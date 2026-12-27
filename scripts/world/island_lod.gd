extends Node3D
## Group sixteen adjacent 64 m heightfields into one distant mesh. Reuse
## samples of the real terrain. The physics heightfields remain authoritative
## for remote battles, returning carts and navigation, even under a map camera.
const GROUP=256.
var tiles={}
var last=Vector2.INF

func record(tile,origin,res,arrays,corner):
	var key=Vector2i(((origin-corner)/GROUP).floor())
	if not tiles.has(key):
		tiles[key]={"detail":[],"center":corner+(Vector2(key)+Vector2(.5,.5))*GROUP,
			"active":true,"v":PackedVector3Array(),"n":PackedVector3Array(),"c":PackedColorArray(),"idx":PackedInt32Array()}
	var batch=tiles[key]
	batch.detail.append(tile)
	var v:PackedVector3Array=batch.v
	var n:PackedVector3Array=batch.n
	var c:PackedColorArray=batch.c
	var idx:PackedInt32Array=batch.idx
	var step=int(res/8)
	for j in range(-1,10):
		for i in range(-1,10):
			var source=(1+step*clampi(j,0,8))*(res+3)+1+step*clampi(i,0,8)
			var pos=tile.position+arrays[Mesh.ARRAY_VERTEX][source]
			if i==-1 or j==-1 or i==9 or j==9:pos.y-=9.
			var k=v.size()
			v.append(pos)
			n.append(arrays[Mesh.ARRAY_NORMAL][source])
			c.append(arrays[Mesh.ARRAY_COLOR][source])
			if j>=0 and i>=0:idx.append_array(PackedInt32Array([k-12,k-11,k-1,k-11,k,k-1]))
	batch.v=v
	batch.n=n
	batch.c=c
	batch.idx=idx

func finish(material):
	for batch in tiles.values():
		var data=[]
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX]=batch.v
		data[Mesh.ARRAY_NORMAL]=batch.n
		data[Mesh.ARRAY_COLOR]=batch.c
		data[Mesh.ARRAY_INDEX]=batch.idx
		var uv=PackedVector2Array()
		uv.resize(batch.v.size())
		uv.fill(Vector2(90,90))
		data[Mesh.ARRAY_TEX_UV2]=uv
		for k in ["v","n","c","idx"]:batch.erase(k)
		var mi=MeshInstance3D.new()
		mi.mesh=ArrayMesh.new()
		mi.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
		mi.material_override=material
		mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.hide()
		add_child(mi)
		batch.proxy=mi
	update_tiles(Vector2.ZERO)

func update_tiles(at):
	if at.distance_squared_to(last)<144.:return
	last=at
	for batch in tiles.values():
		var nearby=batch.center.distance_to(at)<(675. if batch.active else 605.)
		if nearby==batch.active:continue
		batch.proxy.visible=not nearby
		for part in batch.detail:part.visible=nearby
		batch.active=nearby

func _process(_dt):
	var cam=get_viewport().get_camera_3d()
	if cam:update_tiles(Vector2(cam.global_position.x,cam.global_position.z))
