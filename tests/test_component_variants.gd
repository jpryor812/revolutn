extends SceneTree
const Catalog=preload("res://scripts/build/piece_catalog.gd")
const Ships=preload("res://scripts/world/industrial_ships.gd")
var failures=0
func check(condition,what):
	if not condition:
		failures+=1
		push_error(str(what))
func _initialize():
	var seen={}
	var ghost=StandardMaterial3D.new()
	for row in 4:
		for d in Catalog.menu(row):
			if seen.has(d.id): continue
			seen[d.id]=true
			var root3d=Node3D.new()
			var pieces=Catalog.build_meshes(root3d,d)
			var preview=Catalog.build_meshes(root3d,d,ghost)
			check(pieces.size()>0 and pieces.size()==preview.size(),d.id)
			for p in pieces:
				check(p.mesh and p.mesh.get_surface_count()>0 and p.get_aabb().size.length()>0,d.id)
			for p in preview: check(p.material_override==ghost,d.id+" ghost")
			root3d.free()
	for id in ["freighter","liner"]:
		var mesh=Ships.model(id)
		var bounds=mesh.get_aabb()
		check(mesh==Ships.model(id) and mesh.get_surface_count()==1,id+" batching")
		check(absf(bounds.size.z-Ships.DIMENSIONS[id].z)<.4 and bounds.position.y<0,id+" size")
		var vertices=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for v in vertices:
			check(v.is_finite(),id+" vertex")
		print(id," vertices ",vertices.size(),"  triangles ",mesh.surface_get_array_index_len(0)/3)
	print("Catalog IDs ",seen.size()," failures ",failures)
	quit(failures)
