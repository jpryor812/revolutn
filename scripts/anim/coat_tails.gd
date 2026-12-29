extends RefCounted
## Coat tails, skirts and sash ends as two hanging links a side (joints Hem and Tail), in world space so they
## trail, swing over, settle and lie down on the ground by themselves. About 0.03 ms a body; frontier_rig.gd
## runs it for bodies near the camera.
var at: Array[Vector3] = []           # right knee-joint, right tip, left knee-joint, left tip (world)
var before: Array[Vector3] = []
var rest: Array[Vector3] = []         # the two links of each side at rest, model space
var long: Array[float] = []
var bend: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY]   # what the joints get, model space
var stiff := 34.
var room := 1.                       # how far the cloth keeps off the legs; a skirt already goes round them
var _fresh := true
var on_bench := false
var fitted := false

func _init(rig: Node3D, hem_y: float) -> void:
	for j in 2:
		var h: Vector3 = rig.bind[9+7*j]
		var k: int = rig._extra["LTail" if j else "RTail"]
		var mid: Vector3 = rig.bind[k]-h
		var tip := Vector3(mid.x*.35, hem_y-rig.bind[k].y, mid.z*.45)
		rest.append_array([mid, tip]); long.append_array([mid.length(), tip.length()])
		for n in 2: at.append(Vector3.ZERO); before.append(Vector3.ZERO)

func step(rig: Node3D, dt: float) -> void:
	if on_bench:
		# Drape the hem over the knees rather than through the seat.
		for side in 2:
			bend[side*2]=Basis(Vector3.RIGHT,-1.44)
			bend[side*2+1]=Basis(Vector3.RIGHT,-.15)
		return
	var sk: Skeleton3D = rig.sk
	var pose: Array[Transform3D] = rig.pose
	var world := sk.global_transform
	var size := world.basis.y.length()
	var up := world.basis.y/size
	var floor_y := world.origin.y+.018*size
	var hang := pose[0].basis.orthonormalized()
	# Standing up the tails hang from the hips but mostly want to point down.
	hang = hang.slerp(Basis(Vector3.UP, hang.get_euler().y), .72)
	dt = minf(dt, .05)
	var parts := 1 if dt < .02 else 3
	var h := dt/parts
	for j in 2:
		var i := 3+7*j
		var root: Vector3 = world*pose[0]*(rig.bind[i+6]-rig.bind[0])
		var a := j*2
		var want_mid := world.basis*(hang*rest[a])
		var want_tip := world.basis*(hang*rest[a+1])
		var l0 := long[a]*size
		var l1 := long[a+1]*size
		if _fresh or at[a].distance_squared_to(root) > 1.2:
			at[a] = root+want_mid; at[a+1] = at[a]+want_tip
			before[a] = at[a]; before[a+1] = at[a+1]
		# The leg it hangs behind.
		var hip := world*pose[i].origin
		var knee := world*pose[i+1].origin
		var foot := world*pose[i+2].origin
		var back := -world.basis.z/size
		var give := stiff*(.82 if j == 0 else 1.18)                  # the two sides never swing in step
		for s in parts:
			for n in 2:
				var p := at[a+n]
				var v := (p-before[a+n])*exp(-(4.2 if n == 0 else 3.0)*h)
				before[a+n] = p
				var target: Vector3 = root+want_mid if n == 0 else at[a]+want_tip
				at[a+n] = p+v.limit_length(.30)+(Vector3.DOWN*5.0*size+(target-p)*give*(1.6 if n == 0 else 1.))*h*h
			for again in 2:
				at[a] = root+(at[a]-root).normalized()*l0
				_clear(a, hip, knee, foot, back, size)
				at[a+1] = at[a]+(at[a+1]-at[a]).normalized()*l1
				_clear(a+1, hip, knee, foot, back, size)
				for n in 2:
					if at[a+n].y < floor_y:
						at[a+n].y = floor_y
						before[a+n] = before[a+n].lerp(at[a+n], .5)      # the ground holds it
		# Keep the tail inside the cone behind him: never over the shoulders, never through the front.
		var inv := world.basis.inverse()
		var m: Vector3 = inv*(at[a]-root)
		m.z = minf(m.z, -.02); m.y = minf(m.y, -.02)
		var t: Vector3 = inv*(at[a+1]-at[a])
		t.y = minf(t.y, .04); t.z = minf(t.z, m.z*.2+.03)
		if fitted:
			# Limit sideways flare on the founder during sharp turns and starts.
			# Keep the trailing swing and leave room to fold when crouching.
			var drop := clampf((root.y-floor_y)/(l0+l1),0.,1.)
			m.x = clampf(m.x,-long[a]*.32,long[a]*.32)
			t.x = clampf(t.x,-long[a+1]*.45,long[a+1]*.45)
			m.y = minf(m.y,-long[a]*.70*drop)
			t.y = minf(t.y,-long[a+1]*.46*drop)
		bend[a] = _swing(rest[a], m)
		bend[a+1] = _swing(rest[a+1], t)
	_fresh = false

func _clear(n: int, hip: Vector3, knee: Vector3, foot: Vector3, back: Vector3, size: float) -> void:
	var p := at[n]
	for seg in 2:
		var a := hip if seg == 0 else knee
		var b := knee if seg == 0 else foot
		var d := b-a
		var u := clampf((p-a).dot(d)/maxf(d.length_squared(), .0001), 0., 1.)
		var r := (.135 if seg == 0 else .100)*size*room
		var away := p-(a+d*u)
		var dist := away.length()
		if dist < r:
			# Out behind the leg rather than round its front.
			var way := (away/maxf(dist, .001)+back*1.4).normalized()
			p = a+d*u+way*r
	at[n] = p

static func _swing(from: Vector3, to: Vector3) -> Basis:
	return Basis(Quaternion(from.normalized(), to.normalized()))
