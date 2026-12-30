extends SceneTree
## godot --headless --path game --script res://tests/animation_test.gd
## Drive both the live presentation and a separate bare simulation frame by frame.

const Sim = preload("res://sim.gd")
var game
var seen := {}
var ticks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		if failures < 8:
			push_error("%s at tick %d, finish %d" % [what, game.sim.ticks, game.finish])

func _sim_snapshot(s: Sim) -> Array:
	var result := [s.ticks, s.freeze, s.winner, s.done, s.hp.duplicate(), s.events.duplicate(true), s.pair_lead]
	for i in 2:
		var f := s.fighters[i]
		result.append([s.observation(i), f.x, f.h, f.age, f.face, f.vy, f.air_speed, f.recoil,
			f.connected, f.landed_hit, f.hit_kind, f.combo, f.combo_time, f.guard_window, f.guard_held])
	return result

func _snapshot(actors_only := false) -> Array:
	var result := []
	if not actors_only:
		result.append([game.zoom, game.focus, game.fx.shake, game.beat])
	for m in game.motion:
		result.append([m.root, m.st, m.age, m.face, m.phase, m.pose.duplicate(),
			m.cloth[0].duplicate(), m.cloth[1].duplicate(), m.history.duplicate(true)])
	return result

func _valid_track(m) -> bool:
	if not m.root.is_finite() or m.root.y > 0.01 or not is_finite(m.age) or abs(m.face) != 1:
		return false
	if m.pose.size() != 8 or m.cloth.size() != 2 or m.history.size() > m.SAMPLES:
		return false
	for joint in m.pose:
		if not joint.is_finite() or joint.length() > 360:
			return false
	for j in 2:
		var tail: PackedVector2Array = m.cloth[j]
		if tail.size() != 17 or tail[0].distance_to(m.pose[1]) > 0.001:
			return false
		# Floor contact can shorten a link. It must never stretch or sink.
		var link_limit := 7.501 if j == 0 else 5.651
		for i in tail.size():
			var point: Vector2 = tail[i]
			if not point.is_finite() or point.y + m.root.y > 0.001:
				return false
			if i and point.distance_to(tail[i-1]) > link_limit:
				return false
	return true

func _check_scene() -> void:
	_check(is_finite(game.zoom) and game.zoom > 0 and game.focus.is_finite() and game.fx.shake.is_finite(), "camera")
	for m in game.motion:
		seen[m.st] = true
		_check(_valid_track(m), "actor, joints or scarf outside bounds in state %d" % m.st)
		var at: Vector2 = game.screen(m.root.x, -m.root.y)
		_check(at.is_finite() and Rect2(0, 0, 1280, 720).has_point(at), "fighter left the camera frame")

func _pause_check() -> void:
	var before := [_snapshot(), _sim_snapshot(game.sim)]
	game._pause()
	for i in 16:
		game._physics_process(1.0/60.0)
	_check(game.state == game.PAUSED and before == [_snapshot(), _sim_snapshot(game.sim)], "pause should hold fighters, cloth, camera and combat")
	game._pause()

# Each row is [tick count, player 1 command, player 2 command].
func _fight(rows: Array, health := 100, pause_at := -1) -> Array:
	# Use the close drill's spawn without its automatic health restoration.
	game._begin()
	game.sim.practice = false
	var bare := Sim.new()
	for i in 2:
		var actor = game.motion[i]
		var x: float = game.sim.fighters[i].x
		bare.fighters[i].x = x
		_check(actor.root == Vector2(x, 0) and actor.st == Sim.IDLE and actor.history.size() <= 1, "round reset")
	game.sim.hp[1] = health
	bare.hp[1] = health
	var frames := []
	for row in rows:
		for _tick in row[0]:
			var frozen := _snapshot(true) if bare.freeze else []
			bare.step(row[1], row[2])
			game._fight_tick(row[1], row[2])
			ticks += 1
			_check(_sim_snapshot(bare) == _sim_snapshot(game.sim), "presentation changed combat")
			_check_scene()
			if not frozen.is_empty():
				_check(_snapshot(true) == frozen, "body, scarf or history changed during hitstop")
			if bare.ticks == pause_at:
				_pause_check()
			frames.append(_snapshot())
	if health < 100:
		_check(bare.done and bare.winner == 0, "scripted finish")
		for i in 101:
			game._physics_process(1.0/60.0)
			_check_scene()
		_check(game.state == game.FINISHED and _sim_snapshot(bare) == _sim_snapshot(game.sim), "finish advances presentation only")
	return frames

func _run() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.audio.muted = true
	game.mode = 1
	game.dummy = 1
	var toss := [[7, Sim.THROW, Sim.GUARD], [38, 0, 0]]
	var first := _fight(toss, 100, 17)
	_fight([[7, Sim.THROW, Sim.THROW], [20, 0, 0]])
	_fight([[5, Sim.JAB, Sim.THROW], [9, Sim.DASH, 0], [27, 0, 0]])
	_fight([[5, 0, Sim.JAB], [6, 0, Sim.KICK], [32, 0, 0]])
	_fight([[16, Sim.HEAVY, Sim.GUARD], [32, 0, 0]])
	_fight([[9, Sim.KICK, 0], [1, 0, Sim.GUARD], [30, 0, 0]])
	_fight([[16, 0, Sim.HEAVY], [65, 0, 0]])
	# Walk both fighters into the left wall, exchange sides, then pull the
	# camera back as far as possible with the fighters at opposite walls.
	_fight([[125, Sim.BACK, Sim.WALK], [5, Sim.JAB, 0], [6, Sim.DASH, 0],
		[22, 0, 0], [265, Sim.BACK, Sim.BACK]])
	_fight([[12, Sim.WALK, Sim.BACK], [16, Sim.DASH, 0], [2, Sim.JUMP, 0],
		[1, Sim.KICK, 0], [50, 0, 0], [1, Sim.NEUTRAL_JUMP, Sim.BACK_JUMP], [50, 0, 0]])
	_fight([[7, Sim.THROW, Sim.GUARD], [21, 0, 0]], 10)
	_fight([[16, Sim.HEAVY, 0]], 18)
	_check(first == _fight(toss), "replaying after KO should restore the same motion, cloth and camera")
	for st in range(Sim.BREAKAWAY + 1):
		_check(seen.has(st), "missing state %d" % st)
	print("Animation tests: %d failures, %d combat ticks, %d presentation states." % [failures, ticks, seen.size()])
	quit(1 if failures else 0)
