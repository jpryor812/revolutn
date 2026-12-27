extends RefCounted
const D=preload("res://scripts/town/district_art.gd")
const DARK="26323c"
const ROCK="574e49"
const OCHRE="bf7841"
const BLUE="27abbf"
const RED="bd4931"

static func board(n,at,words,w=3.,c=D.IRON):
	D.block(n,at,Vector3(w,.62,.1),c)
	return D.signpost(n,words,at+Vector3.BACK*.07,minf(.006,w/maxi(1,words.length())*.029))

static func wheel(n,p,r):
	var w=D.node(n,p)
	D.A._tube(w,r,r,.16,D.IRON,Vector3.ZERO,Vector3(0,0,PI/2))
	for i in 4:D.block(w,Vector3.ZERO,Vector3(.19,.085,r*1.89),D.GOLD).rotation.x=i*PI/4.
	D.A._tube(w,.11,.11,.24,D.WOOD,Vector3.ZERO,Vector3(0,0,PI/2))
	D.bake(w)
	return w

static func cart(parent,pos):
	var n=D.node(parent,pos)
	if pos.z==-8:D.hit(n,Vector3(0,.94,0),Vector3(2.,1.85,1.95))
	var wheels=[]
	for x in [-.8,.8]:
		for z in [-.59,.59]:wheels.append(wheel(n,Vector3(x,.35,z),.31))
	D.block(n,Vector3(0,.61,0),Vector3(2.,.19,2.),D.IRON)
	for y in 4:D.block(n,Vector3(0,.82+.236*y,0),Vector3(1.85+.09*y,.228,1.72+.09*y),[OCHRE,RED,RED,D.GOLD][y])
	for x in [-.83,.83]:
		for z in [-1.,1.]:D.block(n,Vector3(x,1.12,z),Vector3(.15,1.15,.13),D.IRON)
	for i in 12:
		D.block(n,Vector3((i%4-1.5)*.43,1.62,(i/4-1)*.47),Vector3(.59,.44,.61),[ROCK,DARK,D.IRON][i%3]).rotation=Vector3(i*.31,i*.89,.25)
	D.signpost(n,"P A    •    06",Vector3(0,1.2,1.04),.005)
	D.bake(n)
	n.set_meta("wheels",wheels)
	return n

static func rail(n,x,z,len_m):
	for i in int(len_m):D.block(n,Vector3(x,.014,z+len_m*.5-i-.5),Vector3(2.3,.05,.23),D.WOOD)
	for side in [-1,1]:D.block(n,Vector3(x+side*.79,.058,z),Vector3(.095,.08,len_m),D.IRON)

# The actual 11 m ore face and all hillside collision belong to Island.height.
# Extend the timber sets into the cut, where the roof meets bedrock. The same
# headframe reads as a vertical shaft on pre-Cordillera saves with flat yards.
static func surface(n):
	for i in 5:
		var z=-.55-.83*i
		for side in [-1,1]:
			D.block(n,Vector3(side*2.05,1.75,z),Vector3(.34,4.25,.32),D.WOOD)
			D.truss(n,Vector3(side*2.,2.62,z),Vector3(side*1.18,3.67,z),.2)
			D.block(n,Vector3(side*2.05,1.06,z),Vector3(.39,.31,.37),D.IRON)
		D.block(n,Vector3(0,3.86,z),Vector3(4.62,.32,.32),D.WOOD)
	for i in 12:
		D.block(n,Vector3((i-5.5)*.41,4.08,-3.24),Vector3(.39,.16,3.6),D.WOOD if i%3 else "754535")
	for side in [-1,1]:
		# Retaining sleepers support both flanks, with braces and mineral spoil.
		for row in 6:
			D.block(n,Vector3(side*4.87,.27*row,-1.84),Vector3(5.38,.255,.24),["765139","835936","916143"][row%3])
		for col in 4:
			D.block(n,Vector3(side*(2.35+col*1.66),.64,-1.64),Vector3(.24,2.18,.24),D.IRON)
		for j in 12:
			var at=Vector3(side*(2.3+.43*j),.16,-1.23+.23*sin(j))
			D.block(n,at,Vector3(.57,.41,.67),[ROCK,"88675b","a67754"][j%3]).rotation=Vector3(.43,j,.6)
		D.hit(n,Vector3(side*4.87,.74,-1.78),Vector3(5.4,1.72,.4))
	# The same blue air line continues on both sides of the shaft transition.
	D.truss(n,Vector3(-7.55,1.69,-1.53),Vector3(-2.42,1.69,-1.53),.15,BLUE)
	D.truss(n,Vector3(-2.42,1.69,-1.53),Vector3(-2.42,.1,-.79),.15,BLUE)
	for x in [-7.,-5.,-3.]:
		D.block(n,Vector3(x,1.69,-1.53),Vector3(.09,.23,.23),D.IRON)
	for j in 11:
		D.block(n,Vector3(-1.66+j*.33,1.61,-.91),Vector3(.067,3.47,.076),D.IRON)
	for y in [.36,2.8]:D.block(n,Vector3(0,y,-.84),Vector3(3.6,.14,.15),OCHRE)
	D.block(n,Vector3(0,1.65,-2.04),Vector3(4.06,4.22,.37),DARK,true)
	for x in [-1.95,1.95]:
		for z in [-2,.1]:
			D.truss(n,Vector3(x,-1,z),Vector3(x*.62,10,z-.6),.41)
		for i in 3:
			D.truss(n,Vector3(x*(.94-i*.11),4+i*1.9,.05),Vector3(-x*(.94-i*.11),5.9+i*1.9,.05),.19)
			D.truss(n,Vector3(x,3+i*.43,0),Vector3(x*1.48,0,1.4),.17)
		D.block(n,Vector3(x,1.8,.1),Vector3(.36,5,.45),D.WOOD,true)
		D.lamp(n,Vector3(x,2.8,.45))
	for y in [4.,9.9,10.3]:D.block(n,Vector3(0,y,-1),Vector3(4.8,.34,3.35),D.WOOD)
	# Lean-to canopy. Leave clearance for the moving sheave and its cables.
	for z in [-2.4,.4]:
		var top=12.12-.13*(z+1.)
		D.block(n,Vector3(0,top-.1,z),Vector3(4.72,.2,.2),D.WOOD)
		for side in [-1.,1.]:
			var x=side*1.94
			D.truss(n,Vector3(x,10.38,z),Vector3(x,top,z),.21)
			D.truss(n,Vector3(x,top-.74,z),Vector3(side*1.31,top-.16,z),.13)
			D.block(n,Vector3(x,10.56,z),Vector3(.26,.24,.26),D.IRON)
	for j in 13:
		D.block(n,Vector3((j-6)*.4,12.21,-1),Vector3(.4,.18,3.85),RED if j%3 else "a93c2d").rotation.x=.13
	D.block(n,Vector3(0,11.93,.91),Vector3(5.25,.18,.09),OCHRE)
	var drum=wheel(n,Vector3(0,10.98,-1),.94)
	for x in [-.72,.72]:
		D.truss(n,Vector3(x,11,-1),Vector3(x,0,-1),.065,D.IRON)
		D.truss(n,Vector3(x,11,-1),Vector3(5.,3.,1.),.066,D.IRON)
	board(n,Vector3(0,3.56,.44),"PIEDRA ALTA    •    № 6",4.5)
	var house=D.node(n,Vector3(5.9,0,.4))
	D.shed(house,4.1,3.3,3.6,RED)
	D.bake(house)
	D.block(n,Vector3(3.24,1.6,2.57),Vector3(2.38,1.62,.15),D.WOOD,true)
	board(n,Vector3(3.24,2.25,2.72),"BELOW    |    HOME",2.5)
	for x in [2.35,4.15]:D.block(n,Vector3(x,.68,2.53),Vector3(.12,2.7,.12),D.IRON)
	var tags=D.node(n,Vector3(2.74,1.75,2.72))
	for j in 6:D.block(tags,Vector3((j%3-1)*.27,-.36*(j/3),.02),Vector3(.18,.27,.04),D.GOLD)
	board(n,Vector3(-2.85,1.32,1.1),"DECLARED EMPTY",2.1,RED)
	D.block(n,Vector3(-2.85,.46,1.03),Vector3(.13,2.3,.14),D.WOOD)
	rail(n,0,3,8)
	for side in [-1.,1.]:
		D.block(n,Vector3(side*1.16,.12,6.77),Vector3(.28,.36,.38),RED)
	var wagon=cart(n,Vector3.ZERO)
	D.bake(n,170.)
	return {"wagon":wagon,"tags":tags,"wheel":drum}

static func station(n,p,title,tint):
	D.block(n,p+Vector3.UP*.58,Vector3(1.25,1.16,.73),tint,true)
	D.block(n,p+Vector3.UP*1.18,Vector3(1.36,.09,.83),D.WOOD)
	board(n,p+Vector3.UP*1.86,title,1.95)
	D.lamp(n,p+Vector3(.49,1.46,0),false)
	var handle=D.node(n,p+Vector3(0,1.2,0))
	D.block(handle,Vector3.UP*.24,Vector3(.06,.46,.06),D.IRON)
	D.block(handle,Vector3.UP*.5,Vector3(.33,.13,.13),D.GOLD)
	handle.rotation.x=.83
	return handle

# Contiguous, hand-cut strata. The box behind each face remains the collision
# boundary. Keep variation shallow along walking routes, deeper at the crown.
static func stone(n,base,normal,width,height,relief=.32,vertical=Vector3.UP):
	var across=vertical.cross(normal)
	var rng=RandomNumberGenerator.new()
	rng.seed=hash(base)
	var cols=ceili(width/1.42)
	var rows=ceili(height/1.23)
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev=[]
	for row in rows+1:
		var line=[]
		var t=float(row)/rows
		for i in cols+1:
			var u=float(i)/cols
			var x=(u-.5)*width
			if i>0 and i<cols:x+=rng.randf_range(-.34,.34)*width/cols
			var h=t*height
			if row>0 and row<rows:
				h+=(sin(x*.73+row*.51)*.19+rng.randf_range(-.15,.15))*height/rows
			var d=rng.randf_range(.14,.94)
			if height>=8. and vertical==Vector3.UP:d*=1.+3.*smoothstep(.34,1.,t)
			line.append(base+across*x+vertical*h+normal*d*relief)
			if not row or not i:continue
			var quad=[prev[i-1],line[i-1],line[i],prev[i]]
			if rng.randf()<.5:quad.append(quad.pop_front())
			var tint=Color("635659").lerp(Color("456073"),.5+.46*sin(x*.41+row*.84))
			if row%4==2:tint=tint.lerp(Color("906953"),.36)
			for k in [1,2]:
				var face=(quad[k+1]-quad[0]).cross(quad[k]-quad[0]).normalized()
				var shade=rng.randf_range(.72,1.14)*(.84+face.y*.23)
				st.set_normal(face)
				for j in [0,k,k+1]:
					var c=tint*shade
					if vertical==Vector3.UP and (quad[j]-base).y<.05:c*=.48
					c.a=1.
					st.set_color(c)
					st.add_vertex(quad[j])
		prev=line
	var skin=MeshInstance3D.new()
	var mat=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	st.set_material(mat)
	skin.mesh=st.commit()
	skin.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(skin)

static func gallery(n,expanded=false):
	for f in [[6,5,12],[3,-3,5],[0,-49,-3]]:
		var y=f[0]
		var mid=(f[1]+f[2])*.5
		var length=f[2]-f[1]
		D.block(n,Vector3(0,y-2,mid),Vector3(12,4,length),ROCK,true)
		var gap=2. if y<6 else 0.
		D.block(n,Vector3(0,y+5.,mid-gap*.5+.12),Vector3(12,.6,length-gap+.24),DARK,true)
		# Join the stepped ceilings above both ladder openings.
		if y>0:
			D.block(n,Vector3(0,y+3.43,f[1]-2.),Vector3(12,3.62,.34),DARK,true)
			D.block(n,Vector3(0,y+5.,f[1]-1),Vector3(12,.6,2.2),DARK,true)
			var ladder=D.node(n,Vector3(0,y-3,f[1]-.1))
			ladder.rotation.y=PI
			ladder.set_meta("top",3.)
			ladder.add_to_group("ladders")
			for side in [-1,1]:D.block(ladder,Vector3(.52*side,1.83,0),Vector3(.095,3.82,.1),D.GOLD)
			for i in 10:D.block(ladder,Vector3(0,.28+i*.29,0),Vector3(1.07,.077,.1),D.IVORY)
			D.bake(ladder)
			board(n,Vector3(1.97,y+1.75,f[1]+.02),"↓   SERVICE   ↓",2.1,BLUE)
		for side in [-1,1]:
			var door=1 if y==3 else -36
			var branch=expanded and side==-1 and y!=6
			if branch:
				for span in [[f[1],door-2],[door+2,f[2]]]:
					D.block(n,Vector3(-5.8,y+2.5,(span[0]+span[1])*.5),Vector3(1.1,5.5,span[1]-span[0]),DARK,true)
				board(n,Vector3(-3.3,y+2.95,door-1.92),"←  CISTERN" if y==3 else "←  BELLS",3.1,BLUE)
			else:D.block(n,Vector3(5.8*side,y+2.5,mid),Vector3(1.1,5.5,length),DARK,true)
			var spans=[[f[1],door-2],[door+2,f[2]]] if branch else [[f[1],f[2]]]
			for span in spans:
				stone(n,Vector3(side*5.25,y,(span[0]+span[1])*.5),Vector3.LEFT*side,span[1]-span[0],5.,.27)
		stone(n,Vector3(0,y+4.7,f[1]),Vector3.DOWN,10.5,length-gap,.22,Vector3.BACK)
		if y>0:stone(n,Vector3(0,y+1.62,f[1]-1.83),Vector3.BACK,10.5,3.37,.26)
		for z in range(f[1]+1,f[2]-(2 if y<6 else 0),4):
			for side in [-1,1]:
				if expanded and side==-1 and y!=6 and abs(z-(1 if y==3 else -36))<2:continue
				D.block(n,Vector3(side*4.96,y+2.25,z),Vector3(.31,4.5,.32),D.WOOD)
				D.truss(n,Vector3(side*4.94,y+3,z),Vector3(side*3.4,y+4.35,z),.25)
			D.block(n,Vector3(0,y+4.36,z),Vector3(10.4,.31,.38),OCHRE)
			D.lamp(n,Vector3(-2,y+3.94,z),(z-f[1])%8==1)
			D.A._tube(n,.105,.105,4,BLUE,Vector3(4.2,y+3.4,z+.97),Vector3(PI/2,0,0))
			D.block(n,Vector3(4.2,y+3.87,z),Vector3(.08,.94,.08),D.IRON)
	for z in [12,-49]:D.block(n,Vector3(0,5,z),Vector3(12,12,.45),DARK,true)
	stone(n,Vector3(0,0,-48.77),Vector3.BACK,10.5,5.,.48)
	stone(n,Vector3(0,6,11.77),Vector3.FORWARD,10.5,5.,.1)
	stone(n,Vector3(-2.07,0,-31.64),Vector3.BACK,6.5,4.4,.12)
	for x in [-4.3,4.3]:
		D.lamp(n,Vector3(x,3.23,-47.7))
		D.truss(n,Vector3(x,3.48,-47.7),Vector3(x,4.64,-47.7),.05,D.IRON)
	rail(n,0,-17,27)
	# Maintenance plaques, rock chips, and shift tally beside the lunch station.
	for z in range(-44,-4,3):
		for side in [-1,1]:
			for i in 3:
				D.block(n,Vector3(side*(4.66+.17*sin(z+i)),.04,z+.42*i),Vector3(.31,.23,.46),[ROCK,D.IRON,"815d49"][i]).rotation=Vector3(.23,z,i)
	for i in 6:
		D.block(n,Vector3(-4.33+i*.11,1.57,-32.51),Vector3(.035,.43,.045),D.IVORY).rotation.z=-.13 if i!=4 else 1.3
	for i in 2:
		D.A._tube(n,.13,.13,.31,D.IVORY,Vector3(-1.23+i*.31,1.39,-33.89))
		D.A._tube(n,.14,.14,.05,RED,Vector3(-1.23+i*.31,1.55,-33.89))
	D.block(n,Vector3(3.07,2.12,-16.8),Vector3(.48,4.36,19.8),D.WOOD,true)
	for i in 19:D.block(n,Vector3(3.32,2.,-8-i),Vector3(.13,4.,.94),[ROCK,OCHRE,D.WOOD][i%3])
	board(n,Vector3(4.,2.97,-7.1),"PIPE   →",2.,BLUE)
	for z in [-7,-16,-25]:D.lamp(n,Vector3(4,2.4,z))
	D.block(n,Vector3(-3.5,.73,-13),Vector3(2.4,1.46,1.46),D.WOOD,true)
	D.block(n,Vector3(-4.1,2,-23),Vector3(2.2,4,2),ROCK,true)
	D.block(n,Vector3(-2.07,2,-32),Vector3(6.5,4.6,.72),ROCK,true)
	board(n,Vector3(-1.,2.28,-31.5),"LOCKER    →",3.5)
	D.block(n,Vector3(-2,2,-40),Vector3(6.6,4.7,1.2),DARK,true)
	D.block(n,Vector3(4.66,2,-40),Vector3(1.5,4.7,1.2),DARK,true)
	var seal=D.node(n,Vector3(2.62,0,-40))
	D.block(seal,Vector3(0,2,0),Vector3(2.8,4.6,1.3),ROCK,true)
	for i in 11:
		D.block(seal,Vector3(sin(i*2.37)*.89,i*.39,.5),Vector3(1.1,.93,.64),[OCHRE,ROCK][i%2]).rotation.z=i*.84
		D.truss(seal,Vector3(sin(i*4.)*.34,i*.4,1),Vector3(sin((i+1)*4.)*.34,(i+1)*.4,1),.088,D.GOLD)
	D.bake(seal)
	board(n,Vector3(2.61,3.87,-38.94),"SHIFT  6",2.)
	for i in 14:
		D.block(n,Vector3(2.81,1.95,-7.97-i*1.35),Vector3(.13,4.,.11),OCHRE)
	for z in [-11,-19,-25]:D.block(n,Vector3(2.75,1.2,z),Vector3(.07,.28,2.1),D.GOLD)
	var cage=D.node(n,Vector3(-2.1,4.4,-46.35))
	for y in [.06,2.99]:D.block(cage,Vector3.UP*y,Vector3(4,.12,3.65),D.IRON)
	for i in 11:D.block(cage,Vector3((i-5)*.38,1.5,-1.7),Vector3(.075,3,.08),D.GOLD)
	for side in [-1,1]:
		for z in [-1.7,1.7]:D.block(cage,Vector3(1.9*side,1.56,z),Vector3(.12,3,.12),D.GOLD)
		D.block(cage,Vector3(side,5,0),Vector3(.09,4,.09),DARK)
	D.bake(cage)
	board(n,Vector3(-2,3.72,-46),"CAGE  6   ↑",3.)
	var gun=D.node(n,Vector3(0,.05,-29.7))
	D.block(gun,Vector3.UP*.67,Vector3(.22,1.35,.24),D.IRON)
	for side in [-1,1]:D.truss(gun,Vector3.UP*.88,Vector3(side*.65,0,.35),.14)
	for i in 6:D.A._tube(gun,.065,.065,1.3,D.IRON,Vector3(.13*cos(i),1.36+.13*sin(i),.28),Vector3(PI/2,0,0))
	for z in [.76,0]:D.A._tube(gun,.21,.21,.15,D.GOLD,Vector3(0,1.36,z),Vector3(PI/2,0,0))
	D.bake(gun)
	var levers=[]
	for st in [[-2,-6,"CART"],[2.37,-28,"CUT FEED"],[-2.83,-34,"LOCKER"],[-.7,-34,"BENCH"],[4.3,-36.8,"3 TAPS"],[4,-43.5,"POINTS"],[.65,-46,"HOIST"]]:
		levers.append(station(n,Vector3(st[0],0,st[1]),st[2],BLUE if st[2]=="3 TAPS" else RED))
	D.bake(n)
	return {"gun":gun,"levers":levers,"seal":seal,"cage":cage,"cart":cart(n,Vector3(0,0,-8))}

# Follow the actual contour of the mountain rather than extruding another wall.
# This is cosmetic cover on the exposed seam. Never create it at a legacy shaft.
static func exposed_seam(yard,land):
	var origin=yard.global_position
	if land.ground_height(origin.x,origin.z-10.)-origin.y<6.:return
	var rocks=[[],[],[]]
	var ferns=[]
	var rng=RandomNumberGenerator.new()
	rng.seed=7370
	for flank in [-1.,1.]:
		for j in 10:
			var x=flank*(2.6+1.32*j)
			var samples=[]
			for i in 33:
				var z=-2.5-.5*i
				samples.append(Vector3(x,land.ground_height(origin.x+x,origin.z+z)-origin.y,z))
			# Stagger low broken debris, long bedding planes and a weathered lip.
			var bands=[.6,2.3,4.4,6.5,9.,10.8] if flank<0 else [1.,4.2,8.7]
			for band in bands:
				if rng.randf()<.17:continue
				var target=band+rng.randf_range(-.7,.6)
				var size=rng.randf_range(.85,1.32)
				for p in samples:
					if p.y<target:continue
					var kind=rng.randi_range(0,2)
					var basis=Basis.from_euler(Vector3(-.14,rng.randf_range(-.32,.31),.18))
					basis=basis.scaled(Vector3(1.62,1.08,.89)*size)
					var pose=Transform3D(basis,p+Vector3(0,-.16,.08))
					rocks[kind].append(pose)
					# Only the base of the cut is accessible from the yard.
					if p.y<2.3:
						var body=StaticBody3D.new()
						body.set_meta("impact_surface","stone")
						var collider=CollisionShape3D.new()
						var shape=ConvexPolygonShape3D.new()
						var points:PackedVector3Array=land.BOULDERS[kind].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
						shape.points=Transform3D(basis,Vector3.ZERO)*points
						collider.shape=shape
						body.add_child(collider)
						yard.add_child(body)
						body.position=pose.origin
					break
			if j<4:continue
			for i in 3:
				var spot=Vector2(x+rng.randf_range(-.56,.56),rng.randf_range(-5.,-2.6) if i else -17.)
				var at=Vector3(spot.x,land.ground_height(origin.x+spot.x,origin.z+spot.y)-origin.y-.18,spot.y)
				ferns.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.88,1.55)),at))
	for k in rocks.size():
		if rocks[k]:_seam_batch(yard,land.WORN[k],land.stone_material,rocks[k])
	_seam_batch(yard,preload("res://assets/models/nature/plants/fern_0.res"),land.foliage_material,ferns)

static func _seam_batch(yard,mesh,material,poses):
	var batch=MultiMeshInstance3D.new()
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=mesh
	mm.instance_count=poses.size()
	for i in poses.size():mm.set_instance_transform(i,poses[i])
	batch.multimesh=mm
	batch.material_override=material
	batch.visibility_range_end=165.
	yard.add_child(batch)
