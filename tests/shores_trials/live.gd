extends RefCounted
## Real actors, physics and the actual five coastal terraces. The clock skips
## empty travel time only. During a wave it advances 1.5 game minutes/second.
var g
var total
var shot_at=0.
var wake_at=0.

# Create collision sites without opening placement controls or the journal.
class Sites extends Node3D:
	const Art=preload("res://scripts/island/site_art.gd")
	var g
	var sites={}
	var stamp=-1
	func sync():
		if stamp==g.land.revision: return
		stamp=g.land.revision
		var alive={}
		for firm in g.firms:
			for b in firm.buildings:
				var id="%d/%d"%[firm.id,b.id]
				var signature=[b.key,b.hp>0,b.get("parts",31)]
				alive[id]=true
				if sites.has(id):
					if sites[id].get_meta("shape")==signature: continue
					sites[id].free()
				sites[id]=Art.create(self,firm,b)
				sites[id].set_meta("shape",signature)
		for id in sites.keys():
			if not alive.has(id):
				sites[id].free()
				sites.erase(id)

class Army extends "res://scripts/island/combat.gd":
	var totals
	func raid(i,source=-1,small=false,night=0):
		if not super.raid(i,source,small,night): return false
		waves[i].night=night
		return true
	func finish(i,w):
		var before=g.firms[i].defenses
		var left=remaining(i)
		super.finish(i,w)
		var t=totals[i]
		t.raids+=1
		if w.night: t.nights+=1
		t.held+=g.firms[i].defenses-before
		t.lost+=w.loot
		print("RAID day=",w.day," port=",i," enemy=",w.source," night=",w.night," major=",w.major,
			" held=",g.firms[i].defenses>before," escaped=",left," stolen=",w.loot)

func setup(game,root,observations):
	g=game
	total=observations
	preload("res://scripts/fx/sfx.gd").muted=true
	g.island=preload("res://scripts/island/island.gd").new()
	root.add_child(g.island)
	g.island.setup(g)
	g.survivor=preload("res://scripts/player.gd").new()
	g.survivor.start_unarmed=false
	g.survivor.use_device_input=false
	g.survivor.position=g.land.dock(0)+Vector3.UP*.15
	root.add_child(g.survivor)
	g.survivor.set_active(true)
	g.builder=Sites.new()
	root.add_child(g.builder)
	g.builder.g=g
	g.combat=Army.new()
	root.add_child(g.combat)
	g.combat.setup(g)
	g.combat.totals=total
	g.crew=preload("res://scripts/island/crew.gd").new()
	root.add_child(g.crew)
	g.crew.setup(g)

func cleanup():
	for node in [g.crew,g.combat,g.builder,g.survivor,g.island]: node.free()

func step(dt):
	if g.island.has_method("tick"): g.island.tick(dt/1.5)
	g.crew.tick(dt)
	g.builder.sync()
	var player=g.survivor
	player.intent.fire=false
	player.intent.aim=false
	if player.dead:
		if not wake_at: wake_at=g.now+8.
		if g.now>=wake_at:
			g.wake()
			wake_at=0.
		return
	if not g.combat.waves.has(0): return
	# A deliberately simple defender stays at the pier and uses the actual
	# aim, trigger, reload and resupply paths. No forced hits or damage.
	if player.reserve<12:
		var key=InputEventKey.new()
		key.physical_keycode=KEY_E
		key.pressed=true
		g.combat.handle(key)
	var closest=INF
	var point
	for soldier in g.combat.waves[0].soldiers:
		if not is_instance_valid(soldier) or soldier.is_queued_for_deletion() or not soldier.is_alive(): continue
		var candidate=soldier.aim_point()
		var dist=candidate.distance_squared_to(player.position)
		if dist>=closest or g.combat.ray(player.aim_point(),candidate,player): continue
		point=candidate
		closest=dist
	if not point: return
	var direction=player.orbit.global_position.direction_to(point)
	if absf(direction.y)>.999 or direction.is_zero_approx(): return
	player.intent.aim=true
	player.orbit.look_at(point)
	if g.now>=shot_at:
		player.intent.fire=true
		shot_at=g.now+1.25
