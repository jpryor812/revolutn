extends "res://scripts/anim/army_art.gd"
## Use the original cast, including its officer, sabre, sash, medals and
## epaulettes. Dyes are instance uniforms, never mutations of the shared mesh.
const Weapons=preload("res://scripts/anim/army_weapons.gd")
# Wool, facings, plume, amount of trouser dye.
const LIVERY={
	"fast":["f1a614","21636b","fff0bc",.94],
	"thief":["37354c","9487b0","847898",.92],
	"sniper":["205639","acba72","99ab50",.82],
	"heavy":["24354b","ca732c","d49333",.97],
	"snatcher":["b56a34","283641","f4bf67",.92],
	"saboteur":["ed6425","282942","ffe15b",.06],
	"sergeant":["fff2d8","12816c","fff5de",.78],
	"rocket":["8a933c","a12f29","e4bc39",.94],
	"torch":["c62b23","ff9e15","ffb520",.86],
	"second":["7f43a3","efd5ff","b97bfd",.3],
	"cart":["45656e","bb4f29","e1c389",.94],
	"officer":["edb638","253c64","ffd27a",0.],
	"elite":["77192e","231b35","fffbe6",.96],
	"gunner":["884433","273445","ffc34e",.91],
}
const SHAKO=["officer","elite","second","fast"]

static func equip(who,role):
	who.set_meta("raider",role)
	dress(who.rig,role)
	if role=="cart":
		var maker=load("res://scripts/anim/army_uniform.gd").new()
		var cart=maker.mount(who.visual,"mantlet",maker.carriage)
		cart.name="ArmouredCart"
		cart.rotation.y=PI

static func strip(who):
	var cart=who.visual.get_node_or_null("ArmouredCart")
	if cart:
		who.visual.remove_child(cart)
		cart.queue_free()
	remove(who.rig)

static func dress(rig,role):
	if not LIVERY.has(role): return
	var dyes=LIVERY[role]
	rig.fabric.set_instance_shader_parameter("coat_dye",Color(dyes[0]))
	rig.fabric.set_instance_shader_parameter("facing_dye",Color(dyes[1],dyes[3]))
	if role!="officer": rig.fabric.set_instance_shader_parameter("plume",Color(dyes[2]))
	rig.bareheaded=role not in SHAKO
	var tailor=load("res://scripts/anim/army_uniform.gd").new()
	var sk=rig.sk
	if rig.bareheaded:
		var anchor=sk.get_bone_global_rest(sk.find_bone("Hat")).origin
		tailor.fit(sk,role,"Head",tailor.hat.bind(role),anchor)
	if role in ["heavy","sniper","rocket","sergeant","thief","snatcher","torch","gunner"]:
		tailor.fit(sk,role,"Chest",tailor.harness.bind(role),Vector3.ZERO)
	if role=="heavy" or role=="sergeant":
		for side in [-1,1]:
			var name="RArm" if side<0 else "LArm"
			tailor.fit(sk,role,name,tailor.sleeve.bind(role,side),sk.get_bone_global_rest(sk.find_bone(name)).origin)
	if role!="gunner": Weapons.new().arm(rig,role)

func fit(sk,role,joint,draw,at):
	var hook=BoneAttachment3D.new()
	hook.name="Uniform"+joint
	sk.add_child(hook)
	hook.bone_name=joint
	var piece=mount(hook,role+"_"+joint,draw)
	piece.transform=sk.get_bone_global_rest(hook.bone_idx).affine_inverse()*Transform3D(Basis.IDENTITY,at)

static func remove(rig):
	for node in rig.sk.get_children():
		if node is BoneAttachment3D and node.name.begins_with("Uniform"):
			rig.sk.remove_child(node)
			node.queue_free()
	rig.bareheaded=false
	for dye in ["coat_dye","facing_dye"]: rig.fabric.set_instance_shader_parameter(dye,Color(0,0,0,0))

func band(y,r,h,dye,top:=-1.):
	tube(Vector3(0,y,0),r,h,dye,Vector3.ZERO,top,32).scale.z=1.06

func visor(dye):
	oval(Vector3(0,-.005,.117),Vector3(.308,.033,.213),dye).rotation.x=.083
	oval(Vector3(0,-.01,.118),Vector3(.304,.025,.215),LEATHER).rotation.x=.083

func goggles():
	band(.056,.161,.04,LEATHER)
	rod(Vector3(-.09,.057,.153),Vector3(.09,.057,.153),.012,BRASS)
	for side in [-1,1]:
		var p=Vector3(side*.064,.056,.154)
		var angle=Vector3(PI*.5,side*.26,0)
		tube(p,.06,.048,LEATHER,angle)
		tube(p+Vector3(side*.006,0,.025),.055,.016,GOLD,angle)
		tube(p+Vector3(side*.01,0,.036),.044,.01,INK,angle)
		oval(p+Vector3(side*.011,0,.04),Vector3(.076,.076,.022),LENS)
		oval(p+Vector3(side*.011-.013,.015,.051),Vector3(.023,.011,.005),IVORY)

func studs(r,y):
	for i in 12:
		var a=i*TAU/12
		oval(Vector3(sin(a)*r,y,cos(a)*r*1.06),Vector3.ONE*.018,GOLD)

func crown(at,size,dye):
	# Stop the dome at its rim, above the moving brows.
	var shell=oval(at,size,dye)
	shell.mesh.is_hemisphere=true
	shell.mesh.height=.5

func hat(role):
	var dye=LIVERY[role][0]
	var pip=LIVERY[role][1]
	match role:
		"sniper","snatcher":
			band(.085,.16,.176,dye,.117)
			oval(Vector3(0,.161,0),Vector3(.246,.047,.253),dye)
			band(.008,.291,.018,LEATHER if role=="snatcher" else "193f2f",.287)
			band(.018,.28,.011,dye,.279)
			band(.052,.162,.053,LEATHER,.152)
			band(.077,.155,.008,GOLD)
			if role=="sniper":
				# Three swept cock feathers, wrapped into the leather band.
				for i in 3:
					var p=Vector3(-.142,.046,.016)
					var tip=p+Vector3(-.095-i*.029,.29-i*.053,-.157)
					var feather=oval((p+tip)*.5,Vector3(.061,p.distance_to(tip),.032),[pip,"759035","e0cb64"][i])
					feather.basis=Basis(Quaternion(Vector3.UP,p.direction_to(tip)))*feather.basis
					rod(p+Vector3(0,0,.018),tip+Vector3(0,0,.012),.004,IVORY,.001)
			else:
				for y in [.04,.055,.07]: ring(Vector3(0,y,0),.17-y*.2,.008,"ffd280").scale.z=1.07
			box(Vector3(0,.052,.17),Vector3(.067,.045,.013),GOLD)
			box(Vector3(0,.052,.178),Vector3(.046,.022,.005),INK)
		"heavy","cart","gunner":
			var metal=GUN if role=="heavy" else STEEL
			crown(Vector3(0,.024,0),Vector3(.367,.391,.376),metal)
			band(.003,.221,.041,metal,.177)
			band(-.014,.222,.012,BRASS)
			band(.049,.188,.046,INK,.182)
			studs(.187,.047)
			for side in [-1,1]:
				var ear=Vector3(side*.153,-.033,0)
				tube(ear,.066,.039,LEATHER if role=="gunner" else metal,X)
				tube(ear+Vector3(side*.021,0,0),.048,.014,BRASS,X)
				tube(ear+Vector3(side*.03,0,0),.032,.011,INK,X)
			if role=="heavy":
				for i in 17:
					var a=(i-8)*.125
					rod(Vector3(0,.031+cos(a)*.145,sin(a)*.157),Vector3(0,.032+cos(a)*.296,sin(a)*.27),.022,RED if i%2 else "d74125",.033)
				oval(Vector3(0,.126,0),Vector3(.058,.235,.388),BRASS)
				band(.088,.18,.013,BRASS)
			elif role=="cart": goggles()
			else: band(.09,.18,.03,RED,.172)
		"sergeant":
			visor(INK)
			band(.079,.153,.157,dye,.175)
			band(.155,.179,.017,pip)
			band(.032,.165,.054,pip)
			cross_badge(Vector3(0,.093,.177),.103,pip,IVORY)
		"thief":
			crown(Vector3(0,.016,-.012),Vector3(.345,.314,.367),dye)
			band(.029,.169,.07,INK)
			for y in [.015,.044,.073]: band(y,.171,.009,pip)
			oval(Vector3(.037,.184,-.019),Vector3(.098,.083,.095),pip)
			# Soft half mask, with open eyes.
			for side in [-1,1]:
				ring(Vector3(side*.05,-.064,.143),.048,.009,INK,Z).scale.z=.86
		"saboteur","rocket":
			crown(Vector3(0,.01,0),Vector3(.33,.316,.36),dye)
			if role=="saboteur":
				visor(INK)
				band(.03,.167,.078,pip)
				oval(Vector3(0,.147,0),Vector3(.366,.147,.371),dye)
				band(.14,.186,.015,pip)
			else:
				band(.012,.195,.039,"575930",.163)
				for side in [-1,1]:
					tube(Vector3(side*.151,-.017,0),.084,.056,LEATHER,X)
					tube(Vector3(side*.18,-.016,0),.066,.024,BRASS,X)
					tube(Vector3(side*.195,-.016,0),.054,.011,GUN,X)
			goggles()
		"torch":
			crown(Vector3(0,.008,0),Vector3(.35,.339,.36),RED)
			band(.007,.227,.032,RED,.182)
			band(-.008,.229,.011,BRASS)
			oval(Vector3(0,.12,-.011),Vector3(.048,.253,.357),BRASS)
			oval(Vector3(0,.126,-.011),Vector3(.056,.201,.32),RED)
			tube(Vector3(0,.085,.166),.068,.027,BRASS,Z,-1.,6)
			tube(Vector3(0,.085,.182),.046,.014,RED,Z,-1.,6)

func sleeve(role,side):
	if role=="heavy":
		oval(Vector3(side*.036,.025,0),Vector3(.278,.197,.326),STEEL)
		for i in 3:
			var p=Vector3(side*(.039+i*.014),-.008-i*.059,0)
			tube(p,.14-i*.008,.06,GUN,X*side*.092,.119-i*.008).scale.z=1.13
			tube(p-Vector3(0,.03,0),.141-i*.008,.013,BRASS,X*side*.092).scale.z=1.13
			oval(p+Vector3(side*(.135-i*.008),0,0),Vector3.ONE*.022,GOLD)
	else:
		tube(Vector3(side*.027,-.136,0),.089,.124,"0a715f",X*side*.12)
		for y in [-.19,-.082]: tube(Vector3(-side*y*.2,y,0),.091,.009,GOLD,X*side*.12)
		for v in [Vector3(.018,.094,.033),Vector3(.018,.033,.094)]: box(Vector3(side*.114,-.135,0),v,IVORY)

func pack(dye):
	box(Vector3(0,1.28,-.24),Vector3(.403,.414,.204),LEATHER)
	box(Vector3(0,1.29,-.279),Vector3(.43,.369,.158),dye)
	box(Vector3(0,1.401,-.358),Vector3(.424,.1,.02),dye)
	for side in [-1,1]:
		for y in [1.162,1.369]:
			box(Vector3(.218*side,y,-.256),Vector3(.018,.036,.218),LEATHER)
			tube(Vector3(.229*side,y,-.295),.014,.012,GOLD,X)
		box(Vector3(.136*side,1.28,-.278),Vector3(.053,.429,.192),LEATHER)
		box(Vector3(.136*side,1.33,-.378),Vector3(.065,.055,.014),BRASS)
		box(Vector3(.136*side,1.33,-.388),Vector3(.042,.032,.01),INK)

func harness(role):
	match role:
		"heavy":
			oval(Vector3(0,1.259,.012),Vector3(.541,.489,.489),GUN)
			for i in 3:
				var p=Vector3(0,1.105+i*.095,.022)
				tube(p,.258,.105,STEEL if i%2 else GUN,Vector3.ZERO,.234,24)
				tube(p,.256,.017,BRASS,Vector3.ZERO,.255,24)
			for side in [-1,1]:
				rod(Vector3(0,1.269,.275),Vector3(.149*side,1.382,.195),.017,BRASS)
			tube(Vector3(0,1.292,.276),.058,.017,GOLD,Z,-1.,6)
		"rocket","gunner":
			pack("49513b" if role=="rocket" else "7e462c")
			for side in [-1,1]:
				var p=Vector3(side*.205,1.411,-.262)
				tube(p,.084,.561,GUN)
				for y in [-.245,.181,.27]: tube(p+Vector3(0,y,0),.087,.036,BRASS)
				tube(p+Vector3(0,.356,0),.075,.161,RED if role=="rocket" else BRASS,Vector3.ZERO,.019)
				tube(p+Vector3(0,.342,0),.052,.024,IVORY,Vector3.ZERO,.048)
				oval(p+Vector3(0,.436,0),Vector3.ONE*.04,GOLD)
		"sergeant":
			pack("fff6da")
			tube(Vector3(0,1.291,-.396),.115,.02,"0a715f",Z)
			for size in [Vector3(.051,.166,.017),Vector3(.166,.051,.017)]: box(Vector3(0,1.291,-.412),size,IVORY)
		"sniper":
			pack("3d5a35")
			tube(Vector3(0,1.506,-.244),.085,.527,"859057",X)
			for x in [-.19,.19]: tube(Vector3(x,1.506,-.244),.088,.047,LEATHER,X)
		"thief":
			oval(Vector3(0,1.236,-.273),Vector3(.535,.535,.451),"bb8959")
			tube(Vector3(0,1.509,-.273),.057,.144,"c79861",Vector3.ZERO,.124)
			for y in [1.451,1.474,1.497]: ring(Vector3(0,y,-.273),.089,.016,LEATHER)
			for y in [1.141,1.344]:
				ring(Vector3(0,y,-.273),.241,.016,LEATHER).scale.z=.85
			rod(Vector3(-.16,1.077,-.415),Vector3(-.269,1.703,-.31),.026,GUN)
			rod(Vector3(-.269,1.703,-.31),Vector3(-.306,1.752,-.334),.029,STEEL)
			rod(Vector3(-.306,1.752,-.334),Vector3(-.373,1.751,-.355),.029,STEEL)
			rod(Vector3(-.373,1.751,-.355),Vector3(-.399,1.696,-.369),.028,SILVER,.012)
		"snatcher":
			for i in 5: ring(Vector3(.175,1.291,-.237-i*.029),.192,.017,"efbe6b",Z).scale.z=1.24
			box(Vector3(.175,1.509,-.298),Vector3(.073,.087,.166),LEATHER)
		"torch":
			pack("903626")
			for x in [-.23,.23]:
				tube(Vector3(x,1.254,-.283),.071,.292,"246048")
				tube(Vector3(x,1.43,-.283),.071,.063,"246048",Vector3.ZERO,.032)
				tube(Vector3(x,1.493,-.283),.032,.069,IVORY)
				tube(Vector3(x,1.259,-.283),.073,.088,RED)

func carriage():
	# A wheeled mantlet around the operator. Leave a full stride of open
	# space under the gun, with no floor or solid axle through the boots.
	for side in [-1,1]:
		var hub=Vector3(.526*side,.455,0)
		ring(hub,.414,.045,INK,X)
		ring(hub,.387,.026,BRASS,X)
		tube(hub,.112,.185,GUN,X)
		tube(hub+Vector3(.097*side,0,0),.084,.056,GOLD,X)
		for i in 10:
			var a=i*TAU/10
			var p=Vector3(0,sin(a),cos(a))
			rod(hub+p*.105,hub+p*.385,.029,STEEL)
			tube(hub+p*.367+Vector3(side*.02,0,0),.018,.032,GOLD,X,-1.,8)
		box(Vector3(side*.431,.645,.083),Vector3(.076,.461,.914),GUN)
		box(Vector3(side*.431,.869,.03),Vector3(.083,.053,.973),BRASS)
		rod(Vector3(side*.447,.495,.188),Vector3(side*.447,.837,.494),.034,STEEL)
		for i in 4: tube(Vector3(.468*side,.784,-.203+i*.19),.018,.021,BRASS,X,-1.,8)
	for i in 4:
		box(Vector3(0,.418+i*.135,.543),Vector3(.95,.132,.062),STEEL if i%2 else "4d686c")
	for y in [.351,.922]:
		box(Vector3(0,y,.542),Vector3(.989,.045,.074),BRASS)
	for x in [-.415,-.24,.24,.415]:
		box(Vector3(x,.636,.584),Vector3(.052,.539,.045),GUN)
		for i in 4: tube(Vector3(x,.421+i*.138,.61),.016,.017,GOLD,Z,-1.,8)
	tube(Vector3(0,.644,.584),.191,.047,BRASS,Z,-1.,24)
	tube(Vector3(0,.644,.61),.169,.026,RED,Z,-1.,24)
	for i in 9:
		var dir=Vector3(sin(i*TAU/9),cos(i*TAU/9),0)
		rod(Vector3(0,.644,.64)+dir*.032,Vector3(0,.644,.64)+dir*.154,.03,GOLD,.001)
	oval(Vector3(0,.644,.64),Vector3(.126,.126,.067),GOLD)
