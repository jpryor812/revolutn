extends SceneTree
const Site=preload("res://scripts/island/site_art.gd")
var land=preload("res://scripts/island/land.gd").new()
var errors=0

class Host extends Node3D:
	var g

func check(ok,label):
	if not ok:
		print("FAIL ",label)
		errors+=1

func _initialize():
	run.call_deferred()

func bounds(node):
	var result=AABB()
	for part in node.find_children("*","MeshInstance3D",true,false):
		var xf=node.global_transform.affine_inverse()*part.global_transform
		var box=xf*part.get_aabb()
		result=result.merge(box) if result.has_volume() else box
	return result

func run():
	land.setup(self)
	var host=Host.new()
	host.g=self
	root.add_child(host)
	var firm={"id":2,"color":Color("56cef0")}
	var tint=StandardMaterial3D.new()
	for key in land.specs:
		var s=land.specs[key]
		var b={"id":1,"key":key,"x":2,"z":4,"w":s.w,"h":s.h,"rot":1,"hp":s.hp,"max_hp":s.hp}
		var built=Site.create(host,firm,b)
		var visual=bounds(built)
		check(visual.has_volume() and absf(visual.position.y)<.1,key+" grounded model")
		check(visual.size.x<=s.w*land.CELL+.01 and visual.size.z<=s.h*land.CELL+.01,key+" fits plot")
		check(built.position.is_equal_approx(land.point(firm,b)) and built.basis.is_equal_approx(Basis(Vector3.UP,land.yaw(firm.id)+PI*.5)),key+" company rotation")
		var shapes=built.find_children("*","CollisionShape3D",true,false)
		check(shapes.is_empty()==(key in ["road","dirt","park"]),key+" walkable ground")
		for shape in shapes:
			var size=shape.shape.size
			# The two roof slopes rotate their collision boxes around the ridge.
			var local_box=shape.transform*AABB(-size*.5,size)
			check(size.x>0 and size.y>0 and size.z>0 and visual.grow(.01).encloses(local_box),key+" collision within model")
			if key=="wall": check(size.is_equal_approx(visual.size),"Continuous full height barricade")
		var ghost=Node3D.new()
		host.add_child(ghost)
		Site.model(key,s,ghost,tint)
		check(bounds(ghost).size.is_equal_approx(visual.size),key+" identical preview size")
		for part in ghost.find_children("*","GeometryInstance3D",true,false):
			check(part.material_override==tint and not part.cast_shadow,key+" preview tint")
		if key in land.STORE_TYPES or key=="tower":
			var band=built.get_child(0).get_node("CompanyTrim")
			check(band.material_override.albedo_color.is_equal_approx(firm.color),key+" company paint")
			check(band.mesh==ghost.get_child(0).get_node("CompanyTrim").mesh,key+" shared trim geometry")
		b.hp=0
		var ruin=Site.create(host,firm,b)
		check(ruin.find_children("*","CollisionShape3D",true,false).is_empty(),key+" disabled building clears collision")
		ruin.free()
		ghost.free()
		built.free()
	host.free()
	print("Site errors ",errors)
	quit(errors)
