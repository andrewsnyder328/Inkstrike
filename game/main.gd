extends Node2D
const Sim = preload("res://sim.gd")
const Stage = preload("res://stage.gd")
const Rig = preload("res://rig.gd")
const Motion = preload("res://motion.gd")
const Sound = preload("res://foley.gd")
const Policy = preload("res://ml/policy.gd")
const FX = preload("res://effects.gd")
const Controls = preload("res://controls.gd")
const Options = preload("res://options.gd")
const SETTINGS := Rect2(879,22,226,51)
const OVERLAY_SETTINGS := Rect2(448,298,188,46)
const OVERLAY_MOVES := Rect2(644,298,188,46)
const PAPER := Stage.PAPER
const INK := Rig.BLACK
const RED := Rig.RED
const BLUE := Rig.BLUE
const FLOOR := 577.0
const MODES := ["VS CPU","PRACTICE","VS MODEL"]
const DUMMIES := ["STAND", "GUARD", "SPAR", "GUARD AFTER HIT", "KICK DRILL", "THROW DRILL", "RANDOM GUARD"]
const DRILL_GAPS := [430, 100, 430, 115, 150, 96, 112]
const MOVES_BUTTON := Rect2(1128,645,152,75)
const CLOSE_CARD := Rect2(1010,90,140,60)
const REBIND := Rect2(130,553,333,66)
const CALLOUTS := {"counter":"COUNTER HIT", "counter_smash":"COUNTER HIT",
	"perfect":"PERFECT GUARD", "tech":"BREAK", "switch":"SIDE SWITCH", "toss":"THROW"}
const START := Rect2(78,475,390,80)
const WATCH := Rect2(78,575,296,39)
const MODE := Rect2(78,396,390,56)
const AUDIO := Rect2(1128,27,54,44)
const FULL := Rect2(1192,27,54,44)
const PAUSE := Rect2(608,91,64,36)
const OPTIONS := [Rect2(440,360,400,58),Rect2(440,432,400,58),Rect2(440,504,400,58)]

enum { SELECT, FIGHT, PAUSED, FINISHED }
var sim := Sim.new()
var stage := Stage.new()
var audio := Sound.new()
var rig := Rig.new(self)
var fx := FX.new(self)
var state := SELECT
var mode := 0
var model: Array[int] = []
var model_action := 0
var dummy := 0
var dummy_blocks := false
var card_open := false
var binding := false
var controls := Controls.new()
var options := Options.new()
var settings_open := false
var disconnected := false
var pad_claimed := false
var input_focused := true
var messages := ["", ""]
var message_time := [0, 0]
var cursor := 0
var t := 0
var beat := 0
var motion: Array[Motion] = []
var floor_level := 558.0
var impact := 0.0
var pressure := 0.0
var damage_beat := [0,0]
var keys_lit := [0,0,0,0,0,0,0,0]
var menu_age := 0
var card_age := 0
var mode_age := 0
var overlay_age := 0
var choice_y := 360.0
var ui_origin := Vector2.ZERO
var finish := 0
var intro := 0
var focus := Vector2(640,370)
var zoom := 1.0
var lag_hp := [100.0,100.0]
var buffer := 0
var buffered := 0
var branch_only := false
var guard_tap := false
var pad := false
var mouse := Vector2(-1,-1)
var demo := false
var caption := ""
var watching := false
var big := SystemFont.new()
var text := SystemFont.new()
var mono := SystemFont.new()

func _ready() -> void:
	big.font_names = PackedStringArray(["Impact","Anton","Arial Black","DejaVu Sans"])
	big.font_weight = 900
	text.font_names = PackedStringArray(["Arial","Helvetica","DejaVu Sans"])
	text.font_weight = 700
	mono.font_names = PackedStringArray(["Consolas","DejaVu Sans Mono","Courier New"])
	mono.font_weight = 700
	stage.z_index = -5
	add_child(stage)
	add_child(audio)
	Input.joy_connection_changed.connect(_joy_connection)
	for id in Input.get_connected_joypads():
		_joy_connection(id,true)
	_reload_policy()
	var args := OS.get_cmdline_user_args()
	if "--watch" in args and not model.is_empty():
		var arg := args.find("--watch")+1
		_watch()
		if arg < args.size() and args[arg].is_valid_int():
			sim.reset(args[arg].to_int())

func _reload_policy() -> void:
	model.clear()
	if OS.has_feature("template"):
		model = Policy.load_actions(OS.get_executable_path().get_base_dir().path_join("policy.json"))
	if model.is_empty():
		model = Policy.load_actions()

func _select() -> void:
	controls.suppress()
	watching = false
	state = SELECT
	menu_age = 0
	mode_age = 0
	stage.title = true
	stage.queue_redraw()
	stage.position = Vector2.ZERO
	beat = 0
	fx.reset()
	_reload_policy()
	if model.is_empty() and mode == 2: mode = 0

func _watch() -> void:
	if model.is_empty(): return
	watching = true
	mode = 2
	_begin()

func _begin() -> void:
	controls.suppress()
	sim.reset(randi())
	sim.practice = mode == 1
	if sim.practice:
		sim.fighters[0].x = 640.0 - DRILL_GAPS[dummy] * .5
		sim.fighters[1].x = 640.0 + DRILL_GAPS[dummy] * .5
		dummy_blocks = sim.rng.randf() < .5
	messages = ["", ""]
	message_time = [0, 0]
	guard_tap = false
	branch_only = false
	lag_hp = [100.0,100.0]
	impact = 0.0
	pressure = 0.0
	damage_beat = [0,0]
	keys_lit.fill(0)
	floor_level = 558.0
	motion.assign([Motion.new(),Motion.new()])
	zoom = 1.0
	focus = Vector2(640,370)
	state = FIGHT
	stage.title = false
	stage.queue_redraw()
	finish = 0
	beat = 0
	intro = 47 if mode != 1 else 0
	buffer = 0
	fx.reset()
	_sample_fighters()
	_camera(true)
	audio.play("select")

func _cycle(d: int) -> void:
	mode = posmod(mode + d, 2 if model.is_empty() else 3)
	mode_age = 0
	audio.play("move")

func _pause() -> void:
	controls.suppress()
	if state == FIGHT and not sim.done:
		state = PAUSED
		overlay_age = 0
		choice_y = 360
		cursor = 0
		audio.play("move")
	elif state == PAUSED:
		state = FIGHT
		buffer = 0
		guard_tap = false
		audio.play("move")

func _choice() -> void:
	audio.play("select")
	if cursor == 0:
		if state == PAUSED: _pause()
		else: _begin()
	elif state == PAUSED and cursor == 1: _begin()
	else: _select()

func _toggle_screen() -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

func _joy_connection(id: int, connected: bool) -> void:
	if demo: return
	if connected:
		if controls.device == -1 and state == SELECT and not disconnected:
			controls.use_device(id)
			pad = true
	elif id == controls.device:
		var in_use := pad or not controls.held.is_empty()
		controls.use_device(-1)
		pad_claimed = false
		if not in_use: return
		pad = false
		disconnected = true
		binding = false
		options.cancel(controls)
		if state == FIGHT and not watching and not sim.done:
			card_open = false
			_pause()
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		input_focused = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and not demo:
		input_focused = false
		controls.stop_vibration()
		controls.clear()
		if state == FIGHT and not watching and not sim.done:
			_pause()

func _exit_tree() -> void:
	controls.stop_vibration()

func _settings(open: bool) -> void:
	settings_open = open
	options.reset(controls)
	audio.play("move")
	queue_redraw()

func _toggle_card() -> void:
	card_open = not card_open
	card_age = 0
	binding = false
	buffer = 0
	guard_tap = false
	controls.message = ""
	controls.suppress()
	audio.play("move")
	queue_redraw()

func _mouse_input(pos: Vector2, click: bool) -> void:
	mouse = pos
	if click:
		pad = false
		disconnected = false
	queue_redraw()
	if settings_open:
		options.mouse(self,pos,click)
		return
	if card_open:
		if click:
			if CLOSE_CARD.has_point(mouse):
				_toggle_card()
			elif REBIND.has_point(mouse):
				binding = not binding
				controls.message = ""
		return
	if click and MOVES_BUTTON.has_point(mouse):
		_toggle_card()
		return
	if state in [PAUSED, FINISHED]:
		if click and OVERLAY_MOVES.has_point(mouse):
			_toggle_card()
			return
		if click and OVERLAY_SETTINGS.has_point(mouse):
			_settings(true)
			return
		for i in (3 if state == PAUSED else 2):
			if OPTIONS[i].has_point(mouse):
				cursor = i
				if click: _choice()
				return
	if not click: return
	if state == SELECT:
		if START.has_point(mouse): _begin()
		elif WATCH.has_point(mouse): _watch()
		elif MODE.has_point(mouse): _cycle(-1 if mouse.x < MODE.position.x+65 else 1)
		elif AUDIO.has_point(mouse): audio.muted = not audio.muted
		elif FULL.has_point(mouse): _toggle_screen()
		elif SETTINGS.has_point(mouse): _settings(true)
	elif state == FIGHT and PAUSE.has_point(mouse):
		_pause()

func _pad_menu_key(id: int) -> int:
	if Controls.DIRECTION.has(id): return controls.menu_direction(id)
	match id:
		JOY_BUTTON_START:
			if settings_open or card_open or state in [FIGHT,PAUSED]: return KEY_ESCAPE
			return KEY_F1 if state == SELECT else KEY_ENTER
		JOY_BUTTON_A: return KEY_ENTER
		JOY_BUTTON_B: return KEY_ESCAPE
		JOY_BUTTON_X:
			if not settings_open and not card_open: return KEY_V if state == SELECT else KEY_F1
		JOY_BUTTON_Y: return KEY_T if card_open else KEY_H
		JOY_BUTTON_RIGHT_STICK: return KEY_H
		JOY_BUTTON_BACK: return KEY_TAB
	return 0

func _input(event: InputEvent) -> void:
	if demo or not input_focused: return
	if event is InputEventMouseMotion:
		_mouse_input(event.position,false)
		return
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_mouse_input(event.position,true)
		return
	var k := 0
	var id := -1
	if event is InputEventKey and event.pressed and not event.echo:
		k = event.keycode
		pad = false
	elif event is InputEventJoypadButton or event is InputEventJoypadMotion:
		# A pad detected at startup can display prompts before anyone claims it.
		# Once claimed, switching requires a button press at Fighter Select.
		var change := state == SELECT and event is InputEventJoypadButton and not (card_open or settings_open)
		id = controls.feed(event, not pad_claimed or change)
		if id < 0: return
		pad_claimed = true
		disconnected = false
		pad = true
		mouse = Vector2(-1,-1)
		if state == FIGHT and not card_open and not settings_open:
			match id:
				JOY_BUTTON_START: k = KEY_ESCAPE
				JOY_BUTTON_RIGHT_STICK: k = KEY_H
				JOY_BUTTON_BACK: k = KEY_TAB
				_:
					_buffer_action(controls.combat_action(id))
					return
		else: k = _pad_menu_key(id)
	else: return
	disconnected = false
	_command(k,id)

func _command(k: int, id := -1) -> void:
	if settings_open:
		options.key(self,k,id)
		queue_redraw()
		return
	if binding:
		if (id < 0 and k == KEY_ESCAPE) or id == JOY_BUTTON_START:
			binding = false
			controls.message = ""
		else:
			binding = not controls.capture(k,id)
		controls.suppress()
		queue_redraw()
		return
	if k == KEY_H or (card_open and k == KEY_ESCAPE):
		_toggle_card()
		return
	if k == KEY_F11: _toggle_screen()
	if k == KEY_M: audio.muted = not audio.muted
	if card_open:
		if k == KEY_T:
			binding = true
			controls.suppress()
			controls.message = ""
		queue_redraw()
		return
	if k == KEY_F1 and state != FIGHT:
		_settings(true)
		return
	match state:
		SELECT:
			if k in [KEY_LEFT,KEY_A,KEY_UP]: _cycle(-1)
			elif k in [KEY_RIGHT,KEY_D,KEY_DOWN,KEY_TAB]: _cycle(1)
			elif k == KEY_V: _watch()
			elif k in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE,KEY_J]: _begin()
		FIGHT:
			if k == KEY_ESCAPE: _pause()
			elif k == KEY_R: _begin()
			elif k == KEY_TAB and mode == 1:
				dummy = (dummy + 1) % DUMMIES.size()
				_begin()
			else:
				_buffer_action({KEY_J:Sim.JAB, KEY_K:Sim.KICK, KEY_L:Sim.HEAVY,
					KEY_W:Sim.JUMP, KEY_UP:Sim.JUMP, KEY_S:Sim.GUARD, KEY_DOWN:Sim.GUARD,
					KEY_SPACE:Sim.DASH, controls.keyboard:Sim.THROW}.get(k,0))
		PAUSED, FINISHED:
			var n := 3 if state == PAUSED else 2
			if k == KEY_ESCAPE:
				if state == PAUSED: _pause()
				else: _select()
			elif k == KEY_R: _begin()
			elif k in [KEY_W,KEY_UP,KEY_S,KEY_DOWN]:
				cursor = posmod(cursor + (-1 if k in [KEY_W,KEY_UP] else 1),n)
				audio.play("move")
			elif k in [KEY_ENTER,KEY_KP_ENTER,KEY_J,KEY_SPACE]: _choice()

func _buffer_action(a: int) -> void:
	if watching or sim.done or intro >= 10 or a == Sim.IDLE: return
	if a == Sim.GUARD:
		guard_tap = true
		buffer = 0
		return
	guard_tap = false
	buffered = a
	buffer = 7
	branch_only = sim.fighters[0].state == Sim.JAB and a in [Sim.KICK,Sim.DASH]

func _player() -> int:
	var f := sim.fighters[0]
	var toward := 1 if f.x < sim.fighters[1].x else -1
	var axis := controls.horizontal() * toward
	if guard_tap:
		if sim.freeze == 0: guard_tap = false
		return Sim.GUARD
	# An attempted jab follow-up expires with the cancel. A late tap on a
	# blocked jab must never produce an unrelated dash on recovery.
	if branch_only and (f.state != Sim.JAB or f.age > 13 or (f.connected and not f.landed_hit)):
		buffer = 0
		branch_only = false
	if buffer > 0:
		if sim.freeze == 0:
			buffer -= 1
			var allowed := f.free_to_act() and (f.state != Sim.JUMP or buffered in [Sim.JAB,Sim.KICK,Sim.HEAVY])
			if allowed or (f.can_chain() and buffered in [Sim.KICK,Sim.DASH]):
				buffer = 0
		if buffered == Sim.JUMP:
			return Sim.JUMP if axis > 0 else Sim.BACK_JUMP if axis < 0 else Sim.NEUTRAL_JUMP
		return buffered
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) or controls.holding(Sim.GUARD):
		return Sim.GUARD
	if Input.is_key_pressed(KEY_J) or controls.holding(Sim.JAB): return Sim.JAB
	if Input.is_key_pressed(KEY_K) or controls.holding(Sim.KICK): return Sim.KICK
	if Input.is_key_pressed(KEY_L) or controls.holding(Sim.HEAVY): return Sim.HEAVY
	return Sim.IDLE if axis == 0 else Sim.WALK if axis > 0 else Sim.BACK

func _rival() -> int:
	if mode == 2:
		if sim.ticks % Policy.REPEAT == 0:
			model_action = Policy.choose(model,sim.observation(1))
		return model_action
	if mode == 1:
		match dummy:
			0: return Sim.IDLE
			1: return Sim.GUARD
			3: return Sim.GUARD if sim.fighters[0].combo_time > 0 else Sim.IDLE
			4,5:
				# Close the gap again after recoil before repeating the drill.
				var gap := absf(sim.fighters[1].x - sim.fighters[0].x)
				if gap > DRILL_GAPS[dummy]: return Sim.WALK
				if sim.ticks % 90 != 60: return Sim.IDLE
				return Sim.KICK if dummy == 4 else Sim.THROW
			6:
				if sim.fighters[0].age == 1 and sim.fighters[0].state in [Sim.JAB,Sim.KICK,Sim.HEAVY]:
					dummy_blocks = sim.rng.randf() < .5
				return Sim.GUARD if dummy_blocks or sim.fighters[0].combo_time > 0 else Sim.IDLE
	return sim.bot(1)

func _camera(snap := false) -> void:
	var a := motion[0].root
	var b := motion[1].root
	var span := absf(a.x - b.x)
	# Lead rising jumps so the head stays under the HUD. Pull back quickly
	# on separation and return more slowly to the close fighting distance.
	var rise := maxf(-a.y,-b.y)
	var high := rise + maxf(0,maxf(sim.fighters[0].vy,sim.fighters[1].vy))*3.5
	var sky := smoothstep(38,148,high)
	var level := 558.0 + 27.0*sky + 5.0*pressure
	floor_level = level if snap else lerpf(floor_level,level,.24)
	var framing := clampf(1120.0/(span+510.0),.95,1.455)
	if intro > 0:
		framing += .21 * smoothstep(0,47,intro)
	var goal := minf(framing+pressure*.078,(floor_level-112.0)/(high+177))
	goal = clampf(goal,.92,1.55)
	zoom = goal if snap else lerpf(zoom,goal,.21 if goal < zoom else .113)
	zoom = minf(zoom,1060.0/maxf(span,1.0))
	var limit := minf(640.0,640.0/zoom)
	var mid := (a.x+b.x)*.5
	var aim := clampf(mid,limit,1280.0-limit)
	var center := aim if snap else lerpf(focus.x,aim,.125)
	# The camera can lag a dash, but never lose the outside fighter.
	center = clampf(center,maxf(a.x,b.x)-532/zoom,minf(a.x,b.x)+532/zoom)
	focus = Vector2(center,FLOOR-(floor_level-360.0)/zoom)
	stage.advance(beat,focus.x-640,floor_level,zoom)

func screen(x: float, h: float) -> Vector2:
	return (Vector2(x,FLOOR-h)-focus)*zoom + Vector2(640,360) + fx.shake

func _sample_fighters() -> void:
	for i in 2:
		var f := sim.fighters[i]
		var m := motion[i]
		var old := m.st
		var y := m.root.y
		m.sample(rig,f,sim.fighters[1-i],beat+i*24,finish,sim.hp[i]<=0,sim.winner==i,intro)
		if old in [Sim.FALL,Sim.KO] and y < 0 and m.root.y == 0:
			fx.emit(["crash",m.root.x,0.0,-m.face])
			pressure = maxf(pressure,.28)
		if (m.st == Sim.DASH and m.age in [1.0,11.0]) or (m.st == Sim.KICK and m.age == 6):
			fx.emit(["step",m.world(m.pose[7]).x,0.0,m.face])
		if old in [Sim.WALK,Sim.BACK] and m.st == Sim.IDLE:
			fx.emit(["step",m.world(m.pose[6]).x,0.0,m.face if old == Sim.WALK else -m.face])

func _physics_process(_delta: float) -> void:
	if pad and not card_open and (state != FIGHT or settings_open) and not (options.capture or options.confirm):
		var key := controls.repeat_key()
		if key: _command(key)
	if settings_open:
		queue_redraw()
		return
	if card_open:
		card_age += 1
		queue_redraw()
		return
	t += 1
	if state == SELECT:
		beat += 1
		menu_age += 1
		mode_age += 1
		stage.advance(beat,0.0,555.0,1.0)
	elif state == FIGHT:
		if intro > 0:
			intro -= 1
			beat += 1
			if intro == 13: audio.play("start")
			_sample_fighters()
			_camera()
		elif sim.done:
			_finish_tick()
		else:
			_fight_tick(sim.bot(0) if watching else _player(),_rival())
	else:
		overlay_age += 1
		choice_y = lerpf(choice_y,OPTIONS[cursor].position.y,.41)
	queue_redraw()

func _finish_tick() -> void:
	finish += 1
	_decay()
	for i in 2:
		lag_hp[i] = move_toward(float(lag_hp[i]),sim.hp[i],1.45)
	if finish > 9:
		beat += 1
		_sample_fighters()
	if finish > 98:
		controls.suppress()
		state = FINISHED
		overlay_age = 0
		choice_y = 360
		cursor = 0
	_camera()

func _decay() -> void:
	fx.tick()
	impact *= .81
	pressure *= .90
	if impact < .004: impact = 0.0
	if pressure < .004: pressure = 0.0
	for i in 2:
		damage_beat[i] = maxi(0,damage_beat[i]-1)
		message_time[i] = maxi(0,message_time[i]-1)
	for i in keys_lit.size():
		keys_lit[i] = maxi(0, keys_lit[i]-1)

func _fight_tick(a: int, b: int) -> void:
	_decay()
	var animate := sim.freeze == 0
	if animate: beat += 1
	sim.step(a, b)
	if animate:
		_sample_fighters()
		if not watching and a > 0:
			var index: int = [-1,0,0,1,2,4,5,6,3,7,1,1][a]
			keys_lit[index] = 10
	var pulse := 0.0
	for ev in sim.events:
		var name: String = ev[0]
		if CALLOUTS.has(name):
			for i in 2:
				if name == "tech" or ev[4] == i:
					messages[i] = CALLOUTS[name]
					message_time[i] = 48
		elif sim.practice and name == "block":
			messages[ev[4]] = "BLOCKED"
			message_time[ev[4]] = 28
		var kind := Sim.JAB
		var knockout := false
		if name in ["hit","counter","smash","counter_smash","toss"]:
			var victim: int = 1-ev[4]
			kind = sim.fighters[victim].hit_kind
			damage_beat[victim] = 13
			var weight := .35 if kind == Sim.JAB else .60 if kind in [Sim.KICK,Sim.AIR] else .91
			if name.begins_with("counter"): weight += .21
			pulse = maxf(pulse,weight*(1.0 if victim == 0 else .67))
			impact = maxf(impact,weight)
			pressure = maxf(pressure,weight)
			if sim.done and sim.hp[victim] == 0:
				pulse = 1.0
				impact = 1.5
				pressure = 1.55
				knockout = true
		elif name == "perfect":
			pulse = maxf(pulse,.64 if ev[4] == 0 else .39)
			pressure = maxf(pressure,.66)
			impact = maxf(impact,.48)
		elif name in ["block","tech"]:
			pulse = maxf(pulse,.21)
		audio.play(name)
		fx.emit(ev,kind)
		if knockout: fx.emit(["ko_impact",ev[1],ev[2],ev[3]],kind)
	if pulse > 0 and pad and not (demo or watching):
		controls.pulse(pulse,.04+.095*pulse)
	for i in 2:
		if damage_beat[i] < 6:
			lag_hp[i] = move_toward(float(lag_hp[i]),sim.hp[i],.90)
	_camera()

func _draw() -> void:
	if state == SELECT:
		_title()
	else:
		_battle()
		if state in [PAUSED,FINISHED]: _overlay()
	if card_open: _move_card()
	if settings_open: options.draw(self)

func _label(s: String,x: float,y: float,sz: int,col:=INK,font: Font=null,align:=0,slant:=0.0,width:=0.0) -> void:
	if font == null: font = text
	var w := font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
	var sx := minf(width/maxf(1,w),1.0) if width>0 else 1.0
	var start := x - align*w*sx*.5
	draw_set_transform_matrix(Transform2D(Vector2(sx,0),Vector2(-slant,1),Vector2(start,y)+ui_origin))
	draw_string(font,Vector2.ZERO,s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,col)
	draw_set_transform(Vector2.ZERO)

func _box(x: float,y: float,w: float,h: float,color: Color,skew:=0.0) -> void:
	x += ui_origin.x
	y += ui_origin.y
	draw_colored_polygon(PackedVector2Array([Vector2(x+skew,y),Vector2(x+w+skew,y),Vector2(x+w,y+h),Vector2(x,y+h)]),color)

func _bar(x:float, y:float, w:float, h:float, col:Color) -> void:
	draw_rect(Rect2(x+ui_origin.x,y+ui_origin.y,w,h),col)

func _badge(id: int, center: Vector2, fg: Color, bg: Color, size := 1.0) -> void:
	var p := Vector2.ZERO
	draw_set_transform(center+ui_origin,0,Vector2.ONE*size)
	if id in [JOY_BUTTON_A,JOY_BUTTON_B,JOY_BUTTON_X,JOY_BUTTON_Y]:
		var accent: Color = fg
		if controls.family() == 1:
			accent = [Color("79d594"),Color("ff7964"),Color("64beff"),Color("ffcf55")][id]
		elif controls.family() == 2:
			accent = [Color("79bdff"),Color("ff8074"),Color("ff99ce"),Color("63e3bf")][id]
		if bg.a < .5 or bg.get_luminance() > .35: accent = fg
		draw_circle(p,15,accent,false,2,true)
		if controls.family() == 2:
			match id:
				JOY_BUTTON_A:
					for s in [-1,1]:
						draw_line(p+Vector2(-6,-6*s),p+Vector2(6,6*s),accent,2.5,true)
				JOY_BUTTON_B: draw_circle(p,8,accent,false,2.4,true)
				JOY_BUTTON_X: draw_rect(Rect2(p-Vector2(7,7),Vector2(14,14)),accent,false,2.2,true)
				JOY_BUTTON_Y: draw_polyline(PackedVector2Array([p+Vector2(0,-9),p+Vector2(9,6),p+Vector2(-9,6),p+Vector2(0,-9)]),accent,2.1,true)
		else:
			_label(controls.name_of(id),center.x,center.y+6*size,roundi(18*size),accent,text,1)
	else:
		draw_rect(Rect2(p-Vector2(19,14),Vector2(38,28)),Color(fg,.77),false,1.6,true)
		_label(controls.name_of(id),center.x,center.y+6*size,roundi(17*size),fg,mono,1)
	draw_set_transform(Vector2.ZERO)

func _controls() -> void:
	_bar(0,645,1280,75,INK)
	var captions := ["MOVE","JUMP","GUARD","DASH","JAB","KICK","UPPER","THROW","MOVES"]
	var keys := ["A D","W","S","SPACE","J","K","L",controls.label(false),"H"]
	var actions := [0,Sim.JUMP,Sim.GUARD,Sim.DASH,Sim.JAB,Sim.KICK,Sim.HEAVY,Sim.THROW]
	var x := 35.0
	for i in keys.size():
		var w := 40.0 if pad else maxf(32,keys[i].length()*10+16)
		if i == 8:
			_bar(1128,645,152,75,RED if MOVES_BUTTON.has_point(mouse) else Color("363738"))
			x = 1144
		var u := float(keys_lit[i]) / 10.0 if i < 8 and state == FIGHT else 0.0
		if u > 0.0:
			_box(x-1,665-3*u,w+2,34,Color(RED,u),2)
		if pad:
			var p := Vector2(x+w*.5,682-3*u)
			if i == 0:
				for dir in [-1,1]:
					var tip := p+Vector2(16*dir,0)
					draw_polyline(PackedVector2Array([tip-Vector2(7*dir,7),tip,tip-Vector2(7*dir,-7)]),PAPER,2,true)
				draw_line(p-Vector2(16,0),p+Vector2(16,0),PAPER,2,true)
			else:
				var id := JOY_BUTTON_RIGHT_STICK if i == 8 else controls.button(actions[i])
				_badge(id,p,PAPER,INK.lerp(RED,u))
		else:
			draw_rect(Rect2(x,666-3*u,w,32),Color("777973").lerp(PAPER,u),false,1.4)
			_label(keys[i],x+w*.5,688-3*u,17,PAPER,mono,1)
		_label(captions[i],x+w+10,688,15,PAPER)
		x += [150,131,146,158,119,121,135,133,0][i]

func _move_card() -> void:
	var open := 1.0 - pow(1.0-clampf((card_age+1)/9.0,0,1),3.0)
	_bar(0,0,1280,720,Color(.045,.055,.06,.74*open))
	ui_origin = Vector2(0,36*(1.0-open))
	_box(86,72,1080,582,PAPER,20)
	_box(134,104,9,38,RED,9)
	_box(149,104,9,38,RED,9)
	_label("KAI   /   MOVE LIST",182,141,46,INK,big,0,.1,465)
	_label(Controls.FAMILIES[controls.family()] if pad else "KEYBOARD",968,133,19,Color("515451"),mono,2)
	_box(1017,98,111,47,RED if CLOSE_CARD.has_point(mouse) else INK,6)
	var back_label := controls.name_of(JOY_BUTTON_START if binding else JOY_BUTTON_B) if pad else "ESC"
	_label(back_label+(" CANCEL" if binding else " BACK"),1075,128,17,PAPER,mono,1,0,100)
	_bar(135,169,990,2,INK)
	_bar(628,198,1,321,Color(INK,.22))
	var sequences := [[Sim.JAB,Sim.KICK,Sim.HEAVY],[Sim.JAB,Sim.KICK],[Sim.JAB,Sim.DASH],
		[Sim.THROW],[Sim.JUMP],[],[Sim.GUARD],[]]
	var rows := [
		["J / K / L", "Jab, kick, uppercut", "Fast check, long reach or a blockable launch."],
		["J  >  K", "Finish", "Kick as a grounded jab lands for 18 damage."],
		["J  >  SPACE", "Side switch", "Slip past on a jab hit. Swap sides for 6 total."],
		[controls.label(pad), "Shoulder throw", "Grab close guards. Jump out or jab early."],
		["W  +  direction", "Jump", "Jump straight up, toward or away. No air steering."],
		["IN AIR", "Flying kick", "Tap any strike once after leaving the ground."],
		["S", "Guard / perfect guard", "Hold to block. Press in the last 3 ticks for a push."],
		["INTERRUPT", "Counter hit", "Strike during a windup for 2 extra damage."]
	]
	for i in rows.size():
		var x := 134 if i < 4 else 660
		var y := 222 + (i % 4)*85
		var row: Array = rows[i]
		_box(x,y-24,129,30,INK,4)
		if pad and not sequences[i].is_empty():
			var seq: Array = sequences[i]
			var gap := 42 if i == 0 else 54
			for j in seq.size():
				var cx := x+66+(j-(seq.size()-1)*.5)*gap
				if i == 4: cx -= 34
				_badge(controls.button(seq[j]),Vector2(cx,y-9),PAPER,INK,.72)
				if j > 0:
					_label("/" if i == 0 else ">",cx-gap*.5,y-4,14,PAPER,mono,1)
			if i == 4: _label("+ DIR",x+86,y-3,16,PAPER,mono,1)
		else: _label(row[0],x+66,y-3,17,PAPER,mono,1,0,116)
		_label(row[1],x+151,y,28,INK,big,0,.075,303)
		_label(row[2],x,y+29,18,Color("484944"),text,0,0,459)
	_bar(135,539,990,1,Color(INK,.35))
	_box(134,562,321,49,RED if binding or REBIND.has_point(mouse) else INK,6)
	var prompt := controls.name_of(JOY_BUTTON_Y)+"   REBIND THROW" if pad else "T   REBIND THROW"
	if binding: prompt = "PRESS A NEW INPUT"
	_label(prompt,297,594,19,PAPER,mono,1)
	var note := "Both players throwing together break free."
	if binding:
		note = "Choose a free letter or digit. Esc cancels."
		if pad: note = "Assigned buttons swap. "+controls.name_of(JOY_BUTTON_START)+" cancels."
	if not controls.message.is_empty(): note = controls.message
	_label(note,492,594,19,INK,text,0,0,626)
	ui_origin = Vector2.ZERO

func _title() -> void:
	# Arcade cabinet header.
	_box(66,30,10,34,RED,11)
	_box(82,30,10,34,RED,11)
	_label("INKSTRIKE",110,63,40,INK,big,0,.12,218)
	_bar(322,47,539,1,Color(INK,.22))
	var settings_col := RED if SETTINGS.has_point(mouse) else INK
	var shortcut := controls.name_of(JOY_BUTTON_START) if pad else "F1"
	_label(shortcut+"   SETUP",1084,54,19,settings_col,mono,2,0,203)
	if disconnected: _label("CONTROLLER DISCONNECTED",579,40,16,RED,mono,1)
	# Speaker / full screen
	var sound_col := RED if AUDIO.has_point(mouse) else INK
	draw_colored_polygon(PackedVector2Array([Vector2(1141,44),Vector2(1147,44),Vector2(1155,37),Vector2(1155,59),Vector2(1147,52),Vector2(1141,52)]),sound_col)
	if audio.muted:
		for d in [-1,1]:
			draw_line(Vector2(1160,48-5*d),Vector2(1170,48+5*d),sound_col,2,true)
	else:
		for r in [8,13]:
			draw_arc(Vector2(1154,48),r,-.81,.81,14,sound_col,2,true)
	for dx in [-1,1]:
		for dy in [-1,1]:
			var corner := Vector2(1218+dx*11,48+dy*10)
			var col := RED if FULL.has_point(mouse) else INK
			draw_polyline(PackedVector2Array([corner-Vector2(8*dx,0),corner,corner-Vector2(0,7*dy)]),col,2.5,true)
	# The only character in the roster.
	ui_origin.x = -88*pow(1.0-clampf(menu_age/16.0,0,1),3.0)
	_bar(78,149,42,4,RED)
	_label("FIGHTER SELECT",135,157,19,INK,mono)
	_label("KAI",64,329,194,INK,big,0,.13,332)
	_box(368,284,68,41,RED,8)
	_label("01",400,314,28,PAPER,big,1,.11,45)
	_label("STRIKER",82,366,21,INK,text)
	_label(" / ",186,366,21,Color("94928d"),mono)
	_label("KICK OR SWITCH",231,366,20,Color("646461"),mono)
	ui_origin.x = 0
	_bar(78,396,390,56,Color(PAPER,.86))
	draw_rect(MODE,INK,false,2,true)
	_label(MODES[mode],273,433+10*(1.0-smoothstep(0,9,mode_age)),27,INK,big,1,.08,225)
	for side in [-1,1]:
		var x: int = 273+side*165
		var arrow := RED if MODE.has_point(mouse) else INK
		draw_polyline(PackedVector2Array([Vector2(x-side*4,416),Vector2(x+side*4,424),Vector2(x-side*4,432)]),arrow,3,true)
	var over := START.has_point(mouse)
	_box(77,481,378,80,INK,12)
	_box(77,474,378,80,RED.lightened(.12) if over else RED,12)
	var gleam := fposmod(menu_age+21.0,146.0)/46.0
	if gleam < 1:
		var glint := sin(PI*gleam)
		_box(84+gleam*308,474,36,80,Color(PAPER,glint*.16),12)
		_box(125+gleam*308,474,5,80,Color(PAPER,glint*.20),12)
	_label("FIGHT",109,535,53,Color.WHITE,big,0,.13,195)
	if pad: _badge(JOY_BUTTON_A,Vector2(376,516),Color.WHITE,Color.TRANSPARENT)
	else: _label("ENTER",376,523,18,Color.WHITE,mono,1)
	var nudge := sin(t*.11)*3
	for i in 2:
		var k := 416+i*10+nudge
		draw_polyline(PackedVector2Array([Vector2(k,506),Vector2(k+9,516),Vector2(k,526)]),Color.WHITE,3,true)
	if not model.is_empty():
		var link_col := RED if WATCH.has_point(mouse) else INK
		if pad: _badge(JOY_BUTTON_X,Vector2(93,593),link_col,PAPER)
		else:
			draw_rect(Rect2(80,581,27,25),link_col,false,1.5)
			_label("V",93,599,16,link_col,mono,1)
		_label("WATCH CPU VS MODEL",120,600,17,link_col,mono)
	rig.hero(Vector2(914,501 + 3*sin(t*.05)), t)
	fx.leaves(t,true)
	_controls()

func _hp(i: int) -> void:
	var left := i == 0
	var x := 57.0 if left else 732.0
	var accent := RED if left else BLUE
	var name_x := 60 if left else 1220
	var flash: float = damage_beat[i] / 13.0
	_label("KAI",name_x,58,42,INK,big,0 if left else 2,.1,110)
	var who := "P1" if left else ["CPU","DUMMY","MODEL"][mode] as String
	if left and watching: who = "CPU"
	_label(who,145 if left else 1138,53,19,accent.darkened(.17),mono,0 if left else 2)
	_label(str(sim.hp[i]),548 if left else 732,55+flash*2,int(24+flash*7),INK.lerp(accent,flash*.76),mono,2 if left else 0)
	_box(x-5,67,503,26,INK,8 if left else -8)
	for k in 2:
		var w := float(lag_hp[i] if k == 0 else sim.hp[i])*4.93
		if w>0.1:
			_box(x+(0 if left else 493-w),71,w,18,Color("f8b54b") if k == 0 else accent.lightened(flash*.31),5 if left else -5)
	for j in range(1,10):
		_bar(x+49.3*j,83,2,6,Color(INK,.65))
	var f := sim.fighters[i]
	if f.combo_time > 0 and f.combo > 1:
		var pulse := maxf(0.0, (f.combo_time - 41.0)/7.0)
		ui_origin.x = (-1 if left else 1)*((1-smoothstep(0,7,f.combo_time))*200)
		_box(51 if left else 1094,109,125,49,INK,7)
		_label("%d HIT" % f.combo,113 if left else 1156,148+3*pulse,int(38+6*pulse),accent,big,1,.11,107)
		ui_origin.x = 0

	if message_time[i] > 0:
		var cx := 182 if left else 1098
		var y := 170 if f.combo_time > 0 and f.combo > 1 else 108
		var enter := minf(1.0,(49-message_time[i]) / 5.0)
		var edge := (-1 if left else 1) * ((1.0-enter)*42.0 + (1.0-smoothstep(0,8,message_time[i]))*326.0)
		_box(cx-122+edge,y,239,37,INK,6)
		_box(cx-122+edge,y,7,37,accent,6)
		_label(messages[i],cx+edge,y+28,27,PAPER,big,1,.09,211)

func _ground_shadow(m: Motion) -> void:
	var base := screen(m.root.x,0)
	var z := zoom*(1.0-.43*clampf(-m.root.y/155,0,1))
	var width := (71.0+absf(m.pose[7].x-m.pose[6].x)*.18)*z
	var lean := clampf((base.x-640.0)*.14,-62,62)
	# A soft, foreshortened shadow is separate from the little contact prints.
	for k in 4:
		var u := k/4.0
		draw_set_transform(base+Vector2(lean*.15,1.7*z),0,Vector2(width*(1-u*.75),z*(11.0-7*u)))
		draw_circle(Vector2.ZERO,1.0,Color(INK,.06+.045*u),true,-1,true)
	for j in [6,7]:
		var foot := m.world(m.pose[j])
		var touch := 1.0-smoothstep(10,36,-foot.y)
		if touch < .02: continue
		var at := screen(foot.x,0)+Vector2(m.face*zoom*4,0)
		draw_set_transform(at,0,Vector2(zoom*22,zoom*3.6))
		draw_circle(Vector2.ZERO,1,Color(INK,.39*touch),true,-1,true)
	draw_set_transform(Vector2.ZERO)

func _traces(m: Motion, tint: Color) -> void:
	var strength := m.trace_strength()
	if strength <= .009: return
	for k in [5, 3, 1]:
		if m.history.size() <= k: continue
		var sample: Array = m.history[k]
		if sample[3] != m.st: continue
		var loc: Vector2 = sample[0]
		var alpha: float = strength*(1.1-float(k)*.142)
		if m.st in [Sim.KICK,Sim.HEAVY]:
			# Retain a crisp planted body and trace only the accelerating limb.
			var joint := 6 if m.st == Sim.KICK else 5
			var old: Vector2 = sample[2][joint]
			var tail := screen(loc.x + sample[1]*old.x,-loc.y-old.y)
			var tip := m.world(m.pose[joint])
			var delta := screen(tip.x,-tip.y)-tail
			if delta.length() < 18: continue
			var brush: Vector2 = delta.normalized().orthogonal()*zoom*(9-k)
			draw_colored_polygon(PackedVector2Array([tail,tail+delta-brush,tail+delta+brush]),Color(tint,alpha*1.45))
		else:
			rig.draw(sample[2],screen(loc.x,-loc.y),sample[1],zoom,m.st,m.phase,tint,alpha,false,sample[4])

func _impact_backdrop() -> void:
	if impact < .035: return
	var power := minf(1.0,impact)
	_bar(0,0,1280,645,Color(PAPER,power*.31))
	if impact < .46: return
	var target := screen((motion[0].root.x+motion[1].root.x)*.5,105)
	for k in 36:
		var dir := Vector2.from_angle(k*2.4)
		var reach := 340 + 104*sin(k*4.72)
		var start := target+dir*reach/impact
		var end := target+dir*1030
		var width := dir.orthogonal()*(2+4*power)
		draw_colored_polygon(PackedVector2Array([start,end+width,end-width]),Color(INK,power*.11))

func _battle() -> void:
	fx.leaves(beat,false)
	_impact_backdrop()
	for i in 2: _ground_shadow(motion[i])
	for i in 2: _traces(motion[i], RED if i == 0 else BLUE)
	# Draw an active limb over the victim. A grab and a side switch always
	# keep the initiating silhouette in front as the two roots cross.
	var front := maxi(0,sim.pair_lead)
	if sim.pair_lead < 0 and motion[0].st in [Sim.HURT,Sim.BLOCK,Sim.FALL,Sim.KO]:
		front = 1
	for i in [1-front,front]:
		var m := motion[i]
		var accent := RED if i == 0 else BLUE
		var at := screen(m.root.x,-m.root.y)
		fx.swoosh(m.st,m.age,at,m.face,zoom,accent,m.pose)
		var flash: bool = damage_beat[i] >= 11 and m.st in [Sim.HURT,Sim.FALL,Sim.THROWN] and not sim.done
		rig.draw(m.pose,at,m.face,zoom,m.st,m.phase,accent,0.0,flash,m.age,m.cloth)
	fx.draw_effects(zoom)
	_hp(0)
	_hp(1)
	if not sim.practice:
		var seconds := ceili((Sim.LIMIT-sim.ticks)/60.0)
		var pulse := (1.0-smoothstep(0,12,sim.ticks%60)) if seconds <= 10 else 0.0
		_label("%02d" % seconds,640,81,int(69+pulse*7),INK.lerp(RED,pulse),big,1,.05,98)
	else:
		draw_circle(Vector2(624,59),16,INK,false,6,true)
		draw_circle(Vector2(656,59),16,INK,false,6,true)
	var pause_col := RED if PAUSE.has_point(mouse) else INK
	_bar(633,99,5,15,pause_col)
	_bar(642,99,5,15,pause_col)
	var guide := "ESC   PAUSE      R   RESTART"
	if pad: guide = controls.name_of(JOY_BUTTON_START)+"   PAUSE"
	if sim.practice:
		guide = (controls.name_of(JOY_BUTTON_BACK) if pad else "TAB") + "   DUMMY / " + DUMMIES[dummy] + "      " + guide
		if dummy in [4,5]:
			var next := (60 - sim.ticks) % 90
			var fill := 1.0 - posmod(next,90) / 90.0
			_bar(548,134,184,5,Color(INK,.18))
			_bar(548,134,184*fill,5,RED)
	if demo and not caption.is_empty(): guide = caption
	var width := mono.get_string_size(guide,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
	_bar(624-width*.5,603,width+32,30,Color("e7e5dc"))
	_label(guide,640,624,16,Color("35383a"),mono,1)
	if intro > 13:
		_banner("READY",232,47-intro,34)
	elif intro > 0:
		_banner("FIGHT",232,13-intro,13)
	if finish > 8 and finish < 74:
		_banner("K.O." if sim.hp.min()<=0 else "TIME",141,finish-9,65)
	_controls()

func _banner(word: String, y: int, tick: int, duration: int) -> void:
	# A screen-printed wipe with a brush fringe. Leave the action visible.
	var arrival := 1.0 - pow(1.0-clampf((tick+1.0)/minf(7,duration*.33),0,1),3.0)
	var leave := smoothstep(duration-minf(6,duration*.28),duration,tick)
	var travel := -500*(1-arrival) + 740*leave*leave
	var cx := 640+travel
	var emphasis := word in ["K.O.","FIGHT"]
	var accent := RED if emphasis else INK
	var under := INK if emphasis else RED
	var w := (157.0+18*(1-arrival))*minf(1.0,arrival*1.55)
	var h := 42.0+sin(arrival*PI)*11
	for i in 23:
		var u := i/22.0
		var d := cos(i*54.71)
		var pen := sin(i*7.13+1.2)
		var x := cx-w+(1-u)*16-19*pen
		var width := 2*w+36+42*d+16*pen
		var p := Vector2(x,y+u*2*h)
		var c := accent if i%5 else under
		draw_colored_polygon(PackedVector2Array([p,p+Vector2(width, -13*pen),p+Vector2(8,6+d)]),c)
	_box(cx-w-8,y+6,w*2,h*2,under,16)
	_box(cx-w-12,y,w*2,h*2,accent,16)
	_label(word,cx-1,y+h+30,int(77+15*(1-arrival)),PAPER,big,1,.14,w*1.77)

func _overlay() -> void:
	var open := 1.0 - pow(1.0-clampf((overlay_age+1)/10.0,0,1),3.0)
	_bar(0,0,1280,720,Color(.06,.065,.08,.67*open))
	ui_origin = Vector2(0,45*(1-open))
	_box(387,173,492,424,PAPER,16)
	var heading := "PAUSED"
	if state == FINISHED:
		heading = "YOU WIN" if sim.winner==0 else ("DRAW" if sim.winner<0 else "YOU LOSE")
		if watching and sim.winner>=0:
			heading = "MODEL WINS" if sim.winner==1 else "CPU WINS"
	_label(heading,634,283,79,INK,big,1,.1,413)
	var options := ["RESUME","RESTART","FIGHTER SELECT"] if state == PAUSED else ["REMATCH","FIGHTER SELECT"]
	for i in options.size():
		var r: Rect2 = OPTIONS[i]
		var chosen := clampf(1.0-absf(choice_y-r.position.y)/65.0,0,1)
		_box(r.position.x-4-6*chosen,r.position.y,r.size.x+12*chosen,r.size.y,INK.lerp(RED,chosen),8)
		_label(options[i],638,r.position.y+40,33,PAPER,big,1,.08,362)
	if disconnected:
		_label("CONTROLLER LOST  /  PRESS A BUTTON OR KEY",640,326,16,RED,mono,1,0,415)
	else:
		var opts := controls.name_of(JOY_BUTTON_X) if pad else "F1"
		var moves := controls.name_of(JOY_BUTTON_Y) if pad else "H"
		_label(opts+"  OPTIONS",541,326,17,RED if OVERLAY_SETTINGS.has_point(mouse) else INK,mono,1,0,166)
		_label("/",640,326,17,Color(INK,.45),mono,1)
		_label(moves+"  MOVES",735,326,17,RED if OVERLAY_MOVES.has_point(mouse) else INK,mono,1,0,166)
	var ok := controls.name_of(JOY_BUTTON_A) if pad else "ENTER"
	var back := controls.name_of(JOY_BUTTON_B) if pad else "ESC"
	var help := ok+"  CONFIRM    "+back+("  RESUME" if state == PAUSED else "  BACK")
	_label(help,640,584 if state == PAUSED else 548,16,INK,mono,1,0,413)
	ui_origin = Vector2.ZERO
