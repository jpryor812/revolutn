extends RefCounted
## Canela uses the north road's mount, gait and seated gesture. Her local
## ride never consumes a freight vehicle or changes the playable bounds.
const Art=preload("res://scripts/town/town_art.gd")
const Harness=preload("res://scripts/anim/horse_rig.gd")
var pony
var gait
var rider

func mount(c):
	if not is_instance_valid(pony):
		pony=Art.horse()
		pony.name="Canela"
		pony.scale=Vector3(.85,.9,.88)
		for side in ["ear_l","ear_r"]:
			var ear=pony.find_child(side,true,false)
			if ear:ear.scale*=Vector3(1.35,2.3,1.3)
		for mesh in pony.find_children("*","MeshInstance3D",true,false):
			if "mane" in mesh.name:mesh.hide()
			for surface in mesh.mesh.get_surface_count():
				var mat=mesh.mesh.surface_get_material(surface)
				if mat and mat.resource_name=="skin":mesh.set_surface_override_material(surface,Art.mat("887969"))
		c.player.add_child(pony)
		pony.rotation.y=PI
		gait=Harness.new()
		pony.add_child(gait)
		gait.setup(pony)
	rider=c.shooter
	rider.cancel()
	rider.riding=true
	rider.crouching=false
	rider.crouch_amount=0.
	rider.rig.play_gesture("ride",true)
	pony.show()
	pose(0.)

func dismount():
	if not is_instance_valid(rider):return
	rider.riding=false
	rider.rig.stop_gesture()
	if rider.rig.gun:rider.rig.gun.show()
	rider.body_pivot.position.y=0.
	rider=null
	pony.hide()

func pose(dt):
	# Keep the collision anchor at the animal's feet. Only the body moves
	# up to the saddle, leaving the camera and ground sampler in agreement.
	rider.body_pivot.position.y=.88
	if rider.rig.gun:rider.rig.gun.hide()
	gait.update(Vector2(rider.velocity.x,rider.velocity.z).length(),dt)
