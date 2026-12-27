extends SceneTree
const Catalog=preload("res://scripts/build/piece_catalog.gd")
const Piece=preload("res://scripts/build/buildable.gd")
const Art=preload("res://scripts/town/town_art.gd")
const Weapons=preload("res://scripts/combat/weapon_models.gd")
var fails=0
func check(ok,label):
	if not ok:
		print("FAIL ",label)
		fails+=1
func _initialize():
	var material=StandardMaterial3D.new()
	for id in Catalog.Services:
		var def=Catalog.get_def(id)
		var piece=Piece.new()
		piece.setup(def)
		var ghost=Node3D.new()
		var parts=Catalog.build_meshes(ghost,def,material)
		check(parts.size()>0 and parts.size()<=3,id+" assembly count")
		check(parts.size()==piece._meshes.size(),id+" previews")
		for k in parts.size():
			var p=parts[k]
			check(p.mesh==piece._meshes[k].mesh and p.material_override==material,id+" reusable")
			check(p.mesh.get_surface_count() and p.get_aabb().size.y>0,id+" bounds")
		if id=="hand_peel": check(piece.rotor.get_child_count()==1 and piece.head.get_child_count()>=2,"Separate moving assemblies")
		piece.free()
		ghost.free()
	check(Art.mound_parts().front()[0].get_aabb().size.x>.5,"Mulched plot")
	for stage in 4: check(Art.plant_parts(stage).size()>0,"Crop stage %d"%stage)
	for gun in ["38_revolver","hunting_rifle"]:
		var model=Weapons.make(gun)
		check(model.find_child("muzzle",true,false)!=null,gun+" muzzle")
		model.free()
	print("Component checks ",Catalog.Services.size()," structures, four plants, two guns, ",fails," failures")
	quit(fails)
