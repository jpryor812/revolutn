extends RefCounted
## Use the original mounted sight and mortar trajectory with estate terrain,
## soldiers and shared ammunition. The ordinary camera stays current so that
## menus, input and the aim ray always see the same transform.
const Mortar=preload("res://scripts/town/mortar.gd")
const Pad=preload("res://scripts/core/gamepad.gd")
const Fruit=preload("res://scripts/fx/banana_fx.gd")
const Sfx=preload("res://scripts/fx/sfx.gd")
const Founder=preload("res://scripts/town/founder.gd")
const RANGE=45.
var arc:MeshInstance3D
var model:Node3D
var walked_off=false
var shells=[]

func enter(fight,post):
	if not post:return
	fight.shooter.cancel()
	fight.shooter.mounted=true
	fight.mount=post
	fight.player.cooldown=maxf(.25,fight.player.cooldown)
	# Let the player release the keys they approached with before walk-off.
	walked_off=fight.move_dir.length()<.2
	model=fight.g.land.structures.get(int(post.id),{}).get("node")
	if model:model.hide()
	fight.overlay.sight.feed(fight.g.s.ammo)
	fight.overlay.sight.show()
	view(fight.g)

func leave(fight):
	if not fight.mount:return
	fight.mount={}
	fight.shooter.mounted=false
	fight.shooter._trigger_latched=true
	if is_instance_valid(model):model.show()
	model=null
	if is_instance_valid(arc):arc.hide()
	fight.overlay.sight.hide()
	fight.player.show()
	fight.shooter.camera_reach=INF
	if fight.g.has_method("update_camera"):fight.g.update_camera()

func clear(fight):
	leave(fight)
	for shell in shells:shell.node.queue_free()
	shells.clear()

func view(game):
	var fight=game.combat
	if not fight or not fight.mount or not game.third:return false
	var cam=game.camera
	cam.fov=44.
	cam.h_offset=0.
	cam.v_offset=0.
	cam.rotation=Vector3(game.pitch,game.yaw,0.)
	cam.position=fight.ground(game.pos(fight.mount))+Vector3.UP*2.2-cam.basis.z*.68
	fight.player.hide()
	return true

func step(fight,_dt):
	var g=fight.g
	if fight.move_dir.length()<.2:walked_off=true
	if (walked_off and fight.move_dir.length()>.5) or g.build.selected or not fight.running:
		leave(fight)
		return
	if fight.mount.kind=="mortar":
		var target=fight.mortar_landing(g.camera.position,-g.camera.basis.z,105.)
		arc=Mortar.preview(fight,arc,g.camera.position,target)
	if fight.overlay.sight.rounds!=g.s.ammo:fight.overlay.sight.feed(g.s.ammo)
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Pad.trigger(Pad.device(),Pad.R2):fight.fire()

func fire(fight):
	var g=fight.g
	var mortar=fight.mount.kind=="mortar"
	var cost=Mortar.COST if mortar else 1
	if g.s.ammo<cost:
		fight.player.cooldown=.6
		Sfx.play_ui(fight,"empty",-9.)
		return
	view(g)
	var start=g.camera.position
	var ray=-g.camera.basis.z
	if mortar:
		var target=fight.mortar_landing(start,ray,105.)
		if not Mortar.eligible(start,target):
			fight.player.cooldown=.25
			g.note("Aim at the ground between 12 and 80 metres")
			return
		fight.player.cooldown=Mortar.RELOAD
		var node=MeshInstance3D.new()
		node.mesh=Fruit.banana()
		node.scale=Vector3.ONE*3.
		node.position=start
		fight.add_child(node)
		var duration=sqrt(maxf(4.,start.distance_to(target)*.23)/4.)
		shells.append({"node":node,"start":start,"target":target,"duration":duration,"age":0.})
	else:
		fight.player.cooldown=(.8 if Founder.owned(g.s,9) else 1.)/3.125
		var end=start+ray*RANGE
		var hit=fight.trace_shot(start,end)
		var who=hit.get("collider")
		var point=hit.get("position",end)
		Fruit.shot(fight,start+Vector3.DOWN*.25,point,Callable(),1.2)
		if who:
			fight.hit_soldier(who,point.y-who.position.y>1.56)
			var kind="hit" if who.is_alive() else "kill"
			fight.overlay.hitmarker(kind)
			Sfx.play_ui(fight,"hitmarker" if who.is_alive() else "kill",-10.)
	g.s.ammo-=cost
	fight.player.recoil=.2
	fight.overlay.sight.feed(g.s.ammo)
	Sfx.play(fight,"shot",start,-3.)

# Continue flight after dismount. The estate uses sampled height rather than
# physics bodies, so trace each segment against the same cover as the rifle.
func tick_shells(fight,dt):
	for index in range(shells.size()-1,-1,-1):
		var shell=shells[index]
		shell.age+=dt
		var fraction=minf(1.,shell.age/shell.duration)
		var next=Mortar.position_at(shell.start,shell.target,fraction)
		var hit=fight.trace_shot(shell.node.position,next)
		shell.node.position=hit.get("position",next)
		if hit or fraction>=1.:
			fight.blast(shell.node.position,Mortar.RADIUS,3)
			shell.node.queue_free()
			shells.remove_at(index)
