extends RefCounted
## Cached visual routes. The dispatcher's clocks and amounts remain authoritative.
const Road=preload("res://scripts/world/north_road.gd")
const Track=preload("res://scripts/town/track.gd")
# Stop the centre of a wagon short of the receiving apron at x=9.
const YARD=Vector2(6.2,25)
const BAY=Vector2(146,69.3)
var network:=AStar2D.new()
var paths:={}
var lane_paths:={}
var land
var track_key=""
var rail_cells:={}
var pending:=[]
var rails:Node3D
var id:=0

func add(point:Vector2,prev:int)->int:
	id+=1
	network.add_point(id,point)
	if prev: network.connect_points(prev,id)
	return id

func setup(terrain,root):
	land=terrain
	rails=Node3D.new()
	rails.name="Railroad"
	root.add_child(rails)
	var yard=add(YARD,0)
	var hub=add(Vector2(1,25),yard)
	var prev=hub
	# Pass west of the well and fountain before rejoining the pass.
	for p in [Vector2(-2.8,22),Vector2(-3.8,17),Vector2(-3.8,11),Vector2(-2.,5)]:
		prev=add(p,prev)
	for z in range(0,-536,-5):
		prev=add(Road.trail(z),prev)
	# Keep carts out of the beach sentry cover and away from the Gatling.
	prev=hub
	for p in [Vector2(.4,43),Vector2(.4,59),Vector2(.5,68),Vector2(4,72),Vector2(11,72),Vector2(20,68),Vector2(33,61),Vector2(40,60),Vector2(47,60),Vector2(55,62),Vector2(65,68.75),Vector2(114,68.75),Vector2(124,66.1),Vector2(131,65.83),Vector2(135,66.),Vector2(141,69.25),BAY]:
		prev=add(p,prev)
	for side in [-1.,1.]:
		for outer in [false,true]:
			prev=0
			for z in range(-185 if not outer else -275,-742,-5):
				prev=add(Road.outer_flank(z,side) if outer else Road.flank(z,side),prev)
	for z in Road.CROSSINGS:
		prev=0
		var old=id
		for x in range(-475,476,5):
			var p=Road.branch(x,z)
			var j=network.get_closest_point(p)
			prev=add(p,prev)
			if j<=old and network.get_point_position(j).distance_to(p)<4.9:
				network.connect_points(j,prev)

func site(t,k)->Vector2:
	if k=="": return YARD
	if k=="bay": return BAY
	var flag=Track.point(t,k)
	var near=network.get_point_position(network.get_closest_point(flag))
	return flag.move_toward(near,4.)

func point(p:Vector2)->Vector3:
	return Vector3(p.x,maxf(.3,land.ground_height(p.x,p.y)),p.y)

func segment(t,a,b)->PackedVector3Array:
	var start=site(t,a)
	var end=site(t,b)
	var key=[start,end]
	if paths.has(key):return paths[key]
	var path=network.get_point_path(network.get_closest_point(start),network.get_closest_point(end))
	var line=PackedVector2Array([start])
	for p in path:
		# Bound the length before smoothing, or a long beach leg drags the
		# previous switchback through open water.
		var from=line[-1]
		var n=ceili(from.distance_to(p)/5.)
		if from.distance_to(p)>1.:
			for i in n:line.append(from.lerp(p,(i+1.)/n))
	if line[-1].distance_to(end)>.4:line.append(end)
	else:line[-1]=end
	# Round the switchbacks and station approaches.
	for pass_index in 2:
		var smooth=line.duplicate()
		for j in range(1,line.size()-1):
			smooth[j]=line[j].lerp((line[j-1]+line[j+1])*.5,.44)
		line=smooth
	var pts=PackedVector3Array([point(line[0])])
	for j in range(1,line.size()):
		var n=ceili(line[j].distance_to(line[j-1])/2.5)
		for i in n:pts.append(point(line[j-1].lerp(line[j],(i+1.)/n)))
	paths[key]=pts
	var reverse=pts.duplicate()
	reverse.reverse()
	paths[[end,start]]=reverse
	return pts

func itinerary(t,a,b,train:bool):
	if not train:return [a,b]
	var left=Track.path(t,a)
	var right=Track.path(t,b)
	if left.is_empty() or right.is_empty():return []
	var joint=left.pop_back()
	right.pop_back()
	while left and right and left[-1]==right[-1]:
		joint=left.pop_back()
		right.pop_back()
	right.reverse()
	return left+[joint]+right

# Cart wheels follow a separate lane at the height of its own ground.
# Cache each direction. Only nearby individual wheels resample the surface.
func road_lane(t,a,b):
	var key=[site(t,a),site(t,b)]
	if lane_paths.has(key):return lane_paths[key]
	var line=segment(t,a,b)
	var lane=PackedVector3Array()
	for i in line.size():
		var pre=line[maxi(0,i-1)]
		var post=line[mini(i+1,line.size()-1)]
		var mid=line[i]
		var tangent=Vector2(post.x-pre.x,post.z-pre.z).normalized()
		var offset=Vector2(tangent.y,-tangent.x)*2.45
		# Hug the inland side in either direction along the strand.
		if mid.z>50 or mid.x>8 and mid.z>48:
			var coastal=Vector2(tangent.y,-tangent.x)*(2.31 if b=="bay" else -2.31)
			offset=offset.lerp(coastal,smoothstep(62.,76.,mid.z) if mid.x<3. else 1.)
		# Funnel down to one lane at the narrow gate and loading apron.
		if absf(mid.x)<7.:
			offset*=smoothstep(1.,9.,absf(mid.z-60.))
			if mid.z>20. and mid.z<33. and offset.y<0.:
				offset*=smoothstep(24.,33.,mid.z)
		var shifted=Vector2(mid.x,mid.z)+offset
		if mid.z>62.:
			# Inland bypass between the sentry barricade and the seine.
			shifted.y=lerpf(shifted.y,60.4,1.-smoothstep(1.9,7.2,absf(shifted.x-119.)))
		lane.append(point(shifted))
	lane_paths[key]=lane
	return lane

func route(t,legs,train=true)->Curve3D:
	var curve=Curve3D.new()
	curve.bake_interval=.7
	for j in range(1,legs.size()):
		var line=segment(t,legs[j-1],legs[j]) if train else road_lane(t,legs[j-1],legs[j])
		for p in line:
			if not curve.point_count or curve.get_point_position(curve.point_count-1).distance_to(p)>.02:curve.add_point(p)
	return curve

func update_tracks(t):
	var net=t.civic.get("track",{})
	var signature=[]
	for k in net:
		var link=net[k]
		if not link.get("access",true) or not t.civic.estates.has(k):continue
		signature.append([k,link.parent,site(t,k),site(t,link.parent),link.get("broken",false)])
	var key=str(signature)
	if key==track_key:return
	track_key=key
	for child in rails.get_children(): child.queue_free()
	rail_cells.clear()
	pending.clear()
	var used={}
	for link in signature:
		var pts=segment(t,link[0],link[1])
		# The trip coordinate marks the wagon centre. Leave steel under the
		# leading axle right up to the buffers at the receiving yard.
		var terminal=link[1]==""
		if terminal:
			pts=pts.duplicate()
			pts.append(pts[-1]+Vector3.RIGHT*2.86)
		for j in range(1,pts.size()):
			if link[4] and j<4:continue
			var a=pts[j-1]
			var b=pts[j]
			var center=(a+b)*.5
			var k=Vector3i(center.round())
			if used.has(k):continue
			used[k]=true
			var cell=Vector2i(floori(center.x/50.),floori(center.z/50.))
			if not rail_cells.has(cell):
				rail_cells[cell]=[]
				pending.append(cell)
			# Share endpoints across cell boundaries. Offsetting each straight
			# segment independently leaves daylight in the outside of bends.
			var tangent=(b-a).normalized()
			var incoming=(a-pts[j-2]).normalized() if j>1 else tangent
			var outgoing=(pts[j+1]-b).normalized() if j+1<pts.size() else tangent
			rail_cells[cell].append([a,b,join_normal(incoming,tangent),join_normal(tangent,outgoing),terminal and j==pts.size()-1])

static func join_normal(a:Vector3,b:Vector3)->Vector3:
	var side=Vector3.UP.cross(a+b).normalized()
	return side/maxf(.76,side.dot(Vector3.UP.cross(b).normalized()))

# One surface per section. Bake nearby ties first and budget the rest across frames.
func build_nearest(eye:Vector3):
	if pending.is_empty():return
	var at=Vector2(eye.x,eye.z)/50.
	var choice=0
	for i in pending.size():
		if at.distance_squared_to(pending[i])<at.distance_squared_to(pending[choice]):choice=i
	var cell=pending.pop_at(choice)
	var parts=rail_cells[cell]
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for pair in parts:
		var delta:Vector3=pair[1]-pair[0]
		var distance=delta.length()
		if distance<.01:continue
		var axis=Basis.looking_at(delta,Vector3.UP,true)
		var center=(pair[1]+pair[0])*.5
		# Ballast fills shallow dips under the sleepers on the coastal bank.
		if center.z>50.:
			block(st,center-Vector3.UP*.24,axis,Vector3(2.1,.5,distance+.11),Color("8a7861"))
		for side in [-1.,1.]:
			var p=pair[0]+pair[2]*(side*.675)
			var q=pair[1]+pair[3]*(side*.675)
			if p.distance_squared_to(q)<.0001:continue
			block(st,(p+q)*.5+Vector3.UP*.146,Basis.looking_at(q-p,Vector3.UP,true),Vector3(.095,.104,p.distance_to(q)+.06),Color("879192"))
		if pair[4]:
			var end=pair[1]
			block(st,end+Vector3.UP*.86,axis,Vector3(1.99,.275,.188),Color("a13c2c"))
			for side in [-1.,1.]:
				var post=end+axis.x*(side*.675)
				block(st,post+Vector3.UP*.481,axis,Vector3(.167,.785,.161),Color("354950"))
				block(st,post+Vector3.UP*.86,axis,Vector3(.265,.235,.205),Color("ffdf97"))
		var count=maxi(1,roundi(distance/.8))
		for j in count:
			block(st,pair[0]+delta*((j+.5)/count)+Vector3.UP*.04,axis,Vector3(1.98,.128,.24),Color("704833") if j%2 else Color("63412e"))
	var inst=MeshInstance3D.new()
	inst.mesh=st.commit()
	inst.material_override=preload("res://scripts/build/component_mesh.gd").finish(false)
	inst.visibility_range_end=190
	inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rails.add_child(inst)
	rail_cells.erase(cell)

static var cube=BoxMesh.new().get_mesh_arrays()
static func block(st,pos,basis,size,tint):
	for index in cube[Mesh.ARRAY_INDEX]:
		st.set_normal(basis*cube[Mesh.ARRAY_NORMAL][index])
		st.set_color(tint)
		st.add_vertex(pos+basis*(cube[Mesh.ARRAY_VERTEX][index]*size))
