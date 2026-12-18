extends RefCounted
## One short, deterministic pose track, starting at the actual stride or crouch.
## All targets are in the skeleton's local space. The body stays lootable at
## its gameplay origin and the resting pose costs no more animation ticks.
const Burst = preload("res://assets/fx/burst.gd")
const Sfx = preload("res://scripts/fx/sfx.gd")
var initial: Array[Transform3D]
var downrange: Vector3
var axis: Vector3
var slope: Basis
var hand: float
var launch: Vector3
var carried: Transform3D
var landed := false
var on_dirt := false
var dressed := false                  # knockout.gd does the face, cloth and hat itself
var silent := false
var _was := 0.

func _init(rig, push: Vector3, speed: Vector3, normal: Vector3, dirt: bool, bias: float) -> void:
	initial = rig.pose.duplicate()
	var local: Basis = rig.sk.global_basis.inverse()
	downrange = (local*push).normalized()
	axis = Vector3.UP.cross(downrange).normalized()
	hand = -1. if bias<0. else 1.
	launch = (local*speed).slide(Vector3.UP).limit_length(5.)*.043
	slope = Basis(Quaternion(Vector3.UP,(local*normal).normalized()))
	on_dirt = dirt
	if rig.gun: carried = rig.gun.transform

func sample(t: float, rig) -> void:
	var pose: Array[Transform3D] = rig.pose
	var go := smoothstep(0.,.26,t)
	var buckle := smoothstep(.045,.53,t)
	var contact := smoothstep(.23,.68,t)
	var settle := smoothstep(.65,.91,t)
	var bounce := sin(settle*PI)
	var bend := sin(PI*buckle)
	var drag := downrange*(.095*go+.265*buckle+.078*contact)+launch*go
	var floor_frame := Basis.IDENTITY.slerp(slope,contact)
	var tilt := Basis(axis, .14*go+.28*buckle+1.15*contact-.069*bounce)
	var roll := Basis(Vector3.UP,hand*(.21*bend+.115*contact))
	var root := floor_frame*tilt*roll
	var across := -axis if axis.x<0. else axis
	var hip := initial[0].origin.lerp(Vector3(0,.143,0),buckle)
	hip += drag + Vector3.UP*(.029*bounce-.013*settle)
	pose[0] = Transform3D(initial[0].basis.slerp(root,go),floor_frame*hip)
	var arch := .24*sin(go*PI)-.26*bend+.043*contact
	var chest := floor_frame*Basis(axis,arch)*tilt*Basis(Vector3.UP,hand*(.29*bend+.13*contact))
	pose[1] = Transform3D(initial[1].basis.slerp(chest,go),rig._joint(1))
	var head := chest*Basis(Vector3.UP,hand*(.23*go+.27*settle))*Basis(axis,-.16*bend+.06*bounce)
	pose[2] = Transform3D(initial[2].basis.slerp(head,go),rig._joint(2))
	pose[17] = Transform3D(initial[17].basis.slerp(chest,go),rig._joint(17))
	for j in 2:
		var side := float(j*2-1)
		var i := 3+7*j
		var lead := side==hand
		var slide := smoothstep(.1 if lead else .21,.59 if lead else .74,t)
		var end := drag-downrange*(.69 if lead else .81)+across*side*(.27 if lead else .18)
		end.y = .118+.028*bounce if lead else .108
		var foot := initial[i+2].origin.lerp(floor_frame*end,slide)
		foot.y += sin(slide*PI)*(.094 if lead else .043)
		var knee := initial[i+1].origin-initial[i].origin
		knee = knee.lerp(Vector3(side*.23,.05,1),go).lerp(Vector3.UP+across*side*.68,contact)
		rig._solve(i,foot,knee,initial[i+2].basis.slerp(root*Basis(Vector3.UP,side*.52),slide))
		pose[i+6] = Transform3D(initial[i+6].basis.slerp(root,go),rig._joint(i+6))
		var arm := smoothstep(.035 if lead else .1,.63 if lead else .76,t)
		var palm := drag+downrange*(.67 if lead else .30)+across*side*(.59 if lead else .53)
		palm.y = .076+.033*bounce
		var target := initial[i+5].origin.lerp(floor_frame*palm,arm)
		target += Vector3.UP*sin(PI*arm)*(.20 if lead else .1)
		var elbow := (initial[i+4].origin-initial[i+3].origin).lerp(across*side*.85-Vector3.UP*.16,arm)
		rig._solve(i+3,target,elbow,initial[i+5].basis.slerp(root*Basis(Vector3.FORWARD,side*.33),arm))
		rig.fingers_pose(j,pose[i+5].basis,lerpf(.93,.29,arm),0.)
	if rig.gun: rig.gun.transform = gun_at(t)
	rig.fabric.set_instance_shader_parameter("wind",Vector3.ZERO)
	# Whoever plays this, the extra joints (face, hat, tails, elbows) go along.
	if not dressed: rig._dress(clampf(t-_was,0.,.1)*.94)
	_was = t
	if silent: return
	rig.apply_pose()
	if not landed and t>=.61:
		landed = true
		var at: Vector3 = rig.sk.to_global(pose[1].origin)
		Sfx.play(rig,"land",at,-4.,.09,45.)
		if on_dirt:
			var dust := Burst.new()
			dust.effect = "fall_dust"
			rig.add_child(dust)
			dust.global_transform = Transform3D(Basis(Vector3.RIGHT,PI*.5),at)

## Where the dropped gun is at time t.
func gun_at(t: float) -> Transform3D:
	var go := smoothstep(0.,.26,t)
	var buckle := smoothstep(.045,.53,t)
	var contact := smoothstep(.23,.68,t)
	var across := -axis if axis.x<0. else axis
	var release := smoothstep(.06,.64,t)
	var rest := downrange*(.095*go+.265*buckle+.078*contact)+launch*go-across*.67+downrange*.36
	rest.y = .061+.034*sin(smoothstep(.65,.91,t)*PI)
	var floor_frame := Basis.IDENTITY.slerp(slope,contact)
	var flat := floor_frame*Basis(Vector3.UP,hand*.79)*Basis(Vector3.FORWARD,PI*.5)
	var size := carried.basis.get_scale()
	return Transform3D(carried.basis.orthonormalized().slerp(flat,release).scaled(size),carried.origin.lerp(floor_frame*rest,release)+Vector3.UP*.13*sin(PI*release))
