extends Node3D
## The fishermen's workshop and local water traffic. Keep clear of the two launch berths.
const Art=preload("res://scripts/town/town_art.gd")
const Coast=preload("res://scripts/town/coastal_art.gd")
const Bake=preload("res://scripts/build/component_mesh.gd")
const Oak="6b3f2e"
const Yellow="efb240"
const Buff="ffe3a9"
const Ink="273b46"
const Reef="1d756e"
const Rust="c74a34"
const Hemp="d9ab64"
var clock:=0.
var bobbing:=[]
var gulls:=[]
var gull_mesh:ArrayMesh

# Flatten static primitives into local sections so the entire beach isn't drawn
# when the camera faces one end of it. Leave interactive or articulated props alone.
static func batch(root,except=null,far_clip=135.):
	var cells={}
	for node in root.get_children():
		if node==except or not node is MeshInstance3D or node.get_child_count() or not node.material_override is StandardMaterial3D: continue
		var key=Vector3i((node.position/20.).floor())
		if not cells.has(key): cells[key]=[]
		cells[key].append(node)
	for parts in cells.values():
		var joined:=MeshInstance3D.new()
		joined.mesh=Bake.bake(parts)
		joined.visibility_range_end=far_clip
		joined.visibility_range_end_margin=6.
		root.add_child(joined)
		for part in parts: part.free()

func plank(x,y,z,w,h,d,tint,angle=0.):
	return Art._box(self,Vector3(w,h,d),tint,Vector3(x,y,z),Vector3(0,0,angle))

func post(x,y,z,r,l,tint):
	return Art._tube(self,r,r,l,tint,Vector3(x,y,z))

func lantern(at:Vector3):
	# Let the glass stay luminous past the point where the local light fades.
	var lamp:=OmniLight3D.new()
	add_child(lamp)
	lamp.position=at
	lamp.light_color=Color("ffd39a")
	lamp.omni_range=6.5
	lamp.light_energy=1.6
	lamp.distance_fade_enabled=true
	lamp.distance_fade_begin=38.
	var glass:=Art._tube(lamp,.18,.18,.42,"ffd273",Vector3.ZERO)
	var glow:=StandardMaterial3D.new()
	glow.albedo_color=Color("ffe6a4")
	glow.emission_enabled=true
	glow.emission=Color("ffbe4a")
	glass.material_override=glow
	glass.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.visibility_range_end=115.
	post(at.x,at.y+.66,at.z,.026,.92,Ink)
	Art._tube(self,.31,.09,.18,Ink,at+Vector3.UP*.28)
	post(at.x,at.y-.23,at.z,.216,.075,Ink)
	for i in 4:
		post(at.x+.18*cos(i*PI/2),at.y,at.z+.18*sin(i*PI/2),.013,.42,Ink)

func fish_crate(pos:Vector3):
	# A repeated fish stencil ties the cover on the beach to the market sign.
	for side in [-1,1]:
		var x=pos.x+side*.81
		var z=pos.z+side*1.306
		for j in 6:
			var y=pos.y-.62+.25*j
			var stain=["b57743","c58b4f","cc9257"][j%3]
			plank(x,y,pos.z,.024,.229,2.6,stain)
			plank(pos.x,y,z,1.6,.229,.025,stain)
		for y in [pos.y-.63,pos.y+.63]:
			plank(pos.x,y,z+side*.03,1.66,.115,.065,Oak)
			plank(x+side*.027,y,pos.z,.057,.115,2.59,Oak)
		for i in [-1,1]:
			plank(pos.x+i*.68,pos.y,z+side*.039,.103,1.45,.065,Hemp)
			for y in [pos.y-.58,pos.y+.58]:
				plank(x+side*.055,y,pos.z+i*.95,.04,.073,.073,Hemp)
		plank(pos.x,pos.y,z+side*.03,.93,.47,.052,Reef)
		Art._tube(self,.14,.027,.52,Buff,Vector3(pos.x+.06,pos.y,z+side*.036),Vector3(0,0,PI/2),6)
		Art._tube(self,.025,.16,.16,Buff,Vector3(pos.x-.29,pos.y,z+side*.036),Vector3(0,0,PI/2),4)
		plank(pos.x,pos.y,pos.z+side*.95,1.68,1.552,.124,Ink)
		plank(x+side*.022,pos.y,pos.z,.044,.137,1.84,Hemp,0.).rotation.x=side*.5

func workshop():
	# Tiled gable, painted sliding doors, salt-bleached plank siding.
	for side in [-1,1]:
		var x=156+side*4.
		for i in 15:
			var y=1.29+.24*i
			plank(x,y,59.16,3.76,.221,.08,["338182","39898b","36787e"][i%3])
			plank(156+5.78*side,y,55,.08,.224,7.75,["327477","37676b"][i%2])
			plank(156+2.88*side,y,51.17,5.8,.224,.06,["327477","37676b"][i%2])
		for i in 8:
			plank(x+side*(i-3.5)*.412,2.92,59.23,.39,3.27,.12,["ce6335","c95334","d66d39"][i%3])
		for y in [1.42,4.42]:
			plank(x,y,59.32,3.42,.165,.115,Oak)
		for j in [-1,1]:
			plank(x+j*1.56,2.93,59.33,.12,3.1,.12,Hemp)
			plank(x+j*1.2,4.6,59.32,.14,.48,.1,Ink)
			Art._tube(self,.117,.117,.15,"66787c",Vector3(x+j*1.2,4.74,59.38),Vector3(PI/2,0,0))
		plank(x,2.94,59.34,4.14,.16,.11,Hemp,side*.76)
		plank(156+2*side,2.91,59.39,.21,3.64,.22,Buff)
		plank(156+4*side,4.79,59.25,4,.12,.18,Ink)
		# Fish market sign with twin fish and brass end pins.
		for sign_y in [4.93,5.93]:
			plank(156+1.82*side,sign_y,59.612,3.64,.044,.04,Hemp)
		Art._tube(self,.135,.03,.65,Buff,Vector3(156+side*3.05,5.45,59.64),Vector3(0,0,side*PI/2))
		Art._tube(self,.022,.17,.19,Yellow,Vector3(156+side*3.44,5.45,59.64),Vector3(0,0,-side*PI/2),4)
		for i in 7:
			plank(156+side*(i+.5)*.87,4.89,59.59,.87,.12,.14,Rust if i%2 else Buff)
		# House lamps and tackle hanging clear of the doors.
		for z in [52.8,57.25]:
			# Visible from the beach as well as from inside the workshop.
			var edge=156+6.14*side
			plank(edge,2.99,z,.09,1.59,1.4,Oak)
			plank(edge+side*.058,3.,z,.055,1.41,1.22,Ink)
			for j in range(-2,3):
				plank(edge+side*.12,3+.26*j,z,.2,.08,1.25,Hemp).rotation.z=-side*.44
			for y in [2.21,3.79]:
				plank(edge+side*.08,y,z,.26,.09,1.59,Buff)
			for dx in [-.49,.49]:
				plank(156+5.72*side,3,z+dx,.15,1.66,.08,Oak)
			plank(156+5.68*side,3,z,.1,1.37,.88,Ink)
			for j in range(-2,3):
				plank(156+5.6*side,3+.26*j,z,.19,.085,.93,Hemp)
		for z in [51.6,54.9,58.4]:
			if side==1: plank(156,4.97,z,11.8,.22,.2,Oak)
			Coast.beam(self,Vector3(156+side*5.47,4.92,z),Vector3(156,6.73,z),.17,Oak)
		for pair in [[.24,Yellow],[.31,Buff],[.38,Hemp]]:
			Coast.ring(self,Vector3(156+side*4.89,2.75,59.51),pair[0],pair[1])
	# Raised boards and the radio operator's brass-handled drawers.
	for j in 20:
		plank(156,1.136,51.35+.398*j,11.73,.058,.39,["976545","905f42","865637"][j%3])
	for j in [-1,1]:
		plank(156+j*1.43,1.7,55.51,.14,1.13,.1,Oak)
		for k in 3:
			var y=1.38+k*.32
			plank(156+j*.68,y,55.52,1.29,.293,.055,"b97740")
			plank(156+j*.68,y,55.58,.26,.062,.084,Yellow)
	# Chart board, marine radio dial, earphones, logbook and signal leads.
	plank(156,3.15,51.27,3.65,2.2,.16,Oak)
	plank(156,3.15,51.37,3.41,2.02,.06,"e3c57f")
	for j in 11:
		plank(154.56+.29*j,3.15,51.407,.009,1.93,.009,"aa9c72")
	for j in 6:
		plank(156,2.38+.31*j,51.408,3.35,.009,.009,"aa9c72")
	# Segmented shoals and a compass rose on the captain's chart.
	for j in 12:
		var width=.42+.19*cos(j*.69)+.1*sin(j*1.45)
		var y=2.28+.158*j
		plank(157.66-width/2,y,51.416,width,.159,.008,"81966a")
		plank(157.66-width,y,51.42,.036,.16,.008,"578774")
		if j<6: plank(154.34+width/2,y,51.416,width,.159,.008,"95a868")
	for j in 4:
		plank(155.12,3.86,51.425,.026,.48 if j%2==0 else .3,.012,Oak,j*PI/4)
	Art._tube(self,.053,.053,.024,Rust,Vector3(155.12,3.86,51.44),Vector3(PI/2,0,0))
	var last=Vector3(154.65,3.6,51.44)
	for j in 7:
		var pin=Vector3(154.74+.4*j,3.12+.45*cos(j*.85),51.44)
		Coast.beam(self,last,pin,.039,Rust)
		Art._tube(self,.065,.065,.095,Reef,pin,Vector3(PI/2,0,0))
		last=pin
	plank(156,2.295,55,3.18,.11,1.11,"e6a855")
	plank(155.06,2.38,55.12,.74,.05,.58,Buff)
	plank(155.06,2.41,55.12,.027,.02,.58,Oak)
	for i in 4: plank(154.88,2.41,55+.062*i,.22,.012,.019,Oak)
	for j in [-1,1]:
		post(156+.28*j,3.03,54.87,.025,.68,"d99e37")
		plank(156+.51*j,2.62,55,.15,.54,.44,Oak)
	plank(156,2.747,55.237,.71,.107,.024,Hemp)
	for i in 17:
		plank(155.68+i*.04,2.762,55.253,.011,.072 if i%4==0 else .032,.013,Ink)
	plank(156.092,2.749,55.264,.016,.105,.01,Rust)
	for i in 3:
		var dial=Vector3(155.8+i*.2,2.58,55.25)
		Art._tube(self,.089,.081,.096,Yellow,dial,Vector3(PI/2,0,0),16)
		Art._tube(self,.073,.063,.054,"354950",dial+Vector3(0,0,.068),Vector3(PI/2,0,0),16)
		Coast.beam(self,dial+Vector3(0,0,.098),dial+Vector3(.047*sin(i-1),.044*cos(i-1),.098),.013,Buff)
	# Telegraph key on a varnished plinth and its insulated return lead.
	plank(157.03,2.387,55.13,.53,.066,.39,Oak)
	for i in [-1,1]:
		post(157.03+i*.185,2.46,55.13,.041,.083,Yellow)
	plank(157.03,2.51,55.13,.46,.025,.044,Yellow,.11)
	post(157.22,2.559,55.13,.084,.05,Ink)
	Coast.beam(self,Vector3(156.84,2.45,55.13),Vector3(156.75,2.37,54.86),.021,Ink)
	Coast.beam(self,Vector3(156.75,2.37,54.86),Vector3(156.552,2.44,54.86),.021,Ink)

func net(x,z,span):
	# A sagging seine laced between tarred spars, with cork floats.
	for side in [-1,1]:
		post(x+side*span/2.,2.69,z,.087,3.27,Oak)
		for k in 3:post(x+side*span/2.,4.-k*.054,z,.108,.042,Hemp)
	var last=Vector3(x-span/2.,2.55,z+.15)
	for i in 19:
		var t=i/18.
		var offset=sin(t*PI)
		var anchor=Vector3(x+(t-.5)*span,4.-.55*offset,z)
		var bottom=anchor+Vector3(0,-1.45,.15)
		if i: Coast.beam(self,last,bottom,.036,Oak)
		last=bottom
		if i==0 or i==18:
			Coast.beam(self,anchor,bottom,.036,Hemp)
		if i%2==0:
			Art._tube(self,.08,.065,.18,Yellow if i%4 else Rust,anchor)
		for dir in [-1,1]:
			var j=clampi(i+dir*6,0,18)
			if i==j:continue
			var f=j/18.
			var length=absf(i-j)/6.
			Coast.beam(self,anchor,Vector3(x+(f-.5)*span,4.-.55*sin(f*PI)-1.45*length,z+.15*length),.019,"586b69")
	Coast.rope(self,Vector3(x-span/2.,4.,z),Vector3(x+span/2.,4.,z),.55)

func pier():
	# Guide ropes and mooring tackle stop short of the landing lanes.
	for side in [-1.,1.]:
		var x=156+3.45*side
		Coast.rope(self,Vector3(x,1.8,75),Vector3(x,1.8,82),.46)
		for z in [70,82]:
			post(x,2.14,z,.16,.24,Rust)
			post(x,2.34,z,.135,.19,Buff)
			post(x,2.47,z,.189,.07,Ink)
		for i in 3:
			Coast.ring(self,Vector3(x-.58*side,1.21+i*.049,75.36),.34-i*.06,Hemp).rotation.x=0.
		for i in 6:
			var at=Vector3(x,.84,71.8+i*.28)
			post(at.x,at.y,at.z,.125,.26,Reef if i%2 else Rust)
			post(at.x,at.y,at.z,.132,.065,Buff)
		for z in [74,78,85,92,98]:
			Coast.beam(self,Vector3(x,.35,z),Vector3(x,.69,z+2.9),.16,Oak)
	for side in [-1,1]:
		var x=156+side*3.25
		for j in 46:
			var z=66+j*.78
			plank(x,1.17,z,.086,.017,.59,"dec078")
			for k in [0,1]:
				post(x-side*(.16+k*.33),1.171,z-.2,.041,.02,"354950")
			if j%4==0:
				plank(x-side*1.8,1.171,z+.16,2.21,.006,.023,"815036")
		for z in [70,75,82,101]:
			for j in 4:
				post(156+3.45*side,1.59-.054*j,z,.208,.038,Hemp)
			post(156+3.45*side,.09,z,.205,.57,"436f71")
		for z in [68,78,86]:
			for j in 4:
				Art._tube(self,.14,.135,1.1,Hemp,Vector3(x,.56,z+j*.14),Vector3(.04,0,0))
			Coast.beam(self,Vector3(x,-.22,z),Vector3(x,1.,z+3.),.16,Oak)

func sail(skiff,index):
	# Triangular lateen cloth with a contrasting lower panel.
	var mast=Vector3(0,5.,0)
	var clew=Vector3(.32,1.49,4.16)
	var tack=Vector3(-.24,1.84,-4.61)
	Art._tube(skiff,.085,.073,4.87,Oak,Vector3(0,3.17,0))
	Coast.beam(skiff,mast,tack,.095,Oak)
	Coast.beam(skiff,clew,tack,.094,Oak)
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 8:
		var lo=j/8.
		var hi=(j+1)/8.
		var a=tack.lerp(mast,lo)
		var b=clew.lerp(mast,lo)
		var c=clew.lerp(mast,hi)
		var d=tack.lerp(mast,hi)
		st.set_color(Color([Rust,Reef,Yellow][index%3] if j in [0,6] else Buff))
		for v in [a,b,c,a,c,d]:
			v.x+=.42*sin((v.y-1.5)*PI/3.5)
			st.add_vertex(v)
	st.generate_normals()
	var mesh=MeshInstance3D.new()
	mesh.mesh=st.commit()
	var mat=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mesh.mesh.surface_set_material(0,mat)
	skiff.add_child(mesh)
	batch(skiff,null,220.)
	bobbing.append([skiff,skiff.position.y])

static func make_gull() -> ArrayMesh:
	var mold=Node3D.new()
	for side in [-1,1]:
		Art._box(mold,Vector3(.62,.047,.21),Buff,Vector3(side*.36,.10,0),Vector3(0,0,side*.26))
		Art._box(mold,Vector3(.27,.046,.13),Ink,Vector3(side*.76,.135,.02),Vector3(0,0,-side*.31))
	Art._tube(mold,.12,.06,.53,Buff,Vector3.ZERO,Vector3(PI/2,0,0))
	Art._tube(mold,.071,.008,.19,Yellow,Vector3(0,0,-.31),Vector3(-PI/2,0,0))
	var mesh=Bake.bake(mold.get_children())
	mold.free()
	return mesh

func birds():
	gull_mesh=make_gull()
	for i in 6:
		var gull=MeshInstance3D.new()
		gull.mesh=gull_mesh
		gull.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gull.visibility_range_end=172.
		add_child(gull)
		gulls.append(gull)

func _process(dt):
	clock+=dt
	var camera=get_viewport().get_camera_3d()
	if not camera or camera.global_position.distance_squared_to(Vector3(127,1,70))>190.*190.:return
	for i in bobbing.size():
		var boat=bobbing[i][0]
		boat.position.y=bobbing[i][1]+.06*sin(clock*1.63+i*2.)
		boat.rotation.z=.037*sin(clock*1.17+i)
	for i in gulls.size():
		var t=clock*(.16+.009*i)+i*2.3
		var radius=12.+i*1.46
		gulls[i].position=Vector3(149.+radius*cos(t),10.+i+1.4*sin(t*1.8),82.+radius*sin(t))
		gulls[i].rotation=Vector3(.09*cos(t*1.8),PI-t,-.23+.21*sin(t*1.78))
