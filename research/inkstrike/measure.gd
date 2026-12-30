extends SceneTree
## Run from the repo root with --headless --path game --script ../research/inkstrike/measure.gd.
## Replays the original study with the frozen v1 simulator and original self-play model.
## The playable project and the current training tools use game/sim.gd.
const Sim = preload("v1/sim.gd")
const Policy = preload("res://ml/policy.gd")
const MODEL = "res://ml/checkpoints/selfplay.json"
const OUTPUT = "res://../research/inkstrike/measurements.json"
const INPUTS = ["idle", "forward", "back", "jump", "guard", "jab", "kick", "uppercut", "dash"]

class Guardable:
	extends "v1/sim.gd"

	# Only change the guard check on uppercut. Inherit ordinary non-jab block rules.
	func _impact(i: int, kind: int, blocked: bool) -> void:
		if kind == HEAVY and fighters[1-i].state in [GUARD, BLOCK]:
			blocked = true
			fighters[i].landed_hit = false
		super._impact(i, kind, blocked)

func corner(a: int, wall: float, defense: int, variant: bool, hold: bool = false) -> Dictionary:
	var s: Sim = Guardable.new() if variant else Sim.new()
	var b := 1-a
	s.fighters[b].x = wall
	s.fighters[a].x = wall + (Sim.GAP if wall == Sim.LEFT else -Sim.GAP)
	var hits := []
	var first_free := 0
	var first_block := 0
	for t in range(1, 297):
		var before := s.hp[b]
		if t > 16 and not first_free and not s.freeze and s.fighters[b].free_to_act():
			first_free = t
		var attack := Sim.HEAVY if hold or (t-1)%56 == 0 else Sim.IDLE
		var response := defense if t > 16 else Sim.IDLE
		if a == 0:
			s.step(attack, response)
		else:
			s.step(response, attack)
		if s.hp[b] < before:
			hits.append(t)
		if s.fighters[b].state == Sim.BLOCK and not first_block:
			first_block = t
		if s.done:
			break
	return {"hits": hits, "first_action": first_free, "first_block": first_block, "hp": s.hp[b]}

func corners() -> Dictionary:
	var result := {}
	for variant in [false, true]:
		var runs := {}
		for defense in 9:
			var outcome := corner(0, Sim.RIGHT, defense, variant)
			for a in 2:
				for wall in [Sim.LEFT, Sim.RIGHT]:
					assert(corner(a, wall, defense, variant) == outcome, "Mirrored results differ")
			runs[INPUTS[defense]] = outcome
		result["blockable" if variant else "current"] = runs
	result["current_hold_uppercut_vs_guard_after_hit"] = corner(0, Sim.RIGHT, Sim.GUARD, false, true)
	result["mirrors"] = "Checked both seats at both walls for timed sequence"
	return result

func midfield(s: Sim, gap: int) -> void:
	s.fighters[0].x = 640 - gap * 0.5
	s.fighters[1].x = 640 + gap * 0.5

func exchange(move: int, gap: int, variant: bool, guard: bool, reply: int, wall: bool = false) -> Dictionary:
	var s: Sim = Guardable.new() if variant else Sim.new()
	if wall:
		s.fighters[1].x = Sim.RIGHT
		s.fighters[0].x = Sim.RIGHT - gap
	else:
		midfield(s, gap)
	var contact := 0
	var block := false
	var attacker_ready := 0
	var defender_ready := 0
	for t in range(1, 95):
		if contact and not s.freeze:
			if not attacker_ready and s.fighters[0].free_to_act():
				attacker_ready = t
			if not defender_ready and s.fighters[1].free_to_act():
				defender_ready = t
		var b := Sim.GUARD if guard else Sim.IDLE
		if defender_ready == t:
			b = reply
		s.step(move if t == 1 else Sim.GUARD, b)
		if not contact and s.fighters[0].connected:
			contact = t
			block = s.fighters[1].state == Sim.BLOCK
	if reply:
		return {"contact": contact, "punish": block and s.hp[0] < 100}
	return {"contact": contact, "blocked": block,
		"advantage": defender_ready - attacker_ready if contact else null}

func ranges(gaps: Array) -> Array:
	var spans := []
	for gap in gaps:
		if spans.is_empty() or gap > spans.back()[1] + 1:
			spans.append([gap, gap])
		else:
			spans.back()[1] = gap
	return spans

func spacing() -> Dictionary:
	var out := {}
	for move in [Sim.JAB, Sim.KICK, Sim.HEAVY, -1]:
		var variant: bool = move == -1
		var button: int = Sim.HEAVY if variant else move
		var label: String = "test_blockable_uppercut" if variant else INPUTS[button]
		var land := []
		var answers := {}
		var wall_answers := {}
		var wall_land := []
		for reply in [Sim.JAB, Sim.KICK]:
			var wins := []
			var wall_wins := []
			for gap in range(91, 211):
				var x := exchange(button, gap, variant, true, reply)
				var y := exchange(button, gap, variant, true, reply, true)
				if reply == Sim.JAB and x.contact:
					land.append(gap)
				if reply == Sim.JAB and y.contact:
					wall_land.append(gap)
				if x.punish:
					wins.append(gap)
				if y.punish:
					wall_wins.append(gap)
			answers[INPUTS[reply]] = ranges(wins)
			wall_answers[INPUTS[reply]] = ranges(wall_wins)
		out[label] = {"contact": ranges(land), "punish": answers,
			"wall_contact": ranges(wall_land), "wall_punish": wall_answers,
			"vs_guard_at_100": exchange(button, 100, variant, true, 0),
			"vs_idle_at_100": exchange(button, 100, variant, false, 0),
			"vs_guard_at_tip": exchange(button, land.back(), variant, true, 0)}
	return out

func chain() -> Dictionary:
	var out := {}
	for tick in range(10, 20):
		var started := []
		var combos := []
		var blocked := []
		for gap in range(91, 131):
			var s := Sim.new()
			midfield(s, gap)
			for t in range(1, 36):
				s.step(Sim.JAB if t == 1 else (Sim.KICK if t == tick else Sim.IDLE),
					Sim.IDLE if t <= 5 else Sim.GUARD)
				if t == tick and s.fighters[0].state == Sim.KICK:
					started.append(gap)
				if s.hp[1] < 94:
					combos.append(gap)
					break
				if s.fighters[1].state == Sim.BLOCK:
					blocked.append(gap)
					break
		out[str(tick)] = {"kick_started": ranges(started), "two_hits": ranges(combos), "blocked": ranges(blocked)}
	return out

func audit(actions: Array[int], prefer_chain: bool = false) -> Dictionary:
	# Diagnostic only. Force kick on the next scheduled decision after a jab hits
	# a grounded target. Keep the same action repeat and the same legal inputs.
	var counts := []
	for i in 2:
		counts.append({"jab": 0, "kick": 0, "uppercut": 0, "air": 0, "grounded_jab": 0, "jab_kick": 0, "wins": 0})
	for trial in range(500000, 500100):
		var s := Sim.new()
		s.reset(trial)
		var a := 0
		var last_hit := [-1, -1]
		while not s.done:
			if s.ticks % Policy.REPEAT == 0:
				a = Policy.choose(actions, s.observation(1))
				var f := s.fighters[1]
				if prefer_chain and f.state == Sim.JAB and f.landed_hit and f.age <= 13 and s.fighters[0].state == Sim.HURT:
					a = Sim.KICK
			var left := s.hp[0]
			var right := s.hp[1]
			s.step(s.bot(0), a)
			for i in 2:
				var victim := s.fighters[1-i]
				if s.hp[1-i] == (right if i == 0 else left):
					continue
				var k := victim.hit_kind
				var key: String = "air" if k == Sim.AIR else INPUTS[k]
				counts[i][key] += 1
				if k == Sim.JAB and victim.state == Sim.HURT:
					counts[i].grounded_jab += 1
				if k == Sim.KICK and last_hit[i] == Sim.JAB and s.fighters[i].combo == 2:
					counts[i].jab_kick += 1
				last_hit[i] = k
		if s.winner >= 0:
			counts[s.winner].wins += 1
	return {"seeds": [500000, 500099], "p1_scripted": counts[0], "p2_model": counts[1],
		"force_chain": prefer_chain}

func _initialize() -> void:
	var actions := Policy.load_actions(MODEL)
	if actions.is_empty():
		push_error("The v1 selfplay.json checkpoint is required")
		quit(1)
		return
	var result := {"godot": Engine.get_version_info().string, "sim_sha256": FileAccess.get_sha256("res://../research/inkstrike/v1/sim.gd"),
		"model_sha256": FileAccess.get_sha256(MODEL), "corner": corners(), "spacing": spacing(),
		"jab_then_kick": chain(), "bouts": audit(actions), "diagnostic": audit(actions, true),
		"model_vs_grounded_hurt": actions.slice(20,25).map(func(a): return INPUTS[a])}
	var file := FileAccess.open(OUTPUT, FileAccess.WRITE)
	if not file:
		push_error("Cannot write " + OUTPUT)
		quit(1)
		return
	file.store_line(JSON.stringify(result, "  "))
	file.close()
	print("Saved ", OUTPUT)
	quit()
