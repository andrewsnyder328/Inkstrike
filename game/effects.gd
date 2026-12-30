extends RefCounted
## Camera, brushwork and particles are entirely separate from combat physics.
const Sim = preload("res://sim.gd")
const RED := Color("f34329")
const INK := Color("16181b")
const TEAL := Color("008993")
const ICE := Color("51e4df")
const GOLD := Color("ffb942")
const BONE := Color("fffcf0")
const ASH := Color("746b5d")
const LIFE := {
	"block":16, "hit":17, "smash":24, "land":18, "dash":19, "jump":18,
	"perfect":25, "counter":20, "counter_smash":25, "grab":6, "catch":10,
	"tech":16, "toss":26, "slip":12, "switch":14, "air_back":18, "air_up":18,
	"ko_impact":31, "crash":23, "step":13,
}
const SHAKE := {
	"block":1.4, "hit":3.7, "smash":8.6, "perfect":2.3, "counter":5.1,
	"counter_smash":9.1, "catch":1.6, "tech":2.5, "toss":7.2, "crash":4.3,
	"ko_impact":9.5,
}
var stage
var bursts: Array = []
var impact := 0.0
var shake := Vector2.ZERO
var impulse := Vector2.ZERO
var shake_age := 0
var rng := RandomNumberGenerator.new()

func _init(canvas: Node2D) -> void:
	stage = canvas

func reset() -> void:
	bursts.clear()
	impact = 0
	shake = Vector2.ZERO
	impulse = Vector2.ZERO
	shake_age = 0

func emit(ev: Array, strike: int = Sim.JAB) -> void:
	var kind: String = ev[0]
	if not LIFE.has(kind): return
	var facing := -1 if ev[3] < 0 else 1
	# A finishing strike inherits the attack angle and replaces its regular sparks.
	if kind == "ko_impact":
		for i in range(bursts.size()-1,-1,-1):
			var b: Array = bursts[i]
			if b[4] > 0: break
			if b[0] in ["hit","smash","counter","counter_smash"] and b[3] == facing:
				strike = b[5]
				bursts.remove_at(i)
				break
	if kind in ["smash","counter_smash"]: strike = Sim.HEAVY
	bursts.append([kind,ev[1],ev[2],facing,0,strike])
	if SHAKE.has(kind):
		var strength: float = SHAKE[kind]
		if kind in ["hit","counter"] and strike in [Sim.KICK,Sim.AIR]: strength += 1.3
		if strength < impact: return
		impact = strength
		shake_age = 0
		impulse = Vector2(-facing,-.31)
		if strike == Sim.HEAVY: impulse = Vector2(-.36*facing,.96)
		if kind in ["crash","toss"] or strike == Sim.TOSS: impulse = Vector2(.12*facing,1)
		shake = impulse * impact

func tick() -> void:
	# A damped recoil along the attack axis avoids drifting the camera at rest.
	if impact > 0:
		shake_age += 1
		impact *= .73
		if impact < .12: impact = 0
		shake = (impulse*cos(shake_age*1.47) + impulse.orthogonal()*.25*sin(shake_age*.9))*impact
	for i in range(bursts.size()-1,-1,-1):
		bursts[i][4] += 1
		if bursts[i][4] >= LIFE[bursts[i][0]]: bursts.remove_at(i)

func _ease(t: float) -> float:
	return t*(2.0-t)

# Elliptical ink stroke. Both edges taper, with most pressure just before release.
func _arc(c: Vector2, radii: Vector2, angle: float, sweep: float, width: float, color: Color) -> void:
	if color.a < .012 or width < .12 or absf(sweep) < .035: return
	var count := clampi(ceili(absf(sweep)*10),6,45)
	var strip := PackedVector2Array()
	strip.resize((count+1)*2)
	var cap := minf(width*.5,minf(radii.x,radii.y)*.8)
	for i in count+1:
		var u := float(i)/count
		var axis := Vector2.from_angle(angle + sweep*u)
		var pressure := cap * sin(PI*u) * (.32 + 1.27*u)
		var p := c + radii*axis
		axis = (radii*axis).normalized()
		strip[i] = p + axis*pressure
		strip[-i-1] = p - axis*pressure
	# Drop the duplicate start and end vertices before triangulating.
	strip.remove_at(count+1)
	strip.resize(strip.size()-1)
	stage.draw_colored_polygon(strip,color)

func _cut(p: Vector2, delta: Vector2, width: float, color: Color) -> void:
	if color.a < .012 or width < .15 or delta.length_squared() < .5: return
	var side := delta.normalized().orthogonal()*width*.5
	stage.draw_colored_polygon(PackedVector2Array([
		p,p+delta*.26+side,p+delta,p+delta*.37-side*.83]),color)

func _dot(p: Vector2, size: float, color: Color) -> void:
	if color.a > .012 and size > .18:
		stage.draw_circle(p,size,color,true,-1,true)

func _glint(p: Vector2, angle: float, size: float, tint: Color) -> void:
	for k in 4:
		var axis := Vector2.from_angle(angle + k*PI*.5)
		_cut(p-axis*size*.08,axis*size*(.53 if k%2 else 1.0),size*.095,tint)

# Attack trail heads follow the actual wrist / ankle, including close-range poses.
func swoosh(state: int, age: float, loc: Vector2, facing: int, z: float, color: Color,
		pose := PackedVector2Array()) -> void:
	var center := Vector2.ZERO
	var head := Vector2.ZERO
	var t := 0.0
	var sweep := 0.0
	var width := 0.0
	var live := pose.size() >= 8
	if state == Sim.JAB and age >= 3 and age < 10:
		t = (age-3)/7
		stage.draw_set_transform(loc,0,Vector2(z*facing,z))
		var palm: Vector2 = pose[3] if live and age <= 5 else Vector2(128,-142)
		var a := smoothstep(0, .31, t+.06)*(1.0-smoothstep(.48,1,t))
		for k in 3:
			var tip := palm+Vector2(-k*17+12,8-k*11)
			_cut(tip,Vector2(-86+8*k,8-k*4),5-k,Color(color,a*(.88-k*.15)))
		_cut(palm+Vector2(11,-8),Vector2(-92,1),2.8,Color(BONE,a))
		stage.draw_set_transform(Vector2.ZERO)
		return
	elif state == Sim.KICK and age >= 8 and age < 18:
		t = (age-8)/10
		center = Vector2(-4,-98)
		head = pose[6] if live else Vector2(146,lerpf(-105,-156,_ease(t)))
		if live and head.x < 85: head = Vector2(85,-110)
		head.x += 12
		sweep = -1.12
		width = 14
	elif state == Sim.HEAVY and age >= 13 and age < 25:
		t = (age-13)/12
		center = Vector2(20,-128)
		head = pose[5] if live else center+Vector2.from_angle(.8-2.25*_ease(t))*122
		head += (head-center).normalized()*12
		sweep = -1.87
		width = 20
	elif state == Sim.AIR and age >= 4 and age < 16:
		t = (age-4)/12
		center = Vector2(-10,-94)
		head = pose[6] if live else Vector2(127,-88+83*t)
		head.x += 15
		sweep = 1.20
		width = 13
	elif state == Sim.THROWN and age >= 8 and age < 19:
		t = (age-8)/11
		center = pose[0] if live else Vector2(0,-80)
		head = center + Vector2.from_angle(PI*.5+PI*1.5*smoothstep(0,20,age))*116
		sweep = 1.63
		width = 7
	else:
		return
	var reach := head-center
	var r := maxf(44,reach.length())
	var fade := 1.0-smoothstep(.36,1,t)
	var alpha := smoothstep(0,.22,t+.04)*fade
	var end := reach.angle()
	sweep *= (.18+.82*smoothstep(0,.40,t))*(.35+.65*fade)
	var start := end-sweep
	stage.draw_set_transform(loc,0,Vector2(facing*z,z))
	_arc(center,Vector2.ONE*r,start,sweep,width,Color(color,alpha*.92))
	_arc(center,Vector2.ONE*(r+width*.32),start+sweep*.17,sweep*.90,width*.22,Color(BONE,alpha))
	# Broken outer bristles and two fine, swept-back filaments.
	_arc(center,Vector2.ONE*(r+width*.67),start-sweep*.14,sweep*.83,2.7,Color(color,.80*alpha))
	_arc(center,Vector2.ONE*(r+width*.67),end-sweep*.22,sweep*.28,2.1,Color(INK,.60*alpha))
	_arc(center,Vector2.ONE*(r-width*.59),start+sweep*.17,sweep*.65,3.4,Color(color,.56*alpha))
	for k in 5:
		var axis := Vector2.from_angle(start+sweep*(.14*k-.17))
		var p := center + axis*(r+width*(.57+.27*sin(k*7.31))+8*t)
		_cut(p,axis.orthogonal()*signf(sweep)*(6+4*(k%3)),1.9+.7*(k%2),Color(INK,.63*alpha))
	stage.draw_set_transform(Vector2.ZERO)

# The same random sequence is replayed each draw. Flecks follow continuous
# trajectories even when the camera tracks or an impact holds the poses.
func _flecks(angle: float, spread: float, t: float, distance: float, count: int, tint: Color) -> void:
	for i in count:
		var axis := Vector2.from_angle(angle + rng.randf_range(-spread,spread))
		var travel := distance * rng.randf_range(.52,1.15)
		var weight := rng.randf_range(.7,2.6)
		var drag := rng.randf_range(.75,1.32)
		var u := minf(1,t*drag)
		var fade := 1.0-smoothstep(.35,1,u)
		var lift := Vector2(0,48*u*u)
		var point := axis*travel*(.12+.88*_ease(u)) + lift
		var col := Color(INK if i%3 == 0 else tint,.88*fade)
		var streak := axis*(travel*.26*(1-u)) + lift*.13
		_cut(point,-streak,weight*1.85,col)
		_dot(point,weight*(1-.46*u),col)
		if i%4 == 1:
			_dot(point-streak*1.48+axis.orthogonal()*3,weight*.62,col)

func _hit(kind: String, t: float, strike: int) -> void:
	if strike == Sim.TOSS:
		# A KO throw already emitted a ground impact. Accent its upper half only.
		var crown := Vector2(70+144*_ease(t),30+100*_ease(t))
		var tint := 1.0-smoothstep(.19,.95,t)
		_arc(Vector2.ZERO,crown,PI+.07,PI-.17,13*tint,Color(INK,.88*tint))
		_arc(Vector2.ZERO,crown+Vector2.ONE*7,PI+.37,2.21,4*tint,Color(RED,tint))
		_flecks(-PI*.5,1.09,t,165,18,GOLD)
		_glint(Vector2(0,-26),-.13,97*tint*tint,Color(BONE,tint))
		return
	var smash := strike == Sim.HEAVY
	var counter := kind in ["counter","counter_smash"]
	var ko := kind == "ko_impact"
	var force := 1.36 if smash else 1.1 if strike in [Sim.KICK,Sim.AIR] else .88
	if counter: force += .12
	if ko: force = 1.57
	var angle := -1.10 if smash else .41 if strike == Sim.AIR else -.15
	var fade := 1.0-smoothstep(.15,.89,t)
	var expansion := _ease(t)
	var core := 1.0-smoothstep(.03,.32,t)
	# Hollow out the center quickly to expose the recoil silhouette.
	var ring := (17+60*expansion)*force
	var lead := angle-.92+t*.25
	_arc(Vector2.ZERO,Vector2.ONE*ring,lead,1.92,10*fade,Color(RED,fade))
	_arc(Vector2.ZERO,Vector2.ONE*(ring+3),lead+.19,1.63,2.8,Color(BONE,fade))
	_arc(Vector2.ZERO,Vector2.ONE*ring,lead+2.48,1.81,6*fade,Color(INK,.87*fade))
	if ko:
		var outer := Vector2.ONE*(36+158*expansion)
		for j in 3:
			var theta := angle + j*TAU/3 + expansion*.68
			_arc(Vector2.ZERO,outer,theta,1.83,13*fade,Color(INK,.92*fade))
			_arc(Vector2.ZERO,outer+Vector2.ONE*8,theta-.08,1.49,3*fade,Color(RED,fade))
	# Long paired cuts point along the force of a strike. Counters form an X.
	for j in (4 if counter else 3):
		var offset: float = [-.52,.52,PI-.52,PI+.52][j] if counter else (j-1)*.67
		var axis := Vector2.from_angle(angle+offset)
		var root := axis*(4+105*expansion)*force
		var length := 96.0 if counter else 104.0-31.0*absf(offset)
		var delta := axis*length*force*fade
		_cut(root,delta,14*fade,Color(RED if counter or j==1 else INK,fade))
		_cut(root,delta*.91,6*fade,Color(GOLD if counter else BONE,fade))
	for j in 10:
		var axis := Vector2.from_angle(angle+j*TAU/10+rng.randf_range(-.23,.23))
		var length := rng.randf_range(27,68)*force
		var root := axis*length*expansion*1.37
		_cut(root,axis*length*fade,7*fade,Color(BONE if j%3 else RED,fade))
	_flecks(angle,1.26,t,129*force,13 if smash or ko else 8,GOLD)
	_flecks(angle+PI,1.58,t,73*force,6,BONE)
	if core > 0:
		_dot(Vector2.ZERO,18*force*core,Color(BONE,core))
		_glint(Vector2.ZERO,angle+.11,83*force*core,Color(BONE,core))
		_glint(Vector2.ZERO,angle+.88,47*force*core,Color(Color.WHITE,core))

func _guard(t: float, perfect: bool) -> void:
	var fade := 1.0-smoothstep(.12,.95,t)
	var u := _ease(t)
	var radius := 22.0 + (84.0 if perfect else 37.0)*u
	# On block a narrow crescent faces the strike. A precision block completes
	# the brush circle and sends the shards back in a high, reverse fan.
	var center := Vector2(17,0)
	var axes := Vector2(radius*.77,radius*1.09)
	_arc(center,axes,1.83,2.63,11*fade,Color(TEAL,fade))
	_arc(center,axes+Vector2.ONE*2,2.21,2.27,3.5*fade,Color(BONE,fade))
	_arc(center,axes+Vector2.ONE*8,1.53,1.8,2.6,Color(INK,.73*fade))
	if perfect:
		var ring := Vector2.ONE*radius
		for i in 2:
			var a := PI*i - 2.8 + u*.94
			_arc(Vector2.ZERO,ring,a,2.86,8.5*fade,Color(TEAL,fade))
			_arc(Vector2.ZERO,ring+Vector2.ONE*5,a+.68,2.51,4.5*fade,Color(ICE,fade))
			_arc(Vector2.ZERO,ring+Vector2.ONE*12,a+.08,.96,2.4,Color(INK,.68*fade))
			var gem := Vector2.from_angle(a+2.55)*radius
			_glint(gem,a+.51,26*fade,Color(BONE,fade))
		var flash := 1.0-smoothstep(.12,.64,t)
		_glint(Vector2.ZERO,-1.21,109*flash,Color(TEAL,flash))
		_glint(Vector2.ZERO,-1.21,85*flash,Color(BONE,flash))
		_flecks(PI+.56,.86,t,154,12,ICE)
	else:
		_glint(Vector2.ZERO,-1.26,45*fade*fade,Color(BONE,fade))
		_flecks(PI,1.52,t,76,8,TEAL)

func _grip(kind: String, t: float) -> void:
	var fade := 1.0-smoothstep(.19,1,t)
	if kind == "grab":
		var p := Vector2(23+17*t,25)
		_arc(p,Vector2(78,64),-1.34+.54*t,1.17,5*fade,Color(INK,.58*fade))
		_arc(p,Vector2(87,68),-1.08+.54*t,.84,3*fade,Color(BONE,fade))
		return
	var escape := kind == "tech"
	var radius := 18 + (69*_ease(t) if escape else 27*(1-t)*(1-t))
	for i in 2:
		var angle := PI*i
		var axis := Vector2.from_angle(angle)
		var arc := Vector2(radius,radius*.75+9)
		_arc(Vector2.ZERO,arc,angle-1.17,2.34,9*fade,Color(INK,fade))
		_arc(Vector2.ZERO,arc,angle+.84,-1.68,4*fade,Color(GOLD,fade))
		var tip := axis*radius
		_cut(tip,axis*(-23 if escape else 14),6*fade,Color(BONE,fade))
		if escape: _flecks(angle,.42,t,109,5,GOLD)
	_glint(Vector2.ZERO,-1.22,49*fade*fade,Color(BONE,fade))

# Near-ground ripples are flattened in perspective. Slams add heavier fragments
# with short ballistic arcs, followed by slowly dissipating curls of dust.
func _shock(t: float, weight: float, slam: bool) -> void:
	var u := _ease(t)
	var fade := 1.0-smoothstep(.17,.82,t)
	var radii := Vector2(32+119*u,4+10*u)*weight
	_arc(Vector2.ZERO,radii,-1.14,PI,5.3*fade,Color(INK,.75*fade))
	_arc(Vector2.ZERO,radii,2.16,2.35,3*fade,Color(INK,.58*fade))
	_arc(Vector2.ZERO,radii*.83,.46,2.5,3.3*fade,Color(BONE,fade))
	if not slam: return
	for j in 2:
		var side := 1.0 if j == 0 else -1.0
		var streak := Vector2(side*142,-4)*weight
		_cut(streak*u*.67,streak*fade,10*fade,Color(INK,fade))
		_cut(streak*u*.55,streak*.84*fade,4*fade,Color(BONE,fade))
		for i in 8:
			var speed := rng.randf_range(47,146)
			var rise := rng.randf_range(12,61)
			var d := minf(1.0,t*rng.randf_range(1.1,1.59))
			var p := Vector2(side*(23+speed*d),-rise*4*d*(1-d))*weight
			var size := rng.randf_range(2.8,7.8)*(1-d)*weight
			var axis := Vector2.from_angle(i+d*8)
			_cut(p-axis*size,axis*size*2.3,size,Color(INK,1.0-d))
			_dot(p+Vector2(7,4),size*.42,Color(ASH,fade))
			var spray := Vector2(side*speed,-rise*.95)*weight
			_cut(spray*u,spray*fade*.61,4.7*fade,Color(BONE if i%2 else GOLD,fade))

func _dust(kind: String, t: float) -> void:
	var slam := kind in ["crash","toss"]
	var sideways := kind in ["step","dash","slip","air_back"]
	var weight := 1.25 if kind == "toss" else 1.0
	if kind == "step": weight = .49
	elif kind == "land": weight = .74
	elif kind == "slip": weight = .81
	if slam or kind == "land":
		_shock(t,weight,slam)
	var u := _ease(t)
	var fade := 1.0-smoothstep(.17,.98,t)
	var travel := 61.0 if kind == "air_up" else 123.0 if sideways else 98.0
	var rise := 54.0 if kind == "air_up" else 43.0 if slam else 25.0
	for i in (1 if sideways else 2):
		var side := 1.0 if i == 1 or kind == "air_back" else -1.0
		var track := Vector2(side*travel,-3)*weight
		var point := track*(u*.46)
		_cut(point,track*.92*fade,5.2*weight*fade,Color(ASH,.56*fade))
		if sideways:
			_cut(point+Vector2(0,-7),track*.66*fade,3.6*weight*fade,Color(BONE,.91*fade))
		for j in (7 if slam else 5):
			var dist := rng.randf_range(.57,1.24)
			var loft := rng.randf_range(.34,1.10)
			var size := rng.randf_range(8,19)*weight*(.41+.65*sin(t*PI))
			var center := Vector2(side*(17+travel*u*dist),-5-rise*loft*u)*weight
			# Scalloped, paper-colored leading edges on darker rolling clouds.
			_dot(center,size,Color(ASH,.27*fade))
			_dot(center+Vector2(side*.18,-.35)*size,size*.88,Color(BONE,.63*fade))
			_dot(center+Vector2(-side*.81,.09)*size,size*.71,Color(BONE,.46*fade))
			_dot(center+Vector2(side*.74,-1.45)*size,size*.18,Color(INK,.65*fade))
		for j in 5:
			var dist := rng.randf_range(.3,1.26)
			var loft := rng.randf_range(.5,1.5)
			var fleck := Vector2(side*(31+travel*dist*t),-rise*loft*3.6*t*(1-t))*weight
			_cut(fleck,Vector2(side*13,7*t-5)*weight,2.3*weight,Color(INK,.70*fade))

func _switch(t: float) -> void:
	# Pass under the shoulders, then unwind toward the planted foot.
	var fade := 1.0-smoothstep(.09,1,t)
	var u := _ease(t)
	var p := Vector2(-26+65*u,-43)
	for j in 2:
		var a := PI*j + u*1.9
		_arc(p,Vector2(110,27),a,2.92,6*fade,Color(INK,.58*fade))
		_arc(p,Vector2(111,29),a+.27,2.56,3.8,Color(BONE,fade))
	_flecks(.19,.25,t,124,5,BONE)

func draw_effects(z: float) -> void:
	for ev in bursts:
		var pos: Vector2 = stage.screen(ev[1],ev[2])
		var kind: String = ev[0]
		var t := float(ev[4]) / float(LIFE[kind])
		rng.seed = int(ev[1]*139) + int(ev[2])*397
		stage.draw_set_transform(pos,0,Vector2(z*ev[3],z))
		match kind:
			"block","perfect": _guard(t,kind == "perfect")
			"grab","catch","tech": _grip(kind,t)
			"switch": _switch(t)
			"hit","smash","counter","counter_smash","ko_impact": _hit(kind,t,ev[5])
			_: _dust(kind,t)
		stage.draw_set_transform(Vector2.ZERO)

func leaves(frame: int, title: bool) -> void:
	# Elliptical gusts turn each leaf edge-on before the pale underside shows.
	for i in 19:
		var depth := .34 + (i%5)*.17
		var phase := i*2.46 + frame*(.022+.011*depth)
		var x := fposmod(i*187.0-frame*depth*1.45+28*sin(phase),1410.0)-65
		var y := fposmod(i*103.0+frame*depth*.42,550.0)+sin(phase*1.4)*17
		var fade := smoothstep(65,138,y)*(1-smoothstep(515,560,y))
		if title: fade *= smoothstep(500,624,x)
		if fade <= .01: continue
		var turn := sin(phase*2.1)
		var axis := Vector2.from_angle(-.43+.58*cos(phase))
		var p := Vector2(x,y)
		var opacity := (.50+.32*depth)*fade
		var delta := axis*depth*(13+i%5)
		var tilt := axis.orthogonal()*turn*depth*3.7
		_cut(p,delta,depth*(1.1+absf(turn)*5),Color(RED,opacity))
		_cut(p+tilt*.31,delta*.78,depth*absf(turn)*1.75,Color(Color("9f2719") if turn<0 else GOLD,opacity))
