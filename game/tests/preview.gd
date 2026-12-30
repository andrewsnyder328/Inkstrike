extends SceneTree
## Rebuild the moves preview with --write-movie and --fixed-fps 60.
## All action pairs run through the same combat, animation and FX as a match.
const Sim = preload("res://sim.gd")
const SCENES := [
	["U    /    THROW THROUGH GUARD", 98],
	["S    /    BLOCK THE UPPERCUT", 128],
	["J  >  K    /    FINISH", 116],
	["J  >  SPACE    /    SIDE SWITCH", 108],
	["W    /    JUMP OVER A THROW", 100],
	["AWAY + W    /    BACK JUMP", 145],
	["J    /    COUNTER THE WINDUP", 122],
	["S    /    PERFECT GUARD", 131],
	["TOWARD + W  >  K    /    FLYING KICK", 317],
	["SPACE  >  L    /    DASH INTO UPPERCUT", 264]
]
const LENGTH := 90
const TITLE := 116
const INTRO := 47
const END := 41
var game
var frame := 0

func _initialize() -> void:
	call_deferred("_begin")

func _begin() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.demo = true
	game.audio.muted = DisplayServer.get_name() == "headless"
	game.mode = 0
	game.dummy = 0
	game.set_physics_process(false)

func _process(_delta: float) -> bool:
	if not is_instance_valid(game): return false
	var elapsed := frame-TITLE-INTRO
	if elapsed < 0:
		if frame == TITLE: game._begin()
		game._physics_process(1.0/60.0)
		frame += 1
		return false
	var scene := floori(float(elapsed)/LENGTH)
	if scene >= SCENES.size() and elapsed >= LENGTH*SCENES.size()+END: return true
	if game.sim.done:
		game._physics_process(1.0/60.0)
		frame += 1
		return false
	if scene >= SCENES.size(): return true
	var t := elapsed % LENGTH
	if t == 0:
		game.mode = 1
		game.dummy = 1
		game.audio.muted = true
		game._begin()
		game.audio.muted = DisplayServer.get_name() == "headless"
		game.caption = SCENES[scene][0]
		game.sim.fighters[0].x = 640.0 - SCENES[scene][1] * .5
		game.sim.fighters[1].x = 640.0 + SCENES[scene][1] * .5
		game.beat = frame
		if scene == SCENES.size()-1:
			game.sim.practice = false
			game.sim.hp[1] = 18
			game.lag_hp[1] = 18.0
		game.fx.rng.seed = 12 + scene
	var a := Sim.IDLE
	var b := Sim.IDLE
	match scene:
		0:
			if t == 28: a = Sim.THROW
			b = Sim.GUARD
		1:
			if t >= 11: a = Sim.GUARD
			if t == 25: b = Sim.HEAVY
		2,3:
			if t == 28: a = Sim.JAB
			if t == 38: a = Sim.KICK if scene == 2 else Sim.DASH
		4:
			if t == 27: b = Sim.THROW
			if t == 31: a = Sim.NEUTRAL_JUMP
			if t == 55: a = Sim.KICK
		5:
			if t == 28: b = Sim.KICK
			if t == 26: a = Sim.BACK_JUMP
		6:
			if t == 25: b = Sim.HEAVY
			if t == 31: a = Sim.JAB
		7:
			if t == 28: b = Sim.KICK
			if t >= 36 and t < 44: a = Sim.GUARD
			if t == 49: a = Sim.KICK
		8:
			if t == 16: a = Sim.JUMP
			if t == 40: a = Sim.KICK
		9:
			if t == 9: a = Sim.DASH
			if t == 26: a = Sim.HEAVY
	game._fight_tick(a, b)
	game.queue_redraw()
	frame += 1
	return false
