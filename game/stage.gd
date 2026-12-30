extends Node2D
## Ink on paper. Cached prints move in depth while only the wind, birds,
## lights, railway and perspective plane are drawn again during play.
const PAPER := Color("f5f2e9")
const INK := Color("1c1e20")
const SUN := Color("f44229")
enum { SKY, DISC, WIND, DISTANT, TRAIN, NEAR, WIRES, GROUND, BRUSH }
const MOVING := [WIND, TRAIN, WIRES]
var rng := RandomNumberGenerator.new()
var sheets: Array[Node2D] = []
var canvas: Node2D
var tick := 0.0
var pan := 0.0
var level := 555.0
var lens := 1.0
var title := true:
	set(value):
		if title == value: return
		title = value
		for sheet in sheets: sheet.queue_redraw()
		_layout()

func _ready() -> void:
	for index in BRUSH+1:
		var sheet := Node2D.new()
		sheet.draw.connect(_print_sheet.bind(sheet,index))
		add_child(sheet)
		sheets.append(sheet)
	_layout()

func advance(frame: float, camera_x: float, floor_y: float, magnification: float) -> void:
	var moved := pan != camera_x or lens != magnification or level != floor_y
	var breeze := tick != frame
	tick = frame
	pan = camera_x
	level = floor_y
	lens = magnification
	if moved: _layout()
	if sheets.is_empty(): return
	if breeze:
		for index in MOVING: sheets[index].queue_redraw()
	if moved and not title:
		sheets[GROUND].queue_redraw()
		sheets[TRAIN].queue_redraw()

func _layout() -> void:
	if sheets.is_empty(): return
	sheets[BRUSH].visible = title
	sheets[GROUND].visible = not title
	sheets[WIRES].visible = not title
	for i in range(DISC,WIRES+1):
		var depth: float = [0.0,.025,.054,.107,.18,.26,.47][i]
		var zoom := 1.0 if title else 1.0+(lens-1.0)*depth
		sheets[i].scale = Vector2.ONE*zoom
		sheets[i].position = Vector2.ZERO if title else Vector2(640,555)*(1.0-zoom)+Vector2(-pan*depth*zoom,(level-555.0)*depth)

func _print_sheet(sheet: Node2D,index: int) -> void:
	canvas = sheet
	rng.seed = 24886 + index*4057
	match index:
		SKY: _paper()
		DISC: _sun(Vector2(899,320) if title else Vector2(640,277),232 if title else 124)
		WIND: _sky_motion()
		DISTANT:
			_ridges(490.0 if title else 340.0)
			if title:
				_city(485,650,Color("dbd9cf"),.82,false)
				_mast(1170,368,242,Color("b8b8b1"))
			else:
				_city(337,548,Color("dedad1"),.69,false)
				_mast(983,166,282,Color("a3a7a4"))
		TRAIN: _railway(549.0 if title else 395.0)
		NEAR:
			if title:
				_city(544,650,Color("c8cac3"),1.26,true)
				_city(579,650,Color("a2aaa7"),1.72,true)
			else:
				_city(412,578,Color("c6c9c4"),1.08,true)
				_city(450,578,Color("a7afac"),1.68,true)
		WIRES:
			_utility(86,152,-1)
			_utility(1214,187,1)
		GROUND: _floor()
		BRUSH: _title_ink()

func _wash(x: float,y: float,w: float,h: float,a: Color,b: Color,across:=false) -> void:
	var points := PackedVector2Array([Vector2(x,y),Vector2(x+w,y),Vector2(x+w,y+h),Vector2(x,y+h)])
	canvas.draw_polygon(points,PackedColorArray([a,b,b,a] if across else [a,a,b,b]))

func _paper() -> void:
	_wash(-100,-100,1480,430,Color("eae8de"),Color("fff7e5"))
	_wash(-100,330,1480,500,Color("fff7e5"),Color("e9c5a8"))
	# Stable flecks in the paper don't crawl when the camera tracks a fighter.
	for i in 1500:
		var x := rng.randf_range(0,1280)
		var y := rng.randf_range(0,650)
		_line(x,y,x+rng.randf_range(.4,3),y-.25,Color(INK,rng.randf_range(.015,.064)),.74)

func _ridges(base: float) -> void:
	# A snow line broken by paths of bare rock. The train passes in front.
	var cx := 1056.0 if title else 276.0
	var top := base-129
	var stone := Color("e2dacf")
	var ridge := PackedVector2Array([Vector2(cx-72*9,base+85)])
	for i in range(-72,116):
		var x := cx+i*9
		var d := absf(i)*.048
		var y := top+minf(149,pow(d,1.2)*96)+sin(i*.2)*7+sin(i*.51)*2+rng.randf_range(-2,2)
		if abs(i)<3: y = top+rng.randf_range(-1,1)
		ridge.append(Vector2(x,y))
	ridge.append(Vector2(cx+115*9,base+85))
	canvas.draw_colored_polygon(ridge,stone)
	# Follow the actual ridge for the upper contour of the snowcap.
	var snow := ridge.slice(64,82)
	for i in range(8,-10,-1):
		var y := top+absf(i)*4.1+sin(i*.2)*7+rng.randf_range(11,30)
		snow.append(Vector2(cx+i*9,y))
	canvas.draw_colored_polygon(snow,Color("fff8e9"))
	for i in 10:
		var x := rng.randf_range(-11,11)
		_line(cx+x*7,top+absf(x)*4+14,cx+x*11,top+absf(x)*6+27,Color(stone,.85),1.6)
	_wash(-240,base-68,1760,104,Color(PAPER,0),Color(PAPER,.71))

func _rect(x: float, y: float, w: float, h: float, color: Color) -> void:
	canvas.draw_rect(Rect2(x,y,w,h),color)

func _line(a: float,b: float,d: float,e: float,col: Color,w:=1.0) -> void:
	canvas.draw_line(Vector2(a,b),Vector2(d,e),col,w,true)

func _sun(at: Vector2, r: float) -> void:
	for i in range(26,0,-1):
		canvas.draw_circle(at,r*(1.0+pow(i/26.0,2)*1.04),Color("ff9848",.009))
	canvas.draw_circle(at,r,SUN,true,-1,true)
	# Broad, striped vermilion ink wash with dry edges.
	for i in 74:
		var u := rng.randf_range(-.99,.99)
		var x := r*sqrt(1.0-u*u)
		_rect(at.x-x,at.y+r*u,2*x,rng.randf_range(.4,3.5),Color("ffb84f",rng.randf_range(.02,.105)))
	for i in 25:
		var y := rng.randf_range(-.94,.94)
		var x := sqrt(1.0-y*y)*r
		var dir := -1 if i%2 else 1
		var point := at+Vector2(x*dir,r*y)
		var z := rng.randf_range(4.0,64.0)
		canvas.draw_colored_polygon(PackedVector2Array([point+Vector2(dir*18,-1),point-Vector2(dir*z,0),point+Vector2(dir*10,1)]),Color(PAPER,.77))
	for i in 6:
		var y := at.y + r*rng.randf_range(.42,.92)
		var x := at.x + r*rng.randf_range(-1,.7)
		_rect(x,y,rng.randf_range(30,170),rng.randf_range(1,3),Color(PAPER,.47))

func _city(top: int, ground: int, tint: Color, size: float, detail: bool) -> void:
	var x := -248.0
	while x < 1520:
		var w := rng.randf_range(18,62)*size
		var y := rng.randf_range(top,minf(top+101,ground-16))
		_rect(x,y,w,ground-y,tint)
		_rect(x+w*.74,y,w*.26,ground-y,Color(INK,.045))
		if detail and rng.randf()<.22:
			_rect(x+3,y-10,w*.31,10,tint)
			_rect(x+2,y-12,w*.31+2,2,tint.darkened(.07))
		if rng.randf()<.6: _rect(x+w*.33,y-6,w*.4,8,tint)
		if rng.randf()<.3:
			_rect(x+w*.5,y-19,1.7,24,tint)
			_rect(x+w*.5-5,y-17,9,1.4,tint)
		if detail:
			_rect(x-1,y,w+2,3,tint.darkened(.05))
			var windows := Color("ffebc5",.65) if rng.randf()<.16 else Color(PAPER,.34)
			var gap := 11*size
			var h := y+10
			while h < ground-4:
				for i in int((w-6)/gap):
					if rng.randf()<.76: _rect(x+5+i*gap,h,gap*.52,3*size,windows)
				h += 8*size
		x += w + rng.randf_range(-2,5)

func _mast(x: float, y: float, height: float, col: Color) -> void:
	# A distant triangulated radio tower.
	for j in [-1,1]:
		var prev := Vector2(x,y)
		for k in range(1,17):
			var u := k/16.0
			var spread: float = j*height*(.009*u+.07*u*u+.1*pow(u,7))
			var dst := Vector2(x+spread,y+height*u)
			canvas.draw_line(prev,dst,col,2.2,true)
			canvas.draw_line(prev,Vector2(x-spread,dst.y),col,1.1,true)
			prev = dst
		_rect(x-6,y+height*.32,12,7,col)
		_rect(x-16,y+height*.68,32,11,col)
		_rect(x-19,y+height*.68,38,3,col)
	_rect(x-1,y-22,2,32,col)
	_rect(x-2,y+height*.18,4,14,col)

func _cable(start: Vector2, end: Vector2, slack: float, col: Color, width: float) -> void:
	var curve := PackedVector2Array()
	for i in 37:
		var u := i/36.0
		curve.append(start.lerp(end,u) + Vector2(0, 4*(slack+1.6*sin(tick*.031+start.y+1.8*u))*u*(1.0-u)))
	canvas.draw_polyline(curve,col,width,true)

func _utility(x: float, y: float, dir: int) -> void:
	var tone := Color("687173")
	_rect(x-7,y,14,568-y,tone)
	for h in [15,48]:
		_rect(x-39,y+h,78,5,tone)
		for j in [-33,-25,25,33]:
			_rect(x+j,y+h-9,4,11,tone)
			_rect(x+j-1,y+h-6,6,3,tone)
	_rect(x+5*dir-11,y+80,22,46,tone)
	_line(x-33,y+18,x,y+55,tone,3)
	for i in 4:
		var start := Vector2(x+(22 if i%2 else -22),y+(12 if i<2 else 45))
		_cable(start,Vector2(x+dir*295,103+i*13),30+i*3,tone,1.5)
	_cable(Vector2(x-25,y+42),Vector2(x-dir*370,511),61,Color(tone,.47),1.45)
	_cable(Vector2(x-5,y+90),Vector2(x-dir*453,509),69,Color(tone,.44),1.15)

	# Twin tails tied to the cross arm ripple from knot to tip.
	for strand in 2:
		var trail := PackedVector2Array()
		var widths := PackedFloat32Array()
		for i in 20:
			var u := i/19.0
			var phase := tick*.113-u*7.0+strand+x*.003
			var flutter := sin(phase)+.46*sin(phase*.6+.7)+sin(tick*.027)
			trail.append(Vector2(x+27-u*(73-strand*22+sin(tick*.044)*6),y+17+u*(9+strand*11)+flutter*5.1*u))
			widths.append((4.5-strand*1.8)*(1.0-.82*u*u))
		for i in range(19,-1,-1): trail.append(trail[i]+Vector2(0,widths[i]))
		canvas.draw_colored_polygon(trail,Color("c75d45"))

func _sky_motion() -> void:
	# Long, soft slivers go against the train's direction of travel.
	for i in 12:
		var x := fposmod(214*i+855-tick*(.15+.038*(i%4)),2100.0)-570.0
		var y := 141.0+(i*97)%208+sin(i+tick*.014)*3
		var width := 182.0+i%5*71
		var h := 3.0+(i*11)%7
		for j in 4:
			var d := j*j*7.0
			var p := Vector2(x+d,y+j*3+sin(j+.015*tick))
			var v := Vector2(width-d,-14-j*2)
			var wisp := PackedVector2Array([p,p+v*.65-Vector2(0,h*.48),p+v,p+v*.34+Vector2(0,h*.52)])
			canvas.draw_colored_polygon(wisp,Color("fffdfa",.25-j*.041))
	for flock in 2:
		var lead := fposmod(529.0+flock*879.0-tick*(.49+.29*flock),1680.0)-112
		if title and flock == 0: lead += 145
		for i in (6 if flock == 0 else 4):
			var wing := tick*.162+i*2.64
			var bank := tick*.028+i*3
			var x := lead+i*22+sin(bank)*8
			var y := (161 if flock == 0 else 232)+sin(tick*.019+i*.31)*18+sin(bank)*7+(i if i%2 else -i)*5
			var fade := smoothstep(495,620,x) if title else 1.0
			var s := .64+.22*cos(i*2.4)+.28*flock
			var lift := -2.3-3.3*sin(wing)*smoothstep(-.6,.4,sin(bank*.45))
			var p := Vector2(x,y)
			var bird := PackedVector2Array([p+Vector2(-8,lift)*s,p+Vector2(-3,lift*.46-2)*s,p,
				p+Vector2(3,lift*.43-2)*s,p+Vector2(9,lift-1)*s,p+Vector2(3,lift*.43)*s,p+Vector2(0,2)*s,p+Vector2(-3,lift*.46)*s])
			canvas.draw_colored_polygon(bird,Color("444749",fade*.84))

func _railway(y: float) -> void:
	# Register the aviation light with the distant tower, even during a zoom.
	var apex := Vector2(1170,346) if title else Vector2(983,144)
	var point := sheets[TRAIN].to_local(sheets[DISTANT].to_global(apex))
	var pulse := pow(maxf(0.0,cos(tick*.057)),8)
	canvas.draw_circle(point,5.0+pulse*4,Color(SUN,.13*pulse))
	canvas.draw_circle(point,2.0,Color(SUN,.32+.66*pulse),true,-1,true)
	var iron := Color("abb0ac")
	var light := Color("fff0cd")
	var x := fposmod(tick*2.24+995.0,3050.0)-820.0
	for i in range(-3,18):
		_rect(i*99,y,13,85,iron)
		_rect(i*99-6,y+4,25,9,iron)
	_rect(-250,y,1800,7,iron)
	_rect(-250,y-2,1800,2,Color("969d9a"))
	for i in 6:
		var car := x+89*i
		if car < -210 or car>1460: continue
		_rect(car,y-19,87,17,Color("a3aaa8"))
		_rect(car+12,y-21,59,2,iron)
		_rect(car,y-8,87,2,Color("cc8b72"))
		for j in 9: _rect(car+4+9*j,y-16,6,6,light)
		if i == 5:
			canvas.draw_circle(Vector2(car+87,y-8),7,Color(light,.27))
			canvas.draw_circle(Vector2(car+87,y-8),2,light)
	_wash(-250,y+3,1800,32,Color(PAPER,0),Color(PAPER,.43))

func _floor() -> void:
	# Rails lag behind the action. Paving seams align 1:1 with feet at y=555.
	var railing := .74
	var m := 1.0+(lens-1.0)*railing
	canvas.draw_set_transform(Vector2(640*(1.0-m)-pan*railing*m,level-555*m),0,Vector2(m,m))
	for x in range(-248,1570,91):
		_rect(x,451,3.5,60,Color("717878"))
		_rect(x-2,503,8,8,Color("5e6464"))
	_rect(-270,452,1830,3,Color("707878"))
	_rect(-270,479,1830,1.5,Color("717677"))
	_rect(-270,509,1830,19,Color("72797a"))
	_rect(-270,513,1830,13,Color("929797"))
	_wash(-270,528,1830,332,Color("f4ede1"),Color("bbbeb8"))
	_rect(-270,528,1830,4,Color("494c4c"))
	canvas.draw_set_transform(Vector2(640*(1-lens),level-555*lens),0,Vector2(lens,lens))
	var seam_start := 555-23*m/lens
	for j in range(-12,13):
		var dx := j*119-pan
		_line(640+dx*(1.0+(seam_start-555)/135),seam_start,640+dx*3.0,825,Color(INK,.18),1.35)
	for y in [544,574,638,714]:
		_rect(-270,y,1830,1.0,Color("bbbbb4"))
	for i in 110:
		var x := rng.randf_range(-350,1650)
		var y := rng.randf_range(532,720)
		_rect(x-pan*(1.0+(y-555.0)/135.0),y,rng.randf_range(1,18),rng.randf_range(.5,2),Color(INK,.07))

func _swash(origin: Vector2, tangent: Vector2, height: float, col: Color) -> void:
	var n := tangent.normalized().orthogonal()
	for i in 56:
		var k := rng.randf_range(-1.0,1.0)
		var a := origin + n*k*height + tangent*rng.randf_range(-.2,.05)
		var end := a+tangent*(1.1-absf(k)*rng.randf_range(.05,.55))
		canvas.draw_colored_polygon(PackedVector2Array([a,a+n*rng.randf_range(.5,6),end]),col)

func _title_ink() -> void:
	_wash(0,365,525,78,Color(PAPER,0),PAPER)
	_rect(0,443,525,212,PAPER)
	canvas.draw_polygon(PackedVector2Array([Vector2(525,365),Vector2(888,365),Vector2(888,443),Vector2(525,443)]),
		PackedColorArray([Color(PAPER,0),Color(PAPER,0),Color(PAPER,0),PAPER]))
	_wash(525,443,363,212,PAPER,Color(PAPER,0),true)
	_swash(Vector2(1100,435),Vector2(-480,133),18,Color("202122"))
	_swash(Vector2(1000,493),Vector2(-360,86),7,SUN)
	for i in 170:
		var point := Vector2(rng.randfn(850,176),rng.randfn(500,29))
		point.y -= (point.x-850)*.27
		var s := rng.randf_range(.45,2.6)
		if point.x>510: canvas.draw_circle(point,s,INK)
