extends RefCounted
## A common gathering place with buildings facing the flag. Orient the village
## frontage separately from the terrain search performed for each foundation.
const D=preload("res://scripts/town/district_art.gd")
const Detail = preload("res://scripts/world/island_details.gd")
const GARDEN = ["hibiscus","croton","bougain","heliconia","elephant"]

# A single island mask lets the terrain shader paint the approaches directly
# onto slopes. Ground height, collision and the route network are untouched.
static func approaches(land, squares: Dictionary) -> void:
	land.jungle.open_squares(squares.keys())
	if squares.is_empty():
		land.ground_material.set_shader_parameter("council_rect",Vector4.ZERO)
		return
	var area: Rect2 = land.REGION
	var mask := Image.create(int(area.size.x),int(area.size.y),false,Image.FORMAT_R8)
	for center: Vector2 in squares:
		var origin := Vector2i((center-area.position).floor())
		for y in range(-18,19):
			for x in range(-18,19):
				var pixel := origin+Vector2i(x,y)
				var p := Vector2(pixel)+area.position+Vector2(.5,.5)
				if not area.has_point(p): continue
				var dist := p.distance_to(center)
				var value := 1.-smoothstep(2.46,5.34,dist)
				for lot: Vector2 in squares[center]:
					var gap := Geometry2D.get_closest_point_to_segment(p,center,lot).distance_to(p)
					value = maxf(value,.77*(1.-smoothstep(.45,2.1,gap)))
					value = maxf(value,.70*(1.-smoothstep(2.5,4.,p.distance_to(lot))))
				if value>0.: mask.set_pixelv(pixel,Color(value,0,0))
	land.ground_material.set_shader_parameter("council_mask",ImageTexture.create_from_image(mask))
	land.ground_material.set_shader_parameter("council_rect",Vector4(area.position.x,area.position.y,area.size.x,area.size.y))

static func garden(hut,scene,k,slot,tile,beds):
	var dye := Color(DYES[(k+slot)%DYES.size()])
	Detail.new().porch(hut,tile,dye,k+slot)
	# Alternate broad leaves and blossoms in small groups along the foundation.
	for j in 10:
		var side := 1. if (j+slot)%2==0 else -1.
		var local := Vector3(side*(3.08 if tile else 2.68),0,-2.24+.94*floorf(j*.5))
		if j==0: local.x *= 1.17
		var foot: Vector3 = hut.global_transform*local
		var pos := Vector2(foot.x,foot.z)
		var at: Vector3 = scene.point(pos)
		if absf(at.y-foot.y)>.66 or scene.land.near_water(pos.x,pos.y,.6): continue
		var kind: String = GARDEN[(slot+k+j/2)%GARDEN.size()]
		var size := .72+.26*sin(k+j)
		if j==0 and k!=7 and slot%2==0:
			kind = "papaya"
			size = .96
		elif j>7:
			kind = "flowers"
			size = .86
		if not beds.has(kind): beds[kind]=[]
		beds[kind].append(Transform3D(Basis(Vector3.UP,2.4*(j+slot)).scaled(Vector3.ONE*size),at-Vector3.UP*.065))

# Each species in the square shares a draw call across all four gardens.
static func plant_beds(marker,land,beds):
	for kind in beds:
		var mesh: Mesh = land.jungle._mesh(kind+"_0")
		var plants = land._make_multimesh("Garden_"+kind,mesh,land.foliage_material,beds[kind],0,80)
		if kind!="papaya": plants.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plants.reparent(marker,true)

const PLANS=[
	[Vector2(7,-8),Vector2(8,2),Vector2(-2,9),Vector2(-9,6)],
	[Vector2(8,-6),Vector2(8,6),Vector2(-7,-6),Vector2(-7,6)],
	[Vector2(10,1),Vector2(5,-8),Vector2(-3,-9),Vector2(-10,-4)],
	[Vector2(7,-9),Vector2(9,3),Vector2(-6,9),Vector2(-10,-3)]]
const DYES=["c75436","257f7b","e2aa37","426386","a65066","408451","c07833"]

static func plot(k,side,slot):
	var p=PLANS[k%4][slot]*Vector2(side,1.)
	return p.rotated((k%5-2)*.12)

static func dress(n,at,lots,scene,k):
	if k==5 or k==7:return
	var paint=DYES[k%DYES.size()]
	var posts=D.node(n)
	# A porch-to-porch clothesline, held inside the nearest pair of cottages.
	var first=Vector2.INF
	var second=Vector2.INF
	var gap=17.
	for a in lots:
		for b in lots:
			var d=a.distance_to(b)
			if d<7.8 or d>=gap or Geometry2D.get_closest_point_to_segment(at,a,b).distance_to(at)<5.:continue
			first=a
			second=b
			gap=d
	if not first.is_finite():
		posts.queue_free()
		return
	var line=first.direction_to(second)
	var a=scene.point(first+line*3.3)-n.position
	var b=scene.point(second-line*3.3)-n.position
	var length=a.distance_to(b)
	if length<1.4 or absf(a.y-b.y)>1.1:
		posts.queue_free()
		return
	for foot in [a,b]:
		D.block(posts,foot+Vector3.UP*1.49,Vector3(.11,3.6,.11),D.WOOD)
		D.block(posts,foot+Vector3.UP*3.25,Vector3(.16,.14,.16),D.GOLD)
	var count=clampi(floori(length/.65),3,14)
	var last=a+Vector3.UP*3.16
	for j in count:
		var t=float(j+1)/count
		var end=a.lerp(b,t)+Vector3.UP*(3.16-.34*sin(PI*t))
		D.truss(posts,last,end,.035,"574735")
		var banner=(last+end)*.5
		var color=[paint,D.IVORY,D.GOLD][(j+k)%3]
		var height=.37+.15*cos(j*4.+k)
		D.block(posts,banner-Vector3.UP*height*.5,Vector3(.42,height,.04),color).rotation=Vector3(.1*sin(j),-line.angle(),.08*cos(j))
		last=end
	D.bake(posts,90.)
