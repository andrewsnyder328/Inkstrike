extends SceneTree
## Integration check for selection, sparring controls and the live model loader.
const Sim = preload("res://sim.gd")
var game
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _press(code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = true
	game._input(key)

func _trigger(amount: float) -> void:
	var axis := InputEventJoypadMotion.new()
	axis.axis = JOY_AXIS_TRIGGER_LEFT
	axis.axis_value = amount
	game._input(axis)

func _direction(key: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _moves() -> void:
	_press(KEY_H)
	var t: int = game.sim.ticks
	_step(10)
	_check(game.card_open and game.sim.ticks == t, "Move list pauses the fight")
	_press(KEY_T)
	_press(KEY_J)
	_check(game.binding, "Reserved commands cannot replace throw")
	_press(KEY_ESCAPE)
	_press(KEY_H)
	_check(not game.card_open and not game.binding, "Dismiss rebind and return to match")

	game.dummy = 1
	_press(KEY_R)
	_press(game.controls.keyboard)
	_step(28)
	_check(game.sim.hp[1]==90 and game.messages[0]=="THROW", "Keyboard throw through guard")
	game.controls.joy = 0
	_press(KEY_R)
	_trigger(.9)
	_step(7)
	_check(game.sim.fighters[0].state==Sim.TOSS and game.pad,"Trigger starts a throw")
	_trigger(.88)
	_check(not game.buffer, "Holding trigger does not retrigger throw")
	_trigger(0.0)
	_press(KEY_R)
	_press(KEY_J)
	_step(17)
	_press(KEY_SPACE)
	_step(20)
	_check(game.sim.fighters[0].state==Sim.IDLE and game.sim.fighters[0].x<610,"Blocked jab cannot queue a late dash")

	game.dummy = 3
	_press(KEY_R)
	_press(KEY_J)
	_step(5)
	_press(KEY_SPACE)
	_step(24)
	_check(game.sim.fighters[0].x > game.sim.fighters[1].x and game.sim.hp[1] == 94, "Buffered side switch on hit")
	_check(game.messages[0] == "SIDE SWITCH", "Branch HUD")
	_press(KEY_R)
	_press(KEY_J)
	_step(5)
	_press(KEY_K)
	_step(20)
	_check(game.sim.hp[1]==82,"Guard after hit dummy loses to a true combo")
	_press(KEY_R)
	_press(KEY_J)
	_step(15)
	_press(KEY_K)
	_step(12)
	_check(game.sim.hp[1]==94 and game.messages[1]=="BLOCKED","Late follow-up gets blocked")

	_press(KEY_TAB)
	_step(69)
	_press(KEY_S)
	_step(1)
	_check(game.sim.fighters[0].state==Sim.PERFECT and game.messages[0]=="PERFECT GUARD", "Kick drill deflect")
	_press(KEY_TAB)
	_step(61)
	_press(KEY_J)
	_step(5)
	_check(game.sim.hp[1]==92 and game.messages[0]=="COUNTER HIT","Interrupt throw in practice")
	_press(KEY_R)
	_step(62)
	_press(KEY_W)
	_step(8)
	_check(game.sim.fighters[0].air_speed==0 and game.sim.fighters[0].state==Sim.JUMP,"Jump in place to avoid throw")
	_press(KEY_TAB)
	_press(KEY_TAB)
	_check(game.dummy==0, "Practice rotation wraps")
	for key in [KEY_A, KEY_D]:
		_press(KEY_R)
		_direction(key, true)
		_press(KEY_W)
		_step(1)
		_direction(key, false)
		_step(10)
		var travel: float = game.sim.fighters[0].x - 425.0
		_check(travel < -50.0 if key == KEY_A else travel > 60.0, "Direction locks at takeoff")
	_press(KEY_R)

func _step(n: int) -> void:
	for i in n: game._physics_process(1.0/60.0)

func _run() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	# No audio thread time passes during these thousands of manual steps.
	game.audio.muted = true
	_check(game.model.size() in [25,game.Policy.SLOTS],"Model loading")
	_press(KEY_ENTER)
	_step(52)
	_check(game.state==game.FIGHT and game.sim.ticks==5,"CPU starts")
	_press(KEY_ESCAPE)
	_step(10)
	_check(game.state==game.PAUSED and game.sim.ticks==5,"Pause holds the round")
	_press(KEY_DOWN)
	_press(KEY_DOWN)
	_press(KEY_ENTER)
	_check(game.state==game.SELECT,"Leave round")
	_press(KEY_RIGHT)
	_press(KEY_ENTER)
	_check(game.sim.practice and game.mode==1,"Practice select")
	_moves()
	_press(KEY_TAB)
	_step(4)
	_check(game.sim.fighters[1].state==4,"Guard dummy")
	game.dummy = 0
	_press(KEY_R)
	game.sim.fighters[0].x=590.0
	game.sim.fighters[1].x=690.0
	_press(KEY_J)
	_step(5)
	_press(KEY_K)
	_step(20)
	_check(game.sim.hp[1]==82,"Buffered jab into kick")
	_press(KEY_R)
	_step(2)
	_press(KEY_SPACE)
	_step(18)
	_check(game.sim.fighters[0].x>545,"Dash binding")
	_press(KEY_W)
	_step(7)
	_press(KEY_L)
	_step(3)
	_check(game.sim.fighters[0].state==14,"Aerial binding")
	_press(KEY_ESCAPE)
	_press(KEY_DOWN)
	_press(KEY_DOWN)
	_press(KEY_ENTER)
	_press(KEY_RIGHT)
	_press(KEY_ENTER)
	_step(99)
	_check(game.mode==2 and not game.watching and game.sim.fighters[1].x<855,"Model opponent starts")
	_step(3750)
	_check(game.state==game.FINISHED,"End screen")
	_press(KEY_ENTER)
	_check(game.state==game.FIGHT and game.sim.ticks==0,"Rematch")
	_press(KEY_ESCAPE)
	_press(KEY_DOWN)
	_press(KEY_DOWN)
	_press(KEY_ENTER)
	_press(KEY_V)
	game.sim.reset(290)
	_step(3750)
	var result: Array = [game.sim.ticks, game.sim.winner, game.sim.hp.duplicate()]
	_check(game.watching and game.sim.done,"Watch the CPU fight the current model")
	_press(KEY_ENTER)
	game.sim.reset(290)
	_step(3750)
	_check([game.sim.ticks, game.sim.winner, game.sim.hp]==result,"Watch mode is repeatable")
	print("Play tests: ",failures," failures")
	quit(1 if failures else 0)
