extends RefCounted
## Visual detail for the campaign map. Neither the skyline nor the worn earth
## around structures contributes to the playable height field.
const Site=preload("res://scripts/hq/catalog.gd")
var width:int
var origin:Vector2
var wear:ImageTexture
var previous=[]
var previous_clearing=-1

func _init(nw:Vector2,span:int):
	origin=nw
	width=span+1
	wear=ImageTexture.create_from_image(Image.create_empty(width,width,false,Image.FORMAT_R8))

func update_yards(buildings:Array,gardens:Array,disabled:Transform3D,cleared:Dictionary={}):
	var footprints=[]
	for b in buildings:
		var size=Site.size_of(b)
		footprints.append(Rect2(Vector2(b.x,b.z)-size*.5,size))
	# Construction progress and damage don't move a footprint.
	if footprints==previous and previous_clearing==hash(cleared):return
	previous_clearing=hash(cleared)
	previous=footprints
	var pixels=PackedByteArray()
	pixels.resize(width*width)
	for box in footprints:
		var center=box.get_center()-origin
		var half_size=box.size*.5
		var bounds=Rect2i(box.position-origin,box.size).grow(4).intersection(Rect2i(0,0,width,width))
		for j in range(bounds.position.y,bounds.end.y):
			var dy=maxf(0.,absf(j-center.y)-half_size.y)
			for i in range(bounds.position.x,bounds.end.x):
				var dx=maxf(0.,absf(i-center.x)-half_size.x)
				var amount=1.-smoothstep(-.4,3.1,sqrt(dx*dx+dy*dy))
				var k=i+j*width
				pixels[k]=maxi(pixels[k],roundi(255.*amount))
	wear.update(Image.create_from_data(width,width,false,Image.FORMAT_R8,pixels))
	# The same field clears decorative plants in constant time per plant,
	# including those along distant banks. Resource tiles are handled separately.
	for plant in gardens:
		var cell=Vector2i((plant[3]-origin).round())
		var hidden=pixels[cell.y*width+cell.x]>165 or (plant.size()>5 and cleared.has(plant[5]))
		if hidden==plant[4]:continue
		plant[4]=hidden
		plant[0].set_instance_transform(plant[1],disabled if hidden else plant[2])

# Two folded mountain ranges in a single draw, leaving the view out to sea open.
func highlands(noise:FastNoiseLite)->MeshInstance3D:
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STEPS=320
	const ROWS=10
	for layer in 2:
		var offset=layer*(STEPS+1)*(ROWS+1)
		for i in STEPS+1:
			var t=float(i)/STEPS
			var dir=Vector2.from_angle(PI-.28+t*(PI+.56))
			var headland=smoothstep(0.,.14,minf(t,1.-t))
			var radius=860.+layer*335.+noise.get_noise_2d(i*1.8,500.*layer)*42.
			var long_wave=.029*sin(t*23.+layer*2.)+.019*sin(t*39.+.4+layer*3.)
			var crest=radius*(.097+layer*.042+long_wave+.022*noise.get_noise_2d(i*2.,330.*layer))
			for j in ROWS+1:
				var slope=float(j)/ROWS
				var p=dir*(radius+(slope-.5)*210.)
				var rough=noise.get_noise_2d(p.x*.53,p.y*.53)
				var h=(crest+12.*rough)*sin(PI*slope)*headland-9.
				var moss=Color("2f6162").lerp(Color("407568"),clampf(.5+rough,0.,1.))
				var haze=.49*layer+.35*(1.-smoothstep(14.,110.,h))
				st.set_color(moss.lerp(Color("92b5c4"),haze))
				st.add_vertex(Vector3(p.x,h,p.y))
				if i==0 or j==0:continue
				var k=offset+i*(ROWS+1)+j
				for v in [k-ROWS-2,k,k-1,k-ROWS-2,k-ROWS-1,k]:st.add_index(v)
	st.generate_normals()
	var ridge=MeshInstance3D.new()
	ridge.name="Highlands"
	ridge.mesh=st.commit()
	var mat=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	# The full world fog saturates at this distance. Grade the two layers
	# separately and keep the changing ambient/sun colours through the day.
	mat.disable_fog=true
	mat.roughness=1.
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	ridge.material_override=mat
	ridge.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ridge
