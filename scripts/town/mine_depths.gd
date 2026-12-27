extends RefCounted
## Wing coordinates face west. Distances along each branch stay positive here.
const D=preload("res://scripts/town/district_art.gd")
const Art=preload("res://scripts/town/mine_art.gd")
const Sound=preload("res://scripts/fx/sfx.gd")
const FLOW=[3,5,8]
const CALL=[2,0,1]
const BELLS=["I","II","III"]
const VALVES=[Vector2(-8,16),Vector2(8,16),Vector2(0,35)]
const CHIMES=[Vector2(-6,43),Vector2(0,43),Vector2(6,43)]
const SLATE=Vector2(-13,29)
const LATCH=Vector2(0,46)
const RATIONS=Vector2(-4,6)
const VENT=Vector2(12,12)
const OUTPOST=[Vector3(-22,3.1,1),Vector3(-34,3.1,1),Vector3(-21,.1,-35),Vector3(-37,.1,-36),Vector3(-44,.1,-42)]
var wheels=[]
var flags=[]
var bells=[]
var meals=[]
var needle
var dial
var gate
var drum
var lockbox
var exhaust
var water
var journal

static func at(lower,uv):
	return Vector3(-5.25-uv.y,0 if lower else 3,(-36 if lower else 1)-uv.x)

static func room(lower,pos):
	return pos.x< -5.15 and pos.x>(-53.25 if lower else -45.25) and abs(pos.z-(-36 if lower else 1))<(18 if lower else 12) and abs(pos.y-(0 if lower else 3))<4.

static func pressure(q):
	var total=0
	for i in FLOW.size():
		if int(q.sluice)&(1<<i):total+=FLOW[i]
	return total

static func prompt(q,pos):
	if not q.has("sluice"):return ""
	if pressure(q)!=11:
		if pos.y>4.5:return "Follow the blue pipe   •   Descend to the first landing"
		if pos.x> -5.2:return "First landing   •   Turn left to unseal the pump gate"
		return "Cistern   •   Open valves for exactly 11 pressure   •   %d / 11"%pressure(q)
	if room(false,pos):return "Gate open   •   Follow the blue pipe back to the ladder"
	if q.key:
		if room(true,pos):return "Locker key found   •   Follow the blue pipe back to the red locker"
		return ""
	if pos.z> -31:return ""
	if not room(true,pos):return "Locked   •   West of the red locker, enter the bell hall"
	if q.chime>=3:return "Bells answered   •   Take the key behind the center bell"
	if not q.slate:
		if not q.steam and pos.x> -23:return "Ledger on the left   •   Steam valve on the right scatters the patrol"
		return "Bell hall   •   Read Ofelia’s ledger in the left alcove"
	return "Ring the shift call at the far end   •   III   I   II     (%d / 3)"%q.chime

func actions(m,add):
	var q=m.q
	var lower=room(true,m.local())
	if not lower and not room(false,m.local()):return
	var index=int(lower)
	if not (int(q.rations)&(1<<index)):
		m.action(add,"lunch","Open shift lunch • 12 bananas and first aid",at(lower,RATIONS),eat.bind(m,index))
	if not lower:
		if pressure(q)!=11:
			for i in 3:
				var change="Close" if int(q.sluice)&(1<<i) else "Open"
				m.action(add,"valve"+str(i),"%s valve %d"%( [change,FLOW[i]] ),at(false,VALVES[i]),turn.bind(m,i),2.7)
		return
	if not q.steam:m.action(add,"vent","Release steam • scatter the patrol",at(true,VENT),vent.bind(m))
	if not q.slate:m.action(add,"ledger","Read the last pay entry",at(true,SLATE),read_ledger.bind(m))
	elif q.chime<3:
		for i in 3:m.action(add,"bell"+str(i),"Ring bell "+BELLS[i],at(true,CHIMES[i]),strike.bind(m,i),2.7)
	elif not q.key:m.action(add,"key","Take Ofelia’s locker key",at(true,LATCH),take_key.bind(m))

func eat(m,index):
	if int(m.q.rations)&(1<<index):return
	m.q.rations=int(m.q.rations)|(1<<index)
	m.p.add_ammo("bananas",12)
	m.p.health.heal(35.)
	m.g.co.note(["Pili’s lunch • “Mamá, I swapped to nights. Save me a plate.”","Ramón’s lunch • Six portions, one spoon. They stayed together."][index])
	Sound.play(m.stage,"pluck",m.p.global_position)

func turn(m,i):
	if pressure(m.q)==11:return
	m.q.sluice=int(m.q.sluice)^(1<<i)
	var value=pressure(m.q)
	if value==11:
		m.knock()
		m.g.co.note("The gate rises • Three knocks travel up the pipe from below")
	elif value>11:m.g.co.note("Relief whistle • Too much pressure. Close a valve.")
	Sound.play(m.stage,"impact_metal",m.p.global_position)

func read_ledger(m):
	m.q.slate=true
	m.g.co.note("Ofelia • “They crossed out all six names. I hid the key in the bell lock. Third, first, second.”")
	m.knock()

func vent(m):
	if m.q.steam:return
	m.q.steam=true
	for i in [5,6,7]:
		if m.guards.has(i) and is_instance_valid(m.guards[i]) and m.guards[i].is_alive():
			m.g.co.main.director.despawn(m.guards[i])
			m.guards.erase(i)
	m.g.co.note("The patrol abandons the hot pipes • Bell hall clear")
	Sound.play(m.stage,"impact_stone",m.p.global_position)
	for i in 12:
		var puff=D.A._tube(exhaust,.12,.21,.37,"c8e2d8",Vector3(0,1.5,0))
		var t=puff.create_tween().set_parallel()
		t.tween_property(puff,"position",Vector3(cos(i)*1.3,4.+sin(i)*1.7,sin(i)*1.4),1.1+i*.04)
		t.tween_property(puff,"scale",Vector3.ONE*3,.6)
		t.chain().tween_property(puff,"scale",Vector3.ZERO,.55)
		t.chain().tween_callback(puff.queue_free)

func strike(m,i):
	var q=m.q
	if q.chime>=3 or not q.slate:return
	var ok=CALL[int(q.chime)]==i
	q.chime=(int(q.chime)+1 if ok else int(i==CALL[0]))
	var t=bells[i].create_tween()
	t.tween_property(bells[i],"rotation:x",.62,.13)
	t.tween_property(bells[i],"rotation:x",-.36,.28)
	t.tween_property(bells[i],"rotation:x",0.,.33)
	Sound.play(m.stage,"pit_bell"+str(i),m.stage.position+at(true,CHIMES[i]),-4.,0.)
	if not ok:m.g.co.note("The tumblers slip • III, then I, then II")
	if q.chime==3:
		m.g.co.note("Three knocks back • The key box opens")
		m.knock()

func take_key(m):
	if m.q.chime!=3 or m.q.key:return
	m.q.key=true
	m.g.co.note("Ofelia’s key • A piece of her pay slip reads “Six wages withheld.”")
	Sound.play(m.stage,"pluck",m.p.global_position)

func update(q,dt,elapsed):
	var value=pressure(q)
	var speed=dt*4. if dt>0 else 10.
	for i in 3:
		var opened=int(q.sluice)&(1<<i)
		wheels[i].rotation.z=move_toward(wheels[i].rotation.z,1.76 if opened else 0.,speed)
		flags[i].text="OPEN" if opened else "SHUT"
		flags[i].modulate=Color("79ffcc" if opened else D.IVORY)
	needle.rotation.z=move_toward(needle.rotation.z,1.4-value*.175,speed)
	dial.text="%02d  /  11"%value
	gate.position.y=move_toward(gate.position.y,6.7 if value==11 else 3.,speed)
	if value==11:drum.rotation.x+=dt
	water.position.y=.5+value*.1+sin(elapsed)*.055
	lockbox.position.y=move_toward(lockbox.position.y,1.2 if q.chime==3 else -.8,speed)
	lockbox.visible=not q.key
	for i in 2:meals[i].visible=not (int(q.rations)&(1<<i))
	journal.visible=not q.slate

static func light(n,point,color,energy=3.,reach=11.):
	var l=OmniLight3D.new()
	n.add_child(l)
	l.position=point
	l.light_color=Color(color)
	l.light_energy=energy
	l.omni_range=reach
	l.distance_fade_enabled=true
	l.distance_fade_begin=24.
	l.distance_fade_length=9.
	return l

static func cluster(n,p,seed_id):
	for j in 7:
		var a=j*2.4+seed_id
		var r=.32+.24*cos(a)
		var h=1.4+1.1*sin(a*3)+.4*(j%3)
		var tint=["238eac","4ac8ce","417999","8adaba"][j%4]
		# Keep both facets in the chamber batch, including inclined tips.
		var base=p+Vector3(sin(a),0,cos(a))*.65
		var angles=Vector3(.16+.46*absf(cos(a*2.2)),a,.1)
		var up=Basis.from_euler(angles).y
		D.A._tube(n,r,r,h,tint,base+up*h*.5,angles,5)
		D.A._tube(n,r,0.,r*2.4,"b7fff1",base+up*(h+r*1.2),angles,5)

static func arch(n,x,z,width,h):
	for side in [-1,1]:
		var a=x+side*width
		D.block(n,Vector3(a,h*.5,z),Vector3(1.4,h,1.6),"455262",true)
		for y in [.5,h*.73,h-.36]:
			D.block(n,Vector3(a,y,z),Vector3(1.9,.57,2.),"847061")
			D.block(n,Vector3(a,y+.31,z),Vector3(1.95,.11,2.05),D.GOLD)
		D.truss(n,Vector3(a,h*.63,z),Vector3(x+side*width*.52,h,z),.7,"736364")
		D.lamp(n,Vector3(a,2.4,z+.98),false)
	D.block(n,Vector3(x,h,z),Vector3(width*2+.8,.75,1.46),"785f54")
	for j in [-1,0,1]:D.block(n,Vector3(x+j*.92,h-.23,z+.76),Vector3(.64,.64,.18),D.GOLD).rotation.z=PI*.25

func chamber(stage,lower):
	var n=D.node(stage,at(lower,Vector2.ZERO))
	n.rotation.y=PI/2
	var half=18 if lower else 12
	var depth=48 if lower else 40
	var height=12 if lower else 9
	D.block(n,Vector3(0,-.52,-depth*.5),Vector3(half*2+1,1.04,depth),Art.ROCK,true)
	D.block(n,Vector3(0,height,-depth*.5),Vector3(half*2,.8,depth),Art.DARK,true)
	D.block(n,Vector3(0,height*.5,-depth),Vector3(half*2,height,.6),Art.DARK,true)
	for s in [-1,1]:
		D.block(n,Vector3((half+2)*.5*s,height*.5,0),Vector3(half-2,height,.6),Art.DARK,true)
		D.block(n,Vector3(s*half,height*.5,-depth*.5),Vector3(.8,height,depth),Art.DARK,true)
		Art.stone(n,Vector3(s*(half-.4),0,-depth*.5),Vector3.LEFT*s,depth,height,.78)
		Art.stone(n,Vector3((half+2)*.5*s,0,-.3),Vector3.FORWARD,half-2,height,.55)
		for j in range(4,depth,9):cluster(n,Vector3(s*(half-1.6),0,-j),j+s)
		for j in range(1,depth,5):
			D.A._tube(n,.93,.72,6.5,"414452",Vector3(s*(half-2),height,-j),Vector3(.3,j,.53),5)
	Art.stone(n,Vector3(0,0,-depth+.3),Vector3.BACK,half*2,height,.68)
	Art.stone(n,Vector3(0,height-.4,-depth),Vector3.DOWN,half*2,depth,.72,Vector3.BACK)
	# Paving, a blue return line and a pipe leading players back to the narrow door.
	for j in depth:
		for k in [-1,0,1]:D.block(n,Vector3(k*1.29,.014,-j-.5),Vector3(1.24,.043,.96),["6e6056","726353","7d6a5a"][(j+k+1)%3])
	D.A._tube(n,.14,.14,depth,Art.BLUE,Vector3(1.68,4.08,-depth*.5),Vector3(PI/2,0,0))
	for z in range(3,depth,8):
		D.lamp(n,Vector3(1.68,3.74,-z),false)
		light(n,Vector3(1.68,3.56,-z),"ffae60",2.35,9.)
		for s in [-1,1]:
			D.truss(n,Vector3(0,.043,-z+.57),Vector3(s*.62,.043,-z),.075,Art.BLUE)
	arch(n,0,-3,3,5)
	var sign=D.node(n,Vector3(0,3.1,-.85))
	sign.rotation.y=PI
	Art.board(sign,Vector3.ZERO,"LOCKER" if lower else "LADDER")
	Art.board(n,Vector3(0,3.55,-3),"BELL HALL" if lower else "CISTERN    •    SET TO 11",4.7)
	var box=D.node(n,Vector3(RATIONS.x,0,-RATIONS.y))
	meals.append(box)
	D.block(box,Vector3.UP*.46,Vector3(1.36,.92,.86),D.WOOD)
	for i in 6:D.A._tube(box,.074,.052,.6,D.GOLD,Vector3((i-3)*.16,1.,0),Vector3(1.36,i*.14,.3))
	Art.board(box,Vector3(0,1.65,0),"LUNCH  +",1.8)
	D.bake(box)
	if lower:chapel(n)
	else:cistern(n)
	D.bake(n)

func cistern(n):
	arch(n,0,-14,4,7)
	arch(n,0,-31,5,7)
	for s in [-1,1]:
		D.block(n,Vector3(s*5.85,1.69,-23),Vector3(1.36,3.38,13.6),"435061",true)
		for j in range(18,30,4):
			D.A._tube(n,.28,.28,6.,Art.BLUE,Vector3(s*5.85,3,-j))
			D.A._tube(n,.5,.5,.28,D.GOLD,Vector3(s*5.85,3.8,-j))
		light(n,Vector3(s*8,3.,-20),"66f4ff")
	D.block(n,Vector3(0,.58,-10),Vector3(4,1.16,1.1),D.WOOD,true)
	var tank=D.node(n,Vector3(0,0,-24))
	D.hit(tank,Vector3.UP*1.4,Vector3(6,2.8,6))
	for i in 16:
		var a=i*TAU/16.
		var post=D.node(tank,Vector3(sin(a)*3.2,0,cos(a)*3.2))
		post.rotation.y=a
		D.block(post,Vector3.UP*1.25,Vector3(1.28,2.5,.25),"654733")
		for y in [.32,2.31]:D.block(post,Vector3.UP*y,Vector3(1.32,.2,.37),Art.OCHRE)
		D.bake(post)
	water=D.A._tube(tank,3.1,3.1,.1,"41bfbd",Vector3.ZERO,Vector3.ZERO,16)
	var axle=D.node(tank,Vector3(0,4.2,0))
	axle.rotation.y=PI/2
	drum=D.node(axle)
	for i in 24:
		var angle=i*PI/12.
		var rim=Vector3(0,cos(angle),sin(angle))
		D.block(drum,rim*3.41,Vector3(1.14,.25,.94),"a36e42").rotation.x=angle
		if i%2:continue
		D.block(drum,rim*1.78,Vector3(.36,3.48,.18),D.WOOD).rotation.x=angle
		D.block(drum,rim*3.53,Vector3(1.42,.42,.19),D.GOLD).rotation.x=angle
	D.bake(drum)
	D.A._tube(n,1.46,1.46,.34,Art.OCHRE,Vector3(0,3.72,-20.),Vector3(PI/2,0,0),24)
	# Tick angles match the needle for every reachable pressure.
	for i in 17:
		var a=1.4-i*.175
		var point=Vector3(-sin(a)*1.11,3.72+cos(a)*1.11,-19.74)
		var color="0d9474" if i==11 else (Art.RED if i>11 else D.IRON)
		D.block(n,point,Vector3(.14 if i==11 else .044,.3 if i==11 else .17,.038),color).rotation.z=a
	D.A._tube(n,.14,.14,.16,D.IRON,Vector3(0,3.72,-19.63),Vector3(PI/2,0,0))
	D.A._tube(n,1.29,1.29,.27,D.IVORY,Vector3(0,3.72,-19.89),Vector3(PI/2,0,0),20)
	needle=D.node(n,Vector3(0,3.72,-19.72))
	D.block(needle,Vector3.UP*.48,Vector3(.12,1.09,.09),Art.RED)
	dial=Art.board(n,Vector3(0,2.6,-19.3),"00  /  11",3.3)
	for i in 3:
		var a=VALVES[i]
		var p=Vector3(a.x,0,-a.y)
		D.A._tube(n,.53,.53,2.9,Art.BLUE,p+Vector3.UP*1.45,Vector3.ZERO,8)
		D.hit(n,p+Vector3.UP*1.45,Vector3(1.,2.9,1.))
		Art.board(n,p+Vector3(0,2.52,.56),"VALVE   "+str(FLOW[i]),2.3)
		var wheel=D.node(n,p+Vector3(0,1.36,.68))
		wheels.append(wheel)
		flags.append(Art.board(n,p+Vector3(0,.36,.56),"SHUT",1.19))
		D.A._tube(n,.58,.58,.15,D.GOLD,p+Vector3.UP*2.94,Vector3.ZERO,8)
		D.block(wheel,Vector3.UP*.59,Vector3(.17,.24,.19),D.IVORY)
		for j in 6:D.block(wheel,Vector3.ZERO,Vector3(.095,1.25,.1),D.GOLD).rotation.z=j*PI/6.
		for j in 12:
			var a0=j*TAU/12
			D.block(wheel,Vector3(sin(a0)*.61,cos(a0)*.61,0),Vector3(.37,.13,.16),Art.RED).rotation.z=-a0
		D.bake(wheel)

func chapel(n):
	# The patrol controls the nave. Outer aisles are screened by solid pillars.
	for s in [-1,1]:
		for i in [14,24,34]:
			D.block(n,Vector3(8.4*s,2,-i),Vector3(1.6,4,7.6),Art.DARK,true)
			light(n,Vector3(12*s,3.,-i),"46f2ea",3.5)
		D.block(n,Vector3(5*s,1.5,-9),Vector3(7.,3,1.2),D.WOOD,true)
	for z in [-12,-24,-36]:arch(n,0,z,8.4,10)
	for z in [-18,-29]:D.block(n,Vector3(0,.57,z),Vector3(4.4,1.14,1.4),Art.OCHRE,true)
	# A fractured geode crowns the bell frames. Leave the center open
	# for the key and keep the crystal silhouettes clear of the bell ropes.
	for i in [-16,-12,-9,-4,4,8,11,15]:
		cluster(n,Vector3(i,0,-47),i)
	for i in range(-16,17):
		var x=i*.93
		var length=1.1+.7*cos(i*4.2)+1.25*absf(sin(i*.34))
		var angle=Vector3(-.29,.12*sin(i),.28*sin(i*.64))
		var downward=-Basis.from_euler(angle).y
		var root=Vector3(x,11.6,-46.8+.57*sin(i*2.1))
		var radius=.48+.22*sin(i*1.35)
		D.A._tube(n,radius*.68,radius,length,["31789c","348e94","335978"][absi(i)%3],root+downward*length*.5,angle,5)
		D.A._tube(n,0.,radius*.68,.94,"79d5d8",root+downward*(length+.47),angle,5)
	for s in [-1,1]:light(n,Vector3(s*6,7.6,-45.),"53eeff",4.,10.)
	exhaust=D.node(n,Vector3(VENT.x,0,-VENT.y))
	Art.station(exhaust,Vector3.ZERO,"STEAM",Art.RED)
	var desk=D.node(n,Vector3(SLATE.x,0,-SLATE.y))
	Art.station(desk,Vector3.ZERO,"PAY LEDGER",D.WOOD)
	journal=D.block(desk,Vector3(-.3,1.29,.14),Vector3(.56,.09,.4),D.IVORY)
	for i in 6:D.block(desk,Vector3((i-3)*.17,1.51,-.18),Vector3(.12,.21,.07),D.GOLD)
	for i in 3:
		var a=CHIMES[i]
		var p=Vector3(a.x,0,-a.y)
		for s in [-1,1]:D.block(n,p+Vector3(1.49*s,3,0),Vector3(.38,6,.42),D.WOOD,true)
		D.block(n,p+Vector3.UP*5.86,Vector3(3.62,.46,.5),Art.OCHRE)
		Art.board(n,p+Vector3(0,4.96,.35),"BELL   "+BELLS[i])
		var b=D.node(n,p+Vector3.UP*4.6)
		bells.append(b)
		D.A._tube(b,1.11,.62,1.69,"cc7930",Vector3.DOWN*1.)
		D.A._tube(b,1.32,1.07,.36,D.GOLD,Vector3.DOWN*2.)
		for h in [.34,1.54,1.65]:
			var r=.65+.29*(h-.15)
			D.A._tube(b,r+.02,r,.064,D.GOLD,Vector3.DOWN*h)
		D.A._tube(b,.24,.19,.56,D.IRON,Vector3.DOWN*2.37)
		D.A._tube(b,.033,.033,1.26,D.IVORY,Vector3.DOWN*3.12)
		D.bake(b)
		light(n,p+Vector3(0,4,2),"ffab59",4.)
	var p=Vector3(LATCH.x,0,-LATCH.y)
	D.block(n,p+Vector3.UP*.47,Vector3(1.7,.94,.84),Art.RED,true)
	lockbox=D.node(n,p)
	Art.board(lockbox,Vector3.ZERO,"LOCKER KEY",2.)
	D.A._tube(lockbox,.19,.19,.1,D.GOLD,Vector3(-.35,.65,0),Vector3(PI/2,0,0))
	D.block(lockbox,Vector3(.1,.65,0),Vector3(.82,.085,.11),D.GOLD)
	for x in [.31,.48]:D.block(lockbox,Vector3(x,.55,0),Vector3(.08,.2,.11),D.GOLD)
	light(n,p+Vector3.UP*2.6,"7bfff4")

func build(stage):
	chamber(stage,false)
	chamber(stage,true)
	gate=D.node(stage,Vector3(0,3,-2.48))
	D.hit(gate,Vector3.UP*1.78,Vector3(10.7,3.56,.25))
	for j in range(-10,11):D.block(gate,Vector3(j*.51,1.8,0),Vector3(.12,3.6,.14),D.IRON)
	for y in [.4,3.34]:D.block(gate,Vector3(0,y,0),Vector3(10.5,.23,.21),Art.OCHRE)
	Art.board(gate,Vector3(0,2.05,.15),"←   CISTERN   •   11",3.7,Art.RED)
	D.bake(gate)
