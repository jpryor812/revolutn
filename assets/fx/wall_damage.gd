extends Node2D
## Live feedback for a damaged segment. One overlay and one readout per wall,
## even when several shooters hit it during the same frame.
const Buildable = preload("res://scripts/build/buildable.gd")
const Collapse = preload("res://assets/fx/wall_collapse.gd")
const FLASH := .17
const HOLD := 3.1
const NODE := "WallCondition"

# Separate bars on adjacent segments even when compressed by distance.
static var layout_frame := -1
static var occupied: Array[Vector2] = []
var wall: Buildable
var flash := StandardMaterial3D.new()
var original := {}
var elapsed := 0.
var remaining := 0
var trail := 0.
var ratio := 1.
var anchor := Vector3.ZERO
var sight_timer := 0.
var occluded := false

## Keep the build system's single source of truth for damage, retirement,
## structural support and salvage. Capture any upper courses before removal.
static func strike(piece: Buildable, amount: float, at: Vector3, normal: Vector3, info: Dictionary) -> void:
	if piece.def.get("shape","") not in ["wall","window","doorway","half_wall"]:
		piece.take_damage(amount,at,normal,info)
		return
	var before := piece.health
	if before<=0. or not piece.visible or piece.is_queued_for_deletion():
		return
	var others: Array = []
	var grid := piece.get_parent()
	if amount>=before and piece.slot=="edge" and grid.has_method("unsupported_pieces"):
		others = grid.edges.values()
	piece.take_damage(amount,at,normal,info)
	if before<=piece.health:
		return
	if piece.health<=0.:
		Collapse.spawn(piece,at,normal)
		for upper in others:
			if upper!=piece and upper.is_queued_for_deletion():
				Collapse.spawn(upper,upper.global_position,Vector3.ZERO)
		return
	var bar = piece.get_node_or_null(NODE)
	if not bar:
		bar = new()
		bar.name = NODE
		bar.wall = piece
		piece.add_child(bar)
		bar.setup()
	bar.refresh(before)

func setup() -> void:
	flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flash.disable_fog = true
	flash.render_priority = 1
	# Fitted meshes can be stacked or rotated, including imported ranch walls.
	var first := true
	var bounds := AABB()
	for mi in wall._meshes:
		var box: AABB = mi.global_transform * mi.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	anchor = bounds.get_center()+Vector3.UP*(bounds.size.y*.5+.12)

func refresh(before: float) -> void:
	elapsed = 0.
	trail = maxf(trail,before/wall.max_health)
	ratio = wall.health/wall.max_health
	remaining = ceili(wall.health/(before-wall.health))
	for mi in wall._meshes:
		if is_instance_valid(mi) and mi.material_overlay!=flash:
			original[mi] = mi.material_overlay
			mi.material_overlay = flash
	_tint()
	queue_redraw()

func _tint() -> void:
	var color := Color("ffbd73").lerp(Color("ff4e27"),1.-ratio)
	flash.albedo_color = Color(color,.73*pow(1.-clampf(elapsed/FLASH,0.,1.),1.65))

func _restore() -> void:
	for mi in original:
		if is_instance_valid(mi) and mi.material_overlay==flash:
			mi.material_overlay = original[mi]
	original.clear()

func _exit_tree() -> void:
	_restore()

func _physics_process(dt: float) -> void:
	sight_timer -= dt
	if sight_timer>0.: return
	sight_timer = .12
	var cam := get_viewport().get_camera_3d()
	if not cam: return
	var hit := wall.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(cam.global_position,anchor-Vector3.UP*.25,1))
	occluded = not hit.is_empty() and hit.collider!=wall

func _process(dt: float) -> void:
	elapsed += dt
	if elapsed>HOLD+.38 or not wall.visible or wall.health<=0.:
		_restore()
		hide()
		queue_free()
		return
	if elapsed<FLASH:
		_tint()
	elif not original.is_empty():
		_restore()
	if elapsed>.13 and trail>ratio:
		trail = move_toward(trail,ratio,dt*1.25)
		queue_redraw()
	var cam := get_viewport().get_camera_3d()
	visible = cam!=null and not occluded and not cam.is_position_behind(anchor) and cam.global_position.distance_squared_to(anchor)<10000.
	if not visible: return
	var screen := get_viewport_rect().size
	var projected := cam.unproject_position(anchor)
	# Keep the bar clear of the reticle at long range and when hugging a wall.
	if absf(projected.x-screen.x*.5)<88. and absf(projected.y-screen.y*.5)<47.:
		projected.y = screen.y*.5-47.
	if layout_frame!=Engine.get_process_frames():
		layout_frame = Engine.get_process_frames()
		occupied.clear()
	position = Vector2(projected.x,maxf(94.,projected.y-18.)).round()
	for prior in occupied:
		if absf(position.x-prior.x)<152. and absf(position.y-prior.y)<34.:
			position.y = prior.y+35.
	occupied.append(position)
	modulate.a = 1.-smoothstep(HOLD,HOLD+.38,elapsed)

func _draw() -> void:
	var shade := Color("201916ef")
	var fill := Color("94d7aa") if ratio>.55 else (Color("f1ba57") if ratio>.25 else Color("ff6951"))
	var text := "%d / %d   ·   %d %s left" % [ceili(wall.health),int(wall.max_health),remaining,"hit" if remaining==1 else "hits"]
	var font := ThemeDB.fallback_font
	var width := maxf(134.,ceilf(font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x)+16.)
	var x := -floorf(width*.5)
	draw_rect(Rect2(x,-20.,width,30.),shade)
	draw_string(font,Vector2(x,-5.),text,HORIZONTAL_ALIGNMENT_CENTER,width,13,Color("fff0ce"))
	var w := width-10.
	draw_rect(Rect2(x+5.,0.,w,6.),Color("51453e"))
	draw_rect(Rect2(x+5.,0.,w*trail,6.),Color("fff0cf"))
	draw_rect(Rect2(x+5.,0.,maxf(1.,w*ratio),6.),fill)
	for tick in [1,2,3]:
		draw_rect(Rect2(x+5.+floorf(w*tick*.25),0.,1.,6.),shade)
