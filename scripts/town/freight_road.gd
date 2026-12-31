extends RefCounted
## Mark the final approach through the existing square shader. The route
## follows the dispatcher and only exists visually during this visit.
const D=preload("res://scripts/town/district_art.gd")

static func draw(host,land,line:PackedVector2Array,meters:int):
	if line.size()<2 or host.has_node("FreightRoad"): return
	var root=D.node(host)
	root.name="FreightRoad"
	var shader=land.ground_material
	var previous=shader.get_shader_parameter("council_mask")
	var rect=shader.get_shader_parameter("council_rect")
	var area=Rect2(line[0].floor()-Vector2(106,106),Vector2(212,212))
	var mask:Image
	if previous and rect and rect.z>0:
		area=Rect2(rect.x,rect.y,rect.z,rect.w)
		mask=previous.get_image()
	else:
		mask=Image.create(212,212,false,Image.FORMAT_R8)
	var distance=0.
	var milestone=1.
	for i in range(1,line.size()):
		var a=line[i-1]
		var b=line[i]
		if a.is_equal_approx(b): continue
		var local=a-area.position
		var end=b-area.position
		var corner=Vector2i(local.min(end).floor())-Vector2i(4,4)
		var far=Vector2i(local.max(end).ceil())+Vector2i(4,4)
		for y in range(maxi(0,corner.y),mini(far.y,mask.get_height())):
			for x in range(maxi(0,corner.x),mini(far.x,mask.get_width())):
				var p=Vector2(x+.5,y+.5)
				var gap=p.distance_to(Geometry2D.get_closest_point_to_segment(p,local,end))
				var wear=.75*(1.-smoothstep(2.1,3.5,gap))
				if wear>mask.get_pixel(x,y).r: mask.set_pixel(x,y,Color(wear,0,0))
		if distance+a.distance_to(b)>=milestone:
			var tangent=a.direction_to(b)
			var roadside=a+tangent*(milestone-distance)+tangent.orthogonal()*3.1
			marker(root,land,roadside,tangent,meters if milestone==1. else 0)
			milestone+=13.
		distance+=a.distance_to(b)
		if distance>95.: break
	var painted=ImageTexture.create_from_image(mask)
	shader.set_shader_parameter("council_mask",painted)
	shader.set_shader_parameter("council_rect",Vector4(area.position.x,area.position.y,area.size.x,area.size.y))
	root.tree_exiting.connect(func():
		if shader.get_shader_parameter("council_mask")==painted:
			shader.set_shader_parameter("council_mask",previous)
			if shader.get_shader_parameter("council_rect")!=Vector4.ZERO:
				shader.set_shader_parameter("council_rect",rect))

static func marker(parent,land,foot:Vector2,heading:Vector2,meters:int):
	if land.near_water(foot.x,foot.y,.5): return
	var n=D.node(parent,Vector3(foot.x,land.ground_height(foot.x,foot.y),foot.y))
	n.rotation.y=atan2(-heading.x,-heading.y)
	var h=2.15 if meters else .72
	D.block(n,Vector3.UP*(h-.38)*.5,Vector3(.17,h+.38,.17),D.WOOD)
	D.block(n,Vector3.UP*(h-.12),Vector3(.19,.18,.19),D.GOLD)
	if meters:
		D.block(n,Vector3.UP*1.59,Vector3(2.25,.78,.14),D.GOLD)
		D.block(n,Vector3.UP*1.59,Vector3(2.18,.71,.16),"175446")
		for side in [1,-1]:
			var sign=D.signpost(n,"PLATANERA\nFreight   •   %d m"%meters,Vector3(0,1.59,.085*side),.0047,45.)
			if side==-1: sign.rotation.y=PI
			sign.double_sided=false
