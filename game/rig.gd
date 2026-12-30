extends RefCounted
## Fighter animation. Eight landmarks per key: hips, neck, lead elbow/fist,
## rear elbow/fist, front/rear ankle. The knees are solved after interpolation.
const Sim = preload("res://sim.gd")
const BLACK := Color("16181b")
const RED := Color("f34329")
const BLUE := Color("00a9b8")
const PAPER := Color("f6f3eb")
# Strike tracks. The propelling foot stays planted through extension. Hips
# start before the shoulder, which leads the hand by another beat.
const REST = [-5,-80, 11,-134, 50,-112, 78,-145, -2,-96, 32,-126, 54,-8, -54,-8]
const LOW = [-13,-60, 19,-107, 59,-90, 82,-123, -12,-81, 25,-103, 54,-8, -54,-8]
const GUARD = [-12,-71, 5,-121, 48,-109, 55,-154, 29,-91, 38,-137, 54,-8, -54,-8]
const GREETING = [0,-98, 3,-150, 9,-109, 43,-137, 18,-103, 53,-131, 25,-8, -25,-8]
const BOW = [-7,-94, 23,-136, 18,-95, 68,-110, 28,-87, 59,-113, 25,-8, -25,-8]
const FAN = [-8,-81, 3,-135, 38,-142, 70,-173, -28,-106, -59,-98, 42,-21, -45,-8]
const COIL = [-24,-67, -6,-118, 34,-104, 62,-134, -29,-86, 9,-108, 52,-8, -56,-8]
const FIRE = [12,-76, 34,-124, 64,-92, 96,-121, 2,-100, 40,-122, 62,-8, -60,-8]
const JAB = [13,-83, 43,-131, 86,-137, 131,-143, 14,-101, 53,-124, 60,-8, -62,-8]
const SNAP = [18,-82, 49,-128, 92,-133, 139,-139, 27,-93, 61,-119, 60,-8, -62,-8]
const PULL_BACK = [10,-75, 43,-122, 69,-96, 106,-119, 10,-97, 51,-118, 60,-8, -62,-8]
const CHAMBER = [-18,-96, -27,-151, 12,-128, 34,-163, -64,-129, -31,-103, 23,-74, -34,-8]
const ROLL_HIP = [5,-103, -28,-148, 16,-143, 42,-179, -65,-125, -98,-144, 63,-71, -41,-8]
const SIDE = [21,-105, -29,-136, 14,-124, 40,-157, -65,-111, -104,-126, 146,-119, -46,-8]
const HIGH = [23,-110, -30,-134, 11,-115, 36,-152, -61,-105, -102,-113, 136,-161, -46,-8]
const RECHAMBER = [3,-99, -30,-143, 10,-121, 45,-146, -69,-119, -101,-145, 46,-82, -46,-8]
const SET_FOOT = [-6,-80, 0,-135, 36,-109, 66,-135, -32,-103, 4,-85, 61,-23, -46,-8]
const LOAD = [-14,-47, 24,-88, 62,-68, 82,-106, -14,-66, 23,-45, 54,-8, -54,-8]
const DRIVE = [15,-54, 45,-102, 76,-77, 96,-112, 29,-61, 78,-70, 68,-8, -68,-8]
const SWEEP = [27,-72, 63,-112, 44,-78, 76,-102, 95,-83, 136,-106, 58,-8, -63,-10]
const HOOK = [35,-85, 60,-134, 25,-107, 67,-94, 102,-122, 140,-142, 53,-8, -53,-18]
const EXTEND = [33,-98, 51,-152, 12,-131, 54,-116, 95,-162, 114,-205, 48,-8, -38,-27]
const FINISH = [31,-104, 36,-158, -6,-147, 30,-121, 72,-183, 75,-228, 48,-8, -22,-44]
const RECOIL = [23,-96, 22,-150, -14,-125, 30,-118, 64,-161, 88,-196, 48,-8, -42,-16]
const RUN_IN = [13,-50, 57,-84, 19,-61, -21,-71, 94,-62, 117,-101, 65,-8, -75,-16]
const DASH = [3,-57, 54,-83, 12,-66, -34,-79, 18,-59, -26,-49, 18,-28, -95,-14]
const DASH_STEP = [-6,-61, 44,-85, 10,-54, -30,-69, 75,-56, 96,-93, 63,-18, -71,-39]
const DASH_STOP = [-16,-47, 31,-82, 73,-77, 105,-105, -7,-62, -50,-70, 71,-8, -58,-19]
const ASCEND = [-5,-89, 21,-139, 61,-119, 76,-160, -15,-111, -51,-89, 35,-63, -69,-8]
const TUCK = [0,-74, 32,-121, 74,-104, 89,-144, -8,-106, 14,-68, 28,-61, -69,-41]
const DESCEND = [0,-83, 15,-137, 55,-118, 77,-154, -26,-118, -60,-90, 54,-13, -65,-33]
const TAKEOFF = [-2,-76, 17,-127, 58,-110, 82,-144, -18,-100, -56,-77, 41,-38, -57,-5]
const SKY_COIL = [-4,-94, -29,-144, 16,-135, 39,-173, -71,-124, -86,-83, 19,-77, -56,-25]
const FLY = [7,-94, -36,-132, 6,-118, 38,-149, -78,-117, -110,-88, 124,-65, -66,-45]
const FLY_THRUST = [18,-96, -33,-122, 4,-101, 40,-128, -71,-99, -112,-112, 132,-28, -67,-49]
const FLY_FOLLOW = [11,-86, -30,-124, 10,-108, 41,-140, -71,-111, -100,-78, 109,-7, -64,-32]
const FALL_BACK = [-8,-84, -26,-138, 18,-127, 45,-163, -66,-118, -97,-144, 30,-57, -54,-46]
const STAGGER = [-9,-82, -45,-125, -3,-109, 38,-95, -87,-109, -112,-77, 55,-8, -54,-8]
const REEL = [-21,-77, -67,-110, -25,-129, 18,-113, -104,-134, -127,-98, 48,-13, -58,-8]
const BUCKLE = [-17,-57, 23,-97, 62,-76, 28,-55, 0,-60, 41,-76, 54,-8, -59,-8]
const SHELL = [-21,-59, -12,-115, 31,-103, 41,-147, 17,-84, 25,-128, 51,-8, -59,-8]
const TRAIL = [-8,-76, -62,-89, -28,-116, 17,-117, -99,-64, -129,-92, 77,-34, 37,-7]
const PINWHEEL = [4,-76, -44,-50, -52,-92, -15,-114, -71,-84, -104,-54, 79,-131, 111,-74]
const FLAIL = [2,-69, -54,-64, -36,-105, -3,-78, -90,-94, -124,-70, 69,-122, 98,-44]
const DOWN = [0,-16, -57,-23, -21,-48, 19,-20, -92,-41, -127,-12, 106,-9, 69,-10]
const SPRAWL = [0,-16, -56,-26, -14,-38, 23,-16, -88,-57, -125,-42, 100,-42, 78,-52]
const REBOUND = [0,-36, -55,-42, -21,-67, 17,-42, -91,-69, -122,-40, 95,-17, 51,-50]
const ROCK = [-7,-35, -62,-26, -36,-56, 5,-46, -95,-53, -114,-13, 37,-126, -10,-111]
const BRIDGE = [-12,-67, -60,-42, -21,-56, 14,-32, -90,-64, -99,-10, 73,-99, 43,-66]
const KIP = [-14,-78, -42,-125, 1,-135, 36,-104, -69,-91, -81,-49, 55,-20, -50,-8]
const CROUCH = [-9,-38, 28,-81, 64,-57, 82,-95, 13,-44, 34,-10, 54,-8, -61,-8]
const VICTORY = [0,-98, 6,-154, 46,-135, 62,-175, 16,-114, 56,-145, 35,-8, -28,-8]
const SALUTE = [0,-91, 20,-144, 64,-134, 78,-172, 34,-106, 72,-139, 38,-8, -30,-8]
const FLOURISH = [-7,-83, 3,-139, 47,-150, 86,-174, -37,-122, -70,-150, 52,-8, -57,-8]
const FOCUS = [-14,-68, 8,-119, 32,-85, 65,-116, -23,-91, 19,-74, 54,-8, -60,-8]
const KATA = [[0,REST],[8,FOCUS],[14,FLOURISH],[19,FLOURISH],[32,VICTORY],[37,SALUTE],[45,SALUTE],[58,VICTORY]]
# A vertical jump gathers both knees. The retreat leaves the lead hand extended.
const SPRING = [1,-87, 5,-141, 41,-167, 40,-207, -29,-117, -14,-156, 27,-34, -42,-4]
const PIKE = [0,-80, 17,-131, 49,-103, 76,-133, -24,-111, -61,-93, 10,-52, -52,-46]
const DROP = [0,-83, 10,-136, 50,-110, 75,-138, -25,-116, -58,-140, 38,-11, -38,-12]
const REPEL = [-4,-82, -24,-132, 17,-112, 61,-117, -40,-96, -6,-121, 65,-40, -16,-6]
const RETREAT = [5,-81, -19,-130, 21,-119, 56,-145, -57,-111, -18,-97, 34,-58, -30,-33]
const BRACE = [3,-80, 8,-134, 47,-115, 65,-151, -29,-109, -65,-93, 64,-29, -29,-7]
# Grip at 7. On contact pull the wrist in, turn the hip under the falling
# shoulder, then drive the hands past the finish before bringing them back.
const REACH = [10,-69, 26,-119, 66,-108, 105,-130, 44,-81, 86,-95, 57,-8, -62,-8]
const MISS = [26,-69, 68,-104, 106,-91, 135,-66, 71,-64, 111,-47, 64,-8, -62,-8]
const DRAW_IN = [0,-49, 46,-76, 11,-99, 41,-132, 79,-54, 71,-98, 54,-8, -62,-8]
const LEVER = [-10,-47, 18,-93, -22,-112, 1,-153, 57,-105, 49,-149, 54,-8, -62,-8]
const HOIST = [-6,-79, -24,-128, 10,-153, 49,-177, 20,-127, 59,-152, 54,-8, -54,-8]
const CAST = [17,-70, 38,-119, 78,-133, 111,-154, 78,-99, 114,-119, 60,-8, -54,-8]
const FOLLOW = [25,-54, 67,-86, 103,-67, 135,-36, 68,-47, 102,-22, 65,-8, -54,-8]
const REBUFF = [-23,-74, -39,-126, -8,-99, 28,-119, -65,-94, -99,-114, 34,-8, -67,-8]
const DEFLECT = [-12,-68, 3,-119, 40,-100, 53,-145, 46,-125, 66,-165, 53,-8, -56,-8]
const SWAT = [-4,-81, 8,-133, 47,-112, 53,-155, 43,-149, 73,-178, 53,-8, -56,-8]
# The two performers pass at age 9 and reverse facing at 11. Match the
# silhouettes on both sides of the turn with a brief front-facing pose.
const DIP = [9,-60, 53,-88, 89,-73, 118,-96, 16,-78, -21,-54, 71,-8, -66,-8]
const SKIM = [-1,-35, 47,-53, 11,-36, -35,-43, 86,-45, 102,-11, 72,-8, -97,-9]
const PIVOT = [0,-46, 0,-98, 38,-70, 78,-82, -38,-70, -78,-82, 67,-8, -67,-8]
const BRAKE = [3,-60, -30,-102, 9,-88, 50,-108, -57,-73, -95,-54, 75,-22, -65,-8]
const TWIST = [-10,-88, -42,-131, -7,-109, 28,-134, -71,-107, -106,-125, 40,-8, -53,-8]
const OPEN = [0,-87, 0,-141, 37,-122, 70,-146, -37,-122, -70,-146, 45,-8, -45,-8]
# Tuck in body space. Rotation is applied around the hips, independently
# of the throw's world-space arc, so the torso stays rigid through inversion.
const CAUGHT = [3,-80, 8,-134, 39,-106, 61,-147, -24,-105, 14,-91, 49,-8, -52,-8]
const PULL = [0,-75, 3,-129, 44,-127, 74,-101, -26,-102, -13,-64, 42,-8, -52,-12]
const LIFTED = [0,-88, 1,-142, 39,-129, 73,-153, -39,-145, -58,-108, 23,11, -41,-21]
const FLIP = [0,-89, -3,-143, 30,-116, 52,-75, -45,-132, -48,-92, 44,-27, -39,5]
const UNROLL = [0,-68, 6,-121, 43,-103, 59,-62, -31,-132, -72,-108, 27,28, -18,-10]
const FALL_FLAT = [0,-24, 4,-80, -12,-50, 19,-26, 34,-100, 8,-134, 29,78, 13,31]
const IMPACT = [0,-24, -56,-28, -26,-12, -2,-43, -76,-58, -110,-32, 102,-53, 55,-37]
const BOUNCE = [-6,-36, -51,-67, -13,-49, 25,-65, -75,-36, -102,-10, 71,-11, 29,-23]
# The title begins in the long hold of an aerial side kick. A controlled
# landing into a palm strike and a short salute sets up the next leap.
const HERO = [9,-63, -30,-104, 13,-92, 39,-127, -71,-87, -102,-56, 112,-112, -67,-5]
const HERO_CUT = [15,-64, -28,-99, 14,-83, 46,-115, -68,-80, -108,-91, 108,-81, -77,-32]
const HERO_TUCK = [0,-70, 16,-122, 56,-102, 81,-134, -22,-100, -62,-79, 18,-51, -53,-15]
const PALM = [14,-77, 41,-124, 83,-135, 126,-131, 9,-94, 52,-88, 64,-8, -66,-8]
const HERO_LOAD = [-14,-84, -25,-137, 16,-119, 44,-151, -65,-119, -80,-82, 23,-66, -48,-12]
const SHOW = [[0,HERO],[30,HERO],[44,HERO_CUT],[52,HERO_TUCK],[61,CROUCH],[68,LOW],
	[85,REST],[95,COIL],[100,PALM],[108,PALM],[119,FOCUS],[138,VICTORY],[155,VICTORY],
	[167,LOW],[174,CROUCH],[181,HERO_LOAD],[187,HERO],[201,HERO]]
const KEYS = {
	Sim.JAB: [[0,REST],[1.6,COIL],[3.6,FIRE],[5,JAB],[6,SNAP],[7,JAB],[10,PULL_BACK],[13,LOW],[17,REST]],
	Sim.KICK: [[0,REST],[3,LOW],[6,CHAMBER],[8,ROLL_HIP],[10,SIDE],[13,HIGH],[14,HIGH],
		[16,SIDE],[20,RECHAMBER],[24,SET_FOOT],[27,LOW],[31,REST]],
	Sim.HEAVY: [[0,REST],[5,COIL],[10,LOAD],[11,LOAD],[13,DRIVE],[15,SWEEP],[16,HOOK],
		[18,EXTEND],[21,FINISH],[23,FINISH],[27,RECOIL],[32,SET_FOOT],[36,LOW],[42,REST]],
	Sim.DASH: [[0,LOW],[2,RUN_IN],[4,DASH],[7,DASH_STEP],[9,RUN_IN],[12,DASH_STOP],[14,LOW],[16,REST]],
	Sim.AIR: [[0,TUCK],[3,SKY_COIL],[4,ROLL_HIP],[6,FLY],[10,FLY_THRUST],[12,FLY_THRUST],
		[15,FLY_FOLLOW],[19,FALL_BACK],[22,TUCK],[25,DESCEND]],
	Sim.HURT: [[0,STAGGER],[2,REEL],[5,STAGGER],[9,BUCKLE],[12,LOW],[15,REST]],
	Sim.BLOCK: [[0,GUARD],[2,SHELL],[5,GUARD],[8,REST]],
	Sim.RISE: [[0,DOWN],[2,ROCK],[4,BRIDGE],[6,KIP],[8,CROUCH],[10,LOW],[13,REST]],
	Sim.FALL: [[0,STAGGER],[4,TRAIL],[9,PINWHEEL],[14,FLAIL],[18,FLAIL],
		[22,PINWHEEL],[25,SPRAWL],[28,REBOUND],[32,DOWN],[34,DOWN]],
	Sim.KO: [[0,STAGGER],[4,TRAIL],[8,PINWHEEL],[14,FLAIL],[18,FLAIL],
		[21,PINWHEEL],[23,SPRAWL],[27,REBOUND],[32,DOWN],[35,SPRAWL],[40,DOWN]],
	Sim.GRAB: [[0,REST],[2,COIL],[4,FIRE],[7,REACH],[10,MISS],[13,MISS],[17,BUCKLE],[22,COIL],[27,REST]],
	Sim.TOSS: [[0,REACH],[4,DRAW_IN],[8,LEVER],[13,HOIST],[17,CAST],[21,FOLLOW],
		[23,FOLLOW],[26,CROUCH],[28,LOW],[32,REST]],
	Sim.THROWN: [[0,CAUGHT],[4,PULL],[8,LIFTED],[13,FLIP],[17,UNROLL],[21,FALL_FLAT]],
	Sim.BREAKAWAY: [[0,REACH],[3,REBUFF],[5,REEL],[8,REBUFF],[11,LOW],[14,REST]],
	Sim.SLIP: [[0,JAB],[3,DIP],[6,SKIM],[9,SKIM],[10.5,PIVOT],[13,BRAKE],[15,CROUCH],[18,REST]],
	Sim.TURN: [[0,STAGGER],[3,REEL],[6,TWIST],[9,TWIST],[10.5,OPEN],[13,REBUFF],[16,LOW],[18,REST]],
	Sim.PERFECT: [[0,DEFLECT],[2,SWAT],[3,SWAT],[5,REST]],
}
const GET_UP = [[21,IMPACT],[24,BOUNCE],[26,KIP],[28,CROUCH],[30,LOW],[32,REST]]
const JUMPS = [
	[[0,TAKEOFF],[6,ASCEND],[17,TUCK],[23,TUCK],[33,DESCEND],[39,LOW]],
	[[0,TAKEOFF],[6,SPRING],[17,PIKE],[22,PIKE],[32,DROP],[39,LOW]],
	[[0,REPEL],[7,REPEL],[17,RETREAT],[23,RETREAT],[32,BRACE],[39,LOW]]
]
var c: Node2D

func _init(canvas: Node2D) -> void:
	c = canvas

func _mix(a: Array, b: Array, t: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	t = clampf(t,0,1)
	t = lerpf(t, t*t*(3.0 - 2.0*t), .58)
	for i in range(0,16,2):
		p.append(Vector2(lerpf(a[i],b[i],t),lerpf(a[i+1],b[i+1],t)))
	return p

func _key(keys: Array, t: float) -> PackedVector2Array:
	# Tangents follow the line of action across poses. Adjacent copies of a
	# drawing create hard holds. Pinned coordinates do not drift on the hold.
	if t <= 0: return _mix(keys[0][1],keys[0][1],0)
	for k in range(1,keys.size()):
		if t > keys[k][0]: continue
		var u := inverse_lerp(keys[k-1][0],keys[k][0],t)
		var a: Array = keys[maxi(k-2,0)][1]
		var b: Array = keys[k-1][1]
		var d: Array = keys[k][1]
		var e: Array = keys[mini(keys.size()-1,k+1)][1]
		var p := PackedVector2Array()
		for i in range(0,16,2):
			var v := Vector2(b[i],b[i+1]).cubic_interpolate(Vector2(d[i],d[i+1]),
				Vector2(a[i],a[i+1]),Vector2(e[i],e[i+1]),u)
			if b[i] == d[i]: v.x = b[i]
			if b[i+1] == d[i+1]: v.y = b[i+1]
			p.append(v)
		return p
	return _mix(keys[-1][1],keys[-1][1],0)

func _rotate_body(p: PackedVector2Array, angle: float) -> void:
	for i in range(1,8):
		p[i] = p[0] + (p[i]-p[0]).rotated(angle)

func victory(age: float, phase: float) -> PackedVector2Array:
	var p := _key(KATA,age)
	for i in 6:
		p[i].y += sin(phase*.09-i*.12)*1.7*smoothstep(47,60,age)
	return p

func salute(tick: float) -> PackedVector2Array:
	return _key([[0,GREETING],[7,GREETING],[14,BOW],[19,BOW],[25,GREETING],
		[31,FAN],[35,LOW],[38,LOW],[42,GUARD],[47,REST]],tick)

func _footwork(state: int, frame: float, phase: float) -> PackedVector2Array:
	var moving := state == Sim.WALK or state == Sim.BACK
	var speed := 4.8 if state == Sim.WALK else -3.9
	var p := _mix(REST,GUARD,clampf(frame*.45,0,1) if state == Sim.GUARD else 0.0)
	var sway := sin(phase*.104)
	var pulse := sin(phase*.185) + .24*sin(phase*.37)
	if moving:
		# Each half-cycle has eleven planted ticks, then a toe-off and glide.
		# Subtract the exact root displacement until the foot leaves the floor.
		for j in 2:
			var u := fposmod(frame + (11 if j == int(speed > 0.0) else 0),22.0)
			var stride := 5.5 - u if u < 11 else lerpf(-5.5,5.5,smoothstep(11,22,u))
			var lift := sin(PI * maxf(0.0,u-11.0)/11.0)
			p[6+j] = Vector2((43 if j==0 else -43) + speed*stride,-8-lift*(16+4*j))
		sway = sin(frame*TAU/22)
		pulse = cos(frame*TAU/11)
	for i in 6:
		var delay := i*.35
		var bob := pulse*(3.3 if moving else 2.25) - sin(phase*.09-delay)*1.2
		p[i].y += bob + (5 if moving else 0)
		p[i].x += sway*(4.0+delay) + (speed*(1.5 if i else .4) if moving else 0.0)
		if i > 1:
			var offset := 1.0 if i <= 3 else -1.0
			p[i] += offset * Vector2(sway*(9 if moving else 3),sin(phase*.2-delay)*3)
	return p

func pose(state: int, frame: float, phase: float, vy: float = 0, speed: float = 5.6) -> PackedVector2Array:
	if state == Sim.THROWN:
		if frame >= 21.0: return _key(GET_UP,frame)
		var body := _key(KEYS[state],frame)
		_rotate_body(body,1.5 * PI * smoothstep(0.0,20.0,frame))
		return body
	if state == Sim.JUMP:
		# Use vertical speed rather than state age. An air kick can finish
		# before landing and resume the same arc without restarting takeoff.
		var track := 2 if speed < -.1 else 1 if speed <= .1 else 0
		return _key(JUMPS[track],(16.0-vy)/.84)
	if KEYS.has(state):
		var body := _key(KEYS[state],frame)
		if state in [Sim.FALL,Sim.KO] and frame >= 4 and frame < 18:
			_rotate_body(body,-TAU*smoothstep(4.0,18.0,frame))
		return body
	return _footwork(state,frame,phase)

func _bone(a: Vector2, b: Vector2, r: float, s: float, color: Color) -> void:
	if a.distance_squared_to(b) < .01:
		c.draw_circle(a,maxf(r,s),color,true,-1,true)
		return
	var normal := (b-a).normalized().orthogonal()
	c.draw_colored_polygon(PackedVector2Array([a+normal*r,b+normal*s,b-normal*s,a-normal*r]),color)
	c.draw_circle(a,r,color,true,-1,true)
	c.draw_circle(b,s,color,true,-1,true)
	# Thin taper of reflected sky on the upper edge of a solid ink stroke.
	if color.a > .99 and color != PAPER and a.distance_squared_to(b) > 760.0:
		if normal.y > 0: normal = -normal
		var tip := a.lerp(b,.17)+normal*(r*.82)
		var end := a.lerp(b,.84)+normal*(s*.91)
		c.draw_colored_polygon(PackedVector2Array([tip,tip-normal*1.5,end]),color.lightened(.15))

func _leg(hip: Vector2, ankle: Vector2, front: bool, state: int, ink: Color, side: float, frame: float) -> void:
	var span := ankle-hip
	var d := span.length()
	var offset := side * sqrt(maxf(0.0,54.0*54.0-d*d*.25))
	if state in [Sim.FALL,Sim.KO,Sim.RISE]:
		offset *= smoothstep(14.0,61.0,-hip.y)
	var knee := hip.lerp(ankle,.5)+span.normalized().orthogonal()*offset
	var striking := front and state in [Sim.KICK,Sim.AIR,-1] and ankle.y < -18
	var flying := state in [Sim.JUMP,Sim.AIR] or (state == -1 and ankle.y < -12)
	if not front and flying:
		knee = knee.lerp(hip.lerp(ankle,.5)+Vector2(36,22),.85)
	if striking:
		# Lead with the knee as the leg chambers and fold it close on contact.
		var bend := (1.0-smoothstep(53.0,104.0,d))*smoothstep(21,61,-ankle.y)
		knee = knee.lerp(hip+Vector2(58,-19),bend)
	var rotating := (state == Sim.THROWN and frame < 21) or (state in [Sim.FALL,Sim.KO] and frame >= 4 and frame < 19)
	if not rotating:
		knee.y = minf(knee.y,-7.7)
	_bone(hip,knee,9.5,7.7,ink)
	_bone(knee,ankle,7.9,6.4,ink)
	var toes := ankle + Vector2(15*side,1.5)
	if striking:
		toes = ankle + Vector2(14,-9)
	elif rotating:
		toes = ankle + span.normalized().orthogonal()*14.0
	elif ankle.y < -14:
		toes = ankle + Vector2(10,10)*smoothstep(14,22,-ankle.y)+Vector2(15,1)*(1.0-smoothstep(14,22,-ankle.y))
	if not rotating:
		toes.y = minf(toes.y,-6)
	_bone(ankle,toes,7.7,5.7,ink)

func _arm(shoulder: Vector2, elbow: Vector2, fist: Vector2, ink: Color, accent: Color) -> void:
	# Blend toward the two-bone solution. The authored elbow is the pole
	# vector, letting a crossing arm pass smoothly from near side to far.
	var span := fist-shoulder
	var mid := shoulder+span*.5
	var pole := span.normalized().orthogonal()
	var lift := sqrt(maxf(0.0,44.0*44.0-span.length_squared()*.25))
	var side := clampf((elbow-mid).dot(pole)/18.0,-1,1)
	elbow = elbow.lerp(mid+pole*side*lift,.48)
	_bone(shoulder,elbow,8.5,6.5,ink)
	_bone(elbow,fist,7.1,6.1,ink)
	var axis := (fist-elbow).normalized()
	c.draw_line(fist-axis*18,fist-axis*10,accent,13.7,true)
	c.draw_line(fist-axis*22,fist-axis*20,accent,13.5,true)
	c.draw_circle(fist,9.5,ink,true,-1,true)

func _cloth_triangle(a: Vector2, b: Vector2, d: Vector2, ca: Color, cb: Color, cd: Color) -> void:
	if absf((b-a).cross(d-a)) > .015:
		c.draw_polygon(PackedVector2Array([a,b,d]),PackedColorArray([ca,cb,cd]))

func _draw_cloth(cloth: Array, accent: Color) -> void:
	# Interpolate the fold lighting across shared edges so the strip reads
	# as one piece of silk even when it turns completely over.
	for j in range(cloth.size()-1,-1,-1):
		var points: PackedVector2Array = cloth[j]
		var count := points.size()
		if count < 2: continue
		var col := accent.darkened(.24*j)
		var upper := Vector2.ZERO
		var lower := Vector2.ZERO
		var previous := col
		for i in count:
			var u := float(i)/(count-1)
			var dir := (points[mini(i+1,count-1)]-points[maxi(i-1,0)]).normalized()
			var normal := dir.orthogonal()
			var radius := (6.6-1.6*j)*pow(1.0-u,.52)*(.96+.07*sin(9*u))
			var a := points[i]+normal*radius
			var b := points[i]-normal*radius
			var light := clampf(.64+.57*dir.y-.3*absf(dir.y),0,1)
			var silk := col.darkened(.28).lerp(col.lightened(.09),light)
			if i > 0:
				var dark := silk.darkened(.13)
				var last := previous.darkened(.13)
				_cloth_triangle(upper,lower,a,previous,last,silk)
				_cloth_triangle(lower,b,a,last,dark,silk)
				if i < count-2:
					c.draw_line(upper,a,Color(silk.lightened(.46),.7),.9,true)
			previous = silk
			upper = a
			lower = b

func _scarf(start: Vector2, phase: float, amount: float, accent: Color, state: int, frame: float) -> void:
	# Two independent cloth tails. A travelling wave lags changes at the root.
	for j in 2:
		var points := PackedVector2Array()
		var widths: Array[float] = []
		for i in 19:
			var u := i / 18.0
			var wind := sin(phase*.145 - u*6.6 + j*2) * u*11.0
			var drop := (25.0 - 54*amount + j*22) * u + 16*sin(u*PI) + wind
			var tail := Vector2(-(66+52*amount-j*20)*u,drop)
			if state in [Sim.SLIP,Sim.TURN]:
				# The collar pivots first and the tip follows two ticks later.
				var spin := PI * smoothstep(10.0,16.0,frame-u*2.0)
				tail.y *= cos(spin)
				tail = tail.rotated(spin)
				if frame >= 11: tail.x *= -1.0
			if state == Sim.THROWN:
				var lift := smoothstep(3.0,12.0,frame-u*2.0)
				var twist := tail.rotated(lift*(1.16-.46*u))
				twist = twist.lerp(Vector2(-76*u,-5*u-10*sin(u*PI)),smoothstep(18.0,22.0,frame))
				tail = twist.lerp(tail,smoothstep(25.0,31.0,frame))
			points.append(start+tail)
			widths.append((5.8-j)*pow(1.0-u,.48))
		var ra := (points[1]-points[0]).normalized().orthogonal() * widths[0]
		for i in 18:
			var a := points[i]
			var b := points[i+1]
			var normal := (points[mini(18,i+2)]-a).normalized().orthogonal()
			var rb := normal * widths[i+1]
			c.draw_colored_polygon(PackedVector2Array([a+ra,b+rb,b-rb,a-ra]),accent.darkened(j*.16))
			ra = rb

func draw(p: PackedVector2Array, at: Vector2, facing: int, size: float, state: int, phase: float, accent: Color, ghost := 0.0, flash := false, frame := 0.0, cloth: Array = []) -> void:
	c.draw_set_transform(at,0,Vector2(facing*size,size))
	var ink := BLACK if not flash else Color("863126")
	var back := Color("26282a") if not flash else Color("ab4236")
	if ghost > 0:
		ink = Color(accent,ghost)
		back = ink
		accent = ink
	var neck := p[1]
	var hip := p[0]
	var axis := (neck-hip).normalized()
	var side := absf(2.0*smoothstep(8,13,frame)-1.0) if state in [Sim.SLIP,Sim.TURN] else 1.0
	var head := neck + axis * 25.0 + Vector2(3*side,0)
	var breeze := .28
	if state == Sim.JUMP:
		breeze = clampf(.45 + (neck.x-hip.x)*.027,.18,.98)
	elif state in [Sim.AIR,Sim.DASH,Sim.SLIP,-1]:
		breeze = .98
	elif state in [Sim.HEAVY,Sim.KICK,Sim.JAB,Sim.TOSS,Sim.THROWN,Sim.TURN,Sim.PERFECT]:
		breeze = .68
	if ghost < .001 and not cloth.is_empty():
		_draw_cloth(cloth,accent)
	elif ghost < .001 and (neck.y < -45 or state == Sim.THROWN):
		_scarf(neck,phase,breeze,accent,state,frame)
	if ghost < .001 and state in [Sim.SLIP,Sim.TOSS]:
		# Keep two overlapping ink silhouettes legible at the shoulder and grip.
		_bone(hip,neck,13.2,12.6,PAPER)
		c.draw_circle(head,23.4,PAPER,true,-1,true)
		for i in [2,4]:
			_bone(neck,p[i],9.6,8.4,PAPER)
			_bone(p[i],p[i+1],8.4,9.6,PAPER)
	_leg(hip,p[7],false,state,back,side,frame)
	_arm(neck,p[2],p[3],back,PAPER if state == -1 else accent)
	_leg(hip,p[6],true,state,ink,side,frame)
	_bone(hip,neck,11.1,10.4,ink)
	_bone(neck,head,8.5,9.0,ink)
	c.draw_circle(head,21.4,ink,true,-1,true)
	if ghost < .001:
		c.draw_arc(head,18.4,-2.76,-1.20,16,ink.lightened(.19),1.5,true)
	_arm(neck,p[4],p[5],ink,accent)
	# Collar follows the line of the shoulders.
	var across := axis.orthogonal()
	if state == -1:
		_bone(neck+across*10,neck-across*10+axis*2.0,6.8,7.2,BLACK)
	_bone(neck+across*10,neck-across*10+axis*2.0,5.1,5.7,accent)
	c.draw_set_transform(Vector2.ZERO)

func _title_root(at: Vector2,t: float) -> Vector2:
	var ground := smoothstep(45,61,t)*(1.0-smoothstep(174,189,t))
	var snap := smoothstep(87,100,t)*(1.0-smoothstep(107,121,t))
	var gather := smoothstep(43,49,t)*(1.0-smoothstep(49,57,t))
	var takeoff := smoothstep(175,182,t)*(1.0-smoothstep(184,193,t))
	return at+Vector2(23-snap*5,49*2.68*ground+14*gather+21*takeoff)

func hero(at: Vector2, phase: float) -> void:
	var t := fposmod(phase,201.0)
	var p := _key(SHOW,t)
	var ground := smoothstep(45,61,t)*(1.0-smoothstep(174,189,t))
	var loc := _title_root(at,t)
	for i in 6:
		p[i].y += sin(phase*.078-i*.35)*1.8
	# The title has no combat roots. Sample a trailing wave in the space
	# behind the collar, leaving the buttons and lower control strip clear.
	var cloth: Array = []
	for j in 2:
		var tail := PackedVector2Array()
		for i in 17:
			var u := i/16.0
			var wave := phase*.115-u*6.3-j*.8
			var x := -(p[1].x+119-j*16)*u
			var y := u*(14*j+11*sin(wave*1.55)+12*ground)+sin(wave)*18*u
			tail.append(p[1]+Vector2(x,y))
		cloth.append(tail)
	if (t>=35 and t<=55) or (t>=99 and t<=105) or (t>=181 and t<=193):
		for lag in [5,2]:
			var old := _key(SHOW,t-lag)
			draw(old,_title_root(at,t-lag),-1,2.68,-1,phase,RED,.075 if lag>2 else .14)
	draw(p,loc,-1,2.68,-1,phase,RED,0.0,false,t,cloth)
