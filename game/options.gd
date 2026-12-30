extends RefCounted
## The combat layout is editable. Menu controls stay fixed so there's always
## a way to cancel a capture, restore the layout or get back to the match.
const C = preload("res://controls.gd")
const CLOSE := Rect2(997,82,140,48)
const PREFS := ["Vibration", "Stick dead zone", "Stick up / down", "Button labels", "Sound", "Fullscreen", "Exit game"]
const HINTS := [
	"Choose off, light or full impact feedback.",
	"Increase this if the stick drifts. Move it to test the marker above.",
	"Turn off stick jump and guard to use the stick for walking only.",
	"Override the button names if your controller reports a different layout.",
	"Toggle game audio.", "Switch between fullscreen and windowed play.", "Close Inkstrike."
]
var column := 0
var row := 0
var capture := false
var confirm := false

func reset(c: C) -> void:
	column = 0
	row = 0
	cancel(c)

func cancel(c: C) -> void:
	capture = false
	confirm = false
	c.message = ""
	c.suppress()

func _rect(col: int, i: int) -> Rect2:
	return Rect2(127+col*531,202+i*50,477,44)

func _pick(g, col: int, i: int) -> void:
	if column != col or row != i:
		column = col
		row = i
		g.controls.message = ""
		g.audio.play("move")

func mouse(g, pos: Vector2, click: bool) -> void:
	var c: C = g.controls
	if CLOSE.has_point(pos) and click:
		if capture or confirm: cancel(c)
		else: g._settings(false)
		return
	if capture: return
	for col in 2:
		for i in (8 if col == 0 else 7):
			if not _rect(col,i).has_point(pos): continue
			if confirm and (col != column or i != row): return
			_pick(g,col,i)
			if click: _activate(g)
			return

func key(g, k: int, id: int) -> void:
	var c: C = g.controls
	if capture:
		if id == JOY_BUTTON_START or (id < 0 and k == KEY_ESCAPE):
			cancel(c)
		elif id >= 0 and c.assign(row, id):
			cancel(c)
			c.save()
			g.audio.play("select")
		return
	if k in [KEY_ESCAPE,KEY_F1]:
		if confirm: cancel(c)
		else: g._settings(false)
		return
	if k in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE,KEY_J]:
		_activate(g)
		return
	if confirm: return
	if k in [KEY_UP,KEY_W,KEY_DOWN,KEY_S]:
		_pick(g, column, posmod(row + (-1 if k in [KEY_UP,KEY_W] else 1),8-column))
	elif k in [KEY_LEFT,KEY_A,KEY_RIGHT,KEY_D]:
		var col := 0 if k in [KEY_LEFT,KEY_A] else 1
		_pick(g, col, mini(row,7-col))

func _activate(g) -> void:
	var c: C = g.controls
	c.message = ""
	g.audio.play("select")
	c.suppress()
	if column == 0:
		if row < 7:
			capture = true
		elif confirm:
			confirm = false
			c.reset_defaults()
			c.save()
		else:
			confirm = true
		return
	match row:
		0:
			c.vibration = (c.vibration+1)%3
			if g.pad: c.pulse(.85,.12)
		1: c.threshold = 20 if c.threshold >= 60 else c.threshold+10
		2: c.vertical = not c.vertical
		3: c.prompts = (c.prompts+1)%C.FAMILIES.size()
		4: g.audio.muted = not g.audio.muted
		5: g._toggle_screen()
		6:
			if confirm: g.get_tree().quit()
			else: confirm = true
	if row < 4: c.save()

func draw(g) -> void:
	var c: C = g.controls
	var ink: Color = g.INK
	var paper: Color = g.PAPER
	var red: Color = g.RED
	var gray := Color("575954")
	var active: bool = g.pad
	var cancel_label := c.name_of(JOY_BUTTON_START if capture else JOY_BUTTON_B) if active else "ESC"
	var yes := c.name_of(JOY_BUTTON_A) if active else "ENTER"
	g._bar(0,0,1280,720,Color(.045,.055,.06,.77))
	g._box(72,52,1116,616,paper,20)
	g._box(126,84,9,35,red,9)
	g._box(141,84,9,35,red,9)
	g._label("CONTROLLER   /   OPTIONS",174,121,44,ink,g.big,0,.10,480)
	var status := c.device_name if c.device >= 0 else "NO CONTROLLER"
	if status.is_empty(): status = C.FAMILIES[c.family()]+" CONTROLLER"
	g._label(status.to_upper(),962,111,17,gray,g.mono,2,0,287)
	g._box(997,82,140,48,red if CLOSE.has_point(g.mouse) else ink,5)
	g._label(cancel_label+("  CANCEL" if capture or confirm else "  BACK"),1068,112,17,paper,g.mono,1,0,124)
	g._bar(126,148,1012,2,ink)
	g._label("01   /   COMBAT BUTTONS",128,184,20,gray,g.mono)
	g._label("02   /   PREFERENCES",659,184,20,gray,g.mono)
	g._bar(631,170,1,419,Color(ink,.22))
	var p := Vector2(1105,176)
	g.draw_circle(p,18,Color(ink,.16),false,1.4,true)
	var band := Vector2.ONE*c.threshold*.17
	g.draw_rect(Rect2(p-band,band*2),Color(ink,.17))
	g.draw_circle(p+c.stick*17,4,red,true,-1,true)
	var values := [["OFF","LIGHT","FULL"][c.vibration], str(c.threshold)+"%",
		"JUMP / GUARD" if c.vertical else "OFF", C.FAMILIES[c.prompts],
		"OFF" if g.audio.muted else "ON",
		"ON" if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN else "OFF",
		"CONFIRM EXIT" if confirm and column == 1 else "EXIT"]
	for col in 2:
		for i in (8 if col == 0 else 7):
			var r := _rect(col,i)
			var x := r.position.x
			var y := r.position.y
			var selected := column == col and row == i
			var color := paper if selected else ink
			var bg := red if selected and (capture or confirm) else ink if selected else Color(ink,.055)
			g._box(x,y,r.size.x,r.size.y,bg,4)
			var title: String
			var value: String
			if col == 0:
				title = C.NAMES[i] if i < 7 else "Reset controller"
				if i == 7: value = "CONFIRM RESET" if selected and confirm else "DEFAULTS"
				elif selected and capture: value = "PRESS BUTTON"
				else: value = c.name_of(c.buttons[i])
			else:
				title = PREFS[i]
				value = values[i]
			g._label(title,x+18,y+30,21,color,g.text,0,0,250)
			if col == 0 and i < 7 and not (capture and selected):
				g._badge(c.buttons[i],Vector2(x+437,y+22),color,bg)
			else:
				g._label(value,x+455,y+29,18,color,g.mono,2,0,170)
	var hint := "Choose a button to rebind. Assigned buttons swap places."
	if column == 1: hint = HINTS[row]
	elif row == 7: hint = "Restore default buttons, stick, vibration and labels."
	if capture: hint = "Press a face button, bumper, trigger or left stick click. Assigned buttons swap."
	if confirm: hint = "Exit Inkstrike?" if column == 1 else "Restore the default controller settings?"
	if not c.message.is_empty(): hint = c.message
	g._bar(126,609,1012,1,Color(ink,.32))
	g._label(hint,127,642,18,ink,g.text,0,0,700 if not capture else 980)
	if not capture:
		var help := yes+"  CONFIRM" if confirm else ("D-PAD" if active else "ARROWS")+"  SELECT    "+yes+"  CHANGE"
		g._label(help,1136,642,17,gray,g.mono,2,0,285)
