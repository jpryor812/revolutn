extends RefCounted
## A soldier's equipment and assignment are separate. Reserve both together
## so waves, saves and casualties don't change a night's intended mix.
const VL=preload("res://scripts/world/village_layout.gd")
const Catalog=preload("res://scripts/build/piece_catalog.gd")
const Bananas=preload("res://scripts/fx/banana_fx.gd")
const FUSE_SECONDS:=4.
const COMMAND_RADIUS:=15.
const SLOTS:=["support","assault","raider","assault"]

static func duty(kind:String,slot:int) -> String:
	match kind:
		"sniper","rocket","officer","sergeant": return "support"
		"heavy","cart","fast","elite","second": return "assault"
		"thief","snatcher","saboteur","torch": return "raider"
	return SLOTS[slot%4]

static func muster(kinds:Array,fronts:Array) -> Array:
	var line=[]
	var special={"support":[],"assault":[],"raider":[]}
	for kind in kinds:
		if kind!="rifle": special[duty(kind,0)].append(kind)
	# Use alternating rush slots to keep pressure on both forest flanks.
	# Move excess specialists into rifle slots on unusually small waves.
	for i in kinds.size():
		var job=SLOTS[i%4]
		var kind="rifle" if special[job].is_empty() else special[job].pop_front()
		# Rotate fronts across formations to avoid sending all support
		# soldiers to one approach and all the looters to another.
		var route=fronts[(i+i/4)%fronts.size()]
		line.append({"kind":kind,"assignment":job,"approach":route})
	for job in special:
		for kind in special[job]:
			for row in line:
				if row.kind=="rifle":
					row.kind=kind
					row.assignment=job
					break
	# Debut units lead. Scatter extra copies through the reinforcements
	# so the last push on a major night is more than unescorted rifles.
	var seen={}
	for i in line.size():
		var row=line[i]
		if row.kind=="rifle": continue
		if seen.has(row.kind):
			for j in range(line.size()-1,i,-1):
				if line[j].kind=="rifle" and line[j].assignment==row.assignment:
					line[j].kind=row.kind
					row.kind="rifle"
					break
		else:
			seen[row.kind]=true
	return line

static func in_ranks(s:Dictionary) -> bool:
	return s.phase!="home" and is_instance_valid(s.who) and not s.who.is_queued_for_deletion() and s.who.is_alive()

# A single soldier caught in a corner can hold back all reinforcements.
# Give the pathfinder a second chance, then withdraw a genuine straggler.
# Combat, active objectives and deliberate bombardment are all progress.
static func blocked(raid,s:Dictionary,at:Vector2) -> bool:
	var a=s.who
	var stamp:float=raid.battle_time()
	var last:Dictionary=s.get("progress",{})
	if last.is_empty() or s.phase!="in" or a.hold or a.busy or at.distance_to(VL.PLAZA)<raid.front.rules.contest or at.distance_squared_to(last.at)>9. or a.shots_fired!=last.shots or a.health.health!=last.hp:
		s.progress={"at":at,"since":stamp,"shots":a.shots_fired,"hp":a.health.health}
		return false
	var idle:float=(stamp-last.since)*raid.world.clock.REAL_SECONDS_PER_GAME_MINUTE
	if idle>10. and not last.has("rerouted"):
		last.rerouted=true
		a.errand=raid.path_for(s.site,at,VL.PLAZA)
	return idle>24.

static func inspire(soldiers:Array) -> void:
	var officers=[]
	for s in soldiers:
		if s.kind=="officer" and in_ranks(s): officers.append(s.who)
	for s in soldiers:
		if in_ranks(s):
			s.who.inspired=officers.any(func(a):return a!=s.who and a.global_position.distance_squared_to(s.who.global_position)<COMMAND_RADIUS*COMMAND_RADIUS)

static func bundle(host:Node3D) -> Node3D:
	var bomb=Node3D.new()
	host.add_child(bomb)
	bomb.position=Vector3(0,1.,-.34)
	for i in 4:
		var fruit=MeshInstance3D.new()
		fruit.mesh=Bananas.banana()
		bomb.add_child(fruit)
		fruit.position=Vector3(.06*(i-1.5),0,0)
		fruit.rotation.z=PI*.5
		fruit.scale=Vector3.ONE*1.55
	var strap=MeshInstance3D.new()
	var belt=BoxMesh.new()
	belt.size=Vector3(.1,.21,.22)
	var red=StandardMaterial3D.new()
	red.albedo_color=Color("b62525")
	belt.material=red
	strap.mesh=belt
	bomb.add_child(strap)
	return bomb

static func disarm(s:Dictionary) -> void:
	if is_instance_valid(s.get("bomb")): s.bomb.queue_free()
	s.erase("bomb")
	s.erase("bomb_at")
	s.erase("fuse")
	if is_instance_valid(s.get("label")): s.label.text="SABOTEUR"

## An exposed demolitionist has to stay with the charge until the fuse
## catches. Interrupting the soldier during the countdown disarms it.
static func sabotage(raid,s:Dictionary,at:Vector2) -> bool:
	var who=s.who
	var game=raid.world.main.estate
	if s.has("fuse"):
		who.hold=true
		who.busy=true
		who.errand=[]
		s.fuse-=raid.THINK
		s.label.text="BANANA BOMB   •   %d"%maxi(1,ceili(s.fuse))
		s.label.modulate=Color("ff7553") if int(s.fuse*4)%2 else Color("fff3bf")
		if s.fuse<=0.:
			var target:Vector3=s.bomb_at
			disarm(s)
			s.label.hide()
			s.kind="rifle"
			who.busy=false
			who.hold=false
			raid.report.blasted+=1
			raid.report.local.port.blasted+=1
			game.blast(target,5.,65.,"saboteur")
		return true
	if s.get("marching_to_charge",false) and s.reload>0 and not who.errand.is_empty(): return true
	# Approach the outside face of the rotated footprint. A warehouse
	# centre can be several metres behind its first solid wall.
	var nearest=Vector3.INF
	var best=INF
	var origin=who.global_position+Vector3.UP*.9
	for piece in game.damage.buildings():
		var bounds=Catalog.shape_bounds(piece.def.shape)
		var point=piece.to_global(piece.to_local(origin).clamp(bounds.position,bounds.end))
		var d=origin.distance_squared_to(point)
		if d<best:
			nearest=point
			best=d
	if nearest==Vector3.INF: return false
	var dest=Vector2(nearest.x,nearest.z)-VL.RL.CENTER
	who.blinkers=2.
	s.reload=1.
	s.marching_to_charge=true
	if best>2.6*2.6:
		who.errand=raid.path_for("port",at,dest)
		return true
	var wall=who.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(origin,nearest,1))
	# The blast originates on the first surface, including defensive walls.
	s.bomb_at=wall.get("position",nearest)
	s.fuse=FUSE_SECONDS
	s.bomb.position=Vector3(.28,.35,.36)
	who.hold=true
	who.busy=true
	who.errand=[]
	raid.world.main.story.say("Banana bomb! Stop the saboteur before the fuse burns down.",3.)
	return true
