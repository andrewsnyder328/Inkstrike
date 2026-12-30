extends SceneTree
## godot --headless --path game --script res://tests/opponent_eval.gd -- <model.json> <report.json> [baseline.json]
## Use absolute paths. Every policy has exactly the same inference cadence as in play.

const Sim = preload("res://sim.gd")
const Policy = preload("res://ml/policy.gd")
const FIRST_SEED := 500000
const SEEDS := 100
# Close range, move boundaries, approach distances and long starts. Default 430 is separate.
const GAPS := [96,112,124,136,148,164,178,192,210,240,275,310,335,350,370,400,460,510,625,840]
const PROBE_GAPS := [91, 104, 105, 130, 175, 194, 340, 430, 610, 840]
var sim := Sim.new()


func _match(player: Array[int], rival: Array[int], seat: int, rng_seed: int, gap: int, fixed: int = -1) -> Dictionary:
	sim.reset(rng_seed)
	if gap > 0:
		sim.fighters[0].x = 640.0 - gap * 0.5
		sim.fighters[1].x = 640.0 + gap * 0.5
	var a := 0
	var b := 0
	var f := sim.fighters[seat]
	var rival_f := sim.fighters[1-seat]
	var last_hit := -1
	var usage := {"throws": 0, "side_switches": 0, "jab_kicks": 0, "perfect_guards": 0,
		"counters": 0, "neutral_jumps": 0, "back_jumps": 0}
	while not sim.done:
		if sim.ticks % Policy.REPEAT == 0:
			a = Policy.choose(player, sim.observation(seat))
			if not rival.is_empty():
				b = Policy.choose(rival, sim.observation(1 - seat))
		if rival.is_empty():
			b = sim.bot(1 - seat) if fixed < 0 else fixed
		var previous := f.state
		var hp_before := sim.hp[1-seat]
		if seat == 0:
			sim.step(a, b)
		else:
			sim.step(b, a)
		if previous not in [Sim.JUMP, Sim.AIR] and f.state == Sim.JUMP:
			if a == Sim.NEUTRAL_JUMP: usage.neutral_jumps += 1
			if a == Sim.BACK_JUMP: usage.back_jumps += 1
		if sim.hp[1-seat] < hp_before:
			if last_hit == Sim.JAB and f.combo == 2 and rival_f.hit_kind == Sim.KICK:
				usage.jab_kicks += 1
			last_hit = rival_f.hit_kind
		for ev in sim.events:
			if ev.size() < 5 or ev[4] != seat:
				continue
			match ev[0]:
				"toss": usage.throws += 1
				"switch": usage.side_switches += 1
				"perfect": usage.perfect_guards += 1
				"counter", "counter_smash": usage.counters += 1
	return {
		"outcome": "draw" if sim.winner < 0 else ("win" if sim.winner == seat else "loss"),
		"hp": sim.hp[seat], "rival_hp": sim.hp[1 - seat], "ticks": sim.ticks,
		"timeout": sim.ticks >= Sim.LIMIT and sim.hp.min() > 0,
		"mechanics": usage,
	}


func _summary(rows: Array) -> Dictionary:
	var n := rows.size()
	var result := {"matches": n, "wins": 0, "losses": 0, "draws": 0, "timeouts": 0}
	var hp := 0
	var rival_hp := 0
	var usage := {}
	for row in rows:
		match row.outcome:
			"win": result.wins += 1
			"loss": result.losses += 1
			"draw": result.draws += 1
		result.timeouts += int(row.timeout)
		hp += row.hp
		rival_hp += row.rival_hp
		for key in row.mechanics:
			usage[key] = usage.get(key, 0) + row.mechanics[key]
	result.mechanics = usage
	result.mean_hp = float(hp) / n
	result.mean_rival_hp = float(rival_hp) / n
	result.mean_hp_margin = float(hp - rival_hp) / n
	return result


func _suite(player: Array[int], rival: Array[int], fixed: int = -1) -> Dictionary:
	var report := {}
	var all_rows := []
	for seat in 2:
		var rows := []
		if fixed >= 0:
			for gap in PROBE_GAPS:
				rows.append(_match(player, rival, seat, 0, gap, fixed))
		elif rival.is_empty():
			for s in SEEDS:
				rows.append(_match(player, rival, seat, FIRST_SEED + s, 0))
		else:
			for gap in GAPS:
				rows.append(_match(player, rival, seat, 0, gap))
		all_rows.append_array(rows)
		var stats := _summary(rows)
		if not rival.is_empty() or fixed >= 0:
			stats.outcomes_in_gap_order = "".join(rows.map(func(r): return r.outcome.left(1).to_upper()))
		report["left" if seat == 0 else "right"] = stats
	report.total = _summary(all_rows)
	return report


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [2, 3] or not args[0].is_absolute_path() or not args[1].is_absolute_path() or (args.size() == 3 and not args[2].is_absolute_path()):
		printerr("Supply absolute paths to a model, a report file and optionally a baseline model after --")
		quit(2)
		return
	var source := args[2] if args.size() == 3 else "res://ml/policy.json"
	var label := "baseline" if args.size() == 3 else "bundled"
	if args[1] == args[0] or args[1] == source:
		printerr("Choose a report path distinct from the input models")
		quit(2)
		return
	var candidate := Policy.load_actions(args[0])
	var baseline := Policy.load_actions(source)
	if candidate.is_empty() or baseline.is_empty():
		printerr("Could not load both policies through ml/policy.gd")
		quit(2)
		return
	var cpu: Array[int] = []
	var report := {
		"notes": "Results are from the first named player's view. Both seats use the same CPU seeds, so mirrored matches are paired. Policy duels are deterministic. Each gap is one scenario checked from both seats.",
		"cpu_seed_range_inclusive": [FIRST_SEED, FIRST_SEED + SEEDS - 1],
		"candidate_actions": candidate, "comparison_file": source.get_file(),
		label + "_actions": baseline,
		"candidate_vs_cpu": _suite(candidate, cpu), label + "_vs_cpu": _suite(baseline, cpu),
		"candidate_vs_" + label + "_default": {
			"left": _match(candidate, baseline, 0, 0, 0),
			"right": _match(candidate, baseline, 1, 0, 0),
		},
		"centered_start_gaps": GAPS,
		"candidate_vs_" + label + "_varied": _suite(candidate, baseline),
		"probe_gaps": PROBE_GAPS,
		"candidate_vs_advance": _suite(candidate, cpu, Sim.WALK),
		"candidate_vs_guard": _suite(candidate, cpu, Sim.GUARD),
		"candidate_vs_jump": _suite(candidate, cpu, Sim.NEUTRAL_JUMP),
	}
	var out := FileAccess.open(args[1], FileAccess.WRITE)
	if out == null:
		printerr("Could not open report path ", args[1])
		quit(2)
		return
	out.store_line(JSON.stringify(report, "  "))
	out.close()
	print("Candidate vs CPU ", report.candidate_vs_cpu.total)
	print(label.capitalize(), " vs CPU ", report[label + "_vs_cpu"].total)
	print("Default duel ", report["candidate_vs_" + label + "_default"])
	print("Varied duels ", report["candidate_vs_" + label + "_varied"].total)
	print("Timeouts against advance, guard, neutral jump: ", [
		report.candidate_vs_advance.total.timeouts, report.candidate_vs_guard.total.timeouts,
		report.candidate_vs_jump.total.timeouts])
	quit()
