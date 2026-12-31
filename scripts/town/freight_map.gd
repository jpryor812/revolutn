extends RefCounted
## One road graph and smoothed center line for the dispatcher and world.
## The cache stores coordinates only, never actors or campaign state.
const DOCK="@dock"
const Road=preload("res://scripts/world/north_road.gd")
const Track=preload("res://scripts/town/track.gd")
# Stop the centre of a wagon short of the receiving apron at x=9.
const YARD=Vector2(6.2,25)
const BAY=Vector2(146,69.3)
var network:=AStar2D.new()
var lines:={}
var costs:={}
var accesses:={}
var id:=0
var crossing:=0

func add(point:Vector2,prev:int)->int:
	id+=1
	network.add_point(id,point)
	if prev: network.connect_points(prev,id)
	return id

func _init():
	var yard=add(YARD,0)
	var hub=add(Vector2(1,25),yard)
	var prev=hub
	# Pass west of the well and fountain before rejoining the pass.
	for p in [Vector2(-2.8,22),Vector2(-3.8,17),Vector2(-3.8,11),Vector2(-2.,5)]:
		prev=add(p,prev)
	for z in range(0,-536,-5):
		prev=add(Road.trail(z),prev)
		if absf(z-Road.CUT)<2.5: crossing=prev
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

	# The far districts lie beyond the ridge settlement. Follow the actual
	# island arterials and cross the river at the existing bridges.
	for side in [-1.,1.]:
		prev=0
		for z in range(25,-1621,-10):
			prev=add(Vector2(Road.trunk(z,side),z),prev)
		prev=network.get_closest_point(Road.outer_flank(-695,side))
		for z in range(-700,-1541,-10):
			var p=Vector2(450.*side,z)
			p.x-=side*Road.arterial(p).x
			prev=add(p,prev)
	prev=network.get_closest_point(Road.trail(-530))
	for z in range(-540,-1541,-10):
		var p=Vector2(-96,z)
		p.x-=Road.arterial(p).x
		prev=add(p,prev)
	for z in Road.BRIDGES:
		for side in [-1.,1.]:
			var start=0 if z< -680 else 465
			var edge=id
			prev=0
			for x in range(start,1051,10):
				var p=Vector2(x*side,z)
				p.y-=Road.arterial(p).y
				var near=network.get_closest_point(p)
				prev=add(p,prev)
				if near<=edge and network.get_point_position(near).distance_to(p)<8.:
					network.connect_points(prev,near)

func site(t,k)->Vector2:
	if k=="": return YARD
	if k=="bay": return BAY
	if k==DOCK: return t.VL.RL.to_world(t.VL.DOCK)
	var flag=Track.point(t,k)
	if not accesses.has(flag):
		var near=network.get_point_position(network.get_closest_point(flag))
		accesses[flag]=flag.move_toward(near,4.)
	return accesses[flag]

func line_for(t,a,b,bridge=t.civic.get("north_bridge",true)):
	var start=site(t,a)
	var end=site(t,b)
	var key=[start,end,bridge]
	if lines.has(key): return lines[key]
	var path:PackedVector2Array
	if a==DOCK or b==DOCK:
		# Join the old harbor road south of the fountain. The dock end
		# follows the same bends used by the original player's cart.
		path=PackedVector2Array([Vector2(1,25),Vector2(.4,39),Vector2(.4,56)])
		for p in t.VL.CART_ROAD:
			if p.y>=80.: path.append(t.VL.RL.to_world(p))
		if a==DOCK: path.reverse()
	else:
		# Take a flank road around the cut until San Plátano repairs the
		# crossing. Other systems also read this graph, so restore it here.
		if not bridge: network.set_point_disabled(crossing,true)
		path=network.get_point_path(network.get_closest_point(start),network.get_closest_point(end))
		if not bridge: network.set_point_disabled(crossing,false)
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
	lines[key]=line
	var reverse=line.duplicate()
	reverse.reverse()
	lines[[end,start,bridge]]=reverse
	return line

func rail_bridge(t,a,b):
	var net=t.civic.get("track",{})
	var link=net.get(a,{})
	if link.get("parent",null)!=b: link=net.get(b,{})
	return link.get("north_bridge",t.civic.get("north_bridge",true))

func meters(t,a,b,bridge=t.civic.get("north_bridge",true)):
	var key=[site(t,a),site(t,b),bridge]
	if costs.has(key): return costs[key]
	var line=line_for(t,a,b,bridge)
	var length=0.
	for i in range(1,line.size()): length+=line[i-1].distance_to(line[i])
	costs[key]=length
	return length

func itinerary(t,a,b,train:bool):
	if not train or a==DOCK or b==DOCK:return [a,b]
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

