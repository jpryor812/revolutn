extends RefCounted
## Bake painted construction pieces once. A service keeps one instance per
## moving assembly and up to two surfaces for timber/plaster and metal.
const HARD=["243845","66787c","293743","293947","354950","364a52","35464f","293b45","526065","809599","9fbdba","436f71","d99e37","d7a341","ebba5f","be8238","af663c","d8e6df","657d82","4d686c","487b82"]
static var cache={}
static var finishes={}

static func finish(metal):
	if not finishes.has(metal):
		var m=StandardMaterial3D.new()
		m.vertex_color_use_as_albedo=true
		m.vertex_color_is_srgb=true
		m.roughness=.42 if metal else .82
		m.metallic=.42 if metal else .0
		finishes[metal]=m
	return finishes[metal]

static func bake(parts):
	var mesh=ArrayMesh.new()
	for metal in [false,true]:
		var vertices=PackedVector3Array()
		var normals=PackedVector3Array()
		var colors=PackedColorArray()
		var indices=PackedInt32Array()
		for part in parts:
			var mat=part.material_override
			var tint=mat.albedo_color if mat is StandardMaterial3D else Color("ffce35")
			if (tint.to_html(false) in HARD)!=metal: continue
			var xf=part.transform
			var normal=xf.basis.inverse().transposed()
			for surface in part.mesh.get_surface_count():
				var data=part.mesh.surface_get_arrays(surface)
				var pts=data[Mesh.ARRAY_VERTEX]
				var ns=data[Mesh.ARRAY_NORMAL]
				var ids=data[Mesh.ARRAY_INDEX]
				var start=vertices.size()
				vertices.append_array(xf*pts)
				for i in pts.size():
					var n=(normal*ns[i]).normalized() if ns!=null else Vector3.UP
					normals.append(n)
					# Warmer sunlit edges and contact shade at feet.
					var light=clampf(.86+.13*n.y+.11*minf(1.,vertices[start+i].y*2.),.72,1.07)
					colors.append(Color(minf(1.,tint.r*light),minf(1.,tint.g*light),minf(1.,tint.b*light),1.))
				if ids==null:
					for i in pts.size(): indices.append(start+i)
				else:
					for i in ids: indices.append(start+i)
		if not vertices: continue
		var arrays=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=vertices
		arrays[Mesh.ARRAY_NORMAL]=normals
		arrays[Mesh.ARRAY_COLOR]=colors
		arrays[Mesh.ARRAY_INDEX]=indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		mesh.surface_set_material(mesh.get_surface_count()-1,finish(metal))
	return mesh

static func store(id,root):
	var groups={}
	var moving=id in ["auto_peel","hand_peel","mortar"]
	for piece in root.get_children():
		var key="Housing"
		if moving and (piece.get_index()==0 or piece.has_meta("foot")): key="Base"
		elif piece.has_meta("rotor"): key="Rotor"
		if not groups.has(key): groups[key]=[]
		groups[key].append(piece)
	cache[id]={}
	for group in groups: cache[id][group]=bake(groups[group])
	root.free()

static func install(host,id,ghost)->Array:
	var out=[]
	for group in cache[id]:
		var part=MeshInstance3D.new()
		part.name=id.capitalize().replace(" ","")+group
		part.mesh=cache[id][group]
		if group=="Rotor": part.set_meta("rotor",true)
		if ghost:
			part.material_override=ghost
			part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(part)
		out.append(part)
	return out
