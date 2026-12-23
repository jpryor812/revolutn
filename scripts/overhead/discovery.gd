extends MeshInstance3D
## Only walking records a survey. Camera movements never extend the chart.
const SIZE := 2048
const STEP := 4.0
const RADIUS := 14
var marks := {}
var revision := 0
var footsteps := Image.create(SIZE, SIZE, false, Image.FORMAT_L8)
var last := Vector2i.MAX
var chart := Image.create(SIZE, SIZE, false, Image.FORMAT_L8)
var texture := ImageTexture.create_from_image(chart)
var clouds := ShaderMaterial.new()
var dirty := false

func _ready() -> void:
	mesh = QuadMesh.new()
	mesh.size = Vector2(2,2)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16000
	clouds.shader = preload("res://scripts/overhead/clouds.gdshader")
	clouds.set_shader_parameter("chart", texture)
	clouds.set_shader_parameter("extent", SIZE * STEP)
	clouds.render_priority = 126
	material_override = clouds
	hide()

func show_map(weight: float) -> void:
	visible = weight > 0
	if not visible:
		return
	if dirty:
		texture.update(chart)
		dirty = false
	clouds.set_shader_parameter("strength", weight)
	clouds.set_shader_parameter("drift", Time.get_ticks_msec() / 1000.0)

func cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x/STEP),floori(at.z/STEP)) + Vector2i.ONE * (SIZE/2)

func known(at: Vector3) -> bool:
	var c := cell(at)
	return Rect2i(0,0,SIZE,SIZE).has_point(c) and chart.get_pixelv(c).r > .65

func visit(at: Vector3) -> void:
	var c := cell(at)
	if c == last:
		return
	last = c
	_stamp(c)

func _stamp(c: Vector2i) -> void:
	if marks.has(c) or not Rect2i(0,0,SIZE,SIZE).has_point(c):
		return
	marks[c] = true
	revision += 1
	footsteps.set_pixelv(c,Color.WHITE)
	for y in range(maxi(0,c.y-RADIUS),mini(SIZE,c.y+RADIUS+1)):
		for x in range(maxi(0,c.x-RADIUS),mini(SIZE,c.x+RADIUS+1)):
			var a := 1.0-smoothstep(8.,14.,c.distance_to(Vector2i(x,y)))
			if a > chart.get_pixel(x,y).r:
				chart.set_pixel(x,y,Color(a,0,0))
	dirty = true

func save_state() -> Array:
	return marks.keys().map(func(c): return c.x + SIZE * c.y)

func restore(saved: Array) -> void:
	marks.clear()
	revision += 1
	footsteps.fill(Color.BLACK)
	last = Vector2i.MAX
	chart.fill(Color.BLACK)
	dirty = true
	for index in saved:
		_stamp(Vector2i(int(index)%SIZE,int(index)/SIZE))
