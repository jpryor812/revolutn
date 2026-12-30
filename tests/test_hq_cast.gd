extends SceneTree
## Exercise job changes on the same skeleton, including staff returning from
## an assignment. A stale hat on a reused rig is hard to spot in a headshot.
const Portrait=preload("res://scripts/town/recruit_portrait.gd")
const Diplomacy=preload("res://scripts/hq/diplomacy.gd")
var failures=0
var count=0

func _initialize():
	run.call_deferred()

func check(ok,context,message):
	if not ok:
		print("FAIL ",context," ",message)
		failures+=1

func inspect(actor,rig,person):
	count+=1
	Portrait.Details.dress(actor,person,rig)
	var parts=actor.get_child_count()
	Portrait.Details.dress(actor,person,rig)
	check(parts==actor.get_child_count(),person,"Duplicate attachments")
	rig.update({},.05)
	for node in actor.get_children():
		if not node.has_meta("tailoring"):continue
		check(node.bone_idx>=0,person,"Unknown joint")
		var part=node.get_child(0)
		if node.bone_name=="Head" and rig.bareheaded:
			check(part.visibility_range_end>=100.,person,"Hat missing from above")
		var arrays=part.mesh.surface_get_arrays(0)
		var vertices=arrays[Mesh.ARRAY_VERTEX]
		var indices=arrays[Mesh.ARRAY_INDEX]
		for i in indices.size():
			var p=vertices[indices[i]]
			var q=vertices[indices[i-2 if i%3==2 else i+1]]
			if not p.is_finite() or p.distance_to(q)>.12:
				check(false,person,"Invalid triangle on "+str(node.bone_name))
				break

func run():
	for costume in ["villager_a","villager_b","villager_c","villager_d","elder"]:
		var actor=Portrait.Art.person(costume,"")
		var rig=Portrait.Rig.new()
		root.add_child(actor)
		root.add_child(rig)
		rig.setup(actor)
		for identity in ["Ana","Elisa","Jorge","José","Pablo","Carmela"]:
			var palette=null
			for role in ["builder","guard","salesperson","farmer","scout","botanist"]:
				var person={"name":identity,"role":role}
				inspect(actor,rig,person)
				if costume=="elder":continue
				var color=rig.fabric.get_instance_shader_parameter("palette")
				check(color==palette or palette==null,person,"Appearance changed with job")
				palette=color
				check(Portrait.Details.key(person)==Portrait.Details.key(Portrait.driver({"id":4,"name":identity,"role":role})),person,"Driver identity mismatch")
		for i in 3:
			var leader=Diplomacy.profile(i)
			if Portrait.costume(leader)==costume:inspect(actor,rig,leader)
		actor.free()
		rig.free()
		await process_frame
	check(count==183,count,"Expected 183 variants")
	print("Cast variants ",count)
	print("SUMMARY ",failures," errors")
	quit(int(failures>0))
