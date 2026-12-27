extends SceneTree
## Exercise each cab, saddle and paired team with short and tall cast members.
const Vehicle=preload("res://scripts/town/vehicle_art.gd")
const Town=preload("res://scripts/town/town.gd")
var failures=0

func _initialize():
	call_deferred("run")

func check(ok,label):
	if not ok:failures+=1
	print("PASS " if ok else "FAIL ",label)

func run():
	var t=Town.new()
	var camera=Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	for kind in ["pack","small","large","truck","train","car"]:
		var road=Vehicle.new()
		root.add_child(road)
		road.setup(kind)
		var citizen=t.person("chencho")
		var before=citizen.duplicate(true)
		road.set_driver(citizen)
		if kind=="car":
			check(not road.operator,"Trailing railcar has no duplicate driver")
			road.free()
			continue
		var initial=road.operator
		road.set_driver(citizen)
		check(initial==road.operator and initial.sk.get_meta("employee")==citizen.id and initial.sk.scene_file_path.ends_with(citizen.art+".scn"),kind+" reuses assigned worker")
		for id in ["chencho","nena"]:
			road.set_driver(t.person(id))
			var actor=road.operator
			var start=actor.pose[2].basis
			var error=0.
			var contact=0.
			var seated=true
			for frame in 40:
				road.rotation.y+=.022
				road.animate(1./30.,3.,.9)
				for j in 2:
					var wrist=actor.pose[8+7*j]
					var grip=actor.grips[j]/actor.sk.scale.y
					var target=actor._hold(2*j-1,grip,wrist.basis,.018 if kind=="truck" else (.035 if kind=="train" else .012))
					error=maxf(error,target.distance_to(wrist.origin))
					# Check the world-space control, independently from the wrist solver.
					var hand=actor.position+actor.grips[j]
					if kind=="truck":
						var local=road.controls[0].transform.affine_inverse()*hand
						contact=maxf(contact,maxf(absf(local.length()-.189),absf(local.z)))
					elif kind=="train":
						var handle=road.controls[j].transform*Vector3(0,.52,0)
						contact=maxf(contact,hand.distance_to(handle))
					else:
						# The headless renderer discards MultiMesh transforms.
						# Check the generated strap against the live bridle anchors.
						var neck=actor.bridles[mini(j,actor.bridles.size()-1)]
						var end=actor.to_local(neck.to_global(Vector3((j*2-1)*.142,.302,.676)))
						var strap=actor._strap(actor.grips[j],end)
						contact=maxf(contact,(strap.origin-strap.basis.y*.5).distance_to(actor.grips[j]))
						contact=maxf(contact,(strap.origin+strap.basis.y*.5).distance_to(end))
					seated=seated and actor.pose[5+j*7].origin.y<-.25 and actor.pose[4+j*7].origin.z>.19
			check(seated and not actor.pose[2].basis.is_equal_approx(start),kind+" "+id+" stays seated and looks into the turn")
			check(contact<.002,kind+" "+id+" hands meet the moving equipment (%.3f m)"%contact)
			check(error<.012,kind+" "+id+" wrists anchored to controls (%.3f m)"%error)
		check(not is_instance_valid(initial) and road.operator.sk.get_meta("employee")=="nena",kind+" changes crew without leaving a ghost")
		check(citizen==before,kind+" presentation leaves worker data alone")
		camera.position=Vector3(115,1,0)
		var last=road.operator.clock
		road.animate(.1,3.,0.)
		check(not road.operator.visible and road.operator.clock==last,kind+" skips distant posing")
		camera.position=Vector3.ZERO
		road.animate(.1,3.,0.)
		check(road.operator.visible and road.operator.clock>last,kind+" resumes near camera")
		road.set_driver({})
		check(not road.operator,kind+" no worker on unstaffed vehicle")
		road.free()
	camera.free()
	quit(1 if failures else 0)
