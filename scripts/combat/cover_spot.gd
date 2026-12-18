extends RefCounted
## A spot is a pair of real, walkable positions on the same side of a solid.
## Both actors move their actual capsule between them. Never bypass the wall.
const GAP := .65
const LOW := 1.04
const FIRE_HEIGHT := 1.46
const MAX_STEP := .38
var wall: StaticBody3D
var normal: Vector3
var anchor: Vector3
var peek: Vector3
var side := 0
var blocked := false

static func ray(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1))

static func floor_at(space: PhysicsDirectSpaceState3D, pos: Vector3) -> Vector3:
	var ground := ray(space,pos+Vector3.UP*.52,pos-Vector3.UP*.60)
	if ground.is_empty() or ground.normal.y < .76:
		return Vector3.INF
	return ground.position

func intact(space: PhysicsDirectSpaceState3D) -> bool:
	if not is_instance_valid(wall) or wall.is_queued_for_deletion() or not wall.is_visible_in_tree():
		return false
	var chest := anchor + Vector3.UP*.88
	return ray(space,chest,chest-normal*(GAP+.24)).get("collider") == wall

func tangent() -> Vector3:
	return Vector3.UP.cross(normal)

func configure(space: PhysicsDirectSpaceState3D, hit: Dictionary, feet_y: float) -> bool:
	if hit.is_empty() or not hit.collider is StaticBody3D or absf(hit.normal.y) > .50:
		return false
	normal = Vector3(hit.normal.x,0.,hit.normal.z).normalized()
	wall = hit.collider
	var base: Vector3 = hit.position + normal*GAP
	base.y = feet_y
	anchor = floor_at(space,base)
	if not anchor.is_finite() or not intact(space):
		return false
	# Reject narrow posts, floating rails and little rocks.
	for dx in [-.16,.16]:
		var start: Vector3 = anchor + tangent()*dx + Vector3.UP*.87
		if ray(space,start,start-normal*(GAP+.26)).is_empty():
			return false
	var knee := anchor + Vector3.UP*.48
	if ray(space,knee,knee-normal*(GAP+.35)).is_empty():
		return false
	peek = anchor
	side = 0
	blocked = not clear_above(space,anchor)
	if blocked:
		# Nearest open end first, preferring the camera shoulder on ties.
		for step in 9:
			for sign_x in [1,-1]:
				var at: Vector3 = anchor + tangent()*sign_x*(.48+step*.24)
				if not clear_above(space,at) or not clear_above(space,at-tangent()*sign_x*.35):
					continue
				var floor_pos := floor_at(space,at)
				if absf(floor_pos.y-anchor.y)>MAX_STEP:
					continue
				if not ray(space,knee,floor_pos+Vector3.UP*.48).is_empty():
					continue
				peek = floor_pos
				side = sign_x
				blocked = false
				return true
	return true

func clear_above(space: PhysicsDirectSpaceState3D, pos: Vector3) -> bool:
	var h := pos + Vector3.UP*FIRE_HEIGHT
	return ray(space,h,h-normal*(GAP+1.)).is_empty() and ray(space,pos+Vector3.UP*.42,pos+Vector3.UP*2.1).is_empty()

func distance_to(pos: Vector3, exposed: bool) -> float:
	var v := (peek if exposed else anchor) - pos
	return Vector2(v.x,v.z).length()

func motion(pos: Vector3, exposed: bool, speed: float) -> Vector3:
	var v := (peek if exposed else anchor) - pos
	v.y = 0.
	return (v*13.).limit_length(speed)
