extends "res://scripts/build/workshop_art.gd"
## Platanera's public spaces. These batches use the full estate plot in
## metres. Props are shared village meshes, added by land_houses.
const Batch=preload("res://scripts/build/component_mesh.gd")
const CHALK="fffbe0"
const CORAL="dc4c32"
const TEAL="138d83"
static var surfaces={}

static func surface(host,kind):
	if not surfaces.has(kind):
		var plane=PlaneMesh.new()
		plane.size=Vector2(16.7,10.47) if kind=="field" else Vector2(9.4,7.32)
		var mat=ShaderMaterial.new()
		mat.shader=preload("res://scripts/hq/estate_recreation.gdshader")
		mat.set_shader_parameter("grass",preload("res://assets/textures/terrain/village_grass.jpg"))
		mat.set_shader_parameter("water",kind=="pool")
		plane.material=mat
		surfaces[kind]=plane
	var piece=MeshInstance3D.new()
	piece.mesh=surfaces[kind]
	piece.position.y=.083 if kind=="field" else .283
	host.add_child(piece)


static func make(host,kit,kind):
	var key="estate_detail_"+kind
	if not Batch.cache.has(key):
		var r=Node3D.new()
		match kind:
			"field":pitch(r)
			"park":garden(r)
			"pool":deck(r)
			"packing":packing(r)
		Batch.store(key,r)
	Batch.install(host,key,null)
	if kind in ["field","pool"]:surface(host,kind)
	match kind:
		"field":
			kit.prop(host,"lamp",Vector3(-8.65,.06,-6.54),1.16)
			kit.prop(host,"lamp",Vector3(8.65,.06,-6.54),1.16,PI)
			for side in [-1,1]:
				kit.prop(host,"bench",Vector3(4.9*side,.07,6.54),1.14,PI)
				kit.prop(host,"bunting",Vector3(4.7*side,2.89,-5.12),1.15)
		"park":
			kit.prop(host,"bandstand",Vector3(0,.19,-1.32),.94)
			for side in [-1,1]:
				kit.prop(host,"flowerbed",Vector3(side*3.03,.12,2.92),.94)
				kit.prop(host,"bench",Vector3(side*3.86,.12,.15),1.,-side*PI*.5)
				kit.prop(host,"lamp",Vector3(side*1.39,.14,4.13),.91,PI if side==1 else 0.)
				kit.prop(host,"pot",Vector3(side*1.08,.16,1.33),.73)
				kit.prop(host,"bunting",Vector3(3.04*side,2.79,-1.25),.61)
		"pool":
			kit.prop(host,"pot",Vector3(-5.41,.07,3.56))
			kit.prop(host,"pot",Vector3(5.41,.07,-3.56))
		"packing":
			kit.prop(host,"scales",Vector3(0,.08,-2.89),.87)
			kit.prop(host,"trolley",Vector3(-4.98,.06,1.36),1.,.54)
			kit.prop(host,"crate_stack_b",Vector3(3.1,.09,2.4))
			kit.prop(host,"crate_stack_a",Vector3(4.96,.09,1.1),.94,PI*.5)
			kit.prop(host,"coffee_sacks",Vector3(-3.2,.08,2.39))
			kit.prop(host,"cart",Vector3(.08,.11,3.26),.94,.18)

# Alternating paint on the pavilion and shelters is visible even at icon scale.
static func awning(r,x,z,width,depth,height,tint):
	var slices=11
	for side in [-1,1]:
		for end in [-1,1]:
			var px=x+side*(width*.5-.2)
			var pz=z+end*(depth*.5-.21)
			var top=height-end*.15
			plank(r,px,top*.5,pz,.125,top,.125,GREEN)
			plank(r,px,.27,pz,.21,.48,.21,CREAM)
			bar(r,[px,top-.63,pz],[px-side*.46,top-.14,pz],.086,SAND)
		plank(r,x,height-.16-side*.15,z+side*(depth*.5-.21),width-.18,.13,.13,DARK)
	for j in slices:
		var xx=x+width*((j+.5)/slices-.5)
		var dye=tint if j%2==0 else CREAM
		var cloth=plank(r,xx,height,z,width/slices,.09,depth,dye)
		cloth.rotation.x=atan(.32/depth)
		plank(r,xx,height-.23,z+depth*.5-.026,width/slices,.22,.067,dye)
		pipe(r,xx,height-.32,z+depth*.5-.026,.082,width/slices,dye,2)

static func pitch(r):
	# Whitewash on alternating lengths of cut grass. Keep room for the
	# two team benches and space for the nets behind both goal lines.
	var mid=0.
	for s in [-1,1]:
		plank(r,0,.095,mid+s*4.96,16.02,.022,.088,CHALK)
		plank(r,s*7.97,.095,mid,.088,.022,10.,CHALK)
		goal(r,s,mid)
		for area in [[2.37,2.92],[.93,1.85]]:
			plank(r,s*(7.97-area[0]),.095,mid,.08,.022,area[1]*2.,CHALK)
			for edge in [-1,1]:
				plank(r,s*(7.97-area[0]*.5),.095,mid+area[1]*edge,area[0],.022,.08,CHALK)
		pipe(r,s*6.28,.102,mid,.095,.02,CHALK)
		for end in [-1,1]:
			var z=mid+end*5.1
			pipe(r,s*8.12,.79,z,.037,1.44,CREAM)
			plank(r,s*8.35,1.31,z,.46,.32,.052,RED if s==end else BRASS)
		var color=CORAL if s==-1 else TEAL
		awning(r,4.7*s,-6.18,5.21,2.08,3.13,color)
		for row in 3:
			var z=-5.46-.54*row
			var height=.54+.36*row
			for j in 2:plank(r,s*4.7,height,z-.19*j,4.52,.11,.175,HONEY if j else SAND)
			for i in 4:plank(r,s*4.7+(i-1.5)*1.31,height*.5,z-.11,.12,height,.31,DARK)
			plank(r,4.7*s,height-.11,z+.08,4.53,.19,.058,color)
		for j in 4:
			var x=s*(3.14+1.11*j)
			plank(r,x,1.48,-6.91,1.03,.43,.09,HONEY)
			plank(r,x,1.87,-6.91,1.03,.24,.09,SAND)
		# A timber barrier and break at the halfway line for spectators.
		for edge in [-1,1]:
			for y in [.39,.75]:plank(r,s*5.38,y,edge*7.18,8.58,.083,.082,GREEN)
			for j in 6:
				plank(r,s*(1.12+j*1.69),.51,edge*7.18,.11,.95,.11,OAK)
				plank(r,s*(1.12+j*1.69),1.,edge*7.18,.15,.08,.15,CREAM)
	plank(r,0,.094,mid,.083,.02,9.88,CHALK)
	for j in 32:
		var angle=TAU*j/32
		plank(r,1.37*sin(angle),.099,mid+1.37*cos(angle),.278,.024,.087,CHALK).rotation.y=angle
	pipe(r,0,.11,mid,.115,.023,CHALK)
	ball(r)

static func goal(r,s,z):
	for t in [-1,1]:
		pipe(r,8.*s,.94,z+t*1.39,.071,1.78,CHALK)
		bar(r,[s*8.,1.82,z+t*1.39],[s*9.24,.11,z+t*1.39],.054,STEEL)
		plank(r,s*8.62,.13,z+t*1.39,1.29,.064,.058,CREAM)
		for j in range(1,6):
			var h=j*.28
			plank(r,s*(8.62-h*.36),h+.11,z+t*1.39,1.24-h*.72,.022,.022,CREAM)
	pipe(r,s*8.,1.81,z,.072,2.93,CHALK,1)
	for j in 13:
		var at=z+(j-6)*.23
		bar(r,[s*8.,1.78,at],[s*9.24,.11,at],.024,CHALK)
	for j in 7:plank(r,s*(9.24-.206*j),.11+.278*j,z,.024,.024,2.79,CHALK)

static func palm(r,x,z,height):
	for i in 9:
		A._tube(r,.2-i*.009,.17-i*.009,height/9.+.04,"a2643c" if i%2 else "895133",Vector3(x,height*(i+.5)/9.,z))
	for j in 11:
		var angle=j*TAU/11.+x
		var slope=.22 if j%2 else -.22
		var end=Vector3(x,height,z)
		for k in 3:
			var bend=slope+.43-.41*k
			var tip=end+Vector3(sin(angle)*cos(bend),sin(bend),cos(angle)*cos(bend))*.45
			var leaf=A._tube(r,[.095,.23,.16][k],[.23,.16,.01][k],.53,["216742","388f45","66a847","498138"][j%4],(tip+end)*.5,Vector3(PI*.5-bend,angle,0.),6)
			leaf.scale.z=.28
			end=tip
	for i in 3:crown(r,x+.17*cos(i*2.),height-.13,z+.17*sin(i*2.),.127,HONEY)

static func garden(r):
	# Hand-laid sandstone promenade and planting pockets.
	for axis in 2:
		for i in 15:
			for j in 3:
				if axis==1 and abs(i-7)<2:continue
				var x=(i-7)*.65
				var z=(j-1)*.64
				plank(r,x if axis else z,.098,z if axis else x,.637,.095,.625,["d0a572","deaa77","ddbc8e"][(i*13+j)%3])
	for i in 24:
		var a=TAU*i/24
		plank(r,2.63*sin(a),.137,-1.32+2.63*cos(a),.675,.1,.42,"ca7446" if i%2 else "fff1bd").rotation.y=a
	for side in [-1,1]:
		palm(r,side*3.48,-3.42,4.24 if side==-1 else 3.53)
		for end in [-1,1]:
			var x=side*3.
			var z=end*4.54
			plank(r,x,.21,z,3.58,.28,.31,"b45b3e")
			plank(r,x,.38,z,3.61,.104,.35,CREAM)
			# Layer clipped foliage and clusters of hibiscus along the low wall.
			for i in 11:
				var xx=x+(i-5)*.298
				var height=.62+.04*cos(i*2.+end)
				crown(r,xx,height,z,.248,["206746","478839","4c983d"][i%3])
				for j in 3:
					var dx=.126*sin(j*2.+i)
					var petal=[CORAL,"ffb337","ee4987","ffd79b"][i%4]
					var y=height+.136+.08*cos(j*2.+i)
					crown(r,xx+dx,y,z+end*(.16-.044*j),.069,petal)
		for j in 2:
			plank(r,4.61*side,.27,(j*2-1)*2.87,.21,.32,3.39,CREAM)
		pipe(r,4.27*side,1.51,-1.25,.067,2.89,DARK)
		pipe(r,4.27*side,2.96,-1.25,.108,.12,BRASS)

static func deck(r):
	# Canvas parasols shade the poolside loungers at opposite corners.
	for s in [-1,1]:
		var x=5.28*s
		var z=s*3.64
		pipe(r,x,1.27,z,.05,2.43,CREAM)
		A._tube(r,.788,.085,.47,CORAL,Vector3(x,2.41,z))
		pipe(r,x,2.67,z,.072,.095,BRASS)
		for i in 8:
			var a=TAU*i/8.
			bar(r,[x,2.68,z],[x+.785*cos(a),2.19,z+.785*sin(a)],.04,CREAM)
		for i in 3:
			var zz=(i-1)*2.12
			for j in 5:plank(r,5.43*s+(j-2)*.132,.38,zz,.121,.087,1.62,CREAM if j%2 else TEAL)
			for j in [-1,1]:plank(r,5.43*s,.24,zz+.6*j,.59,.32,.11,OAK)

static func packing(r):
	for side in [-1,1]:
		var x=2.51*side
		awning(r,x,-.41,4.39,3.24,2.79,TEAL if side==-1 else CORAL)
		for j in 7:plank(r,x,.98,-.41+(j-3)*.196,3.54,.12,.184,HONEY if j%2 else SAND)
		for leg in [-1,1]:
			for end in [-1,1]:plank(r,x+leg*1.54,.52,-.41+end*.54,.14,.97,.14,DARK)
		for j in 3:
			var xx=x+(j-1)*1.06
			packing_case(r,xx,1.04,-.36,.97)
			for fruit in 5:
				var banana=A._tube(r,.079,.056,.54,"f8c83b",Vector3(xx+(fruit-2)*.14,1.69,-.36))
				banana.rotation.x=PI*.45+.11*sin(fruit)
