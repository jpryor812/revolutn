extends RefCounted
## Lets a CharacterBody3D walk up a ledge lower than `height` (a floor's lip, a porch step,
## a doorsill) instead of stopping dead against it. Anything taller still needs a jump.
## Call just before move_and_slide(). Returns how far the body was lifted (0 if it wasn't),
## so the caller can ease its camera and model up instead of popping.

const MIN_SPEED := 0.3
const LOOK_AHEAD := 0.14

static func try(body: CharacterBody3D, delta: float, height: float) -> float:
	if not body.is_on_floor():
		return 0.0
	var flat := Vector3(body.velocity.x, 0.0, body.velocity.z)
	if flat.length() < MIN_SPEED:
		return 0.0
	var reach := flat.normalized() * maxf(flat.length() * delta, LOOK_AHEAD)
	var start := body.global_transform
	# Only when something stops us at foot level...
	var hit := KinematicCollision3D.new()
	if not body.test_move(start, reach, hit):
		return 0.0
	if hit.get_normal().y > 0.7:
		return 0.0  # ...and it isn't just a slope we can walk up anyway.
	var up := Vector3.UP * height
	if body.test_move(start, up):
		return 0.0  # no headroom
	var raised := start.translated(up)
	if body.test_move(raised, reach):
		return 0.0  # still blocked up there: a wall, not a step
	var over := raised.translated(reach)
	var down := KinematicCollision3D.new()
	if not body.test_move(over, -up, down):
		return 0.0  # nothing to stand on
	if down.get_normal().y < 0.7:
		return 0.0
	var landed := over.origin + down.get_travel()
	var lift := landed.y - start.origin.y
	if lift < 0.03:
		return 0.0
	body.global_position = landed
	return lift
