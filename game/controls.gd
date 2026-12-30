extends RefCounted
## One active controller. Edges and holds come from the same per-device stream.
const Sim = preload("res://sim.gd")
const FILE := "user://inkstrike-controls.cfg"
const RESERVED := [KEY_A, KEY_D, KEY_W, KEY_S, KEY_H, KEY_J, KEY_K, KEY_L,
	KEY_M, KEY_R, KEY_V, KEY_T, KEY_SPACE, KEY_TAB, KEY_ESCAPE, KEY_ENTER,
	KEY_KP_ENTER, KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_F11, KEY_F1]
const ACTIONS := [Sim.JAB, Sim.KICK, Sim.HEAVY, Sim.THROW, Sim.JUMP, Sim.GUARD, Sim.DASH]
const NAMES := ["Jab", "Kick", "Uppercut", "Throw", "Jump", "Guard", "Dash"]
# Private codes for analog controls. Never use these as Godot button indices.
enum { LT = 100, RT, STICK_LEFT, STICK_RIGHT, STICK_UP, STICK_DOWN }
const DEFAULTS := [JOY_BUTTON_X, JOY_BUTTON_B, JOY_BUTTON_Y, LT, JOY_BUTTON_A,
	JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]
const LEGACY := [LT, RT, JOY_BUTTON_LEFT_STICK]
const FAMILIES := ["AUTO", "XBOX", "PLAYSTATION", "NINTENDO"]
const LABELS := [
	["A","B","X","Y","VIEW","", "MENU","L3","R3","LB","RB","LT","RT"],
	["CROSS","CIRCLE","SQUARE","TRI","SHARE","", "OPTIONS","L3","R3","L1","R1","L2","R2"],
	["B","A","Y","X","-","", "+","L3","R3","L","R","ZL","ZR"]
]
const DIRECTION := {
	JOY_BUTTON_DPAD_LEFT:KEY_LEFT, JOY_BUTTON_DPAD_RIGHT:KEY_RIGHT,
	JOY_BUTTON_DPAD_UP:KEY_UP, JOY_BUTTON_DPAD_DOWN:KEY_DOWN,
	STICK_LEFT:KEY_LEFT, STICK_RIGHT:KEY_RIGHT, STICK_UP:KEY_UP, STICK_DOWN:KEY_DOWN
}
var config_path := FILE
var keyboard := int(KEY_U)
var buttons := DEFAULTS.duplicate()
var device := -1
var device_name := ""
var message := ""
var vibration := 1
var threshold := 40
var vertical := true
var prompts := 0
var stick := Vector2.ZERO
var held := {}
var blocked := {}
var _repeat_button := -1
var _repeat_ticks := 0
# Retain the old LT / RT / L3 setting and migrate it to the full layout.
var joy: int:
	get: return LEGACY.find(button(Sim.THROW))
	set(value):
		if value >= 0 and value < LEGACY.size():
			assign(ACTIONS.find(Sim.THROW), LEGACY[value])

func _init(path := FILE) -> void:
	config_path = path
	var config := ConfigFile.new()
	if path.is_empty() or config.load(path) != OK: return
	var key := int(config.get_value("throw", "key", KEY_U))
	if _available(key): keyboard = key
	joy = int(config.get_value("throw", "joy", 0))
	var saved = config.get_value("pad", "layout", [])
	if saved is Array and saved.size() == DEFAULTS.size():
		var seen := {}
		for id in saved:
			if typeof(id) != TYPE_INT or not remappable(id) or seen.has(id): break
			seen[id] = true
		if seen.size() == DEFAULTS.size(): buttons = saved.duplicate()
	vibration = clampi(int(config.get_value("pad","vibration",1)), 0, 2)
	threshold = clampi(int(config.get_value("pad","threshold",40)), 20, 60)
	vertical = bool(config.get_value("pad","vertical",true))
	prompts = clampi(int(config.get_value("pad","prompts",0)), 0, FAMILIES.size()-1)

func save() -> void:
	if config_path.is_empty(): return
	var config := ConfigFile.new()
	config.set_value("throw", "key", keyboard)
	config.set_value("throw", "joy", joy)
	config.set_value("pad", "layout", buttons)
	config.set_value("pad", "vibration", vibration)
	config.set_value("pad", "threshold", threshold)
	config.set_value("pad", "vertical", vertical)
	config.set_value("pad", "prompts", prompts)
	if config.save(config_path) != OK: message = "Changes apply for this session only."

func reset_defaults() -> void:
	buttons = DEFAULTS.duplicate()
	vibration = 1
	threshold = 40
	vertical = true
	prompts = 0
	message = ""

func _available(k: int) -> bool:
	return ((k >= KEY_0 and k <= KEY_9) or (k >= KEY_A and k <= KEY_Z)) and k not in RESERVED

func remappable(id: int) -> bool:
	return id in DEFAULTS or id in LEGACY

func button(action: int) -> int:
	return buttons[ACTIONS.find(action)]

func assign(index: int, id: int) -> bool:
	if not remappable(id) or index < 0 or index >= buttons.size():
		message = "Use a face button, bumper, trigger or left stick click."
		return false
	var previous := buttons.find(id)
	if previous != -1: buttons[previous] = buttons[index]
	buttons[index] = id
	message = ""
	return true

func capture(k: int, id: int) -> bool:
	if id >= 0:
		if not assign(ACTIONS.find(Sim.THROW), id): return false
	elif _available(k):
		keyboard = k
	else:
		message = "Choose an unused letter or number."
		return false
	message = ""
	save()
	return true

func family() -> int:
	if prompts != 0: return prompts
	var s := device_name.to_lower()
	for tag in ["nintendo", "joy-con", "switch", "pro controller"]:
		if tag in s: return 3
	if "xbox" in s: return 1
	for tag in ["dualsense", "dualshock", "playstation", "ps3", "ps4", "ps5", "sony", "wireless controller"]:
		if tag in s: return 2
	return 1

func name_of(id: int) -> String:
	var col := 11 if id == LT else 12 if id == RT else id
	return LABELS[family()-1][col] if col >= 0 and col <= 12 else "?"

func action_label(action: int) -> String:
	return name_of(button(action))

func label(pad: bool) -> String:
	return action_label(Sim.THROW) if pad else OS.get_keycode_string(keyboard)

func use_device(id: int) -> void:
	stop_vibration()
	clear()
	device = id
	device_name = Input.get_joy_name(id) if id in Input.get_connected_joypads() else ""

func clear() -> void:
	held.clear()
	blocked.clear()
	stick = Vector2.ZERO
	_repeat_button = -1

func suppress() -> void:
	# Menu clicks, directional selections and captured bindings must be released
	# before they can become combat actions.
	blocked = held.duplicate()
	_repeat_button = -1
	stop_vibration()

func down(id: int) -> bool:
	return held.has(id) and not blocked.has(id)

func _edge(id: int, pressed: bool) -> int:
	if not pressed:
		held.erase(id)
		blocked.erase(id)
		if _repeat_button == id: _repeat_button = -1
		return -1
	if held.has(id): return -1
	held[id] = true
	return id

func menu_direction(id: int) -> int:
	# Treat the two axis events from a diagonal as one menu gesture.
	if _repeat_button != -1 and down(_repeat_button): return 0
	_repeat_button = id
	_repeat_ticks = 22
	return DIRECTION[id]

func repeat_key() -> int:
	if _repeat_button == -1: return 0
	_repeat_ticks -= 1
	if _repeat_ticks > 0: return 0
	_repeat_ticks = 7
	return DIRECTION[_repeat_button]

func _axis(value: float, negative: int, positive: int, press: float) -> int:
	var release := press*.64
	if value > -release: _edge(negative, false)
	if value < release: _edge(positive, false)
	if value <= -press: return _edge(negative, true)
	if value >= press: return _edge(positive, true)
	return -1

func feed(event: InputEvent, allow_switch: bool) -> int:
	var key := event as InputEventJoypadButton
	var axis := event as InputEventJoypadMotion
	if not key and not axis: return -1
	if event.device != device:
		# Noise or a release from another controller cannot steal the round.
		if device >= 0 and not allow_switch: return -1
		if key:
			if not key.pressed or key.button_index == JOY_BUTTON_GUIDE: return -1
		elif axis.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
			if absf(axis.axis_value) < threshold*.01: return -1
		elif axis.axis not in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] or axis.axis_value < .55:
			return -1
		use_device(event.device)
	if key:
		return _edge(key.button_index, key.pressed)
	var v := axis.axis_value
	match axis.axis:
		JOY_AXIS_LEFT_X:
			stick.x = v
			return _axis(v, STICK_LEFT, STICK_RIGHT, threshold*.01)
		JOY_AXIS_LEFT_Y:
			stick.y = v
			return _axis(v, STICK_UP, STICK_DOWN, threshold*.01)
		JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT:
			var id := LT if axis.axis == JOY_AXIS_TRIGGER_LEFT else RT
			if v < .30: _edge(id, false)
			if v >= .55: return _edge(id, true)
	return -1

func combat_action(id: int) -> int:
	if id == JOY_BUTTON_DPAD_UP or (id == STICK_UP and vertical): return Sim.JUMP
	if id == JOY_BUTTON_DPAD_DOWN or (id == STICK_DOWN and vertical): return Sim.GUARD
	var index := buttons.find(id)
	return ACTIONS[index] if index >= 0 else Sim.IDLE

func holding(action: int) -> bool:
	if action == Sim.GUARD and (down(JOY_BUTTON_DPAD_DOWN) or (vertical and down(STICK_DOWN))):
		return true
	return down(button(action))

func horizontal() -> int:
	var left := Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
	var right := Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	if left or right: return int(right) - int(left)
	if down(JOY_BUTTON_DPAD_LEFT) or down(JOY_BUTTON_DPAD_RIGHT):
		return int(down(JOY_BUTTON_DPAD_RIGHT)) - int(down(JOY_BUTTON_DPAD_LEFT))
	return int(down(STICK_RIGHT)) - int(down(STICK_LEFT))

func stop_vibration() -> void:
	if device >= 0 and device in Input.get_connected_joypads():
		Input.stop_joy_vibration(device)

func pulse(strength: float, duration: float) -> void:
	if vibration == 0 or device < 0 or device not in Input.get_connected_joypads(): return
	var power := clampf(strength*(.52 if vibration == 1 else 1.0),0,1)
	Input.start_joy_vibration(device, sqrt(power)*.82, power, duration)
