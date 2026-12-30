extends RefCounted
## One fighter's visual state, sampled at the same fixed rate as combat.
## Coordinates use the arena floor as y=0. No camera or device input feeds
## into the solver. Hit stop and pause simply stop taking samples.
const Sim = preload("res://sim.gd")
const Rig = preload("res://rig.gd")
const LINKS := 16
const SAMPLES := 7

var pose := PackedVector2Array()
var root := Vector2.ZERO
var face := 1
var st := -1
var age := 0.0
var phase := 0.0
var history: Array = []
var cloth: Array = []
var _ribbons: Array = []
var _previous: Array = []
var _from := PackedVector2Array()
var _mix_ticks := 0
var _elapsed := 0
var _previous_x := 0.0
var _pivot := 0.0
var _compression := 0.0
var _landing_speed := 0.0
var _ending := false
var _lift := 0.0
var _contact_gap := 0.0

func world(local: Vector2) -> Vector2:
	return root + Vector2(local.x*face, local.y)

func _blend_length(state: int) -> int:
	match state:
		Sim.BLOCK, Sim.PERFECT, Sim.HURT, Sim.FALL, Sim.TOSS, Sim.THROWN, Sim.BREAKAWAY:
			return 0
		Sim.JAB, Sim.GUARD, Sim.DASH, Sim.SLIP, Sim.TURN:
			return 2
		Sim.JUMP, Sim.AIR, Sim.GRAB, Sim.KICK, Sim.HEAVY:
			return 3
		Sim.KO:
			return 4
		_: return 5

func _begin_blend(next: int, dir: int, length: int) -> void:
	_from = pose.duplicate()
	_elapsed = 0
	_mix_ticks = 0 if pose.is_empty() else length
	if face != dir and not _from.is_empty():
		# Preserve world positions when the feet switch leads after a cross-up.
		for k in 8:
			_from[k].x *= -1.0
		var ankle := _from[6]
		_from[6] = _from[7]
		_from[7] = ankle
	_pivot = _previous_x
	_lift = 0.0
	_contact_gap = 0.0
	st = next
	face = dir

func _blend() -> void:
	_elapsed += 1
	if _elapsed > _mix_ticks:
		return
	# Settle the hips ahead of the extremities. Entry weights reach 1 before
	# the first active strike frame, including a jab cancelled straight into K.
	for k in 8:
		var lag := .38 if k in [3, 5, 6] else .18 if k > 0 else 0.0
		var u := smoothstep(-.25, _mix_ticks, _elapsed-lag)
		pose[k] = _from[k].lerp(pose[k],u)

func _contact(f: Sim.Fighter, other: Sim.Fighter) -> void:
	if st not in [Sim.JAB, Sim.KICK, Sim.HEAVY, Sim.AIR]:
		return
	var gap := (other.x-f.x)*face
	var first: int = Sim.MOVES[st][0]
	if f.connected and _contact_gap == 0.0:
		_contact_gap = maxf(1.0,gap)
		_lift = clampf(other.h-f.h, -126.0, 160.0)
	if _contact_gap > 0.0:
		gap = _contact_gap
	elif gap < 0 or gap > Sim.MOVES[st][3]+14:
		return
	else:
		_lift = clampf(other.h-f.h, -126.0, 160.0)
	var extension := smoothstep(first-3.0,first,age)
	extension *= 1.0 - smoothstep(first+3.0,first+9.0,age)
	match st:
		Sim.JAB:
			var reach := clampf(gap-15.0, 77, 124)
			var aim := Vector2(reach, -133.0-minf(31, _lift*.4))
			pose[3] = pose[3].lerp(aim, extension*.87)
			pose[2] += Vector2(-12,20) * extension * clampf((118-gap)/27.0,0,1)
		Sim.KICK:
			# Near the chest, fold the heel back and lead with the knee.
			var close := 1.0 - smoothstep(94,132,gap)
			var aim := Vector2(clampf(gap-25,64,150), -128.0 - _lift*.3)
			aim = aim.lerp(Vector2(30,-67),close)
			pose[6] = pose[6].lerp(aim, extension*.9)
		Sim.HEAVY:
			var dx := clampf(gap - 130.0, -28.0, 9.0)
			pose[5] += Vector2(dx,-minf(20.0, _lift*.2))*extension
			pose[4] += Vector2(dx*.56,0)*extension
		Sim.AIR:
			# Direct descending kicks down toward the opponent instead of
			# leaving the extended foot above their head at impact.
			var aim := Vector2(clampf(gap-22,60,122),clampf(-120-_lift,-114,1))
			pose[6] = pose[6].lerp(aim, extension*.91)

func sample(rig: Rig, f: Sim.Fighter, other: Sim.Fighter, clock: float, finish: int, lost: bool, won: bool, intro := 0) -> void:
	var ending := finish > (9 if lost else 14)
	var next := f.state
	var frame := float(f.age)
	var origin := Vector2(f.x,-f.h)
	if ending and lost:
		next = Sim.KO
		frame = finish-9
		if f.state == Sim.THROWN:
			# A throw already finished on the floor. Let the body settle there.
			frame += 23.0
		else:
			var u := clampf(frame/23.0,0.0,1.0)
			var power := 1.36 if f.hit_kind == Sim.HEAVY else .87
			origin.x = clampf(f.x-face*85.0*power*(1.0-pow(1.0-u,2.0)), Sim.LEFT,Sim.RIGHT)
			origin.y = -f.h * (1.0-u) - 4.0*u*(1.0-u)*56*power
	elif ending:
		next = Sim.IDLE
		frame = finish-14
		origin.y *= 1.0-smoothstep(0,12,frame)
	elif next == Sim.FALL and f.h > 0:
		frame = minf(frame,18.0+7.0*clampf(1.0-f.h/52.0,0,1))

	if not pose.is_empty() and root.distance_to(origin) > 100.0:
		# A direct practice reposition or replay seek is a cut, not a dash.
		history.clear()
		_ribbons.clear()
		_previous.clear()
		pose.clear()
		_mix_ticks = 0
	if not pose.is_empty():
		history.push_front([root,face,pose,st,age])
		if history.size() > SAMPLES: history.pop_back()
	else:
		_previous_x = origin.x
	var landed := root.y < -0.1 and origin.y == 0.0 and st in [Sim.JUMP, Sim.AIR]
	if st != next or _ending != ending or (f.face != face and next not in [Sim.TURN,Sim.SLIP]) or pose.is_empty():
		_begin_blend(next, f.face, 8 if ending and not lost else _blend_length(next))
		_ending = ending
	face = f.face
	root = origin
	age = frame
	phase = clock
	if intro > 0:
		pose = rig.salute(47-intro)
	elif ending and not lost:
		pose = rig.victory(age,phase) if won else rig._mix(Rig.REST,Rig.LOW,smoothstep(0,16,age))
	else:
		pose = rig.pose(st,age,phase,f.vy,f.air_speed*f.face)
		_contact(f,other)
		if st in [Sim.KICK,Sim.HEAVY,Sim.JAB]:
			var travel := clampf((origin.x - _pivot)*face,-10,22)
			var release := 1.0-smoothstep(4, 15 if st != Sim.HEAVY else 22, age)
			pose[7].x -= travel * release * .72
	_blend()
	_previous_x = origin.x
	if landed:
		_landing_speed = 10.0
		_compression = 3.0
	_landing_speed = _landing_speed*.62 - _compression*.22
	_compression += _landing_speed
	if st in [Sim.IDLE,Sim.WALK,Sim.BACK,Sim.GUARD]:
		for j in 6:
			pose[j] += Vector2(_compression*.32, _compression*(.85 if j==0 else 1.3))
	if root.y == 0:
		for k in [6,7]: pose[k].y = minf(-7.5, pose[k].y)
	_simulate_cloth()

func _simulate_cloth() -> void:
	# Two independent ribbons in world space. Neck acceleration and turns
	# pull the fabric, with a wind field and an inextensible rope constraint.
	var neck := world(pose[1])
	cloth.clear()
	for j in 2:
		var length := 7.5 if j == 0 else 5.65
		if _ribbons.size() <= j:
			var seed := PackedVector2Array()
			for i in LINKS+1:
				var u := float(i)/LINKS
				seed.append(neck + Vector2(-face * i * length * .86, sin(u*PI)*16.0+u*(11+j*27)))
			_ribbons.append(seed)
			_previous.append(seed.duplicate())
		var nodes: PackedVector2Array = _ribbons[j]
		var prev: PackedVector2Array = _previous[j]
		var pull := neck - nodes[0]
		var rush := clampf(pull.x*face*.07, -.9, 1.0)
		var tangent := Vector2(-face,.53+j*.4-rush*.57).normalized()
		var turning := st in [Sim.SLIP,Sim.TURN] and age >= 8.0 and age <= 16.0
		for i in range(1,LINKS+1):
			var u := float(i)/LINKS
			var wind := sin(phase*.16-u*5.1+j*2.3)*1.26 + sin(phase*.071-u*4.2)*.48
			var v := (nodes[i]-prev[i]).limit_length(15.0)
			prev[i] = nodes[i]
			var flow := Vector2(-face*(1.72+.65*rush),.59+j*.46+wind)
			if turning: flow.y -= 3.3
			# A light breeze straightens the tails between changes of direction.
			# Keep the restoring force small while the fabric whips around.
			var rest := neck + Vector2(-face*i*length*.92, u*(15+j*22)+sin(u*PI)*13)
			var bias := .008 if turning else .034
			flow += (rest-nodes[i]).limit_length(64)*bias
			nodes[i] += v*.856 + flow + pull*pow(1-u,2.6)*.58
		nodes[0] = neck
		# Relax high-frequency bends before enforcing a fixed segment length.
		for i in range(1, LINKS):
			nodes[i] = nodes[i].lerp((nodes[i-1]+nodes[i+1])*.5, .34)
		for i in range(1,LINKS+1):
			var d := (nodes[i]-nodes[i-1]).normalized()
			if d == Vector2.ZERO: d = tangent
			tangent = tangent.lerp(d, .54 if i < 3 else .76).normalized()
			nodes[i] = nodes[i-1] + tangent*length
			nodes[i].y = minf(nodes[i].y,-3.4)
		_previous[j] = prev
		_ribbons[j] = nodes
		var local := PackedVector2Array()
		for pt in nodes:
			local.append((pt-root)*Vector2(face,1))
		cloth.append(local)

func trace_strength() -> float:
	match st:
		Sim.DASH: return .16 * smoothstep(0,4,age) * (1.0-smoothstep(10,15,age))
		Sim.SLIP: return .19 * smoothstep(1,6,age) * (1.0-smoothstep(10,15,age))
		Sim.HEAVY: return .14 * smoothstep(11,16,age) * (1.0-smoothstep(19,24,age))
		Sim.KICK: return .11 * smoothstep(6,10,age) * (1.0-smoothstep(12,17,age))
		Sim.AIR: return .14 * smoothstep(1,5,age) * (1.0-smoothstep(11,16,age))
		Sim.THROWN: return .115 * smoothstep(3,11,age) * (1.0-smoothstep(17,21,age))
		Sim.KO: return .11 * smoothstep(2,6,age) * (1.0-smoothstep(15,22,age))
		_: return 0.0
