extends RefCounted
const Art=preload("res://scripts/town/town_art.gd")
const Fruit=preload("res://scripts/fx/banana_fx.gd")
const Oak="794632"
const Cream="ffe1a6"
const Brass="e5ac48"
const Iron="24343d"

static func beam(root,a:Vector3,b:Vector3,width,color):
	var part=Art._box(root,Vector3(width,a.distance_to(b),width),color,(a+b)*.5)
	part.quaternion=Quaternion(Vector3.UP,(b-a).normalized())

static func rope(root,a:Vector3,b:Vector3,sag=.34):
	var last:=a
	for i in range(1,7):
		var t=i/6.
		var pt=a.lerp(b,t)-Vector3.UP*(4*sag*t*(1.-t))
		beam(root,last,pt,.047,"cfaa6d")
		last=pt

static func ring(root,at,r,color):
	var part:=MeshInstance3D.new()
	var mesh:=TorusMesh.new()
	mesh.outer_radius=r
	mesh.inner_radius=r*.65
	mesh.rings=18
	mesh.ring_segments=6
	part.mesh=mesh
	part.material_override=Art.mat(color)
	root.add_child(part)
	part.position=at
	part.rotation.x=PI/2
	return part

static func float_ring(root,at):
	var buoy=ring(root,at,.43,"df4d2e")
	for i in 4:
		var angle=i*PI/2
		# Keep wraps as siblings so the ring and all four wraps batch with the pier.
		Art._box(root,Vector3(.14,.16,.17),Cream,at+Vector3(.35*cos(angle),.35*sin(angle),0),Vector3(0,0,angle))
	return buoy

# Red with the launches' diamond until liberation. The fishing crew then
# hoists its own ochre ensign with the twin stripes of the market awning.
static func ensign(root,free_port):
	var flag=MeshInstance3D.new()
	var cloth=QuadMesh.new()
	cloth.size=Vector2(3.,1.55)
	cloth.subdivide_width=11
	flag.mesh=cloth
	flag.position=Vector3(163.5,9,59)
	flag.extra_cull_margin=.5
	flag.visibility_range_end=240.
	var dye=ShaderMaterial.new()
	dye.shader=Shader.new()
	dye.shader.code="""
shader_type spatial;
render_mode cull_disabled;
uniform bool free_port = false;
void vertex() {
	float wave = 8.0*UV.x - TIME*3.7 + UV.y*0.55;
	VERTEX.z += UV.x*0.23*sin(wave);
	VERTEX.y += UV.x*(0.09*cos(wave) - 0.09);
	NORMAL = normalize(vec3(-0.62*UV.x*cos(wave), 0.0, 1.0));
}
void fragment() {
	float diamond = abs(UV.x-0.5)*1.93 + abs(UV.y-0.5);
	float stripe = abs(abs(UV.y-0.5)-0.33);
	vec3 gold = vec3(1.0,0.54,0.044);
	if (free_port) {
		ALBEDO = mix(vec3(0.015,0.21,0.17),gold,smoothstep(0.045,0.055,stripe));
	} else {
		ALBEDO = mix(gold,vec3(0.45,0.018,0.025),smoothstep(0.34,0.36,diamond));
	}
}
"""
	dye.set_shader_parameter("free_port",free_port)
	flag.material_override=dye
	root.add_child(flag)
	return flag

static func fruit(root,at:Vector3,length:float,turn:Vector3):
	var mesh:=MeshInstance3D.new()
	mesh.mesh=Fruit.banana()
	root.add_child(mesh)
	mesh.position=at
	mesh.rotation=turn
	mesh.scale=Vector3.ONE*length/maxf(.01,mesh.mesh.get_aabb().size[mesh.mesh.get_aabb().size.max_axis_index()])
	return mesh

static func crate(root,at):
	var box:=Node3D.new()
	root.add_child(box)
	box.position=at
	Art._box(box,Vector3(1,.52,.82),Oak,Vector3.UP*.26)
	for side in [-1,1]:
		for i in 3:
			Art._box(box,Vector3(1,.16,.055),"ce8b45",Vector3(0,.105+i*.19,.419*side))
		for dx in [-.45,.45]:
			Art._box(box,Vector3(.085,.66,.1),"efb862",Vector3(dx,.33,.42*side))
	for i in 9:
		fruit(box,Vector3(.18*(i%5-2)+(.09 if i>=5 else 0.),.6+.12*(i/5),0),.62,Vector3(.16*sin(i),.04*i,0))
	return box

# Plank strakes around a pointed bow, with a narrower keel and a raked transom.
static func hull(b,color):
	var stations=[[-7.4,.06],[-6.3,1.53],[-4.8,2.22],[-2.,2.5],[3.,2.48],[5.6,2.25],[6.,1.9]]
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev=[]
	for station in stations:
		var z:float=station[0]
		var w:float=station[1]
		var rise:=maxf(0.,-z-4.8)*.16
		var section=[]
		for row in [[-.72,.56],[-.08,.91],[.08,.95],[.64,1.],[.74,1.],[.74,-1.],[.64,-1.],[.08,-.95],[-.08,-.91],[-.72,-.56]]:
			section.append(Vector3(w*row[1],row[0]+rise,z))
		if prev.size():
			for j in 9:
				st.set_color(Color(["812e27","d89e46",color,Cream,"a77240",Cream,color,"d89e46","812e27"][j]))
				for v in [prev[j],section[j],section[j+1],prev[j],section[j+1],prev[j+1]]:st.add_vertex(v)
		prev=section
	st.generate_normals()
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	var shell:=MeshInstance3D.new()
	shell.mesh=st.commit()
	b.add_child(shell)
	Art._box(b,Vector3(3.8,1.12,.12),color,Vector3(0,.17,6))

static func launch(b,side):
	hull(b,"223e4e")
	for j in [-1,1]:
		for i in 6:
			var x=j*2.32
			Art._tube(b,.04,.04,.54,Brass,Vector3(x,1.,i*1.8-4.5))
			Art._tube(b,.12,.12,.065,Brass,Vector3(j*2.45,.41,i*1.47-3.8),Vector3(0,0,PI/2))
		beam(b,Vector3(j*2.32,1.27,-4.5),Vector3(j*2.32,1.27,4.5),.075,Cream)
		beam(b,Vector3(j*2.32,1.27,-4.5),Vector3(0,1.5,-7.2),.07,Cream)
		beam(b,Vector3(0,4.7,5.5),Vector3(j*2.2,1.2,2.8),.034,Iron)
	Art._box(b,Vector3(3.7,1.27,1.6),"e7ce97",Vector3(0,1.36,4.96))
	for j in 4:
		var x=-1.32+j*.88
		Art._box(b,Vector3(.72,.77,.12),"284555",Vector3(x,1.57,4.13))
		Art._box(b,Vector3(.68,.185,.04),"507681",Vector3(x,1.81,4.055))
		Art._box(b,Vector3(.042,.76,.054),Oak,Vector3(x,1.57,4.031))
	Art._box(b,Vector3(3.76,.083,.16),Oak,Vector3(0,1.18,4.076))
	Art._box(b,Vector3(4,.18,2.1),Iron,Vector3(0,2.04,4.9))
	Art._tube(b,.4,.35,1.85,Iron,Vector3(-.9,2.97,5))
	Art._tube(b,.39,.39,.33,"c54b34",Vector3(-.9,3.51,5))
	for y in [2.27,3.28,3.78]:
		Art._tube(b,.427,.427,.071,"66787c",Vector3(-.9,y,5))
	Art._tube(b,.06,.04,4,Oak,Vector3(0,3.55,5.5))
	Art._box(b,Vector3(1.48,.78,.05),"bd3328",Vector3(side*.77,5.,5.5))
	Art._box(b,Vector3(.42,.42,.07),Brass,Vector3(side*.77,5.,5.5),Vector3(0,0,PI/4))
	float_ring(b,Vector3(1.7,1.56,4.03))
	for i in 10:Art._box(b,Vector3(4.4,.024,.036),Oak,Vector3(0,.745,i*.86-4.6))

static func cottage(root,x,z,color):
	var base=Vector3(x,1.15,z)
	for side in [-1,1]:
		for y in [.21,2.85]:
			Art._box(root,Vector3(.125,.14,5.1),Cream,base+Vector3(side*3,y,0))
		for j in [-1,1]:
			Art._box(root,Vector3(.17,2.88,.17),Oak,base+Vector3(side*3,1.44,j*2.47))
		Art._box(root,Vector3(.12,1.24,1.36),Iron,base+Vector3(side*3,1.65,.24))
		for j in 5:
			Art._box(root,Vector3(.2,.083,1.41),Cream,base+Vector3(side*3.12,1.1+.27*j,.24),Vector3(0,0,-side*.44))
		for j in 6:
			Art._box(root,Vector3(3.94,.06,.088),"d16442",base+Vector3(side*1.75,3.76,-3.17+1.34*j),Vector3(0,0,-side*.39))
		Art._box(root,Vector3(3.95,.18,7.6),"ab4932",base+Vector3(side*1.75,3.66,.32),Vector3(0,0,-side*.39))
		beam(root,base+Vector3(side*3.54,2.92,4.14),base+Vector3(0,4.4,4.14),.18,Cream)
		Art._box(root,Vector3(.19,3.02,.19),Cream,base+Vector3(side*2.8,1.51,3.8))
		Art._box(root,Vector3(1.38,1.35,.1),Iron,base+Vector3(side*1.84,1.61,2.55))
		for k in [-1,1]:
			Art._box(root,Vector3(.29,1.5,.13),Cream,base+Vector3(side*1.84+.75*k,1.61,2.6))
		for j in 4:
			Art._box(root,Vector3(1.38,.08,.16),color,base+Vector3(side*1.84,1.14+j*.3,2.65))
		Art._box(root,Vector3(1.88,.12,.14),Cream,base+Vector3(side*1.91,.91,3.8))
		for j in 5:Art._box(root,Vector3(.09,.87,.09),Cream,base+Vector3(side*(1.+j*.4),.49,3.8))
	for j in 6:Art._box(root,Vector3(6.-j*.94,.24,.12),color,base+Vector3(0,3+j*.22,2.51))
	Art._box(root,Vector3(6.24,.16,1.7),Oak,base+Vector3(0,.04,3.32))
	Art._box(root,Vector3(1.66,2.44,.12),Cream,base+Vector3(0,1.22,2.54))
	Art._box(root,Vector3(1.42,2.32,.12),"5e392c",base+Vector3(0,1.16,2.62))
	Art._tube(root,.072,.072,.14,Brass,base+Vector3(.51,1.28,2.74),Vector3(PI/2,0,0))
