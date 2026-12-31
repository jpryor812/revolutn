extends RefCounted
## Small painted details. A whole arrangement is one surface, with no physics or
## per-frame work. Angles and colour variation are independent of the world RNG.
var surface := SurfaceTool.new()
var soil := false
static var paint: StandardMaterial3D

func _init() -> void:
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)

func finish() -> ArrayMesh:
	if paint == null:
		paint = StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo = true
		paint.roughness = .91
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(preload("res://assets/models/village/art.tres") if soil else paint)
	surface.index()
	return surface.commit()

func tri(a: Vector3, b: Vector3, c: Vector3, dye: Color) -> void:
	var normal := (b - a).cross(c - a).normalized()
	surface.set_normal(normal)
	var color := dye.darkened(.25 if soil else .11).srgb_to_linear()
	if soil: color.a = .47
	surface.set_color(color)
	for point: Vector3 in [a,c,b]:
		if soil: surface.set_uv(Vector2(point.x,point.z)*4.)
		surface.add_vertex(point)

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, dye: Color) -> void:
	tri(a,b,c,dye)
	tri(a,c,d,dye)

static func radial(a: float) -> Vector3:
	return Vector3(sin(a),0,cos(a))

func band(bottom: PackedVector3Array, top: PackedVector3Array, dye: Color, variation := .0) -> void:
	for j in top.size():
		var k := (j + 1) % top.size()
		quad(bottom[j],bottom[k],top[k],top[j],dye.darkened(variation * (.5 + .5*sin(j*23.))))

func mound() -> ArrayMesh:
	# A sunken planting cup, moist inner lip, cracked shoulders and dry litter.
	soil = true
	var previous := PackedVector3Array()
	var sides := 19
	for ring in [[.84,-.054,"724533"],[.66,.056,"84513a"],[.45,.168,"9f6540"],
			[.32,.20,"af7748"],[.24,.179,"825134"],[.16,.13,"5b3426"]]:
		var points := PackedVector3Array()
		for i in sides:
			var a := TAU*i/sides
			var r: float = ring[0]*(1.+.086*sin(3.*a)+.067*cos(7.*a+ring[0]))
			points.append(radial(a)*r + Vector3.UP*(ring[1]+.017*sin(a*8.+r*4.)))
		if not previous.is_empty():
			band(previous,points,Color(ring[2]),.19)
		previous = points
	for i in sides:
		tri(previous[i],previous[(i+1)%sides],Vector3.UP*.118,Color("43251d"))
	for i in 32:
		var a := 2.4*i
		var dir := radial(a)
		var r := .385+.09*sin(i*4.)
		var at := dir*r + Vector3.UP*(.213-(r-.35)*.3+.016*sin(a*8.+1.6))
		var axis := radial(a+1.55+.53*sin(i))*(.052+.026*cos(i*8.))
		var edge := dir*.032
		var dye := Color(["c79456","8a5430","e6bd78","ad6e3d"][i%4])
		tri(at-axis-edge,at+edge+Vector3.UP*.018,at+axis,dye)
		tri(at-axis-edge,at+axis,at-edge-Vector3.UP*.017,dye.darkened(.18))
	for i in 18:
		var dir := radial(2.4*i)
		var at := dir*(.70+.17*sin(i)) + Vector3.UP*(.021-.068*sin(i))
		var across := dir.cross(Vector3.UP)*(.064+.025*sin(i*4.))
		var tip := at+Vector3.UP*(.062+.023*cos(i))
		for j in 4:
			tri(at+across.rotated(Vector3.UP,j*PI*.5),at+across.rotated(Vector3.UP,(j+1)*PI*.5),tip,Color("875339"))
	return finish()

func ring(at: Vector3, radius: float, sides := 10) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in sides:
		points.append(at + radial(TAU*i/sides)*radius)
	return points

func jar(at: Vector3, size: float, dye: Color) -> void:
	var prev := ring(at-Vector3.UP*.22,.16*size)
	for shape in [[.24,.15,Color("a4492a")],[.24,.26,Color("d27342")],[.22,.31,dye],
			[.19,.35,Color("f8dd97")],[.22,.42,Color("bc522e")],[.17,.42,Color("ffad67")]]:
		var next := ring(at + Vector3.UP*shape[1]*size,shape[0]*size)
		band(prev,next,shape[2],.055)
		prev = next
	for i in prev.size():
		tri(prev[i],prev[(i+1)%prev.size()],at+Vector3.UP*.34*size,Color("512a22"))
	rosette(at+Vector3.UP*.38*size,.48*size,true)

func rosette(at: Vector3, size: float, flowers: bool) -> void:
	for i in 13:
		var direction := radial(i*2.4+at.x)
		var width := direction.cross(Vector3.UP)*size*(.08+.042*sin(i))
		var tip := at+(direction*(.33+.04*i)+Vector3.UP*(1.26-.088*i))*size
		var fold := at.lerp(tip,.54)+Vector3.UP*(.24*size)
		var edge := fold-Vector3.UP*(size*.09)
		var dye := Color(["648a26","2e7553","86af39","42983f"][i%4])
		if flowers and i<4: dye = Color(["fe5b1e","ffc626","ee3a28","e62a3b"][i])
		quad(at,edge+width,tip,fold,dye)
		quad(at,fold,tip,edge-width,dye.darkened(.18))

func attach(host: Node3D, label: String, reach: float) -> void:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = finish()
	instance.visibility_range_end = reach
	instance.visibility_range_end_margin = 6.
	host.add_child(instance)

func porch(hut: Node3D, tile: bool, dye: Color, variant: int) -> void:
	var side := 1. if tile else -1.
	var x := 1.63 if tile else -1.04
	var z := 2.91 if tile else 2.56
	var y := 2.53 if tile else 2.65
	var half := .79 if tile else .99
	# A short scalloped sunshade over the rail, away from the front steps.
	for i in 7:
		var a := Vector3(x-half+2.*half*i/7.,y,z)
		var w := Vector3.RIGHT*(2.*half/7.)
		var edge := a + Vector3(0,-.25,.50)
		var lower := edge - Vector3.UP*.12
		var cloth := dye if i%2==0 else Color("ffecc4")
		quad(a,a+w,edge+w,edge,cloth)
		quad(lower,lower+w,edge+w,edge,cloth.darkened(.09))
		tri(lower,lower+w*.50-Vector3.UP*.065,lower+w,cloth.darkened(.09))
	var foot := Vector3(side*(2.08 if tile else 1.82),-.06,3.45 if tile else 2.93)
	jar(foot,1.34,dye)
	if variant%2==0: jar(foot-Vector3.RIGHT*(side*.49),.90,dye)
	# A woven runner over the porch rail. Keep the climbing side open.
	if tile and variant%3!=1:
		var base := Vector3(x-.47,1.215,z-.025)
		var fold := Vector3(0,.015,-.16)
		quad(base+fold,base,base+Vector3.RIGHT*.94,base+Vector3.RIGHT*.94+fold,dye)
		for stripe in [[0.,.12,dye],[.12,.17,Color("ffcc4e")],[.17,.42,dye],[.42,.47,Color("fff4d1")],[.47,.55,dye]]:
			var a : Vector3 = base - Vector3.UP*stripe[1]
			var b : Vector3 = base - Vector3.UP*stripe[0]
			quad(a,a+Vector3.RIGHT*.94,b+Vector3.RIGHT*.94,b,stripe[2])
	attach(hut,"PorchGarden",74.)

func standard(host: Node3D, side: float, dye: Color, variant: int) -> void:
	# The original gold field remains the meeting cue. Add a regional border,
	# a two-sided lozenge and a terracotta plinth at the pole.
	var pole := Vector3.RIGHT*side
	var base := ring(pole-Vector3.UP*.22,.40,8)
	for row in [[.39,.10,"944827"],[.31,.16,"ffc063"],[.28,.42,"be5935"],[.06,.45,"f3c994"]]:
		var next := ring(pole+Vector3.UP*row[1],row[0],8)
		band(base,next,Color(row[2]))
		base = next
	for face in [-1.,1.]:
		var center := Vector3(1.55*side,2.85,.03*face)
		var right := Vector3.RIGHT*.55
		for h in [-.31,.31]:
			var a : Vector3 = center+Vector3.UP*h
			quad(a-right,a+right,a+right+Vector3.UP*.038,a-right+Vector3.UP*.038,dye)
		var reach := Vector3.RIGHT*(.20+.04*(variant%3))
		var high := Vector3.UP*.235
		quad(center-reach,center-high,center+reach,center+high,dye)
		center.z += .004*face
		quad(center-reach*.50,center-high*.50,center+reach*.50,center+high*.50,Color("ffefac"))
	attach(host,"CouncilColours",100.)
