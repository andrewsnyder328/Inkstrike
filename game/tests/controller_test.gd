extends SceneTree
## godot --headless --path game --script res://tests/controller_test.gd
## Send events to the real input router without registering a physical device.

const Sim = preload("res://sim.gd")
const PAD := 6
var game
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(what)

func _button(button: JoyButton, down: bool, device := PAD) -> void:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = button
	e.pressed = down
	game._input(e)

func _tap(button: JoyButton, device := PAD) -> void:
	_button(button, true, device)
	_button(button, false, device)

func _axis(axis: JoyAxis, value: float, device := PAD) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = device
	e.axis = axis
	e.axis_value = value
	game._input(e)

func _step(count := 1) -> int:
	for tick in count:
		game._physics_process(1.0/60.0)
	return game.sim.fighters[0].state

func _menu() -> void:
	_axis(JOY_AXIS_LEFT_X, .08)
	_check(game.mode == 0, "Resting stick noise cannot navigate")
	_axis(JOY_AXIS_LEFT_X, .94)
	_axis(JOY_AXIS_LEFT_X, .86)
	_check(game.mode == 1 and game.pad and game.controls.device == PAD, "One mode change from a sustained deflection on pad 6")
	_axis(JOY_AXIS_LEFT_X, 0)
	_axis(JOY_AXIS_LEFT_X, -.95)
	_axis(JOY_AXIS_LEFT_X, 0)
	_check(game.mode == 0, "A centered stick can navigate again")
	_tap(JOY_BUTTON_START)
	_check(game.settings_open and game.state == game.SELECT, "Start opens title settings")
	_tap(JOY_BUTTON_B)
	_check(not game.settings_open and game.state == game.SELECT, "B dismisses settings")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_button(JOY_BUTTON_A, true)
	_check(game.state == game.FIGHT and game.sim.practice and _step(3) == Sim.IDLE, "Holding confirm enters practice without jumping")
	_button(JOY_BUTTON_A, false)
	_tap(JOY_BUTTON_BACK)
	_check(game.dummy == 1, "Back cycles the practice dummy")
	_tap(JOY_BUTTON_RIGHT_STICK)
	_step(4)
	_check(game.card_open and game.sim.ticks == 0, "R3 opens the move list and suspends the round")
	_tap(JOY_BUTTON_B)
	_check(not game.card_open and _step() == Sim.IDLE, "B closes the move list without kicking")

func _actions() -> void:
	game.dummy = 0
	for pair in [[JOY_BUTTON_X, Sim.JAB], [JOY_BUTTON_B, Sim.KICK], [JOY_BUTTON_Y, Sim.HEAVY],
			[JOY_BUTTON_RIGHT_SHOULDER, Sim.DASH], [JOY_BUTTON_A, Sim.JUMP]]:
		game._begin()
		_tap(pair[0])
		_check(_step() == pair[1], "Short tap of button %d reaches combat" % pair[0])
	_step(3)
	_tap(JOY_BUTTON_X)
	_check(_step() == Sim.AIR, "X becomes a flying kick in the air")
	for pair in [[JOY_BUTTON_LEFT_SHOULDER, Sim.GUARD], [JOY_BUTTON_DPAD_DOWN, Sim.GUARD],
			[JOY_BUTTON_DPAD_LEFT, Sim.BACK], [JOY_BUTTON_DPAD_RIGHT, Sim.WALK]]:
		game._begin()
		_button(pair[0], true)
		_check(_step(4) == pair[1], "Held button %d survives multiple ticks" % pair[0])
		_button(pair[0], false)
		_check(_step() == Sim.IDLE, "Release button %d" % pair[0])
	_button(JOY_BUTTON_DPAD_LEFT, true)
	_tap(JOY_BUTTON_DPAD_UP)
	_check(_step() == Sim.JUMP and game.sim.fighters[0].air_speed < 0, "D-pad diagonal jumps backward")
	_button(JOY_BUTTON_DPAD_LEFT, false)
	game.dummy = 4
	game._begin()
	_step(69)
	_tap(JOY_BUTTON_LEFT_SHOULDER)
	_check(_step() == Sim.PERFECT, "A bumper tap between physics ticks can still perfect guard")

func _analog() -> void:
	game.dummy = 0
	game._begin()
	_axis(JOY_AXIS_LEFT_X, .9)
	_check(_step(4) == Sim.WALK, "Stick walks forward")
	_axis(JOY_AXIS_LEFT_X, -.9)
	_check(_step(4) == Sim.BACK, "Stick walks backward")
	_axis(JOY_AXIS_LEFT_X, 0)
	_axis(JOY_AXIS_LEFT_Y, .91)
	_check(_step(4) == Sim.GUARD, "Down guards")
	_axis(JOY_AXIS_LEFT_Y, 0)
	_axis(JOY_AXIS_LEFT_Y, -.9)
	_check(_step() == Sim.JUMP, "Up jumps")
	_step(44)
	_axis(JOY_AXIS_LEFT_Y, -.95)
	_check(_step() == Sim.IDLE, "Holding the stick up cannot trigger another jump on landing")
	_axis(JOY_AXIS_LEFT_Y, 0)
	game.dummy = 1
	game._begin()
	_axis(JOY_AXIS_TRIGGER_LEFT, .12)
	_check(_step() == Sim.IDLE, "Light trigger travel cannot throw")
	_axis(JOY_AXIS_TRIGGER_LEFT, .9)
	_check(_step(7) == Sim.TOSS, "Left trigger throws through guard")
	_axis(JOY_AXIS_TRIGGER_LEFT, .85)
	_step(32)
	_axis(JOY_AXIS_TRIGGER_LEFT, .94)
	_check(_step() == Sim.IDLE and game.sim.hp[1] == 90, "Continuous trigger values produce one throw")
	_axis(JOY_AXIS_TRIGGER_LEFT, 0)
	_axis(JOY_AXIS_TRIGGER_LEFT, .95)
	_axis(JOY_AXIS_TRIGGER_LEFT, 0)
	_check(_step() == Sim.GRAB, "A second short squeeze is accepted after release")

func _connection() -> void:
	game.dummy = 0
	game._begin()
	_tap(JOY_BUTTON_X, PAD+1)
	_axis(JOY_AXIS_LEFT_X, .95, PAD+1)
	_check(_step() == Sim.IDLE and game.controls.device == PAD, "Another controller cannot inject movement or attacks")
	_tap(JOY_BUTTON_START)
	_tap(JOY_BUTTON_START, PAD+1)
	_check(game.state == game.PAUSED, "Only the active pad can resume")
	_axis(JOY_AXIS_LEFT_Y, .9)
	_axis(JOY_AXIS_LEFT_Y, .98)
	_check(game.cursor == 1, "Held stick moves the pause cursor once")
	_axis(JOY_AXIS_LEFT_Y, 0)
	_axis(JOY_AXIS_LEFT_Y, -.9)
	_axis(JOY_AXIS_LEFT_Y, 0)
	_check(game.cursor == 0, "Stick returns to Resume")
	_tap(JOY_BUTTON_START)
	_check(game.state == game.FIGHT and _step() == Sim.IDLE, "Start resumes without a jump")
	_axis(JOY_AXIS_LEFT_X, .94)
	_button(JOY_BUTTON_LEFT_SHOULDER, true)
	_step(2)
	var tick: int = game.sim.ticks
	game._joy_connection(PAD, false)
	_step(8)
	_check(game.state == game.PAUSED and game.sim.ticks == tick, "Disconnect pauses the active round")
	game._joy_connection(PAD, true)
	_check(game.state == game.PAUSED, "Reconnect waits for a deliberate resume")
	_tap(JOY_BUTTON_START)
	_check(game.state == game.FIGHT and _step(2) == Sim.IDLE, "Disconnect clears held guard and axis")
	_tap(JOY_BUTTON_X)
	_check(_step() == Sim.JAB, "Reconnected controller can attack")

func _configure() -> void:
	game._select()
	game.mode = 0
	_axis(JOY_AXIS_LEFT_X,.82)
	_axis(JOY_AXIS_LEFT_Y,.80)
	_check(game.mode == 1, "Diagonal menu gesture moves once")
	_axis(JOY_AXIS_LEFT_X,0)
	_axis(JOY_AXIS_LEFT_Y,0)
	_tap(JOY_BUTTON_START)
	var c = game.controls
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_START)
	_check(game.settings_open and not game.options.capture, "Menu cancels a button capture without exiting")
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_B)
	_check(c.button(Sim.JAB) == JOY_BUTTON_B and c.button(Sim.KICK) == JOY_BUTTON_X, "Conflicting assignments swap")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_tap(JOY_BUTTON_A)
	_check(c.vibration == 2, "Vibration preference")
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_A)
	_check(c.threshold == 50, "Stick dead zone")
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_A)
	_check(not c.vertical, "Disable stick jump and guard")
	_tap(JOY_BUTTON_B)
	_tap(JOY_BUTTON_A)
	_axis(JOY_AXIS_LEFT_X,.45)
	_axis(JOY_AXIS_LEFT_Y,-.86)
	_check(_step() == Sim.IDLE, "Dead zone and horizontal-only stick in a match")
	_axis(JOY_AXIS_LEFT_X,.56)
	_check(_step() == Sim.WALK, "Stick engages above the chosen threshold")
	_axis(JOY_AXIS_LEFT_X,.43)
	_check(_step() == Sim.WALK, "Small return movement does not release the stick")
	_axis(JOY_AXIS_LEFT_X,0)
	_axis(JOY_AXIS_LEFT_Y,0)
	_button(JOY_BUTTON_B,true)
	_check(_step() == Sim.JAB and c.holding(Sim.JAB), "New jab assignment handles press and hold")
	_tap(JOY_BUTTON_START)
	_tap(JOY_BUTTON_X)
	_check(game.settings_open and game.state == game.PAUSED, "Pause menu opens options")
	_tap(JOY_BUTTON_START)
	_tap(JOY_BUTTON_START)
	_step(26)
	_check(_step() == Sim.IDLE, "Held attack cannot leak through a menu")
	_button(JOY_BUTTON_B,false)
	_tap(JOY_BUTTON_RIGHT_STICK)
	_tap(JOY_BUTTON_Y)
	_axis(JOY_AXIS_TRIGGER_RIGHT,.8)
	_check(c.button(Sim.THROW) == c.RT and not game.binding, "Quick throw rebind works with a trigger")
	_tap(JOY_BUTTON_B)
	_axis(JOY_AXIS_TRIGGER_RIGHT,.91)
	_check(_step() == Sim.IDLE, "Captured trigger remains suppressed until released")
	_axis(JOY_AXIS_TRIGGER_RIGHT,0)
	_axis(JOY_AXIS_TRIGGER_RIGHT,.78)
	_check(_step() == Sim.GRAB, "Remapped throw trigger fires on the next squeeze")
	_axis(JOY_AXIS_TRIGGER_RIGHT,0)
	_tap(JOY_BUTTON_START)
	_tap(JOY_BUTTON_X)
	_tap(JOY_BUTTON_DPAD_UP)
	_tap(JOY_BUTTON_A)
	_check(game.options.confirm, "Restoring defaults requires confirmation")
	_tap(JOY_BUTTON_A)
	_check(c.buttons == c.DEFAULTS and c.vertical and c.vibration == 1 and c.threshold == 40, "Restore defaults")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_tap(JOY_BUTTON_A)
	_check(game.options.confirm, "Exit requires confirmation")
	_tap(JOY_BUTTON_B)
	_check(game.settings_open and not game.options.confirm, "Cancel exit")
	_tap(JOY_BUTTON_B)
	_tap(JOY_BUTTON_B)
	game._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_tap(JOY_BUTTON_START)
	_check(game.state == game.PAUSED,"Controller presses while unfocused cannot resume")
	game._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_tap(JOY_BUTTON_START)
	_check(game.state == game.FIGHT,"Resume after focus returns")
	game._joy_connection(PAD,false)
	_tap(JOY_BUTTON_START, PAD+2)
	_check(game.state == game.FIGHT and c.device == PAD+2, "Replacement device can take over after disconnect")
	_tap(JOY_BUTTON_START,PAD+2)
	_tap(JOY_BUTTON_DPAD_DOWN,PAD+2)
	_tap(JOY_BUTTON_DPAD_DOWN,PAD+2)
	_tap(JOY_BUTTON_A,PAD+2)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_check(game.state == game.SELECT and c.device == PAD, "Switch controller at fighter select")
	_tap(JOY_BUTTON_A)
	_step(3750)
	_check(game.state == game.FINISHED and not game.watching, "Gamepad can reach end screen against model")
	_tap(JOY_BUTTON_A)
	_check(game.state == game.FIGHT and game.sim.ticks == 0, "Rematch without keyboard")

func _persistence() -> void:
	# A separate disposable file keeps the player's layout untouched.
	var path := "res://.godot/pad-test-%d-%d.cfg" % [OS.get_process_id(),Time.get_ticks_usec()]
	var previous := ConfigFile.new()
	previous.set_value("throw","key",KEY_P)
	previous.set_value("throw","joy",1)
	_check(previous.save(path) == OK,"Save fixture")
	var c = game.Controls.new(path)
	_check(c.keyboard == KEY_P and c.button(Sim.THROW) == c.RT, "Read existing throw settings")
	c.assign(0,JOY_BUTTON_A)
	c.threshold = 30
	c.vertical = false
	c.vibration = 0
	c.prompts = 3
	c.save()
	var restored = game.Controls.new(path)
	_check(restored.keyboard == KEY_P and restored.buttons == c.buttons and restored.threshold == 30
		and not restored.vertical and restored.vibration == 0 and restored.prompts == 3, "Persist the full profile")
	_check(restored.action_label(Sim.JAB) == "B" and restored.action_label(Sim.THROW) == "ZR", "Nintendo layout")
	restored.prompts = 0
	restored.device_name = "DualSense Wireless Controller"
	_check(restored.action_label(Sim.JAB) == "CROSS" and restored.action_label(Sim.THROW) == "R2", "PlayStation layout")
	restored.device_name = "Xbox Wireless Controller"
	_check(restored.action_label(Sim.JAB) == "A" and restored.action_label(Sim.THROW) == "RT", "Xbox layout")
	previous.set_value("pad","layout",[0,0,0,0,0,0,0])
	previous.save(path)
	restored = game.Controls.new(path)
	_check(restored.button(Sim.JAB) == JOY_BUTTON_X and restored.button(Sim.THROW) == restored.RT, "Ignore a corrupt mapping")
	_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK, "Clean test profile")

func _run() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.audio.muted = true
	game.controls.config_path = ""
	game.controls.reset_defaults()
	game.controls.device = -1
	_menu()
	_actions()
	_analog()
	_connection()
	_configure()
	_persistence()
	game._select()
	_tap(JOY_BUTTON_X)
	_check(game.state == game.FIGHT and game.watching and game.mode == 2, "X on the title starts watch mode")
	print("Controller tests: %d failures in %d checks." % [failures, checks])
	quit(1 if failures else 0)
