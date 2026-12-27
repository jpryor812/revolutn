extends RefCounted
## Each trade occupies the same strip beside the loading doors. The central
## aisle, trolley, and foot of the ramp stay clear at full production.
const D=preload("res://scripts/town/district_art.gd")
const VL=preload("res://scripts/world/village_layout.gd")
const Bake=preload("res://scripts/build/component_mesh.gd")

# Only retain mesh resources when streaming a post out of view.
static var structures={}
static var goods={}

static func build(root,i,paint,unit):
	var yard=D.node(root,VL.at(Vector2(17.5,47.3)))
	yard.name="FreightYard"
	if not structures.has(i):
		structures[i]=structure(i,paint)
		goods[i]=sample(i,paint)
	var stand=MeshInstance3D.new()
	stand.mesh=structures[i]
	stand.visibility_range_end=110.
	yard.add_child(stand)
	D.hit(yard,Vector3(0,.07,0),Vector3(3.55,.18,3.16))
	for x in [-1.68,1.68]:
		D.hit(yard,Vector3(x,1.45,1.3),Vector3(.14,3.,.14))
		if i==3:D.hit(yard,Vector3(x,1.24,-1.3),Vector3(.12,2.6,.12))
	var face=Vector3(0,2.41,-1.7) if i==3 else Vector3(0,2.56,1.2)
	var title=D.signpost(yard,unit,face,.0055,30.)
	title.rotation.y=PI
	# Only the instance count changes when the simulated business grows.
	var cargo=MultiMeshInstance3D.new()
	var batch=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.mesh=goods[i]
	batch.instance_count=9
	for j in 9:
		batch.set_instance_transform(j,Transform3D(Basis.IDENTITY,Vector3((j%3-1)*1.08,.163,(floori(j/3.)-1)*1.035)))
	cargo.multimesh=batch
	cargo.visibility_range_end=85.
	yard.add_child(cargo)
	return batch

static func structure(i,paint):
	var yard=Node3D.new()
	for j in 7:
		D.block(yard,Vector3(0,.083,(j-3)*.46),Vector3(3.55,.16,.445),"b67a45" if j%2 else D.WOOD)
	for x in [-1.68,1.68]:
		D.block(yard,Vector3(x,1.45,1.3),Vector3(.14,3.,.14),D.WOOD)
		D.block(yard,Vector3(x,2.89,1.3),Vector3(.21,.24,.21),D.GOLD)
	D.block(yard,Vector3(0,2.56,1.3),Vector3(3.62,.49,.16),paint)
	D.block(yard,Vector3(0,2.29,1.3),Vector3(3.7,.065,.19),D.IVORY)
	match i:
		1:
			# Cargo tackle and a lifebuoy hanging on the crossbar.
			D.truss(yard,Vector3(1.34,2.3,1.3),Vector3(1.34,2.1,1.17),.055,D.GOLD)
			D.C.float_ring(yard,Vector3(1.34,1.75,1.17))
			D.truss(yard,Vector3(-1.68,2.,1.3),Vector3(-1.68,2.85,-.55),.13)
			D.block(yard,Vector3(-1.68,2.87,.23),Vector3(.15,.15,2.44),D.WOOD)
			D.truss(yard,Vector3(-1.68,2.87,-.81),Vector3(-1.68,1.5,-.81),.042,D.IRON)
			D.C.ring(yard,Vector3(-1.68,1.4,-.81),.15,D.IRON)
		2:
			# A semaphore and the surveyor's alternating half-metre marks.
			# A brass survey level still stands here before the first partner signs.
			var pivot=Vector3(2.41,1.32,.3)
			for j in 3:
				var a=j*TAU/3.
				D.truss(yard,pivot,Vector3(2.41+.48*cos(a),-.03,.3+.48*sin(a)),.063,D.WOOD)
			D.A._tube(yard,.19,.19,.13,D.GOLD,pivot)
			D.A._tube(yard,.067,.067,.21,D.IRON,pivot+Vector3.UP*.13)
			D.A._tube(yard,.088,.12,.59,D.GOLD,pivot+Vector3.UP*.24,Vector3(PI/2,0,0))
			D.A._tube(yard,.084,.084,.06,D.IRON,pivot+Vector3(0,.24,-.31),Vector3(PI/2,0,0))
			for j in 8:
				D.block(yard,Vector3(1.68,.25+j*.5,1.16),Vector3(.135,.5,.16),D.IVORY if j%2 else paint)
			D.block(yard,Vector3(1.04,4.05,1.04),Vector3(1.64,.33,.12),"c54835").rotation.z=-.42
			D.block(yard,Vector3(.57,4.26,1.04),Vector3(.21,.34,.13),D.IVORY).rotation.z=-.42
			D.A._tube(yard,.2,.2,.2,D.GOLD,Vector3(1.68,3.76,.99),Vector3(PI/2,0,0))
		3:
			# Sloped nursery shade with a striped valance.
			for x in [-1.68,1.68]:
				D.block(yard,Vector3(x,1.24,-1.3),Vector3(.12,2.6,.12),D.WOOD)
			D.block(yard,Vector3(0,2.41,-1.64),Vector3(1.78,.37,.09),paint)
			for j in 9:
				var stripe=paint if j%2==0 else D.IVORY
				D.block(yard,Vector3((j-4)*.43,2.77,0),Vector3(.43,.07,3.23),stripe).rotation.x=-.16
				D.block(yard,Vector3((j-4)*.43,2.41,-1.58),Vector3(.43,.23,.07),stripe)
	var mesh=Bake.bake(yard.get_children())
	yard.free()
	return mesh

static func sample(i,paint):
	var box=Node3D.new()
	match i:
		1:
			var full=D.C.crate(box,Vector3.ZERO)
			for side in [-1,1]:
				D.block(full,Vector3(0,.32,side*.46),Vector3(.51,.24,.045),paint)
				D.block(full,Vector3(0,.32,side*.49),Vector3(.13,.13,.02),D.IVORY).rotation.z=PI/4
			box.remove_child(full)
			box.free()
			box=full
		2:
			for k in 3:
				D.block(box,Vector3(0,.1+k*.2,0),Vector3(.98,.2,.78),"995d35" if k%2 else "bc8350")
			for x in [-.32,.32]:
				D.block(box,Vector3(x,.32,0),Vector3(.088,.64,.8),paint)
			for z in [-.22,.22]:
				D.block(box,Vector3(0,.72,z),Vector3(1,.2,.09),D.IRON)
				D.block(box,Vector3(0,.84,z),Vector3(1,.06,.16),"809599")
		3:
			D.A._tube(box,.24,.36,.52,"b95c39",Vector3.UP*.26)
			D.A._tube(box,.39,.39,.1,paint,Vector3.UP*.49)
			D.A._tube(box,.33,.33,.03,"513120",Vector3.UP*.55)
			for j in 5:
				var angle=j*2.4
				var tip=Vector3(.36*sin(angle),.84+.064*j,.36*cos(angle))
				var leaf=D.A._tube(box,.09,.012,tip.distance_to(Vector3.UP*.56),"92bf43" if j%2 else "42854a",tip.lerp(Vector3.UP*.56,.5),Vector3.ZERO,6)
				leaf.quaternion=Quaternion(Vector3.UP,(tip-Vector3.UP*.56).normalized())
	var mesh=Bake.bake(box.get_children())
	box.free()
	return mesh
