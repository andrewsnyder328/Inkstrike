extends RefCounted
## The only combat implementation. Inputs and observations are relative to the other
## fighter. No tree, wall clock, input device or presentation dependencies.

enum { IDLE, WALK, BACK, JUMP, GUARD, JAB, KICK, HEAVY, DASH, HURT, BLOCK, FALL, RISE, KO, AIR }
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

	func enter(next: int, duration: int = 0) -> void:
		state = next
		age = 0
		length = duration
		connected = false
		landed_hit = false

	func free_to_act() -> bool:
		return state <= 2 or state == 4 or (state == 3 and not air_used and h > 25.0)

	func can_chain() -> bool:
		return state == 5 and landed_hit and age >= 6 and age <= 13

var fighters: Array[Fighter] = []
var hp: Array[int] = [100, 100]
var ticks := 0
var freeze := 0
var winner := -1
var done := false
var practice := false
var events: Array = []
var rng := RandomNumberGenerator.new()

func _init() -> void:
	reset()

func reset(seed_value: int = 0) -> void:
	ticks = 0
	freeze = 0
	done = false
	winner = -1
	practice = false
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
		JUMP:
			f.enter(JUMP)
			f.vy = 16.0
			f.air_speed = f.face * 5.6
			f.air_used = false
			events.append(["jump", f.x, 0.0, f.face])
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
	var contact_height := clampf(f.h + (85.0 if kind == AIR else 124.0), victim.h + 30.0, victim.h + 150.0)
	victim.face = -dir
	victim.air_speed = 0.0
	victim.hit_kind = kind
	if blocked:
		freeze = maxi(freeze, 3)
		victim.enter(BLOCK, 8 if kind == JAB else 11)
		victim.recoil = dir * 3.0
		f.recoil = -dir * 2.0
		events.append(["block", victim.x - dir * 32.0, contact_height, dir])
	else:
		hp[1-i] = maxi(0, hp[1-i] - move[4])
		freeze = maxi(freeze, move[6])
		f.combo = f.combo + 1 if victim.state == HURT and f.combo_time > 0 else 1
		f.combo_time = 48
		victim.recoil = dir * move[7]
		if launch:
			victim.vy = 10.2 if kind == HEAVY else 4.0
			victim.enter(FALL, 34)
		else:
			victim.enter(HURT, move[5])
		events.append(["smash" if kind == HEAVY else "hit", victim.x - dir * 25.0, contact_height, dir])

func _advance(f: Fighter) -> void:
	f.age += 1
	f.combo_time = maxi(f.combo_time - 1, 0)
	if f.state == JUMP or f.length == 0 or f.age < f.length:
		return
	if f.state == FALL:
		if f.h <= 0.0:
			f.enter(RISE, 13)
	elif f.h > 0.0:
		f.enter(JUMP)
	else:
		f.enter(IDLE)

func step(a: int, b: int) -> void:
	events.clear()
	if done:
		return
	ticks += 1
	if freeze > 0:
		freeze -= 1
	else:
		var p := fighters[0]
		var q := fighters[1]
		_control(p, a, q)
		_control(q, b, p)
		_move(p)
		_move(q)
		_separate()
		var first := _contact(p, q)
		var second := _contact(q, p)
		var guard_a := p.state in [GUARD, BLOCK] and second != HEAVY
		var guard_b := q.state in [GUARD, BLOCK] and first != HEAVY
		if first:
			p.connected = true
			p.landed_hit = not guard_b
		if second:
			q.connected = true
			q.landed_hit = not guard_a
		# Resolve both contacts even if the first one would end the round.
		if first: _impact(0, first, guard_b)
		if second: _impact(1, second, guard_a)
		if not second: _advance(p)
		if not first: _advance(q)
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
	if f.ai_wait > 0:
		f.ai_wait -= 1
		return f.ai_action
	var d := absf(t.x - f.x)
	var r := rng.randf()
	f.ai_wait = rng.randi_range(5, 13)
	if d > 215:
		f.ai_action = WALK if r < .75 else (DASH if r < .91 else JUMP)
	elif f.state == JUMP:
		f.ai_action = KICK if f.vy < 2.5 else IDLE
	elif t.state in [JAB, KICK, AIR] and r < .48:
		f.ai_action = GUARD
	elif d > 150:
		f.ai_action = KICK if r < .35 else (WALK if r < .73 else (BACK if r < .85 else JUMP))
	elif r < .19:
		f.ai_action = JAB
	elif r < .36:
		f.ai_action = HEAVY
	elif r < .55:
		f.ai_action = KICK
	elif r < .78:
		f.ai_action = GUARD
	elif r < .91:
		f.ai_action = BACK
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
	return obs
