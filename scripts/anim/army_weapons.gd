extends "res://scripts/anim/army_art.gd"
## The Frontier grip and muzzle conventions are shared with weapon_models.
## A role changes the fitted hardware, never the weapon data or the hit ray.
const SIDEARMS=["fast","thief","saboteur","sergeant","officer","torch"]

func arm(rig,role):
	var pistol=role in SIDEARMS
	if not rig.gun or rig.rifle==pistol:
		rig.set_gun("banana_revolver" if pistol else "hunting_rifle")
	if role=="rifle": return
	var gun=rig.gun
	gun.name=role.capitalize()+"Weapon"
	var length=.227 if pistol else .802
	match role:
		"sniper": length=1.02
		"heavy": length=.88
		"rocket": length=.925
		"fast": length=.38
		"thief": length=.25
		"sergeant": length=.31
		"saboteur": length=.35
		"officer": length=.44
		"snatcher": length=.85
		"second": length=.84
		"cart": length=.9
		"torch":
			length=.363
			_igniter(gun)
	mount(gun,role+"_gun",_weapon.bind(role,length))
	# The existing bore marker is a child of the rifle or revolver frame.
	rig.muzzle.position=Vector3(0,.134 if role=="rocket" else (.06 if pistol else .04),-length)

# A continuous, local flame follows the wick through arm swings, and dies
# with the gun. No disposable world emitters or timers per torch bearer.
func _igniter(gun):
	var p=CPUParticles3D.new()
	p.local_coords=true
	p.amount=19
	p.mesh=QuadMesh.new()
	p.mesh.size=Vector2(.12,.16)
	p.mesh.material=preload("res://scripts/fx/fx.gd")._dot_mat(true)
	p.position=Vector3(0,.196,-.334)
	p.lifetime=.38
	p.preprocess=.38
	p.direction=Vector3(0,1,-.35)
	p.spread=13.
	p.initial_velocity_min=.48
	p.initial_velocity_max=.88
	p.gravity=Vector3.ZERO
	p.color_ramp=Gradient.new()
	p.color_ramp.set_color(0,Color("ffb42f"))
	p.color_ramp.set_color(1,Color("fc432600"))
	p.color_ramp.add_point(.45,Color("fa551acf"))
	p.scale_amount_curve=Curve.new()
	p.scale_amount_curve.add_point(Vector2(0,1.))
	p.scale_amount_curve.add_point(Vector2(1,.08))
	p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gun.add_child(p)

func barrel(z0,z1,r,dye,end_r:=-1.,y:=.04):
	tube(Vector3(0,y,-(z0+z1)*.5),r,z1-z0,dye,-Z,end_r,20)

func bore(length,r,dye,y:=.04):
	barrel(length-.04,length,r,dye,-1.,y)
	barrel(length,length+.002,r*.79,INK,-1.,y)
	ring(Vector3(0,y,-length),r*.92,.004,GOLD,Z)

func scope():
	for z in [.045,.30]:
		box(Vector3(0,.087,-z),Vector3(.044,.082,.047),GUN)
		barrel(z-.013,z+.013,.041,BRASS,-1.,.134)
	barrel(-.10,.39,.033,GUN,-1.,.134)
	barrel(-.12,-.03,.047,INK,.038,.134)
	barrel(.345,.46,.035,STEEL,.064,.134)
	barrel(.455,.54,.064,GUN,-1.,.134)
	for z in [-.09,.39,.47,.533]:
		barrel(z-.009,z+.009,.068 if z>.45 else .049,GOLD,-1.,.134)
	barrel(.54,.544,.049,LENS,-1.,.134)
	oval(Vector3(.016,.152,-.547),Vector3(.019,.019,.006),IVORY)
	tube(Vector3(0,.171,-.16),.022,.044,BRASS)
	tube(Vector3(0,.194,-.16),.027,.015,GUN)
	barrel(.655,1.01,.024,GUN)
	barrel(.90,1.008,.038,STEEL)
	for z in [.92,.949,.978]: barrel(z,z+.011,.04,INK)
	bore(1.02,.037,BRASS)

func drum(z,r):
	var pos=Vector3(0,-.077,-z)
	tube(pos,r,.16,GUN,X)
	for side in [-1,1]:
		var p=pos+Vector3(.083*side,0,0)
		tube(p,r*.96,.017,BRASS,X)
		tube(p+Vector3(.007*side,0,0),r*.81,.021,INK,X)
		tube(p+Vector3(.017*side,0,0),r*.36,.022,GOLD,X)
		for i in 8:
			var a=TAU*i/8
			tube(p+Vector3(.02*side,sin(a)*r*.63,cos(a)*r*.63),.011,.01,BRASS,X,-1.,8)

func rocket():
	# Raised over the wooden forestock so both hands stay on their grips.
	barrel(-.34,.85,.096,"505f3b",-1.,.134)
	barrel(-.42,-.27,.132,GUN,.098,.134)
	barrel(-.43,-.41,.14,BRASS,-1.,.134)
	barrel(-.432,-.43,.112,INK,-1.,.134)
	for z in [-.25,-.18,.03,.33,.56,.78]:
		barrel(z,z+.04,.107,GUN,-1.,.134)
		barrel(z+.015,z+.025,.11,GOLD,-1.,.134)
	barrel(.8,.92,.12,GUN,.135,.134)
	bore(.925,.14,BRASS,.134)
	barrel(.925,1.015,.081,"f0b622",.058,.134)
	barrel(.943,.968,.084,RED,-1.,.134)
	barrel(1.015,1.119,.059,"ffe04a",.008,.134)
	box(Vector3(.084,.24,-.18),Vector3(.023,.095,.036),GUN)
	ring(Vector3(.084,.298,-.18),.044,.009,GOLD,Z)
	for i in 3:
		box(Vector3(0,.235,-.42-i*.05),Vector3(.037,.018,.059),RED,Vector3(0,.55,0))

func _weapon(role,length):
	match role:
		"sniper": scope()
		"rocket": rocket()
		"heavy":
			drum(.315,.133)
			barrel(.29,.83,.071,GUN)
			for i in 10:
				var z=.39+i*.041
				barrel(z,z+.018,.088,STEEL if i%3 else BRASS)
			bore(length,.092,GUN)
			for side in [-1,1]:
				rod(Vector3(.065*side,.027,-.67),Vector3(.084*side,-.034,-.34),.012,GOLD)
		"cart":
			barrel(.22,.89,.099,"4d686c",.059)
			for z in [.32,.395,.75,.827]:
				barrel(z,z+.025,.096 if z<.4 else .077,BRASS)
			bore(length,.087,GUN)
			for x in [-.055,.055]:
				box(Vector3(x,.06,-.24),Vector3(.035,.2,.105),STEEL)
		"snatcher":
			# A line thrower with a brass bell and a wound spool.
			barrel(.42,.75,.036,GUN,.065)
			barrel(.735,.849,.063,BRASS,.12)
			bore(length,.123,GOLD)
			for i in 12:
				var z=.38+i*.022
				barrel(z,z+.021,.071,IVORY if i%3 else "cf9452")
			rod(Vector3(0,.106,-.42),Vector3(0,.106,-.75),.009,LEATHER)
		"elite":
			barrel(.38,.77,.027,"6f1e2c")
			for i in 5: barrel(.45+i*.067,.47+i*.067,.031,GOLD)
			box(Vector3(0,-.008,-.76),Vector3(.04,.102,.043),BRASS)
			rod(Vector3(0,-.045,-.72),Vector3(0,-.045,-1.21),.042,SILVER,.001)
			rod(Vector3(0,-.018,-.72),Vector3(0,-.045,-1.20),.021,IVORY,.001)
			box(Vector3(0,-.057,-.76),Vector3(.035,.094,.021),GOLD)
		"second":
			for y in [.04,-.024]:
				tube(Vector3(0,y,-.598),.033,.48,GUN,Z)
				for z in [.38,.63,.81]: tube(Vector3(0,y,-z),.036,.06,BRASS,Z)
				tube(Vector3(0,y,-.843),.026,.008,INK,Z)
			for z in [.39,.63]: box(Vector3(0,.007,-z),Vector3(.075,.079,.05),GOLD)
		"fast","thief","officer","saboteur","sergeant":
			var r={"fast":.034,"thief":.046,"officer":.036,"saboteur":.084,"sergeant":.041}[role]
			var dye={"fast":BRASS,"thief":GUN,"officer":GOLD,"saboteur":GUN,"sergeant":"147a71"}[role]
			barrel(.092,length,r,dye,-1.,.06)
			bore(length,r*1.12,BRASS if role!="thief" else INK,.06)
			if role=="saboteur":
				for z in [.119,.173,.227,.281]: barrel(z,z+.03,.086,"f15324",-1.,.06)
			if role=="sergeant":
				for z in [.12,.16,.20,.24]: barrel(z,z+.012,.045,IVORY,-1.,.06)
				box(Vector3(0,.102,-.275),Vector3(.012,.018,.026),GOLD)
			if role=="officer":
				for i in 5: barrel(.15+i*.053,.18+i*.053,.037,INK,-1.,.06)
				ring(Vector3(0,-.03,-.045),.085,.01,GOLD,X)
				box(Vector3(0,.104,-.4),Vector3(.01,.028,.032),GOLD)
			if role=="thief":
				for z in [.121,.147,.173,.199]: barrel(z,z+.012,.049,INK,-1.,.06)
			if role=="fast":
				for z in [.123,.265,.303]: barrel(z,z+.016,.039,GUN,-1.,.06)
				rod(Vector3(0,-.008,-.11),Vector3(0,-.008,-.33),.013,GUN)
				box(Vector3(0,.098,-.33),Vector3(.01,.024,.023),RED)
		"torch":
			barrel(.108,length,.046,GUN,-1.,.06)
			bore(length,.055,GOLD,.06)
			for z in [.146,.21,.274]: barrel(z,z+.022,.051,RED,-1.,.06)
			tube(Vector3(0,.131,-.312),.027,.124,BRASS,Vector3(-.32,0,0),.064)
			tube(Vector3(0,.173,-.325),.068,.036,GUN,Vector3(-.32,0,0),.071)
			tube(Vector3(0,.199,-.333),.058,.041,"ff8728",Vector3(-.32,0,0),.019)

func charge(sk):
	# Strap the bundle to the hip until the fuse is lit.
	var belt=BoneAttachment3D.new()
	belt.name="UniformBelt"
	sk.add_child(belt)
	belt.bone_name="Hip"
	var bomb=mount(belt,"demolition",_bundle)
	bomb.position=Vector3(-.215,-.027,.19)
	bomb.rotation=Vector3(.13,PI-.66,.14)
	return bomb

func _bundle():
	for i in 4:
		var x=.071*(i-1.5)
		Art._part(parts,preload("res://scripts/fx/banana_fx.gd").banana(),"ffda27",Vector3(x,0,0),Vector3(PI*.5,0,0),Vector3.ONE*1.85)
		oval(Vector3(x,.16,0),Vector3(.024,.029,.026),LEATHER)
		oval(Vector3(x,-.16,0),Vector3(.023,.031,.023),LEATHER)
	box(Vector3(0,0,-.033),Vector3(.317,.112,.152),RED)
	box(Vector3(0,0,-.105),Vector3(.32,.047,.023),INK)
	for x in [-.08,.08]:
		box(Vector3(x,0,-.112),Vector3(.017,.107,.015),GOLD)
	var p=Vector3(0,0,-.133)
	tube(p,.069,.038,BRASS,Z)
	tube(p-Vector3(0,0,.022),.055,.008,IVORY,Z)
	rod(p-Vector3(0,0,.03),p+Vector3(.033,.026,-.03),.006,RED)
	rod(p-Vector3(0,0,.03),p+Vector3(-.026,0,-.03),.006,INK)
	rod(Vector3(.093,.148,0),Vector3(.137,.204,0),.009,LEATHER)
	rod(Vector3(.137,.204,0),Vector3(.183,.18,0),.009,LEATHER)
	oval(Vector3(.183,.18,0),Vector3.ONE*.028,RED)
