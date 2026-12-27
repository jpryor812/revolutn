extends SceneTree
## Validate poses against the real Frontier rig, including off-size residents.
const Art = preload("res://scripts/town/town_art.gd")
const Rig = preload("res://scripts/anim/frontier_rig.gd")
const Work = preload("res://scripts/town/work_motion.gd")
class PoseActor extends "res://scripts/town/villager.gd":
	func _ready(): pass
const Clerk = preload("res://scripts/town/porter.gd")
var failed := false
const DT := 1./30.

func _initialize():
	call_deferred("run")

func check(ok: bool, label: String):
	print(("PASS " if ok else "FAIL ") + label)
	failed = failed or not ok

func run():
	var t = preload("res://scripts/town/town.gd").new()
	t.buy_plot()
	var a = t.person("chencho")
	var b = t.person("tomas")
	a.task = t._deliver(a)
	b.task = t._shelf_task(b,"loading",1.6)
	var clerk = t.VL.STOREHOUSE + Vector2(-.755,-1.04)
	check(a.task.to.distance_to(clerk)>.7 and b.task.to.distance_to(clerk)>.7 and a.task.to.distance_to(b.task.to)>.7, "Three distinct open-front handoff bays")
	for costume in ["villager_b","villager_c"]:
		var actor = Art.person(costume,"d98136")
		actor.scale = Vector3.ONE * float(actor.get_meta("stature",1.))
		root.add_child(actor)
		var rig = Rig.new()
		root.add_child(rig)
		rig.setup(actor)
		var work = Work.new()
		var error := 0.
		var travel := 0.
		var last := Vector3.ZERO
		for action in ["collect","carry","deliver"]:
			for i in 30:
				work.prepare(action,(i+1.)/30.,DT,true)
				var walk = Vector3.BACK*1.75 if action=="carry" else Vector3.ZERO
				rig.update({"velocity":walk,"crouch":work.crouch,"work_pose":work},DT)
				if work.weight>=.99:
					for j in 2:
						var target=work.box*Vector3((j*2.-1.)*.294,.16+.14*work._low,-.075-.08*work._low)
						var wrist=rig.pose[8+7*j].origin*actor.scale.y
						error = maxf(error,wrist.distance_to(target))
				if action=="carry": travel=maxf(travel,last.distance_to(work.box.origin))
				last=work.box.origin
		check(error<.1, "Hands stay on cargo, max error %.3f m" % error)
		check(travel>.001 and travel<.1, "Cargo follows stride without jumps")
		check(abs(work.box.origin.y-.76)<.01 and work.weight<.01, "Dockhand lets go on the second shelf")
		var high := 0.
		var low := 2.
		for i in 150:
			work.prepare("research",0.,DT)
			rig.update({"velocity":Vector3.ZERO,"work_pose":work},DT)
			if work.sample.visible:
				low=minf(low,work.sample.position.y)
				high=maxf(high,work.sample.position.y)
		check(high-low>.3, "Botanist lifts a sample for inspection")
		work.clear()
		check(not work.sample.visible,"Sample stowed after interruption")
		_farm(rig)
		rig.free()
		actor.free()
	quit(int(failed))

# Run the villager pose path against timed tasks, without loading terrain.
func _farm(rig):
	var v = PoseActor.new()
	root.add_child(v)
	v.town = preload("res://scripts/town/town.gd").new()
	v.visual = Node3D.new()
	root.add_child(v.visual)
	rig.sk.reparent(v.visual)
	v.rig = rig
	v.label = Label3D.new()
	var duration = v.town.data().work.harvest
	v.person = {"state":"harvesting","moving":false,"carrying":[],"task":{"left":duration}}
	var last := INF
	var picked := false
	var returned := false
	var frames = roundi(duration/DT)
	for i in frames:
		v.person.task.left = duration - (i+1)*DT
		v._pose(DT, 10.)
		if rig.acting.tool and rig.acting.tool.visible:
			var y = rig.acting.tool.position.y
			if y > last+.001: returned = true
			if y < 1.4: picked = true
			last = y
	check(picked and not returned, "Farmer lowers the bunch just once per harvest")
	v.person.carrying = [1,2]
	v.person.state = "walking"
	v.person.moving = true
	for i in 10:
		v._pose(DT,10.)
		if rig.acting and rig.acting.tool and rig.acting.tool.visible: returned = true
	var a = v.carry_spot(0)
	var b = v.carry_spot(1)
	check(not returned and (a.inverse()*b).origin.is_equal_approx(Vector3.UP*.4), "Crates stack in the grip frame without fruit reappearing")
	v.person.moving = false
	v.person.state = "stowing"
	for i in 36:
		v.person.task.left = 1.2 - (i+1)*DT
		v._pose(DT,10.)
	check(abs(v.carry_spot(0).origin.y-.76)<.01, "Stowing settles the load onto the shelf")
	v.person.carrying = []
	v.person.state = "idle"
	for i in 10: v._pose(DT,10.)
	check(v.work.action.is_empty() and rig.idles, "Farmer releases the load and returns to idle")
	rig.sk.reparent(root)
	v.visual.free()
	v.label.free()
	v.free()
