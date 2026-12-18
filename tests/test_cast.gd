extends SceneTree
## Knocks every body in the cast flat from four sides and checks that nobody comes apart: in each frame of the
## fall, the lying and the getting up, every joint stays on the joint it hangs from and near its own head or
## chest, and every hat ends up back on its owner. Runs every gesture once, and climbs a ladder to see that
## hands and feet that are not stepping are on a rung.
## Run: Godot --headless --path . -s res://tests/test_cast.gd

const Rig := preload("res://scripts/anim/frontier_rig.gd")
const Knock := preload("res://scripts/anim/knockout.gd")
const Gestures := preload("res://scripts/anim/gestures.gd")
const CAST := "res://assets/models/characters/cast/%s.scn"
const TOWN := "res://assets/models/characters/%s.scn"
const BODIES := {"player": CAST, "officer": CAST, "soldier_a": CAST, "soldier_b": CAST, "soldier_c": CAST,
	"villager_a": TOWN, "villager_b": TOWN, "villager_c": TOWN, "villager_d": TOWN, "elder": TOWN}
const FREE := ["Hat", "Crest", "Parrot", "Bugle"]      # allowed to travel: the hat flies, the parrot too
const NECK := ["Lids", "RBrow", "LBrow", "RStache", "LStache", "Jaw", "RMouth", "LMouth", "Tongue"]
var bad: Array[String] = []
var worst := 0.

func _init() -> void: _run.call_deferred()

func _rig(who: String) -> Node3D:
	var actor: Skeleton3D = load(BODIES[who] % who).instantiate()
	root.add_child(actor)
	var rig: Node3D = Rig.new()
	root.add_child(rig)
	rig.setup(actor, who.begins_with("sold") or who == "officer")
	if rig.soldier: rig.set_gun("hunting_rifle")
	for i in 20: rig.update({}, 1./60.)
	return rig

func _check(rig: Node3D, what: String) -> void:
	var sk: Skeleton3D = rig.sk
	for i in sk.get_bone_count():
		var key := sk.get_bone_name(i)
		var p := sk.get_bone_global_pose(i)
		if not p.is_finite():
			bad.append("%s: %s is not a number" % [what, key]); return
		if key in FREE: continue
		var up := sk.get_bone_parent(i)
		if key in NECK or (i >= 32 and up < 0): up = 2
		if i < 32: up = [-1,0,1,0,3,4,1,6,7,0,0,10,11,1,13,14,0,1,8,15,8,8,20,18,18,18,15,15,26,19,19,19][i]
		if up < 0: continue
		var rest := sk.get_bone_global_rest(i).origin.distance_to(sk.get_bone_global_rest(up).origin)
		var off := absf(p.origin.distance_to(sk.get_bone_global_pose(up).origin)-rest)
		worst = maxf(worst, off)
		if off > .12: bad.append("%s: %s is %.2f m off its joint" % [what, key, off]); return
	var face := sk.get_bone_global_pose(2)
	for key: String in NECK:
		var i := sk.find_bone(key)
		if i >= 0 and sk.get_bone_global_pose(i).origin.distance_to(face.origin) > .5: bad.append("%s: %s left the face" % [what, key]); return

func _run() -> void:
	var styles := {}
	for who: String in BODIES:
		for push: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3(-.7, 0, .7)]:
			var rig := _rig(who)
			var what := "%s hit from %s" % [who, push]
			rig.knock_out(push, Vector3(.5, 0, 0), Vector3.UP, false, 1. if push.x > 0. else -1.)
			styles[rig._knock.style] = true
			for i in 150: rig.update({}, 1./60.); _check(rig, what+" down")
			rig.get_up()
			for i in 190: rig.update({}, 1./60.); _check(rig, what+" rising")
			if rig.is_down(): bad.append(what+": never got up")
			var hat: int = rig.sk.find_bone("Hat")
			if hat >= 0:
				var on: Vector3 = rig.sk.get_bone_global_pose(2)*(rig.sk.get_bone_global_rest(hat).origin-rig.sk.get_bone_global_rest(2).origin)
				var gap: float = rig.sk.get_bone_global_pose(hat).origin.distance_to(on)
				if gap > .03: bad.append("%s: hat ended %.2f m from the head" % [what, gap])
			rig.sk.queue_free(); rig.queue_free()
		var rig := _rig(who)
		for g: String in Gestures.DATA:
			if not rig.play_gesture(g): bad.append("%s refused to %s" % [who, g])
			for i in 200: rig.update({}, 1./60.); if i%10 == 0: _check(rig, "%s: %s" % [who, g])
		rig.sk.queue_free(); rig.queue_free()
		await process_frame
	# Six soldiers at once do not fall alike, and after ten rounds no hat is lost.
	var six := {}
	for i in 6:
		var rig := _rig(["soldier_a", "soldier_b", "soldier_c"][i%3])
		for n in (10 if i == 0 else 1):
			rig.knock_out(Vector3.FORWARD)
			six[rig._knock.style] = true
			for k in 90: rig.update({}, 1./60.)
			rig.get_up()
			for k in 190: rig.update({}, 1./60.)
			if rig.hat_at != null: bad.append("a hat was left behind in round %d" % n)
		rig.sk.queue_free(); rig.queue_free()
	if six.size() < 3: bad.append("six soldiers used only %d kinds of fall" % six.size())
	var climb := _ladder()
	for b in bad.slice(0, 12): print("  ", b)
	print("CAST TEST: %s  10 bodies, %d kinds of fall, %d gestures, worst joint %.3f m off, ladder grip %.3f m off%s" % ["PASS" if bad.is_empty() else "FAIL", styles.size(), Gestures.DATA.size(), worst, climb, "" if bad.is_empty() else ", %d problems" % bad.size()])
	quit(0 if bad.is_empty() else 1)

## Climbs 1.7 m at the player's speed. Returns how far the worst resting palm or sole was from its rung.
func _ladder() -> float:
	var rig := _rig("player")
	var most := 0.
	for i in 64:
		var feet := .25+i/60.*1.6
		rig.update({"climb": true, "velocity": Vector3(0, 1.6, 0), "grounded": false, "ladder": {"feet": feet, "gap": .32, "first": .35, "step": .4, "count": 8}}, 1./60.)
		if i < 30: continue
		for j in 2:
			var side := float(j*2-1)
			var hand: Transform3D = rig.pose[8+7*j]
			var palm := hand*Vector3(-side*(.0205*rig.fist-.003+.026), -.080, .019)
			var sole: Vector3 = rig.pose[5+7*j]*Vector3(0, -.097, .10)
			if rig._rung(1.12, j).y < .01: most = maxf(most, _rung_gap(palm, feet))
			if rig._rung(.03, 1-j).y < .01: most = maxf(most, _rung_gap(sole, feet))
	if most > .04: bad.append("on the ladder a hand or foot is %.3f m from its rung" % most)
	rig.sk.queue_free(); rig.queue_free()
	return most

func _rung_gap(p: Vector3, feet: float) -> float:
	var y := p.y+feet      # a sole rests on top of a rung 2.5 cm thick
	var rung := .35+.4*roundf((y-.35)/.4)
	return Vector2(y-rung, minf(absf(p.z-.32), maxf(0., absf(p.z-.32)-.05))).length()
