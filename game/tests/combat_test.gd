extends SceneTree
## Run with: godot --headless --path game --script res://tests/combat_test.gd

const Sim = preload("res://sim.gd")
var failures := 0
var checked_ticks := 0

func _initialize() -> void:
	_strikes()
	_guard()
	_counters()
	_throws()
	_wake_up()
	_branches()
	_movement()
	_outcomes()
	_symmetry()
	_replays()
	print("Combat tests: %d failures, %d replay ticks checked." % [failures, checked_ticks])
	quit(1 if failures else 0)

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _pair(distance: float = 100.0) -> Sim:
	var sim := Sim.new()
	sim.fighters[0].x = 640.0 - distance * 0.5
	sim.fighters[1].x = 640.0 + distance * 0.5
	return sim

func _repeat(sim: Sim, count: int, a: int = Sim.IDLE, b: int = Sim.IDLE) -> void:
	for tick in count:
		sim.step(a, b)

func _emitted(sim: Sim, event: String) -> bool:
	for e in sim.events:
		if e[0] == event:
			return true
	return false

func _at_wall(attacker: int, wall: float, distance: float = Sim.GAP) -> Sim:
	var sim := Sim.new()
	sim.fighters[1-attacker].x = wall
	sim.fighters[attacker].x = wall + (distance if wall == Sim.LEFT else -distance)
	return sim

func _step_as(sim: Sim, attacker: int, action: int, reply: int) -> void:
	if attacker == 0:
		sim.step(action, reply)
	else:
		sim.step(reply, action)

func _strikes() -> void:
	# Expected first hit tick, health lost, freeze duration. Check either side.
	for row in [[Sim.JAB, 5, 6, 4], [Sim.KICK, 10, 12, 6], [Sim.HEAVY, 16, 18, 8]]:
		var move: int = row[0]
		for side in 2:
			var sim := _pair()
			var name := "attack %d, seat %d: " % [move, side]
			sim.step(move if side == 0 else 0, move if side == 1 else 0)
			_repeat(sim, row[1] - 2)
			_check(sim.hp == [100, 100], name + "no premature hit")
			sim.step(0, 0)
			_check(sim.hp[1-side] == 100 - row[2] and sim.freeze == row[3], name + "impact")
			var paused := _pose(sim)
			_repeat(sim, row[3], Sim.DASH, Sim.JUMP)
			_check(sim.freeze == 0 and _pose(sim) == paused and sim.events.is_empty(), name + "hitstop")
			_repeat(sim, 60)
			_check(sim.hp[1-side] == 100 - row[2] and sim.hp[side] == 100, name + "one hit only")
			_check(sim.fighters[0].state == Sim.IDLE and sim.fighters[1].state == Sim.IDLE, name + "recovery")
		var guarded := _pair()
		_repeat(guarded, row[1], move, Sim.GUARD)
		_check(guarded.hp[1] == 100 and guarded.fighters[1].state == Sim.BLOCK, "guard stops strike %d" % move)
		var whiff := Sim.new()
		_repeat(whiff, row[1] + 6, move)
		_check(whiff.hp[1] == 100, "out of range attack %d" % move)
	var combo := _pair()
	combo.step(Sim.JAB, 0)
	_repeat(combo, 4, Sim.KICK)
	_check(combo.observation(0)[14] == 0 and combo.observation(0)[15] == 0, "freeze marks both controls unavailable")
	_repeat(combo, 5, Sim.KICK)
	_check(combo.observation(0)[14] == 1 and combo.observation(1)[15] == 1, "both agents see the combo opportunity")
	_repeat(combo, 11, Sim.KICK)
	_check(combo.hp[1] == 82 and combo.fighters[0].combo == 2, "confirmed jab to kick")
	var guarded_combo := _pair()
	_repeat(guarded_combo, 5, Sim.JAB, Sim.GUARD)
	_repeat(guarded_combo, 8, Sim.KICK)
	_check(guarded_combo.fighters[0].state == Sim.JAB, "blocked jab cannot cancel into kick")

func _guard() -> void:
	# The jab hits on tick 5. A fresh guard on 3, 4 or 5 gets the timed reward.
	var ordinary_gap := 0.0
	for start in range(1, 6):
		var sim := _pair()
		for tick in range(1, 6):
			sim.step(Sim.JAB, Sim.GUARD if tick >= start else Sim.IDLE)
		var perfect := start >= 3
		_check(sim.hp == [100, 100] and sim.fighters[1].state == (Sim.PERFECT if perfect else Sim.BLOCK), "guard pressed on tick %d" % start)
		_check(_emitted(sim, "perfect" if perfect else "block"), "guard feedback")
		_repeat(sim, sim.freeze + 5, 0, Sim.GUARD)
		var gap := sim.fighters[1].x - sim.fighters[0].x
		if perfect:
			_check(sim.fighters[1].free_to_act() and gap > ordinary_gap, "perfect guard shortens stun and increases separation")
		else:
			_check(not sim.fighters[1].free_to_act(), "regular block takes longer to recover")
			ordinary_gap = gap
	var tap := _pair()
	tap.step(Sim.JAB, Sim.GUARD)
	_repeat(tap, 3)
	tap.step(0, Sim.GUARD)
	_check(tap.fighters[1].state == Sim.BLOCK, "rapid guard tapping cannot renew the perfect window")
	var rearmed := _pair()
	rearmed.step(0, Sim.GUARD)
	_repeat(rearmed, 13)
	_repeat(rearmed, 4, Sim.JAB)
	rearmed.step(0, Sim.GUARD)
	_check(rearmed.fighters[1].state == Sim.PERFECT, "guard re-arms after 18 live ticks")
	var punish := _pair()
	_repeat(punish, 16, Sim.HEAVY, Sim.GUARD)
	_repeat(punish, 30, Sim.GUARD, Sim.KICK)
	_check(punish.hp == [88, 100], "guarded uppercut can be punished before recovery")
	var anti_air := _pair()
	_repeat(anti_air, 16, Sim.HEAVY, Sim.NEUTRAL_JUMP)
	_check(anti_air.hp[1] == 82 and anti_air.fighters[1].state == Sim.FALL, "uppercut still catches a high jump")

func _counters() -> void:
	# Land a strike during the opposing attack's startup.
	for side in 2:
		for row in [[Sim.JAB, Sim.THROW, 5, 8], [Sim.KICK, Sim.HEAVY, 10, 14], [Sim.HEAVY, Sim.JAB, 16, 20]]:
			var sim := _pair()
			for tick in range(1, row[2]+1):
				var defending: int = row[1] if row[0] != Sim.HEAVY or tick >= 13 else Sim.IDLE
				_step_as(sim, side, row[0], defending)
			_check(sim.hp[side] == 100 and sim.hp[1-side] == 100-row[3], "startup interruption damage")
			_check(sim.freeze == Sim.MOVES[row[0]][6]+2, "counter adds two ticks of hitstop")
			_check(_emitted(sim, "counter_smash" if row[0] == Sim.HEAVY else "counter"), "counter feedback")
		var tie := _pair()
		# Start a jab two ticks later so strike and grab both become active on tick 7.
		for tick in range(1, 8):
			_step_as(tie, side, Sim.JAB if tick >= 3 else Sim.IDLE, Sim.THROW)
		_check(tie.hp[1-side] == 94 and tie.hp[side] == 100 and not _emitted(tie, "counter"), "active strike wins over simultaneous throw without bonus")
	var combo := _pair()
	_repeat(combo, 5, Sim.JAB, Sim.THROW)
	_repeat(combo, 20, Sim.KICK, Sim.GUARD)
	_check(combo.hp[1] == 80 and combo.fighters[0].combo == 2, "counter jab still confirms and awards the bonus once")
	var recovery := _pair(105)
	_repeat(recovery, 7, Sim.THROW)
	_repeat(recovery, 5, 0, Sim.JAB)
	_check(recovery.hp == [94, 100] and _emitted(recovery, "hit"), "whiff recovery is not startup")

func _throws() -> void:
	for side in 2:
		for wall in [Sim.LEFT, Sim.RIGHT]:
			var sim := _at_wall(side, wall, 104)
			var a := sim.fighters[side]
			var b := sim.fighters[1-side]
			for tick in 6:
				_step_as(sim, side, Sim.THROW, Sim.GUARD)
			_check(a.state == Sim.GRAB and b.state == Sim.GUARD, "six ticks before grab connects")
			_step_as(sim, side, Sim.IDLE, Sim.GUARD)
			_check(a.state == Sim.TOSS and b.state == Sim.THROWN and _emitted(sim, "catch"), "throw reaches 104 through guard")
			var active := 0
			var slams := 0
			var peak := 0.0
			# Try to interrupt both participants every tick, even during the slam.
			while a.state == Sim.TOSS and sim.ticks < 70:
				if not sim.freeze:
					active += 1
				_step_as(sim, side, Sim.HEAVY, Sim.NEUTRAL_JUMP)
				peak = maxf(peak, b.h)
				_check(_valid(sim), "throw stays within the stage")
				if _emitted(sim, "toss"):
					slams += 1
					_check(active == 21, "slam cue on landing")
				_check(sim.hp[side] == 100 and sim.hp[1-side] == (90 if active >= 21 else 100), "damage applies once at ground contact")
			_check(active == 32 and peak > 80 and slams == 1, "synchronized toss duration and arc")
			_check(a.state == Sim.IDLE and b.state == Sim.IDLE and b.h == 0 and is_equal_approx((b.x-a.x)*a.face, 150.0), "throw separates and releases both fighters")
	var miss := _pair(105)
	miss.step(Sim.THROW, 0)
	_repeat(miss, 25)
	_check(miss.fighters[0].state == Sim.GRAB and miss.hp == [100, 100], "105 is outside throw range")
	miss.step(0, 0)
	_check(miss.fighters[0].state == Sim.IDLE, "throw miss recovers after 27 ticks")
	var late_guard := _pair()
	_repeat(late_guard, 6, Sim.THROW)
	late_guard.step(0, Sim.GUARD)
	_check(late_guard.fighters[1].state == Sim.THROWN, "fresh guard cannot parry a throw")
	_repeat(late_guard, 10)
	late_guard.reset()
	var clean := Sim.new()
	_repeat(late_guard, 32)
	_repeat(clean, 32)
	_check(_pose(late_guard) == _pose(clean), "reset cancels the throw and pending slam")
	var tech := _pair()
	_repeat(tech, 7, Sim.THROW, Sim.THROW)
	_check(tech.fighters[0].state == Sim.BREAKAWAY and tech.fighters[1].state == Sim.BREAKAWAY and _emitted(tech, "tech"), "simultaneous throw break")
	_repeat(tech, tech.freeze + 14)
	_check(tech.hp == [100, 100] and tech.fighters[1].x-tech.fighters[0].x > 104 and tech.fighters[1].state == Sim.IDLE, "throw break releases safely")
	for action in [Sim.JUMP, Sim.NEUTRAL_JUMP, Sim.BACK_JUMP, Sim.BACK]:
		var evade := _pair(Sim.GAP)
		_repeat(evade, 6, Sim.THROW, action if action == Sim.BACK else 0)
		evade.step(0, action)
		_check(evade.fighters[0].state == Sim.GRAB and evade.fighters[1].state != Sim.THROWN, "escape grab with action %d" % action)
	for state in [Sim.HURT, Sim.BLOCK, Sim.PERFECT, Sim.FALL, Sim.RISE]:
		var locked := _pair()
		_repeat(locked, 6, Sim.THROW)
		locked.fighters[1].enter(state, 2)
		locked.step(0, 0)
		_check(locked.fighters[1].state == state, "throw protection during state %d" % state)
	var lethal := _pair()
	lethal.hp[1] = 10
	lethal.step(Sim.THROW, 0)
	_repeat(lethal, 48)
	_check(lethal.done and lethal.winner == 0 and lethal.hp[1] == 0, "slam can end the round")

func _wake_up() -> void:
	# Replay the original unavoidable corner loop, then test each throw window.
	for side in 2:
		for wall in [Sim.LEFT, Sim.RIGHT]:
			var sim := _at_wall(side, wall)
			for tick in range(1, 297):
				_step_as(sim, side, Sim.HEAVY if (tick-1)%56 == 0 else 0, Sim.GUARD if tick > 16 else 0)
				if tick == 72:
					_check(sim.fighters[1-side].state == Sim.BLOCK, "held guard on wake-up blocks the first vulnerable tick")
			_check(sim.hp[1-side] == 82 and not sim.done, "guard stops repeated corner launches")
	for wake_tick in range(1, 7):
		var sim := _at_wall(0, Sim.RIGHT)
		var target_tick := 71 + wake_tick
		for tick in range(1, target_tick+1):
			var command: int = Sim.HEAVY if tick == 1 else (Sim.THROW if tick == target_tick-6 else 0)
			sim.step(command, 0)
		_check((sim.fighters[1].state == Sim.THROWN) == (wake_tick == 6), "throw protection on wake tick %d" % wake_tick)

func _branches() -> void:
	# Check every phase of the agents' six-tick action repeat against a
	# defender who holds guard from the instant the jab connects.
	for offset in 6:
		for follow in [Sim.KICK, Sim.DASH]:
			var timed := _pair()
			_repeat(timed, 5, Sim.JAB)
			_repeat(timed, offset, 0, Sim.GUARD)
			_check(timed.observation(0)[25] == 1, "agent can see confirmed jab at offset %d" % offset)
			_repeat(timed, 6, follow, Sim.GUARD)
			_repeat(timed, 10, 0, Sim.GUARD)
			if follow == Sim.KICK:
				_check(timed.hp[1] == 82, "kick confirms at decision offset %d" % offset)
			else:
				_check(timed.fighters[0].state == Sim.SLIP, "pass confirms at decision offset %d" % offset)
	for side in 2:
		for wall in [Sim.LEFT, Sim.RIGHT]:
			for start in [11, 18]:
				# Attacker starts cornered. Both the first and last legal cancel can escape.
				var sim := _at_wall(1-side, wall, 130)
				var a := sim.fighters[side]
				var b := sim.fighters[1-side]
				for tick in range(1, start):
					_step_as(sim, side, Sim.JAB if tick == 1 else 0, Sim.GUARD if tick > 5 else 0)
				var heading := a.face
				_check(a.can_chain() and sim.observation(side)[25] == 1 and sim.observation(1-side)[26] == 1, "jab branch visible from both seats")
				_step_as(sim, side, Sim.DASH, Sim.JAB)
				_check(a.state == Sim.SLIP and b.state == Sim.TURN and _emitted(sim, "slip"), "jab can branch into the pass")
				var crossed := false
				while a.state == Sim.SLIP and sim.ticks < 60:
					_step_as(sim, side, Sim.KICK, Sim.JAB)
					crossed = crossed or _emitted(sim, "switch")
					_check(_valid(sim), "pass stays in bounds")
				_check(crossed and sim.hp[1-side] == 94 and sim.hp[side] == 100, "pass trades damage for position")
				_check(a.face == -heading and a.face == -b.face and is_equal_approx((b.x-a.x)*a.face, 115.0), "pass flips sides and restores facing")
				_check(a.state == Sim.IDLE and b.state == Sim.IDLE, "simultaneous recovery after pass")
	for response in [Sim.GUARD, Sim.NEUTRAL_JUMP]:
		var denied := _pair()
		_repeat(denied, 5, Sim.JAB, response)
		_repeat(denied, denied.freeze + 1)
		_check(not denied.fighters[0].can_chain(), "guard and airborne hits deny branches")
		denied.step(Sim.DASH, 0)
		_check(denied.fighters[0].state == Sim.JAB, "pass requires grounded hit")
	var late := _pair()
	late.step(Sim.JAB, 0)
	_repeat(late, 17)
	late.step(Sim.DASH, 0)
	_check(late.fighters[0].state == Sim.JAB, "tick 19 is too late to pass")

func _movement() -> void:
	for side in 2:
		for jump in [Sim.JUMP, Sim.NEUTRAL_JUMP, Sim.BACK_JUMP]:
			var arc := Sim.new()
			var fighter := arc.fighters[side]
			var start := fighter.x
			_step_as(arc, side, jump, Sim.IDLE)
			var stride := fighter.x - start
			var direction := 1 if jump == Sim.JUMP else (-1 if jump == Sim.BACK_JUMP else 0)
			_check(fighter.state == Sim.JUMP and fighter.h > 0 and signf(stride) * fighter.face == direction, "relative jump direction %d" % jump)
			for tick in 18:
				_step_as(arc, side, Sim.WALK if direction < 1 else Sim.BACK, Sim.IDLE)
			_check(is_equal_approx(fighter.x, start + 19*stride) and fighter.h > 125, "jump commits to an arc")
			_step_as(arc, side, Sim.JAB, Sim.IDLE)
			_check(fighter.state == Sim.AIR, "all jumps allow a flying kick")
			_repeat(arc, 35)
			_check(fighter.h == 0 and fighter.state == Sim.IDLE, "all jumps land")
	var sim := Sim.new()
	sim.step(Sim.WALK, Sim.BACK)
	_check(sim.fighters[0].x > 425 and sim.fighters[1].x > 855, "relative forward and back")
	_repeat(sim, 200, Sim.BACK, Sim.BACK)
	_check(sim.fighters[0].x == Sim.LEFT and sim.fighters[1].x == Sim.RIGHT, "arena boundaries")
	sim.reset()
	sim.step(Sim.DASH, 0)
	_repeat(sim, 15)
	_check(sim.fighters[0].x > 550 and sim.fighters[0].state == Sim.IDLE, "dash and recover")
	sim = _pair(115.0)
	sim.step(Sim.JUMP, 0)
	_repeat(sim, 18)
	_check(sim.fighters[0].h > 125, "jump apex")
	_repeat(sim, 25)
	_check(sim.fighters[0].h == 0 and sim.fighters[0].face == -1, "jump over, land and face opponent")
	sim = _pair(198.0)
	sim.step(Sim.JUMP, 0)
	_check(sim.observation(0)[14] == 0, "jump starts below the aerial attack threshold")
	_repeat(sim, 3)
	_check(sim.observation(0)[14] == 1, "jump has reached the aerial attack threshold")
	sim.step(Sim.KICK, 0)
	_check(sim.fighters[0].state == Sim.AIR, "air kick starts")
	_repeat(sim, 48)
	_check(sim.hp[1] == 90 and sim.fighters[0].h == 0, "air kick connects once and lands")

func _outcomes() -> void:
	var sim := _pair()
	_repeat(sim, 5, Sim.JAB, Sim.JAB)
	_check(sim.hp == [94, 94], "simultaneous hits trade")
	sim = _pair()
	sim.hp.assign([6, 6])
	_repeat(sim, 5, Sim.JAB, Sim.JAB)
	_check(sim.done and sim.winner == -1 and sim.hp == [0, 0], "double knockout")
	sim = _pair()
	sim.hp[0] = 6
	_repeat(sim, 5, 0, Sim.JAB)
	_check(sim.done and sim.winner == 1 and sim.hp == [0, 100], "single knockout")
	var final_tick := sim.ticks
	sim.step(Sim.KICK, Sim.DASH)
	_check(sim.ticks == final_tick and sim.events.is_empty(), "finished rounds cannot advance or emit events")
	sim.reset()
	_repeat(sim, Sim.LIMIT - 1)
	_check(not sim.done, "full timer")
	sim.step(0, 0)
	_check(sim.done and sim.winner == -1, "equal health timeout")
	sim.reset()
	sim.hp[1] = 95
	sim.ticks = Sim.LIMIT - 1
	sim.step(0, 0)
	_check(sim.done and sim.winner == 0, "health lead timeout")
	sim = _pair()
	sim.practice = true
	sim.ticks = Sim.LIMIT - 1
	_repeat(sim, 4, Sim.JAB)
	sim.hp[1] = 1
	sim.step(0, 0)
	_check(not sim.done and sim.hp[1] == 100, "practice restores health and ignores timeout")

func _symmetry() -> void:
	var left := Sim.new()
	var right := Sim.new()
	# Both fighters receive the same relative actions on opposite sides.
	for seq in [[8, 1, 16], [1, 2, 12], [6, 4, 23], [3, 8, 18], [6, 5, 34], [7, 4, 60]]:
		for tick in seq[2]:
			left.step(seq[0], seq[1])
			right.step(seq[1], seq[0])
			for i in 2:
				var a := left.fighters[i]
				var b := right.fighters[1-i]
				if not is_equal_approx(a.x + b.x, Sim.LEFT + Sim.RIGHT) or a.face != -b.face or a.state != b.state or a.h != b.h or left.hp[i] != right.hp[1-i]:
					_check(false, "mirror mismatch at tick %d" % left.ticks)
					return

func _pose(sim: Sim) -> Array:
	var pose := [sim.hp.duplicate(), sim.winner, sim.done]
	for f in sim.fighters:
		pose.append([f.x, f.h, f.vy, f.state, f.face, f.age, f.combo, f.combo_time])
	return pose

func _valid(sim: Sim) -> bool:
	var a := sim.fighters[0]
	var b := sim.fighters[1]
	var paired := false
	for pair in [[Sim.TOSS, Sim.THROWN], [Sim.SLIP, Sim.TURN]]:
		if a.state in pair or b.state in pair:
			if a.state == b.state or a.state not in pair or b.state not in pair or a.age != b.age:
				return false
			paired = true
	if not paired and absf(a.h - b.h) <= 116 and absf(a.x - b.x) < Sim.GAP - 0.001:
		return false
	for i in 2:
		var f := sim.fighters[i]
		var obs := sim.observation(i)
		if f.x < Sim.LEFT or f.x > Sim.RIGHT or f.h < 0 or sim.hp[i] < 0 or sim.hp[i] > 100:
			return false
		if obs.size() != 33 or obs[2] != sim.hp[i] / 100.0 or obs[3] != sim.hp[1-i] / 100.0:
			return false
		if roundi(obs[12] * 14) != f.state or roundi(obs[13] * 14) != sim.fighters[1-i].state:
			return false
		for k in obs.size():
			var limit := 21.0 / 14.0 if k in [12, 13] else 1.0
			if not is_finite(obs[k]) or absf(obs[k]) > limit:
				return false
	return true

func _replays() -> void:
	var first := Sim.new()
	var repeat := Sim.new()
	var inputs := RandomNumberGenerator.new()
	for trial in 12:
		inputs.seed = trial + 99
		first.reset(trial)
		repeat.reset(trial)
		for tick in Sim.LIMIT:
			if trial % 2 == 0:
				first.step(first.bot(0), first.bot(1))
				repeat.step(repeat.bot(0), repeat.bot(1))
			else:
				var a := inputs.randi_range(0, Sim.BACK_JUMP)
				var b := inputs.randi_range(0, Sim.BACK_JUMP)
				first.step(a, b)
				repeat.step(a, b)
			checked_ticks += 1
			if _pose(first) != _pose(repeat) or first.events != repeat.events or first.freeze != repeat.freeze:
				_check(false, "non-repeatable trial %d at tick %d" % [trial, tick])
				return
			if not _valid(first):
				_check(false, "invalid position, health or observation, trial %d tick %d" % [trial, tick])
				return
			if first.done:
				break
		_check(first.done, "trial %d reached a terminal state" % trial)
