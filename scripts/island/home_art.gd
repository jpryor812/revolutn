extends RefCounted
## Island carpentry. Build and preview use the same six pieces. A wall is
## authored facing +Z, then turned around the centre of the 2 × 2 site.
const Art=preload("res://scripts/town/town_art.gd")
const W=preload("res://scripts/build/workshop_art.gd")
const Batch=preload("res://scripts/build/component_mesh.gd")
const DECK=.16
const EDGE=2.24
const TOP=3.04
const SILL=1.16
const HEAD=2.40
const PITCH=.455
const RIDGE=4.21
const TURN={0:0.,1:0.,2:PI*.5,4:PI,8:-PI*.5,16:0.}
const SHUTTER="16645d"
const IVORY="fff0c9"
const TRIM="fff9e6"
const TIMBER="673929"
const SIDING=["f2bc6b","f5c678","efb968","f6c175","f4bf70"]
const TILE=["b64327","d65930","d96a3c","c45330","bc472e","d45c32"]

static func build(host:Node3D,color:Color,walls:int,roof:bool)->Vector3:
	piece(host,color,0)
	for bit in [1,2,4,8]:
		if walls&bit: piece(host,color,bit)
	if roof: piece(host,color,16)
	var bounds=AABB()
	for part in host.get_children():
		if part is MeshInstance3D: bounds=bounds.merge(part.transform*part.get_aabb())
	return bounds.size

static func piece(host:Node3D,color:Color,bit:int)->void:
	# All three window walls share one mould. Split the paint into a second
	# surface so the five companies also share the geometry.
	var key="island_home_"+{0:"deck",1:"entry",16:"roof"}.get(bit,"windows")
	if not Batch.cache.has(key):
		var wood=Node3D.new()
		var trim=Node3D.new()
		match bit:
			0: _floor(wood,trim)
			16: _roof(wood,trim)
			_: _wall(wood,trim,bit==1)
		Batch.store(key,wood)
		Batch.store(key+"_paint",trim)
	for p in Batch.install(host,key,null): p.rotation.y=TURN[bit]
	for p in Batch.install(host,key+"_paint",null):
		p.rotation.y=TURN[bit]
		p.material_override=Art.mat(color.to_html(false))

static func _floor(r,trim):
	# Flat sill all the way around so the player can enter from any open side.
	W.plank(r,0,.055,0,5.08,.11,5.08,TIMBER)
	for j in 20:
		var z=(j-9.5)*.25
		var seam=.44*float(j%7-3)
		for side in [-1.,1.]:
			var end=side*2.5
			var wood=["b76b39","c6824b","c57a42","cf8d4f","b97240"][(j*3+int(side)+1)%5]
			W.plank(r,(seam+end)*.5,.13,z,absf(end-seam)-.008,.06,.244,wood)
	for s in [-1,1]:
		W.plank(r,s*2.555,.08,0,.11,.16,5.22,W.OAK)
		W.plank(r,0,.08,s*2.555,5.,.16,.11,W.OAK)
		W.plank(trim,s*2.61,.105,0,.016,.05,5.2,TRIM)
		W.plank(trim,0,.105,s*2.61,5.2,.05,.016,TRIM)
		for t in [-1,1]:
			W.plank(r,s*2.42,.166,t*2.42,.22,.012,.22,W.INK)
			W.plank(r,s*2.42,.18,t*2.42,.076,.022,.076,W.BRASS,PI*.25)

# Each opening is a clear span. The same list cuts the planks and collision
# boxes, including the solid wall between the windows and the open doorway.
static func _openings(entry):
	if entry: return [[-1.54,.64,SILL],[0.,1.58,DECK],[1.54,.64,SILL]]
	return [[-1.04,1.02,SILL],[1.04,1.02,SILL]]

static func _panels(entry):
	var spans=[]
	var last=-EDGE
	for opening in _openings(entry):
		var x=opening[0]-opening[1]*.5
		spans.append([last,x,DECK,HEAD])
		last=x+opening[1]
		if opening[2]>DECK: spans.append([x,last,DECK,opening[2]])
	spans.append([last,EDGE,DECK,HEAD])
	spans.append([-EDGE,EDGE,HEAD,TOP])
	return spans

static func _wall(r,trim,entry):
	for span in _panels(entry):
		var x=(span[0]+span[1])*.5
		var width=span[1]-span[0]
		var height=span[3]-span[2]
		W.plank(r,x,span[2]+height*.5,EDGE,width,height,.134,W.OAK)
		var rows=roundi(height/.205)
		for j in rows:
			var y=span[2]+(j+.5)*height/rows
			W.plank(r,x,y,EDGE,width,height/rows-.009,.16,SIDING[roundi((y-DECK)*5.)%SIDING.size()])
	for s in [-1,1]:
		W.plank(r,2.155*s,1.60,EDGE,.17,2.88,.25,IVORY)
		W.plank(r,2.155*s,.36,EDGE,.195,.39,.26,TIMBER)
		W.plank(trim,2.155*s,2.72,EDGE,.19,.14,.26,TRIM)
		var start=.79 if entry else 0.
		W.plank(r,s*(2.06+start)*.5,.255,EDGE,2.06-start,.19,.205,TIMBER)
		W.plank(trim,s*(2.06+start)*.5,.375,EDGE,2.06-start,.05,.21,TRIM)
	for opening in _openings(entry):
		if opening[2]==DECK:
			for s in [-1,1]:
				W.plank(r,s*.865,1.28,EDGE,.15,2.24,.265,SHUTTER)
				W.plank(r,s*.81,1.28,EDGE+.145,.04,2.24,.045,IVORY)
			W.plank(r,0,2.485,EDGE,2.02,.17,.3,IVORY)
			W.plank(r,0,2.705,EDGE+.092,1.79,.238,.04,SHUTTER)
			for j in range(-4,5):
				W.plank(trim,j*.185,2.705,EDGE+.13,.113,.113,.045,TRIM,PI*.25)
		else:
			_window(r,trim,opening[0],opening[1])
	W.plank(r,0,2.96,EDGE,4.50,.16,.26,TIMBER)
	W.plank(trim,0,2.85,EDGE,4.45,.064,.24,TRIM)

static func _window(r,trim,x,w):
	var outside=EDGE+.14
	for s in [-1,1]:
		W.plank(r,x+s*(w*.5+.04),1.78,EDGE,.08,1.24,.25,IVORY)
		var leaf=.26 if w<1. else .375
		var at=x+s*(w*.5+.095+leaf*.5)
		W.plank(r,at,1.78,outside,leaf,1.22,.07,SHUTTER)
		for j in 9:
			W.plank(r,at,1.305+j*.118,outside+.045,leaf-.055,.082,.036,"349083").rotation.x=.3
		for y in [1.26,2.29]: W.plank(trim,at,y,outside+.05,leaf,.058,.045,TRIM)
	W.plank(r,x,SILL-.052,EDGE,w+.31,.104,.405,TRIM)
	W.plank(r,x,HEAD+.07,EDGE,w+.28,.14,.305,IVORY)
	# Window boxes sit clear of the opening.
	W.plank(r,x,.952,2.49,w+.12,.235,.26,"975437")
	W.plank(trim,x,1.068,2.49,w+.155,.055,.30,TRIM)
	for j in 5:
		var at=x+(j-2)*w*.19
		W.plank(r,at,1.145,2.54,.096,.20,.10,"458450",.8*sin(j*4.2))
		if j%2==0: W.plank(r,at,1.23,2.56,.11,.112,.1,"f15d58" if j else "ffd054",.45)

static func _roof(r,trim):
	# Exposed tie beams, gables, louvered vents and two runs of barrel tiles.
	for z in [-EDGE,0.,EDGE]:
		W.plank(r,0,3.,z,4.69,.16,.145,TIMBER)
		W.plank(r,0,3.57,z,.13,1.14,.15,TIMBER)
		for s in [-1,1]:
			W.bar(r,[s*1.57,3.,z],[s*.49,3.88,z],.105,W.OAK)
	for s in [-1,1]:
		var z=EDGE*s
		for j in 7:
			var y=3.10+j*.157
			W.plank(r,0,y,z,(RIDGE-y)*2./tan(PITCH),.161,.115,IVORY)
		W.pipe(r,0,3.495,z+s*.12,.305,.114,SHUTTER,1)
		W.rim(r,0,3.495,z+s*.18,.342,TRIM)
		for j in range(-2,3):
			W.plank(trim,0,3.495+j*.084,z+s*.182,.445-abs(j)*.055,.043,.032,TRIM)
		var pitch=-s*PITCH
		var y=RIDGE-1.323*tan(PITCH)
		W.plank(r,s*1.323,y,0,2.96,.128,5.39,TIMBER,pitch)
		for j in 7:
			var x=(j+.5)*.378
			for k in 5:
				W.plank(r,x*s,RIDGE-x*tan(PITCH)+.079,(k-2)*1.07,.438,.053,1.062,TILE[(3*j+5*k)%6],pitch)
		for j in range(-11,12):
			var axis=Vector3(0.,0.,pitch-s*PI*.5)
			Art._tube(r,.072,.063,2.97,TILE[(j+12)%6],Vector3(s*1.327,y+.12,j*.235),axis,8)
		for t in [-1,1]:
			W.plank(r,s*1.323,y-.037,t*2.692,2.965,.19,.099,TRIM,pitch)
			W.plank(trim,s*1.323,y-.04,t*2.745,2.965,.076,.025,TRIM,pitch)
		W.plank(r,s*2.625,2.84,0,.10,.158,5.39,IVORY)
	for j in range(-5,6):
		W.pipe(r,0,RIDGE+.105,j*.49,.14,.495,TILE[(j+6)%6],1)

static func _box(site:StaticBody3D,at:Vector3,size:Vector3):
	var shape=CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=size
	shape.position=at
	site.add_child(shape)
	return shape

static func collisions(site:StaticBody3D,walls:int,roof:bool,entry=1)->void:
	_box(site,Vector3.UP*(DECK*.5),Vector3(5.2,DECK,5.2))
	for bit in [1,2,4,8]:
		if not (walls&bit): continue
		for span in _panels(bit==entry):
			var center=Vector3((span[0]+span[1])*.5,(span[2]+span[3])*.5,EDGE)
			var size=Vector3(span[1]-span[0],span[3]-span[2],.18)
			if bit in [2,8]: size=Vector3(size.z,size.y,size.x)
			_box(site,center.rotated(Vector3.UP,TURN[bit]),size)
	if roof:
		for s in [-1,1]:
			var at=Vector3(s*1.29,RIDGE-1.29*tan(PITCH),0)
			_box(site,at,Vector3(2.86,.2,5.39)).rotation.z=-s*PITCH

# A passage spans the join between two decks. Its open middle and side
# panels have matching collision so long houses are walkable end to end.
static func passage(host,site,side,y,covered):
	var joint=Node3D.new()
	host.add_child(joint)
	var a=TURN[side]
	joint.rotation.y=a
	joint.position.y=y
	W.plank(joint,0,.08,2.65,4.54,.16,.72,TIMBER)
	if covered: W.plank(joint,0,3.,2.65,4.68,.13,.78,TILE[2])
	for s in [-1,1]:
		W.plank(joint,s*EDGE,1.56,2.64,.14,2.96,.76,IVORY)
		_box(site,Vector3(s*EDGE,1.56+y,2.64).rotated(Vector3.UP,a),Vector3(.14,2.96,.76)).rotation.y=a
	_box(site,Vector3(0,.08+y,2.66).rotated(Vector3.UP,a),Vector3(4.54,.16,.72)).rotation.y=a

static func levels(site,land,f,b,color):
	var floors=b.get("stories",0)
	for j in range(floors+1):
		var y=j*TOP
		var part=Node3D.new()
		site.add_child(part)
		part.position.y=y
		var mask=land.local_mask(land.links(f,b,j),b.rot)
		var bits=31 if j<floors else b.get("parts",31)
		var roof=j==floors and bool(bits&16)
		var walls=(bits&15)&~mask
		# Enclosing yesterday's front door with a new room must not
		# strand the whole building behind solid exterior walls.
		var entry=1 if j==0 else 0
		if j==0 and mask&1 and walls: entry=walls&-walls
		piece(part,color,0)
		for bit in [1,2,4,8]:
			if mask&bit:
				passage(part,site,bit,0.,bool(bits&16))
				# The visual inherits its parent height, the collision does not.
				for k in range(1,4): site.get_child(-k).position.y+=y
			elif walls&bit:
				var style=1 if bit==entry else (2 if bit==1 else bit)
				if style==bit:
					piece(part,color,bit)
				else:
					var panel=Node3D.new()
					part.add_child(panel)
					piece(panel,color,style)
					panel.rotation.y=TURN[bit]-TURN[style]
		if roof: piece(part,color,16)
		var first=site.get_child_count()
		collisions(site,walls,roof,entry)
		for k in range(first,site.get_child_count()): site.get_child(k).position.y+=y
		if j<floors:
			for s in [-1,1]: W.plank(part,s*.38,1.58,-1.5,.08,2.9,.1,TIMBER)
			for r in 10: W.plank(part,0,.32+.28*r,-1.49,.8,.068,.11,W.OAK)
	return Vector3(5.4,TOP*floors+(4.4 if b.get("parts",31)&16 else TOP),5.4)
