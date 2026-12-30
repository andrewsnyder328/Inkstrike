extends SceneTree
## Evolutionary self-play on the same v2 policy table read by the Windows game.
## Usage: --script res://ml/self_play.gd -- <output.json> [seed] [generations]
## No CPU calls or baseline model reads. Each match feeds two sets of model inputs.

const Sim = preload("res://sim.gd")
const Policy = preload("res://ml/policy.gd")
const POP := 32
const ROUNDS := 14
const KEEP := 6
const FINALS := 6
const WORKERS := 6
var rng := RandomNumberGenerator.new()
var run_seed := 713
var generations := 32
var games := 0
var population := []
var history := []
var tasks := []
var scores := []
var logs := []

func _initialize() -> void:
	call_deferred("_run")

func _sample_action(slot: int) -> int:
	# Mutate in the part of the action space that matters for this situation.
	# Use the seeded RNG even for small pools so training stays reproducible.
	var choices: Array
	if slot >= Policy.FINISH:
		match slot:
			Policy.PINNED: choices = [Sim.DASH, Sim.DASH, Sim.KICK]
			Policy.FINISH: choices = [Sim.KICK]
			Policy.FOLLOW_UP: choices = [Sim.KICK, Sim.KICK, Sim.DASH]
			Policy.ASCENDING: choices = [Sim.IDLE, Sim.IDLE, Sim.KICK]
			_: choices = [Sim.IDLE, Sim.KICK, Sim.KICK]
	else:
		var band := slot % Policy.BANDS
		var group := floori(float(slot) / Policy.BANDS)
		# Seed reliable approaches against static guards. At 194 units a
		# stationary kick can miss, so close first at the exact edge too.
		if group == Policy.GUARDING:
			choices = [Sim.THROW] if band == 0 else [Sim.WALK, Sim.DASH]
		elif group == Policy.AIRBORNE:
			# A policy that waits for a landing may never see the one free
			# frame between two jumps at the six-tick decision cadence.
			if band >= 4: choices = [Sim.WALK, Sim.DASH]
			elif band == 3: choices = [Sim.WALK, Sim.KICK]
			else: choices = [Sim.HEAVY, Sim.HEAVY, Sim.KICK]
		elif band >= 4:
			choices = [Sim.WALK, Sim.DASH, Sim.JUMP]
		elif group == Policy.GRABBING:
			choices = [Sim.JAB, Sim.BACK, Sim.BACK_JUMP, Sim.NEUTRAL_JUMP, Sim.KICK]
		elif group == Policy.WINDUP:
			choices = [Sim.GUARD, Sim.GUARD, Sim.GUARD, Sim.JAB, Sim.BACK_JUMP, Sim.KICK]
		else:
			choices = [Sim.JUMP, Sim.KICK, Sim.KICK]
			if band > 0: choices.append_array([Sim.WALK, Sim.DASH])
			if band <= 2: choices.append_array([Sim.HEAVY, Sim.HEAVY])
			if band <= 1: choices.append_array([Sim.JAB, Sim.JAB, Sim.JAB])
			if band == 0 and group != Policy.WAKING:
				choices.append_array([Sim.THROW, Sim.NEUTRAL_JUMP])
	return choices[rng.randi_range(0, choices.size()-1)]

func _new_player() -> Array[int]:
	var player: Array[int] = []
	for j in Policy.SLOTS:
		player.append(_sample_action(j))
	return player

func _breed() -> void:
	var next := population.slice(0, KEEP)
	var seen := {}
	for elite in next: seen[str(elite)] = true
	while next.size() < POP:
		var child: Array[int] = population[rng.randi_range(0, KEEP - 1)].duplicate()
		if next.size() >= POP - 3:
			child = _new_player()
		else:
			var other: Array[int] = population[rng.randi_range(0, KEEP + 2)]
			if rng.randf() < 0.50:
				for j in Policy.SLOTS:
					if rng.randf() < 0.32: child[j] = other[j]
			for edit in rng.randi_range(1, 5):
				var slot := rng.randi_range(0, Policy.SLOTS - 1)
				child[slot] = _sample_action(slot)
		if not seen.has(str(child)):
			seen[str(child)] = true
			next.append(child)
	population = next

func _fight(i: int) -> void:
	# Workers own the simulator, RNG and result slot. Policies never change mid-round.
	var job: Array = tasks[i]
	var sim := Sim.new()
	sim.reset(job[4])
	var distance: float = job[2]
	var mid: float = job[3]
	sim.fighters[0].x = mid - distance/2
	sim.fighters[1].x = mid + distance/2
	var noise: float = job[5]
	var a: Array[int] = job[0]
	var b: Array[int] = job[1]
	var idle_ticks := 0
	while not sim.done:
		var left := Policy.choose(a, sim.observation(0))
		var right := Policy.choose(b, sim.observation(1))
		if noise > 0:
			if sim.rng.randf() < noise: left = sim.rng.randi_range(0, Policy.ACTION_COUNT - 1)
			if sim.rng.randf() < noise: right = sim.rng.randi_range(0, Policy.ACTION_COUNT - 1)
		var before := sim.hp[0] + sim.hp[1]
		for frame in Policy.REPEAT:
			sim.step(left, right)
			if sim.done: break
		idle_ticks = idle_ticks + Policy.REPEAT if before == sim.hp[0]+sim.hp[1] else 0
		# A deterministic standoff in a training bout is a penalty to both sides.
		# Finals play out the full match including timeouts.
		if job[6] and idle_ticks >= 480 and not sim.done:
			scores[i] = [-1.0, -1.0, true]
			return
	var result := 0.0 if sim.winner == -1 else (1.0 if sim.winner == 0 else -1.0)
	result += (sim.hp[0]-sim.hp[1])/100.0
	scores[i] = [result, -result, false]

func _play() -> void:
	scores.clear()
	scores.resize(tasks.size())
	var pool := WorkerThreadPool.add_group_task(_fight, tasks.size(), WORKERS)
	WorkerThreadPool.wait_for_group_task_completion(pool)
	games += tasks.size()

func _train_generation(gen: int) -> void:
	tasks.clear()
	# Each challenger sees the same ranges and perturbation schedules. Alternate seats.
	for r in ROUNDS:
		var d := 430 if r % 4 == 0 else rng.randi_range(92, 610)
		var mid := 640.0 if r % 4 == 0 else float(rng.randi_range(405, 875))
		# Include close starts against each wall in every generation.
		if r in [3, 7, 11]:
			d = rng.randi_range(91, 104)
			mid = Sim.LEFT + d * 0.5 if (gen+r/4) % 2 == 0 else Sim.RIGHT - d * 0.5
		var noise := 0.0 if r % 4 == 0 else rng.randf_range(.035,.17)
		var perturb := rng.randi_range(0, 2000000000)
		var shift := rng.randi_range(1, POP-1)
		var past := rng.randi_range(0,history.size()-1) if not history.is_empty() else -1
		for j in POP:
			var a: Array[int] = population[j]
			var b: Array[int] = population[(j+shift)%POP]
			if r % 2 == 1 and past >= 0:
				b = history[past]
				if a == b: b = population[(j+shift)%POP]
			var seat := (gen + r/2) % 2
			tasks.append([a if seat==0 else b, b if seat==0 else a, d, mid, perturb, noise, true, seat])
	_play()
	var fitness := []
	fitness.resize(POP)
	fitness.fill(0.0)
	var stalls := 0
	for idx in scores.size():
		var res: Array = scores[idx]
		fitness[idx % POP] += res[tasks[idx][7]]
		if res[2]: stalls += 1
	var order := range(POP)
	order.sort_custom(func(a, b):
		if fitness[a] == fitness[b]: return a < b
		return fitness[a] > fitness[b])
	var sorted := []
	for idx in order: sorted.append(population[idx])
	population = sorted
	if not history.has(population[0]): history.append(population[0].duplicate())
	logs.append({"generation":gen+1, "training_bouts":games, "stalled":stalls,
		"top_score":fitness[order[0]]/ROUNDS, "champion":history.find(population[0])})
	print("Generation ", gen+1, "/", generations, "  bouts ", games, "  unique leaders ",history.size(), "  stalled ",stalls)

func _finals() -> int:
	# Round robin over unique generational champions. All pairs use the same six tests.
	var totals := []
	totals.resize(history.size())
	totals.fill(0.0)
	tasks.clear()
	for i in history.size():
		for j in i:
			for r in FINALS:
				var d: int = [430, 98, 176, 316, 525, 245][r]
				var mid: int = [640, 129, 800, 520, 640, 735][r]
				var noise: float = [0.0, 0.0, 0.0, .04, .09, .13][r]
				var a := i if r%2 == 0 else j
				var b := j if r%2 == 0 else i
				tasks.append([history[a],history[b],d,mid,run_seed+r,noise,false,a,b])
	if not tasks.is_empty():
		_play()
		for k in tasks.size():
			totals[tasks[k][7]] += scores[k][0]
			totals[tasks[k][8]] += scores[k][1]
	var winner := totals.find(totals.max())
	print("Self-play finals: ",tasks.size()," bouts, selected leader ",winner)
	return winner

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()<1 or args.size()>3 or not args[0].ends_with(".json") or (args.size()>1 and not args[1].is_valid_int()) or (args.size()>2 and not args[2].is_valid_int()):
		printerr("Expected output.json [seed] [generations]")
		quit(2)
		return
	if args.size() > 1: run_seed = int(args[1])
	if args.size() > 2: generations = int(args[2])
	if generations<1 or generations>100 or run_seed<0 or run_seed>2147483640:
		printerr("Use 1-100 generations and a seed in [0,2147483640]")
		quit(2)
		return
	rng.seed = run_seed
	for j in POP: population.append(_new_player())
	for gen in generations:
		if gen: _breed()
		_train_generation(gen)
	var trained := games
	var pick := _finals()
	var model := {"schema":Policy.SCHEMA, "repeat":Policy.REPEAT, "seed":run_seed,
		"method":"population self-play", "generations":generations, "population":POP,
		"episodes":trained, "selection_bouts":games-trained, "finalists":history.size(),
		"leader":pick, "actions":history[pick], "training_log":logs}
	var file := FileAccess.open(args[0]+".tmp",FileAccess.WRITE)
	if not file:
		printerr("Cannot write model to ",args[0])
		quit(1)
		return
	file.store_string(JSON.stringify(model,"  ",false)+"\n")
	file.close()
	if Policy.load_actions(args[0]+".tmp") != history[pick] or DirAccess.rename_absolute(args[0]+".tmp",args[0]) != OK:
		printerr("Failed to validate or install model")
		quit(1)
		return
	print("Saved ",args[0], "  ", history[pick])
	quit()
