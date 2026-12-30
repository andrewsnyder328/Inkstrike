extends RefCounted
## The only combat implementation. Inputs and observations are relative to the other
## fighter. No tree, wall clock, input device or presentation dependencies.

enum { IDLE, WALK, BACK, JUMP, GUARD, JAB, KICK, HEAVY, DASH, HURT, BLOCK, FALL, RISE, KO, AIR,
	GRAB, TOSS, THROWN, SLIP, TURN, PERFECT, BREAKAWAY }
# New commands have their own IDs. They are never passed directly to Fighter.enter().
const THROW := 9
const NEUTRAL_JUMP := 10
const BACK_JUMP := 11
const THROW_RANGE := 104.0
const THROW_START := 7
const THROW_DAMAGE := 10
const THROW_TOTAL := 27
const WAKE_PROTECTION := 5
const PERFECT_WINDOW := 3
const PERFECT_COOLDOWN := 18
const COUNTER_BONUS := 2
const SLIP_TICKS := 18
const TOSS_TICKS := 32
const TOSS_HIT := 21
const LEFT := 80.0
const RIGHT := 1200.0
const LIMIT := 3600
const GAP := 91.0
# Startup counts the first active frame. Recovery and startup exclude hit freeze.
#                         first  active   total  reach  damage stun   freeze  push
const MOVES := {
	JAB:   [5,  3, 17, 122.0,  6, 14, 4, 3.2],
	KICK:  [10, 5, 31, 182.0, 12, 16, 6, 8.5],
	HEAVY: [16, 5, 42, 140.0, 18, 25, 8, 7.5],
	AIR:   [6, 10, 25, 150.0, 10, 16, 5, 6.5],
}

class Fighter:
	var x := 0.0
	var h := 0.0
	var vy := 0.0
	var air_speed := 0.0
	var recoil := 0.0
	var face := 1
	var state := 0
	var age := 0
	var length := 0
	var connected := false
	var landed_hit := false
	var hit_kind := 5
	var combo := 0
	var combo_time := 0
	var ai_wait := 0
	var ai_action := 0
	var air_used := false
	var throw_protection := 0
	var guard_held := false
	var guard_window := 0
	var guard_cooldown := 0

	func enter(next: int, duration: int = 0) -> void:
		state = next
		age = 0
		length = duration
		connected = false
		landed_hit = false

	func free_to_act() -> bool:
		return state <= 2 or state == 4 or (state == 3 and not air_used and h > 25.0)

	func chain_pending() -> bool:
		return state == JAB and landed_hit and age <= 13

	func can_chain() -> bool:
		return chain_pending() and age >= 6

	func in_startup() -> bool:
		if state == GRAB:
			return age + 1 < THROW_START
		return MOVES.has(state) and age + 1 < MOVES[state][0]

	func throwable() -> bool:
		return h <= 0.0 and throw_protection == 0 and state not in [
			JUMP, AIR, HURT, BLOCK, PERFECT, FALL, RISE, KO, BREAKAWAY, TOSS, THROWN, SLIP, TURN]

	func read_guard(action: int) -> void:
		# Track held guard even while locked. An early hold survives wake-up
		# as a normal block, without re-arming perfect guard after every hit.
		guard_cooldown = maxi(0, guard_cooldown - 1)
		guard_window = maxi(0, guard_window - 1)
		var down := action == GUARD
		if not down or not free_to_act() or h > 0.0:
			guard_window = 0
		elif not guard_held and guard_cooldown == 0:
			guard_window = PERFECT_WINDOW
			guard_cooldown = PERFECT_COOLDOWN
		guard_held = down

var fighters: Array[Fighter] = []
var hp: Array[int] = [100, 100]
var ticks := 0
var freeze := 0
var winner := -1
var done := false
var practice := false
var events: Array = []
var rng := RandomNumberGenerator.new()

# During paired moves the two roots follow one shared timeline. Only these
# sequences can temporarily bypass grounded body separation.
var pair_lead := -1
var pair_dir := 1
var pair_x := 0.0
var pair_gap := 0.0

func _init() -> void:
	reset()

func reset(seed_value: int = 0) -> void:
	ticks = 0
	freeze = 0
	done = false
	winner = -1
	practice = false
	pair_lead = -1
	events.clear()
	rng.seed = seed_value
	hp.assign([100, 100])
	fighters.assign([Fighter.new(), Fighter.new()])
	fighters[0].x = 425.0
	fighters[1].x = 855.0
	fighters[1].face = -1

func _control(f: Fighter, action: int, target: Fighter) -> void:
	var dir := 1 if target.x >= f.x else -1
	# A jab may be confirmed into a kick. Holding punch alone never starts the chain.
	var chain := f.can_chain() and action == KICK
	if f.state == JUMP:
		if action in [JAB, KICK, HEAVY] and not f.air_used and f.h > 25.0:
			f.air_used = true
			f.enter(AIR, MOVES[AIR][2])
			events.append(["kick", f.x, f.h, f.face])
		return
	if not f.free_to_act() and not chain:
		return
	f.face = dir
	match action:
		JUMP, NEUTRAL_JUMP, BACK_JUMP:
			f.enter(JUMP)
			f.vy = 16.0
			f.air_speed = f.face * (5.6 if action == JUMP else -4.8 if action == BACK_JUMP else 0.0)
			f.air_used = false
			var cue := "jump" if action == JUMP else "air_back" if action == BACK_JUMP else "air_up"
			events.append([cue, f.x, 0.0, f.face])
		THROW:
			f.enter(GRAB, THROW_TOTAL)
		JAB, KICK, HEAVY:
			f.enter(action, MOVES[action][2])
		DASH:
			f.enter(DASH, 16)
			events.append(["dash", f.x, 0.0, f.face])
		_:
			var next := action if action in [WALK, BACK, GUARD] else IDLE
			if next != f.state:
				f.enter(next)

func _move(f: Fighter) -> void:
	var stride := 0.0
	match f.state:
		WALK: stride = 4.8
		BACK: stride = -3.9
		DASH:
			if f.age < 11:
				stride = 17.0 - 0.95 * f.age
		JAB:
			if f.age < 4: stride = 2.0
			if f.age == 2: events.append(["jab", f.x, f.h, f.face])
		KICK:
			if f.age >= 5 and f.age < 10: stride = 2.4
			if f.age == 6: events.append(["kick", f.x, f.h, f.face])
		GRAB:
			if f.age == 3: events.append(["grab", f.x, 100.0, f.face])
		HEAVY:
			if f.age >= 10 and f.age < 17: stride = 5.0
			if f.age == 11: events.append(["heavy", f.x, f.h, f.face])
	f.x += stride * f.face + f.recoil
	f.recoil *= 0.81 if f.h <= 0.0 else 0.955
	if f.h > 0 or f.vy > 0:
		f.x += f.air_speed
		f.h += f.vy
		f.vy -= 0.84
		if f.h <= 0:
			f.h = 0
			f.air_speed = 0
			f.vy = 0
			f.air_used = false
			events.append(["land", f.x, 0.0, f.face])
			if f.state == JUMP or f.state == AIR:
				f.enter(IDLE)
	f.x = clampf(f.x, LEFT, RIGHT)

func _separate() -> void:
	var a := fighters[0]
	var b := fighters[1]
	if a.x > b.x:
		a = fighters[1]
		b = fighters[0]
	if absf(a.h - b.h) > 116.0:
		return
	var overlap := GAP - (b.x - a.x)
	if overlap > 0:
		a.x = maxf(LEFT, a.x - overlap * 0.5)
		b.x = minf(RIGHT, maxf(a.x + GAP, b.x + overlap * 0.5))
		a.x = minf(a.x, b.x - GAP)

func _contact(f: Fighter, target: Fighter) -> int:
	if f.connected or not MOVES.has(f.state) or target.state in [FALL, RISE, KO]:
		return 0
	var move: Array = MOVES[f.state]
	var frame := f.age + 1
	if frame < move[0] or frame >= move[0] + move[1]:
		return 0
	var distance := (target.x - f.x) * f.face
	if distance < 0.0 or distance > move[3]:
		return 0
	# Sweep the strike across a standing torso. The uppercut can catch high jumps.
	var dh := target.h - f.h
	match f.state:
		JAB:
			if dh > 96 or dh < -47: return 0
		KICK:
			if dh > 109 or dh < -65: return 0
		HEAVY:
			if dh > 185 or dh < -54: return 0
		AIR:
			if dh > 80 or dh < -134: return 0
	return f.state

func _impact(i: int, kind: int, blocked: bool) -> void:
	var f := fighters[i]
	var victim := fighters[1-i]
	var move: Array = MOVES[kind]
	var dir := 1 if victim.x > f.x else -1
	var launch := kind == HEAVY or victim.h > 0.0
	var y := clampf(f.h + (85.0 if kind == AIR else 124.0), victim.h + 30.0, victim.h + 150.0)
	victim.face = -dir
	victim.air_speed = 0.0
	victim.hit_kind = kind
	if blocked:
		var perfect := victim.state == GUARD and victim.guard_window > 0
		victim.guard_window = 0
		freeze = maxi(freeze, 5 if perfect else 3)
		if perfect:
			victim.enter(PERFECT, 5)
			victim.recoil = dir * 1.5
			f.recoil = -dir * 5.5
		else:
			victim.enter(BLOCK, 8 if kind == JAB else 11)
			victim.recoil = dir * 3.0
			f.recoil = -dir * 2.0
		events.append(["perfect" if perfect else "block", victim.x - dir * 32.0, y, dir, 1-i])
		return

	# Only interrupting startup earns the bonus. Active trades and hits
	# during recovery keep their normal damage and combo timing.
	var counter := victim.in_startup()
	var damage: int = move[4] + (COUNTER_BONUS if counter else 0)
	hp[1-i] = maxi(0, hp[1-i] - damage)
	freeze = maxi(freeze, move[6] + (2 if counter else 0))
	f.combo = f.combo + 1 if victim.state == HURT and f.combo_time > 0 else 1
	f.combo_time = 48
	victim.recoil = dir * move[7]
	if launch:
		victim.vy = 10.2 if kind == HEAVY else 4.0
		victim.enter(FALL, 34)
	else:
		victim.enter(HURT, move[5])
	var cue := "smash" if kind == HEAVY else "hit"
	if counter: cue = "counter_smash" if kind == HEAVY else "counter"
	events.append([cue, victim.x - dir * 25.0, y, dir, i])

func _advance(f: Fighter) -> void:
	f.age += 1
	f.combo_time = maxi(f.combo_time - 1, 0)
	f.throw_protection = maxi(f.throw_protection - 1, 0)
	if f.state == JUMP or f.length == 0 or f.age < f.length:
		return
	if f.state == FALL:
		if f.h <= 0.0:
			f.enter(RISE, 13)
	elif f.h > 0.0:
		f.enter(JUMP)
	else:
		if f.state == RISE:
			f.throw_protection = WAKE_PROTECTION
		f.enter(IDLE)

func _grabs(f: Fighter, target: Fighter) -> bool:
	if f.state != GRAB or f.age + 1 != THROW_START or not target.throwable():
		return false
	var d := (target.x - f.x) * f.face
	return d > 0.0 and d <= THROW_RANGE

func _start_pair(i: int, slip: bool) -> void:
	pair_lead = i
	var f := fighters[i]
	var target := fighters[1-i]
	pair_dir = f.face
	pair_x = f.x
	pair_gap = absf(f.x - target.x)
	target.face = -f.face
	for actor in fighters:
		actor.recoil = 0.0
		actor.guard_window = 0
		actor.vy = 0.0
		actor.air_speed = 0.0
	if slip:
		f.enter(SLIP, SLIP_TICKS)
		target.enter(TURN, SLIP_TICKS)
		events.append(["slip", f.x, 0.0, f.face, i])
	else:
		f.enter(TOSS, TOSS_TICKS)
		target.enter(THROWN, TOSS_TICKS)
		events.append(["catch", target.x - f.face * 15.0, 117.0, f.face, i])

# Clamp the pair as a single object. A throw into a wall pushes the thrower
# back, and a side switch can always finish even from the very edge.
func _place_pair(f: Fighter, target: Fighter, origin: float, distance: float) -> void:
	var dx := distance * pair_dir
	f.x = clampf(origin, LEFT - minf(dx, 0.0), RIGHT - maxf(dx, 0.0))
	target.x = f.x + dx

func _pair_tick() -> void:
	var f := fighters[pair_lead]
	var target := fighters[1-pair_lead]
	var t := f.age + 1
	if f.state == SLIP:
		var gap := lerpf(pair_gap, 0.0, smoothstep(1, 9, t)) if t <= 9 else -115.0 * smoothstep(9, 16, t)
		_place_pair(f, target, pair_x + pair_dir * (pair_gap - gap) * .5, gap)
		if t == 11:
			f.face = -pair_dir
			target.face = pair_dir
			events.append(["switch", f.x, 0.0, pair_dir, pair_lead])
	else:
		# Root keyframes synchronized with the throw and the receiver's tumble.
		var gap := 150.0
		if t <= 4:
			gap = lerpf(pair_gap, 72, t / 4.0)
			target.h = t * 4.0
		elif t <= 8:
			gap = lerpf(72, 44, (t - 4) / 4.0)
			target.h = lerpf(16, 70, (t - 4) / 4.0)
		elif t <= 13:
			gap = lerpf(44, 64, (t - 8) / 5.0)
			target.h = lerpf(70, 119, (t - 8) / 5.0)
		elif t <= 17:
			gap = lerpf(64, 112, (t - 13) / 4.0)
			target.h = lerpf(119, 86, (t - 13) / 4.0)
		elif t <= TOSS_HIT:
			gap = lerpf(112, 150, (t - 17) / 4.0)
			target.h = lerpf(86, 0, (t - 17) / 4.0)
		_place_pair(f, target, pair_x, gap)
		if t == TOSS_HIT:
			hp[1-pair_lead] = maxi(0, hp[1-pair_lead] - THROW_DAMAGE)
			target.hit_kind = TOSS
			f.combo = 1
			f.combo_time = 48
			events.append(["toss", target.x, 0.0, pair_dir, pair_lead])
	_advance(f)
	_advance(target)
	if f.state == IDLE:
		pair_lead = -1

func _combat(a: int, b: int) -> void:
	var p := fighters[0]
	var q := fighters[1]
	p.read_guard(a)
	q.read_guard(b)
	if pair_lead == -1:
		if a == DASH and p.can_chain() and q.state == HURT:
			_start_pair(0, true)
		elif b == DASH and q.can_chain() and p.state == HURT:
			_start_pair(1, true)
	if pair_lead >= 0:
		_pair_tick()
		return
	_control(p, a, q)
	_control(q, b, p)
	_move(p)
	_move(q)
	_separate()
	var first := _contact(p, q)
	var second := _contact(q, p)
	if not first and not second:
		# Check both grips before mutating either fighter. A connecting strike
		# always wins on the same frame, regardless of seat or direction.
		var grab_a := _grabs(p, q)
		var grab_b := _grabs(q, p)
		if grab_a and grab_b:
			for fighter in fighters:
				fighter.enter(BREAKAWAY, 14)
				fighter.recoil = -fighter.face * 6.5
			events.append(["tech", (p.x+q.x)*.5, 112.0, p.face])
			return
		if grab_a or grab_b:
			_start_pair(0 if grab_a else 1, false)
			return

	var guard_a := p.state in [GUARD, BLOCK, PERFECT]
	var guard_b := q.state in [GUARD, BLOCK, PERFECT]
	if first:
		p.connected = true
		p.landed_hit = not guard_b and q.h <= 0.0
	if second:
		q.connected = true
		q.landed_hit = not guard_a and p.h <= 0.0
	# Resolve both contacts even if the first one would end the round.
	if first: _impact(0, first, guard_b)
	if second: _impact(1, second, guard_a)
	if not second: _advance(p)
	if not first: _advance(q)

func step(a: int, b: int) -> void:
	events.clear()
	if done:
		return
	ticks += 1
	if freeze > 0:
		freeze -= 1
	else:
		_combat(a, b)
	if practice:
		for i in 2:
			if hp[i] <= 0 or (fighters[i].state <= GUARD and fighters[1-i].combo_time == 0):
				hp[i] = 100
		return
	if ticks >= LIMIT or hp[0] == 0 or hp[1] == 0:
		done = true
		winner = -1 if hp[0] == hp[1] else (0 if hp[0] > hp[1] else 1)
		events.append(["ko", 640.0, 0.0, 0])

func bot(i: int) -> int:
	var f := fighters[i]
	var t := fighters[1-i]
	if freeze > 0: return f.ai_action
	var d := absf(t.x - f.x)
	if f.can_chain():
		var cornered := f.x < LEFT + 140 if f.x < t.x else f.x > RIGHT - 140
		return DASH if cornered and hp[1-i] > 12 else KICK
	if f.ai_wait > 0:
		f.ai_wait -= 1
		return f.ai_action
	var r := rng.randf()
	f.ai_wait = rng.randi_range(5, 13)
	if f.state == JUMP:
		f.ai_action = KICK if f.vy < 2.5 else IDLE
	elif d > 215:
		f.ai_action = WALK if r < .7 else (DASH if r < .89 else JUMP)
	elif d <= THROW_RANGE and t.state == GUARD and r < .74:
		f.ai_action = THROW
	elif t.state == GRAB and d <= THROW_RANGE and r < .45:
		f.ai_action = NEUTRAL_JUMP if r < .25 else BACK_JUMP
	elif t.state in [JAB, KICK, HEAVY, AIR] and r < .48:
		f.ai_action = GUARD
	elif d > 150:
		f.ai_action = KICK if r < .35 else (WALK if r < .73 else (BACK if r < .85 else JUMP))
	elif d > THROW_RANGE and t.state == GUARD and r < .55:
		f.ai_action = WALK
	elif r < .19:
		f.ai_action = JAB
	elif r < .33:
		f.ai_action = HEAVY
	elif r < .49:
		f.ai_action = KICK
	elif r < .67:
		f.ai_action = GUARD
	elif r < .78:
		f.ai_action = THROW if d <= THROW_RANGE else WALK
	elif r < .88:
		f.ai_action = BACK
	elif r < .96:
		f.ai_action = BACK_JUMP if r < .92 else NEUTRAL_JUMP
	else:
		f.ai_action = IDLE
	return f.ai_action

func observation(index: int) -> Array[float]:
	var f := fighters[index]
	var t := fighters[1-index]
	var sense := 1 if f.x < t.x else -1
	var rear := f.x - LEFT if sense == 1 else RIGHT - f.x
	var obs: Array[float] = [
		absf(t.x - f.x) / (RIGHT - LEFT), rear / (RIGHT - LEFT),
		hp[index] / 100.0, hp[1-index] / 100.0,
		clampf(f.h / 300.0, 0.0, 1.0), clampf(t.h / 300.0, 0.0, 1.0),
		clampf(f.vy / 24.0, -1, 1), clampf(t.vy / 24.0, -1, 1),
		maxf(0, f.length - f.age) / 60.0, maxf(0, t.length - t.age) / 60.0,
		maxf(0, LIMIT - ticks) / LIMIT, freeze / 10.0,
		f.state / 14.0, t.state / 14.0,
		float((f.free_to_act() or f.can_chain()) and not freeze and not done),
		float((t.free_to_act() or t.can_chain()) and not freeze and not done)
	]
	for k in 9:
		obs.append(float(k == (KICK if t.state == AIR else t.state)))
	# Extend v1's 25-float prefix. These are observable windows and poses,
	# never an opponent's unexecuted command.
	obs.append(float(f.chain_pending()))
	obs.append(float(t.chain_pending()))
	obs.append(f.throw_protection / float(WAKE_PROTECTION))
	obs.append(t.throw_protection / float(WAKE_PROTECTION))
	obs.append(f.guard_cooldown / float(PERFECT_COOLDOWN))
	obs.append(t.guard_cooldown / float(PERFECT_COOLDOWN))
	obs.append(float(t.in_startup()))
	obs.append(float(f.in_startup()))
	return obs
