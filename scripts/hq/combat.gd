extends Node3D
const Perks=preload("res://scripts/hq/specialist_perks.gd")
const RANSOM_COST=500
const Posts=preload("res://scripts/hq/guard_posts.gd")
const Course=preload("res://scripts/hq/collection_route.gd")
const Founder=preload("res://scripts/town/founder.gd")
## Campaign hours trigger warnings. Movement, volleys and rescues use real seconds.
const Soldier=preload("res://scripts/combat/alien.gd")
const Actor=preload("res://scripts/hq/combat_actor.gd")
const Site=preload("res://scripts/hq/combat_site.gd")
const Overlay=preload("res://scripts/hq/combat_overlay.gd")
const Catalog=preload("res://scripts/hq/catalog.gd")
const Fruit=preload("res://scripts/fx/banana_fx.gd")
const Sfx=preload("res://scripts/fx/sfx.gd")
const Coast=preload("res://scripts/town/coastal_art.gd")
const NAMES={"infantry":"North road patrol","naval":"Beach landing","thieves":"Warehouse thieves","saboteurs":"Demolition squad","pincer":"North and west assault","palace":"Palace guard","village":"Village defense","cart":"Convoy escort"}
const Pass=preload("res://scripts/hq/north_pass.gd")
const RANGE=70.
const Party=preload("res://scripts/hq/raid_party.gd")
const SHOT_RADIUS=.32
const WALLS={"wall":1.,"steel_wall":.4,"stone_wall":.6,"gate":.75,"barricade":1.2}
var g
var player
var move_dir=Vector3.ZERO
var running=false
var hp:int:
	get:return player.hp if player else 100
	set(value):
		if player:player.hp=value
var overlay
var site
var saved_home=Vector3.ZERO
var mount={}
var scope=preload("res://scripts/hq/estate_scope.gd").new()
var shooter=preload("res://scripts/hq/estate_shooter.gd").new()
var motion=preload("res://scripts/hq/founder_motion.gd").new()
var foes=[]
var departing=[]
var alive:
	get:return [] if site and site.kind=="cart" and not site.alerted else foes
var friends=[]
var obstacles=[]
var cells={}
var field:AStarGrid2D
var traps=[]
var posts=[]
var structures_revision=-1
var gun_cool={}
var elapsed=0.
var pending=0
var batch=0
var mode=""
var next_wave=0.
var next_ai=0.
var player_down=0.
var recovered=0.
var active_ship
var sight_bonus=false
var drills=false
var rng=RandomNumberGenerator.new()
var raid:
	get:return g.s.defense
var cache_size=-1

func setup(game):
	g=game
	player=Actor.new()
	add_child(player)
	player.outfit("player")
	add_child(shooter)
	player.gun=shooter
	var layer=CanvasLayer.new()
	add_child(layer)
	layer.layer=4
	overlay=Overlay.new()
	overlay.fight=self
	overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
	layer.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.hide()
	restore()

func office_pos():
	for b in g.s.buildings:
		if b.kind=="office":return g.pos(b)
	return Vector2(0,Catalog.SHORE_SHIFT)

func restore():
	motion.stamina=100.
	clear_units()
	arena("")
	if not g.s.has("defense"):
		g.s.defense={"hp":100,"rifle":false,"raids":0,"major":false,"due":g.now()+24.*(3+int(g.s.get("seed",0))%3),"warned":false,"kind":"infantry","size":6,"rescue":0,"last":"No raid yet."}
	# Earlier weekly saves used even raid indices for major attacks.
	if not raid.has("major"):raid.major=raid.get("orders",false) or (raid.raids>0 and int(raid.raids)%2==0)
	hp=int(raid.hp)
	restore_guns()
	shooter.focus.energy=shooter.focus.MAX
	raid.rescue=0
	for p in g.s.people:
		if p.status=="down":p.status="active"
	player.position=g.land.ground(office_pos()+Vector2(0,12))
	cache_size=-1
	rng.seed=int(g.s.seed)+int(raid.raids)*977

# Use the normal home patrol, including its casualties, XP and rescheduling.
# This flag belongs to the save so a player can save while planning.
func first_warning():
	raid.tutorial=true
	# Before the first harvest there is one sealed gift for the defense.
	# Never add it to export inventory or refill it by revisiting the lesson.
	if not raid.has("emergency_case"):raid.emergency_case=true
	raid.warned=true
	raid.due=g.now()+1.
	raid.kind="infantry"
	raid["size"]=6
	g.pause_event("Lupe   /   Hold the north road",
		"“There they are! Six collectors coming round the ridge. They’ll follow this road to our warehouse.”\n\nPress X by a barricade to take cover. Hold right click or V to peek and aim. Left click fires. Guards bring their own ammunition. You have "+str(g.s.ammo)+" bananas. Stand by the warehouse and press O to open a crate for 30 more. Lupe left one there.\n\nQ slows time. Aim at a soldier and press E to paint an X. Mark more targets, then click once to fire at every X.",
		[["Join the guards now",join_patrol],["Stay on watch   •   One game hour",watch_patrol]])

func watch_patrol():
	g.paused=false
	g.set_third(true)
	g.note("Hold the road   •   "+summary())

func plan_patrol():
	# The save restores the player at the office. Return them to the line.
	player.position=free_spot(Vector2(3,-11))
	g.yaw=-.54
	g.pitch=-.1
	watch_patrol()

func join_patrol():
	if raid.get("tutorial",false) and not running:
		g.start_home(raid.kind,int(raid["size"]))

func warning_hours():
	if g.sites("radio"):return 6
	if g.get("council") and g.council.intel_hours()>0:return g.council.intel_hours()
	if Posts.lookout(g.workers("guard"),g.s.buildings):return 2
	return .5

func summary():
	if running:return "%s   •   %d left   •   HP %d   •   %d bananas"%[NAMES.get(mode,mode),remaining(),hp,g.s.ammo]
	if not raid.warned:return "No sighting   •   %d bananas"%g.s.ammo
	return "%s   •   %d troops in %d min"%[NAMES[raid.kind],raid["size"],ceili(maxf(0.,g.s.get("prep",raid.due-g.now()))*60.)]

func schedule():
	raid.raids+=1
	raid.erase("orders")
	# Two large assaults in each five encounters. The next date is stable across reloads.
	var calendar=RandomNumberGenerator.new()
	calendar.seed=int(g.s.get("seed",0))+int(raid.raids)*7919
	var major=int(raid.raids)%5 in [1,4]
	raid.major=major
	raid.warned=false
	g.s.erase("prep")
	raid.due=g.now()+24.*calendar.randi_range(5,10)
	var options=["infantry","pincer","naval"] if major else ["naval","thieves","saboteurs"]
	raid.kind=options[calendar.randi_range(0,options.size()-1)]
	raid["size"]=mini(100,9+int(g.s.week*.60)) if major else mini(32,5+int(g.s.week*.19))

func tick(hours):
	if running or player_down:return
	recovered+=hours
	if recovered>=1.:
		hp=mini(100,hp+floori(recovered)*(5 if g.sites("clinic") else 2))
		recovered-=floori(recovered)
		raid.hp=hp
	if g.mission!="" or g.battle or (g.get("turns") and g.turns.resolving):return
	if not raid.warned and g.now()+warning_hours()>=raid.due:
		raid.warned=true
		var lookout=Posts.lookout(g.workers("guard"),g.s.buildings)
		var alert="%s spotted approaching soldiers from the watchtower"%lookout.name if lookout and warning_hours()==2 else "Government wire"
		g.pause_event(alert,summary()+"\n"+intel()+"\nAssign guards or prepare your own weapon. E operates field guns and revives a downed citizen.",[["Prepare defenses",prepare_defenses],["Stay on watch",func():pass]])
	elif raid.warned and g.now()>=raid.due:
		g.start_home(raid.kind,int(raid["size"]))

func prepare_defenses():
	g.paused=true
	g.show_page("Defense")
	g.note("Defense planning paused   •   Press Space to resume")

func intel():
	if not raid.warned:return "Lookouts will warn you when the next force is sighted."
	return {"infantry":"They will march south down the main road.","naval":"Troops are landing at the southern dock.","thieves":"They plan to take fruit from the warehouse. They will leave residents alone.","saboteurs":"They are coming from the west to destroy infrastructure.","pincer":"Two columns approach from the north and west."}.get(raid.kind,"")

func has_repeater():
	return raid.rifle or raid.get("repeater_owned",false)

# Reuse the founder's weapon slots, draw timing and per-gun magazines. Loose
# bananas belong to the estate, shared by player weapons, turrets and healing.
func restore_guns():
	shooter.reset_gun()
	shooter.load_kit(raid.get("loadout",{}))
	shooter.give_weapon("38_revolver",false)
	if has_repeater():shooter.give_weapon("hunting_rifle",false)
	select_gun(raid.rifle)
	shooter._fire_cooldown=0.
	shooter._draw_left=0.

func return_spare(person):
	var id=person.get("gun","")
	if not id:return
	if not g.s.has("spares"):g.s.spares={}
	g.s.spares[id]=g.s.spares.get(id,0)+1
	person.erase("gun")

func store_gun():
	raid.loadout=shooter.kit_state()
	raid.loadout.erase("ammo")

func sync_gun():
	raid.rifle=shooter.weapon.id=="hunting_rifle"
	if raid.rifle:raid.repeater_owned=true
	shooter.weapon=shooter.stats_for(shooter.weapon.id)
	shooter.mag=clampi(shooter.mag,0,mini(shooter.weapon.magazine,g.s.ammo))
	shooter.reserve=g.s.ammo-shooter.mag

func select_gun(repeater):
	var id="hunting_rifle" if repeater else "38_revolver"
	shooter.give_weapon(id,false)
	shooter.switch_to_id(id)
	sync_gun()

func pick_gun(pick:int)->bool:
	if not player.armed or mount or player_down>0. or shooter.focus.active:return false
	var old=shooter.slot
	if pick==98 or pick==99:shooter.cycle_weapon(-1 if pick==98 else 1)
	else:shooter.pick_favorite(pick)
	if old==shooter.slot:return false
	sync_gun()
	return true

func loaded_rounds(id:String)->int:
	for i in shooter.weapons.size():
		var gun=shooter.weapons[i]
		if gun.id==id:
			return mini(g.s.ammo,shooter.mag if i==shooter.slot else int(gun.mag))
	return 0

func equip(which):
	match which:
		"ammo":
			var reserved=running and foes.any(func(a):return a.carrying_crate) and not Party.available_crates(self)
			if not reserved and g.economy.consume_crates(1)==1:
				var rounds=50 if g.sites("ammo") else 30
				g.s.ammo+=rounds
				sync_gun()
				g.note("One crate opened   •   +%d rounds"%rounds)
			elif emergency_crate():
				raid.emergency_case=false
				g.s.ammo+=30
				sync_gun()
				g.note("Lupe’s crate   •   +30 rounds")
			elif reserved:g.note("Stop a crate thief to recover ammunition for the warehouse.")
			elif running:g.note("No free crates. Buy ammunition in Defense between fights.")
			else:g.note("No stock available. Buy ammunition from Hale in Defense.")
		"hale":
			if g.pay(30):
				g.s.ammo+=60
				sync_gun()
		"rifle":
			var cost=Catalog.GUN_COSTS.hunting_rifle
			if has_repeater():select_gun(true)
			elif g.sites("armory") and g.s.metal>=cost.metal and g.s.wood>=cost.wood:
				g.s.metal-=cost.metal
				g.s.wood-=cost.wood
				select_gun(true)

func ransom(id):
	for p in g.s.people:
		if p.id==id and p.status=="captured" and g.pay(RANSOM_COST):
			p.status="active"
			g.note(p.name+" returned after a prisoner exchange.")

func panel(ui,key):
	if raid.get("tutorial",false) and not running:
		ui.heading("First defense   /   Hold the north road")
		ui.text("Guards fire automatically. Keep a few bananas for yourself. Press Space to run the countdown or join the fight now.")
		ui.action("Join the guards now",join_patrol)
	ui.heading("Government watch")
	ui.row("Defense against village needs","%d / %d"%[g.town.defense,g.population()])
	ui.text("A watchtower adds 2 defense plus its lookout’s level. Guards on patrol also contribute their level. A Gatling adds 4, plus 2 with a guard.")
	if g.paused and not raid.get("tutorial",false):ui.text("Time is paused. Press Space to resume the countdown and construction.")
	ui.row("Incoming",summary())
	ui.text(intel())
	ui.row("Normal warning time","%d minutes"%int(warning_hours()*60))
	ui.text("A staffed watchtower gives 2 hours, a mountain partner 4 and a radio tower 6. Guards supply their own handheld ammunition.")
	ui.row("Last action",raid.last)
	ui.heading("Defense roster")
	ui.table(["Post","Available","Effect"],[
		["Guards",g.workers("guard").size(),"Automatic patrol"],
		["Towers",g.sites("tower").size(),"One guard each • extra range"],
		["Auto turrets",g.sites("auto").size(),"Fire within 46 m"],
		["Gatlings / mortars",g.sites("gatling").size()+g.sites("mortar").size(),"E to operate in battle"]])
	if not g.landing.opening and not running:
		g.landing.drill.roster(ui)
	ui.buttons([["Hire guards",g.show_page.bind("Hiring")],["Build defenses",g.build.show_buildings.bind("Defense","tower")]])
	ui.heading("Player and turret ammunition   •   %d bananas"%g.s.ammo)
	ui.buttons([["Open 1 crate  +%d"%(50 if g.sites("ammo") else 30),equip.bind("ammo")],["Hale  +60   $30",equip.bind("hale"),g.s.cash<30]])
	if raid.rifle:ui.row("Equipped","Banana rifle   •   Double damage")
	elif has_repeater():ui.action("Equip Banana Repeater",equip.bind("rifle"))
	else:ui.action("Craft rifle   •   Armory, 5 wood and 8 metal",equip.bind("rifle"),not g.sites("armory") or g.s.metal<8 or g.s.wood<5)
	ui.text("Hold right click or V to aim. Click to fire. R reloads. Q slows time, E marks, click fires the volley. X crouches or takes cover, C crouches and H heals. Press O by a warehouse to open a crate. Revive a fallen resident with E, or knock down their captor before they escape.")
	for p in g.s.people:
		if p.status=="captured":ui.action("Exchange $%d for %s"%[RANSOM_COST,p.name],ransom.bind(p.id),g.s.cash<RANSOM_COST)

func arena(which):
	motion.reset()
	if site:
		site.queue_free()
		site=null
		player.position=saved_home
	if which!="":
		saved_home=player.position
		site=Site.new()
		add_child(site)
		var index=int(g.s.get("council",{}).get("selected",-1))
		var district=""
		if which=="village" and index>=0 and index<g.s.get("villages",[]).size():
			district=g.s.villages[index].kind
		site.make(which,district,index)
		player.position=site.point(site.on_trail(48.)) if which=="cart" else Vector3(0,0,10)
	cache_size=-1

func planar(v):return Vector2(v.x,v.z)
func ground(pt):return Vector3(pt.x,0,pt.y) if site else g.land.ground(pt)

func rebuild():
	cache_size=g.s.buildings.size()
	structures_revision=g.land.revision
	sight_bonus=not site and not g.sites("light").is_empty()
	drills=not g.sites("barracks").is_empty()
	obstacles.clear()
	cells.clear()
	field=null
	traps.clear()
	posts.clear()
	if site:
		# One shared, metre-resolution escape grid. Only consult it on collision,
		# when a unit actually needs a way around a building or a barricade.
		field=AStarGrid2D.new()
		field.region=site.limits
		field.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		field.update()
		for shape in site.shapes:
			add_obstacle(shape,{},site.heights.get(shape,0.))
			var pad=shape.grow(.65)
			var corner=Vector2i(pad.position.ceil())
			var bounds=Rect2i(corner,Vector2i(pad.end.floor())-corner+Vector2i.ONE)
			if bounds.intersects(field.region):field.fill_solid_region(bounds.intersection(field.region))
		return
	for b in g.s.buildings:
		if b.progress<1. or b.hp<=0:continue
		if b.kind in ["trench","peel","mine_trap"]:traps.append(b)
		if b.kind in ["gatling","auto","mortar"]:posts.append(b)
		if b.kind in ["dirt","gravel","paved","bridge","rail","trench","peel","mine_trap","farm","field","park","dock","pool"]:continue
		var size=Catalog.size_of(b)
		add_obstacle(Rect2(g.pos(b)-size*.5,size),b)
		if b.kind=="office":
			add_obstacle(Rect2(g.pos(b)+Catalog.BENCH-Vector2(1.1,.43),Vector2(2.2,.86)),b)

	if "forest_cover" in g.land:
		for item in g.land.forest_cover:
			if item[3] and item[3][4]:continue
			if g.s.cleared.has(item[2]):continue
			add_obstacle(item[0],{},item[1])

# Broad phase for character movement and the shoulder camera in crowded towns.
func add_obstacle(shape:Rect2,building,height=0.):
	var area=shape.grow(.3)
	var o={"shape":shape,"building":building,"area":area,"height":height}
	obstacles.append(o)
	for x in range(floori(area.position.x/12.),floori(area.end.x/12.)+1):
		for z in range(floori(area.position.y/12.),floori(area.end.y/12.)+1):
			var key=Vector2i(x,z)
			if not cells.has(key):cells[key]=[]
			cells[key].append(o)

func camera_point(eye:Vector3,desired:Vector3):
	var at=eye
	for i in range(1,17):
		var probe=eye.lerp(desired,i/16.)
		var pt=planar(probe)
		if probe.y<ground(pt).y+.25:break
		var o=solid(pt,true)
		if o and (o.height>1.3 or o.shape.size.y>1. or o.building.get("kind","")!="") and probe.y<ground(pt).y+obstacle_height(o):break
		at=probe
	# Pull in immediately at a wall, ease back as the shoulder clears it.
	var reach=at.distance_to(eye)
	shooter.camera_reach=minf(reach,shooter.camera_reach+get_process_delta_time()*5.)
	at=eye.move_toward(at,shooter.camera_reach)
	player.visible=shooter.camera_reach>.8
	return at

func solid(pt,friend=false):
	var key=Vector2i(floori(pt.x/12.),floori(pt.y/12.))
	if not cells.has(key):return {}
	for o in cells[key]:
		if o.building:
			if o.building.hp<=0 or (friend and o.building.kind=="gate"):continue
		if o.area.has_point(pt):return o
	return {}

# Sample the same ground the soldiers stand on. Even elevated positions
# need a clear line over the ridge, while mortar arcs can still pass over it.
func terrain_blocks(a:Vector3,b:Vector3)->bool:
	if site:return false
	var start=planar(a)
	var end=planar(b)
	if not Rect2(start,end-start).abs().grow(.1).intersects(Pass.BOUNDS):return false
	var steps=ceili(start.distance_to(end)/1.25)
	for i in range(1,steps):
		var t=float(i)/steps
		if g.land.height_at(start.lerp(end,t))>lerpf(a.y,b.y,t):return true
	return false

func obstructed(a:Vector3,b:Vector3,high=false,from_muzzle=false):
	if terrain_blocks(a if from_muzzle else a+Vector3.UP*1.35,b+Vector3.UP*1.35):return true
	if high:return false
	var p=planar(a)
	var diff=planar(b)-p
	var path=Rect2(p,diff).abs().grow(.02)
	for o in obstacles:
		var rect:Rect2=o.shape
		if not path.intersects(rect) or rect.has_point(p) or rect.has_point(p+diff):continue
		if o.building and o.building.hp<=0:continue
		if (o.building and o.building.kind=="barricade") or (o.height>0. and o.height<1.3):
			# Standing riflemen can see over a waist-high barricade. A
			# founder tucked down behind it stays completely concealed.
			if rect.grow(2.).has_point(p):continue
			if not shooter.tucked or not b.is_equal_approx(player.position):continue
		var enter=0.
		var leave=1.
		for i in 2:
			if absf(diff[i])<.0001:
				if p[i]<rect.position[i] or p[i]>rect.end[i]:leave=-1.
			else:
				var x=(rect.position[i]-p[i])/diff[i]
				var y=(rect.end[i]-p[i])/diff[i]
				enter=maxf(enter,minf(x,y))
				leave=minf(leave,maxf(x,y))
		if leave>=enter:return true
	return false

func clear_units():
	shooter.cancel()
	motion.reset()
	for a in foes+friends+departing:a.queue_free()
	departing.clear()
	foes.clear()
	friends.clear()
	if active_ship:
		active_ship.queue_free()
		active_ship=null
	pending=0
	running=false
	scope.clear(self)
	gun_cool.clear()
	player_down=0.
	player.revive()
	overlay.hide()

func free_spot(pt):
	if can_walk(pt):return ground(pt)
	for r in range(1,28):
		for j in 12:
			var p=pt+Vector2.RIGHT.rotated(j*TAU/12)*r
			if can_walk(p):return ground(p)
	return ground(pt)

func start(kind,strength):
	clear_units()
	mode=kind
	shooter.reset_gun()
	raid.stolen=0
	if raid.get("tutorial",false):raid.erase("dispatch")
	rebuild()
	running=true
	hp=maxi(45,raid.hp)
	elapsed=0.
	next_ai=0.
	batch=0
	next_wave=0.
	pending=maxi(1,int(strength))
	if not site and not raid.get("orders",false) and Founder.owned(g.s,34):pending=maxi(1,pending-g.s.villages.filter(func(v):return v.partner).size())
	var duty=Posts.assignments(g.workers("guard"),g.s.buildings) if not site else {}
	var guards=0
	var base=Vector2(0,13) if site else Vector2(0,-12)
	if mode=="naval":base=Vector2(0,45)
	if mode in ["thieves","saboteurs"]:base=Vector2(-32,22)
	if not site and player.position.distance_to(ground(base))>90.:player.position=free_spot(base)
	if site and site.chair:
		site.chair.hide()
		for n in site.get_children():
			if n is Label3D:n.hide()
	for p in g.s.people:
		if mode=="cart":break
		if p.status!="active":continue
		var guard=p.role=="guard"
		if site and mode!="palace" and (not guard or guards>=(4 if Founder.owned(g.s,18) else 3)):continue
		var i=friends.size()
		var a=Actor.new()
		add_child(a)
		var armed=guard or mode=="palace" or p.get("gun","")!=""
		a.outfit("guard" if armed else "villager",i,p)
		var pt=base+Vector2((i%8-3.5)*2,2.5*floorf(i/8.))
		if guard and not site and p.get("watch","")=="road":
			pt=preload("res://scripts/hq/collection_route.gd").ROAD+Vector2(-1.6+3.2*(guards%2),2.+2.*floori(guards/2.))
		elif guard and not site and p.get("watch","")=="dock":
			var docks=g.sites("dock")
			if docks:pt=g.pos(docks[0])+Vector2(guards%3-1,-2.-floori(guards/3.))
		elif guard and duty.has(int(p.id)):
			var assigned=duty[int(p.id)]
			pt=g.pos(assigned)
			if assigned.kind=="gatling":a.turret=assigned
			a.tower=true
		elif not armed:pt=Vector2((i%9-4)*3,7+2*floorf(i/9.))
		if guard:guards+=1
		a.position=ground(pt)+Vector3.UP*Posts.deck_height() if a.tower and not a.turret else free_spot(pt)
		a.cooldown=rng.randf_range(.15,1.)
		friends.append(a)
	if mode=="naval":
		active_ship=Node3D.new()
		add_child(active_ship)
		active_ship.position=Vector3(-9,0,105)
		Coast.launch(active_ship,1)
	if mode=="cart":
		g.note("Solo ambush   •   Follow the yellow diamond. C to sneak, X to take cover.")
	elif mode=="village":
		g.note("%d soldiers on the %s road   •   Take cover by the flag"%[pending,"north" if site.approach.y<0 else "south"])
	else:g.note("%s   •   %d soldiers approaching"%[NAMES.get(mode,mode),pending])
	send_wave()

func send_wave():
	batch+=1
	var count=mini(18,pending)
	pending-=count
	next_wave=elapsed+14.
	if mode=="palace":
		var callout="Front steps" if batch==1 else ("West gate" if batch%2==0 else "East gate")
		if batch>1 and not pending:callout="Final guard   •   Both gates"
		g.note("Palace wave %d   •   %s   •   %d troops"%[batch,callout,count])
	var rear=Party.support_count(count,rng)
	for i in count:
		var lateral=(i%9-4)*2.8+rng.randf_range(-.9,.9)
		var depth=4.*floorf(i/9.)+rng.randf_range(0.,2.)
		var pt=Vector2(lateral,-76-depth)
		var lane=0.
		if site:
			pt=Vector2(lateral,-39-depth)
			if mode=="village":
				# town/competition.raid_approach starts 105 m from the flag.
				pt=Site.FLAG+site.approach*(105.+floori(i/3.)*1.8)+Vector2((i%3-1)*1.65,0)
			elif mode=="cart":
				var z=Site.WAGON.y+4.-floori(i/2.)*3.
				pt=site.on_trail(z)+Vector2(2. if i%2 else -2.,0)
			if mode=="palace" and batch>1:
				var wing=-1 if batch%2==0 else 1
				if not pending and i%2:wing=-wing
				pt=Vector2(wing*(37.+depth),-29.+lateral)
				# Do not spawn reinforcements right on a flanking player.
				if pt.distance_to(planar(player.position))<23.:pt.x=-pt.x
		elif mode=="naval":pt=Vector2(-9+lateral,76-depth)
		elif mode=="saboteurs" or (mode=="pincer" and i%2):pt=Vector2(-82-depth,lateral)
		elif mode=="thieves":pt=Vector2(-68-depth,28+lateral)
		elif mode in ["infantry","pincer"]:
			# One file on each wheel track. Only the northern pincer uses the cut.
			var rank=int(i/2) if mode=="pincer" else i
			lane=-.95 if rank%2==0 else .95
			pt.y=Pass.START-rank*1.68
			pt.x=Pass.lane(pt.y)+lane
		var a=Actor.new()
		add_child(a)
		a.position=free_spot(pt)
		if mode=="naval":
			a.set_meta("deck",Vector3((i%5-2)*.82,.76,-4.1+floori(i/5.)*1.92+.38*(i%2)))
			# Keep the destination fixed as the soldier moves off the ship.
			a.set_meta("landing",Vector2(-9.+a.get_meta("deck").x*2.,72.))
			a.position=active_ship.to_global(a.get_meta("deck"))
		a.outfit("soldier",i+batch)
		Party.assign(self,a,i,count,rear,pt)
		a.add_to_group("aliens")
		a.column_lane=lane
		a.face(Vector3.ZERO)
		if mode=="cart":
			a.label.hide()
			a.face(a.position+Vector3.FORWARD)
		a.cooldown=rng.randf_range(.5,2.)
		foes.append(a)

func remaining():
	var n=pending
	for a in foes:
		if a.hp>0:n+=1
	return n

func closest(pt,targets,range_m=INF):
	var best=null
	var dist=range_m*range_m
	for a in targets:
		if a.hp<=0:continue
		var d=pt.distance_squared_to(a.position)
		if d<dist:
			best=a
			dist=d
	return best

func can_walk(pt):
	if site:
		if not site.limits.has_point(Vector2i(pt.round())):return false
	elif pt.x< -399 or pt.x>399 or pt.y< -679 or pt.y>119:return false
	elif g.land.ground(pt).y<-.65:return false
	return not solid(pt,true)

func step_hero(dt):
	if not g.third:player.show()
	player.velocity=Vector3.ZERO
	var duck=false
	if mount and (mount.hp<=0 or not g.third):scope.leave(self)
	if not g.third or player_down or mount:
		motion.reset()
		motion.release_cover(shooter)
		motion.fatigue(dt,false,shooter.tired)
	if g.third and not g.page and not player_down:
		motion.update_cover(self,dt)
		shooter.advance(dt)
		duck=(not shooter.peeking) if shooter.cover else (shooter.crouch_toggled or shooter.intent.get("crouch_hold",false) or Input.is_key_pressed(KEY_CTRL))
		duck=duck and not mount and not shooter.riding and not shooter.climbing and not shooter.mantling
		if not mount:motion.move(self,dt,duck)
		shooter.view(dt,duck)
		if g.has_method("update_camera"):g.update_camera()
		var forward=-g.camera.global_basis.z
		player.aim=player.position+Vector3.UP*1.5+forward*50
		if mount:scope.step(self,dt)
	if g.third and not g.page and not player_down and not mount:
		player.cooldown=maxf(0.,player.cooldown-dt)
		player.recoil=maxf(0.,player.recoil-dt)
		shooter._animate(dt)
		if shooter.riding:motion.donkey.pose(dt)
	else:player.pose(dt,g.camera,duck,motion)

func emergency_crate():
	return running and raid.get("tutorial",false) and raid.get("emergency_case",false)

func resupply_point():
	if not running or site or player_down or g.s.ammo>12 or mount:return Vector3.INF
	if not Party.available_crates(self) and not emergency_crate():return Vector3.INF
	var nearest=Vector3.INF
	for b in g.s.buildings:
		if b.kind not in Party.STORES or b.progress<1. or b.hp<=0:continue
		var at=ground(g.pos(b))
		if at.distance_squared_to(player.position)<nearest.distance_squared_to(player.position):nearest=at
	return nearest

func context_hint():
	if shooter.focus.active or not running:return ""
	if mode=="cart" and site and not site.alerted:
		return "Wagon   •   %d m     •     C   Sneak     •     X   Take cover"%ceili(player.position.distance_to(site.point(Site.WAGON)))
	if player_down:return "Knocked out   •   Recovering in %d s"%ceili(player_down)
	if remaining()==0:return "The patrol has broken   •   The soldiers are running away" if not raid.stolen else "The thieves are getting away"
	if mount:return ("Mortar   •   Aim at ground 12–80 m   •   %d shells"%floori(g.s.ammo/5.) if mount.kind=="mortar" else "Gatling   •   Hold fire   •   45 m")+"     E   Leave gun"
	var downed=aid_target()
	if downed:return "E   Revive "+downed.person.name
	if not site and g.get("crates"):
		if g.s.get("manual_case",{}) and g.crates.action(g):
			return "O   Open this crate   •   +%d bananas for ammunition and healing"%g.crates.rounds(g)
		var near=g.crates.near(g,planar(player.position))
		if near and near.kind in Party.STORES:
			if Party.available_crates(self)>0:
				return "O   Open a crate   •   +%d bananas for ammunition and healing"%g.crates.rounds(g)
			if emergency_crate():return "O   Open a crate from Lupe   •   +30 bananas for ammunition and healing"
	if g.s.ammo<=12:
		if resupply_point().is_finite():return "%d bananas left   •   Go to a warehouse and press O to open a crate"%g.s.ammo
		for a in foes:
			if a.carrying_crate:return "Stop the crate thief   •   %d m   •   Recover a crate for the warehouse"%roundi(a.position.distance_to(player.position))
		return "%d bananas left   •   Buy ammunition from Hale in Defense between fights"%g.s.ammo
	for a in foes:
		if a.captive:return "Stop the soldier carrying %s   •   %d m"%[a.captive.person.name,roundi(a.position.distance_to(player.position))]
		if a.carrying_crate:return "Stop the crate thief   •   %d m"%roundi(a.position.distance_to(player.position))
	if raid.get("tutorial",false) and not site:
		if hp<=65:return "H   Eat a banana for 10 HP    •    C   Crouch to reduce incoming hits"
		for a in friends:
			if a.person.status=="down":return "Run to %s with Shift   •   Press E nearby to revive before capture"%a.person.name
		if elapsed<4.:return "Watch the road bend   •   Red dots mark soldiers   •   Aim with right click or V"
		if elapsed<12.:return "Q   Slow time   •   E   Mark each target   •   Click once to fire at every X"
		if elapsed<16.:return "Two body hits or one headshot   •   Your guards fire automatically"
	var gun=near_post()
	if gun:return "E   Operate "+Catalog.ITEMS[gun.kind].title
	return "Left click   Fire     •     X   Crouch / cover     •     H   Heal     •     E   Revive"

func aid_target():
	for a in friends:
		if a.person.status=="down" and not a.carrier and player.position.distance_to(a.position)<5.:return a
	return null

func near_post():
	for b in posts:
		if b.hp>0 and b.kind!="auto" and planar(player.position).distance_to(g.pos(b))<5.:return b
	return {}

func input(event):
	if not g.third or g.page or player_down or g.build.selected or g.paused:return false
	if not mount and shooter.input_event(event):return true
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_H or event.physical_keycode==KEY_H:
			if hp<100 and g.s.ammo>0:
				g.s.ammo-=1
				hp=mini(hp+10,100)
				raid.hp=hp
				Sfx.play_ui(self,"pluck",-10.)
			return true
		if running and (event.keycode==KEY_E or event.physical_keycode==KEY_E):
			if mount:scope.leave(self)
			else:
				var citizen=aid_target()
				if citizen:
					citizen.revive()
					g.note("Back on their feet   •   "+citizen.person.name)
				else:scope.enter(self,near_post())
			return true
	if running and event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		fire()
		return true
	return false

func mortar_landing(origin:Vector3,ray:Vector3,reach:float):
	# Shots between soldiers still hit the ground and splash nearby targets.
	var dist=0.
	while dist<reach:
		dist=minf(reach,dist+1.)
		var at=origin+ray*dist
		var surface=ground(planar(at))
		if at.y<=surface.y:return surface
	return origin+ray*reach

func fire():
	if player.cooldown>0. or not running:return
	if not mount:shooter.fire()
	else:fire_mount()

# Headquarters terrain is a height field. Supply the founder's ordinary
# camera ray and muzzle ray with the nearest solid hit in this scene.
func shot_target(origin:Vector3,end:Vector3) -> Dictionary:
	var best={}
	var limit=origin.distance_squared_to(end)
	var line=end-origin
	for foe in foes:
		if foe.hp<=0:continue
		var height=1.19 if foe.tactics.phase=="duck" else 2.
		var center=foe.position+Vector3.UP*height*.5
		var along=clampf((center-origin).dot(line)/maxf(.0001,line.length_squared()),0.,1.)
		if center.distance_squared_to(origin+line*along)>2.25:continue
		# Geometry3D's cylinder runs along Z. Soldiers stand along Y.
		var start=origin-center
		var finish=end-center
		var shape=Geometry3D.segment_intersects_cylinder(Vector3(start.x,start.z,start.y),Vector3(finish.x,finish.z,finish.y),height,SHOT_RADIUS)
		if not shape:continue
		var point=center+Vector3(shape[0].x,shape[0].z,shape[0].y)
		var dist=origin.distance_squared_to(point)
		if dist>=limit:continue
		limit=dist
		best={"position":point,"normal":Vector3(shape[1].x,shape[1].z,shape[1].y),"collider":foe}
	return best

func obstacle_height(o):
	if o.get("height",0.)>0.:return o.height
	var kind=o.building.get("kind","")
	if kind=="barricade" or (not kind and minf(o.shape.size.x,o.shape.size.y)<1. and maxf(o.shape.size.x,o.shape.size.y)>1.):return 1.05
	return 2.4 if kind in ["wall","steel_wall","stone_wall","tower"] else 4.5

func trace_shot(origin:Vector3,end:Vector3,include_people=true) -> Dictionary:
	var hit=shot_target(origin,end) if include_people else {}
	var stop=hit.get("position",end)
	var segment=Rect2(planar(origin),planar(stop)-planar(origin)).abs().grow(.02)
	for obstacle in obstacles:
		if not segment.intersects(obstacle.shape):continue
		var b=obstacle.building
		if b and b.hp<=0:continue
		var rect=obstacle.shape
		var foot=ground(rect.position)
		var height=obstacle_height(obstacle)
		var box=AABB(foot-Vector3.UP*.35,Vector3(rect.size.x,height+.35,rect.size.y))
		var point=box.intersects_segment(origin,stop)
		if point!=null and not box.has_point(origin):
			stop=point
			hit={"position":stop,"normal":(origin-stop).normalized(),"collider":null}
	var steps=ceili(origin.distance_to(stop)/.75)
	for i in range(1,steps+1):
		var point=origin.lerp(stop,float(i)/steps)
		var at=ground(planar(point))
		if point.y<=at.y:return {"position":at,"normal":Vector3.UP,"collider":null}
	return hit

func fire_mount():
	scope.fire(self)

func hit_soldier(hit,head):
	# Keep the original fruit impact audible at range for both pistol and turret.
	Sfx.play_ui(self,"splat",-9.,.12)
	var opening=not hit.has_meta("founder_hit")
	hit.set_meta("founder_hit",true)
	hit.tracking_founder=true
	if opening and Founder.owned(g.s,7):hit.slow=2.
	var multiplier=2 if opening and Founder.owned(g.s,30) else 1
	damage(hit,multiplier*(2 if head or raid.rifle else 1),player)
	if opening and Founder.owned(g.s,36):
		for other in foes:
			if other!=hit and other.position.distance_squared_to(hit.position)<=9.:damage(other,1)
	if hit.hp<=0:shooter.focus.energy=minf(shooter.focus.MAX,shooter.focus.energy+shooter.focus.KILL_GAIN)

func blast(center,radius,limit):
	var n=0
	for a in foes:
		if a.hp>0 and center.distance_to(a.position)<radius:
			damage(a,2)
			n+=1
			if n>=limit:break
	for i in 8:
		var dir=Vector3(1,.35,0).rotated(Vector3.UP,i*TAU/8)
		Fruit.shot(self,center+Vector3.UP,center+dir*radius)
	Sfx.play(self,"impact_metal",center,-4.)

func damage(a,points,source=null):
	if a.hp<=0:return
	if a.hero and hp<25 and Founder.owned(g.s,8):points=roundi(points*.6)
	a.hp=maxi(0,a.hp-points)
	if a.enemy:
		overlay.hit=.17
		a.rig.set_mood("hurt",.28)
		a.flinch=1.
		if a.hp>0:
			Sfx.play(self,"hit_alien",a.aim_point(),-4.,.12,60.)
		else:
			Party.release(self,a,false)
			var push=a.position-source.position if source else a.global_basis.z
			a.knock(push.slide(Vector3.UP).normalized())
			Sfx.play(self,"alien_die",a.aim_point(),0.,.12,120.)
			Fruit.splat(self,a.aim_point(),Vector3.UP,true)
			if raid.get("tutorial",false) and not site:
				raid.dispatch=planar(a.position)
			g.s.kills+=1
			g.earn(1)
	elif a.hero:
		overlay.hurt=.36
		if source:
			var incoming=g.camera.global_basis.inverse()*(source.position-a.position)
			var bearing=Vector2(incoming.x,incoming.z).normalized()
			shooter._hurt_side=bearing.x if absf(bearing.x)>.24 else (.37 if bearing.x>=0. else -.37)
			shooter._hurt_left=.34
			overlay.edges.set_shader_parameter("direction",bearing)
			overlay.arrows.add(atan2(bearing.x,-bearing.y))
		shooter.add_shake(clampf(.3+points/40.,.3,.8))
		Sfx.play(self,"hurt",a.position,-10.)
		if source and source.enemy and hp>0 and not g.s.get("healing_lesson",false) and g.get("ui"):
			# The normal event queue waits until the raid ends. This lesson
			# must freeze combat on the first hit while it is still useful.
			g.s.healing_lesson=true
			g.ui.modal("You’ve been hit   •   %d / 100 HP"%hp,
				"Press H to eat a banana and restore 10 health. Every banana you eat also costs you one shot.\n\nNeed more? Stand beside your warehouse and press O to open a crate. Each crate holds 30 bananas for healing or ammunition.",
				[["Back to the fight",Callable()]],true)
			g.cursor()
		if hp==0:
			player_down=5. if Founder.owned(g.s,19) else 10.
			shooter.cancel()
			player.knock()
			scope.leave(self)
			g.note("Knocked out   •   Use the armory to improve your rifle and bring guards." if running else "Knocked out   •   Recovering at the office")
	else:
		if a.hp==0:
			a.knock()
			if a.tower:
				a.tower=false
				a.turret={}
				a.position=free_spot(planar(a.position))
			g.note(a.person.name+" is down! Press E nearby to revive them before a soldier reaches them.")

func break_site(b,points):
	if not b or b.hp<=0:return
	var resist=WALLS.get(b.kind,1.)
	b.hp=maxf(0.,b.hp-points*resist)
	if b.hp==0:
		cache_size=-1
		if g.get("town"):g.town.stats()
		g.land.refresh()
		if b.kind not in ["mine_trap","peel"]:g.note("Ruined   •   "+Catalog.ITEMS[b.kind].title+"   •   Select the building to repair")

func nearest_asset(pt):
	var target=null
	var distance=INF
	for o in obstacles:
		var b=o.building
		if not b or b.hp<=0 or b.kind in WALLS:continue
		if mode=="thieves" and b.kind not in Party.STORES:continue
		var gap=pt.distance_squared_to(g.pos(b))
		if gap<distance:
			target=b
			distance=gap
	return target

func nav_cell(pt:Vector2):
	var tile=Vector2i(pt.round())
	if field.is_in_boundsv(tile) and not field.is_point_solid(tile):return tile
	var best=tile
	var distance=INF
	for x in range(-2,3):
		for z in range(-2,3):
			var other=tile+Vector2i(x,z)
			if not field.is_in_boundsv(other) or field.is_point_solid(other):continue
			var d=pt.distance_squared_to(Vector2(other))
			if d<distance:
				distance=d
				best=other
	return best

# Homes change as players build, so only allocate a grid on the first
# blocked approach of a raid. Wall contact still requires a physical breach.
func home_grid():
	field=AStarGrid2D.new()
	field.region=Rect2i(-107,-96,215,195)
	field.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	field.update()
	for obstacle in obstacles:
		var rect=obstacle.shape.grow(.58)
		var first=Vector2i(rect.position.ceil())
		var clipped=Rect2i(first,Vector2i(rect.end.floor())-first+Vector2i.ONE).intersection(field.region)
		if clipped.has_area():field.fill_solid_region(clipped)

func seek(a,to,speed):
	var p=planar(a.position)
	var target=planar(to)
	if a.last_goal.distance_squared_to(target)>16.:a.route.clear()
	a.last_goal=target
	if a.blocked and not field and not site:home_grid()
	if field and a.blocked:
		a.blocked=false
		var start=nav_cell(p)
		var end=nav_cell(target)
		if field.is_in_boundsv(start) and field.is_in_boundsv(end):
			a.route=field.get_point_path(start,end,true)
		# Follow enough of the path to round the corner, then retarget.
		a.route.resize(mini(12,a.route.size()))
	while a.route and p.distance_squared_to(a.route[0])<.36:a.route.remove_at(0)
	if a.route:target=a.route[0]
	var direction=(target-p).normalized()
	a.velocity=Vector3(direction.x,0,direction.y)*speed*(.27 if a.slow>0. else 1.)
	a.face(to)

func march(a,dt):
	if a.velocity==Vector3.ZERO or a.tower:return
	var p=planar(a.position)
	var step=planar(a.velocity)*dt
	var block=solid(p+step,not a.enemy)
	if block:
		if a.enemy and a.hp>0 and block.building and not (a.captive or a.carrying_crate) and (block.building.kind in WALLS or mode=="saboteurs"):
			a.velocity=Vector3.ZERO
			if a.cooldown<=0:
				a.cooldown=1.35
				a.recoil=.2
				break_site(block.building,38 if mode=="saboteurs" else 17)
				Sfx.play(self,"impact_wood",a.position,-11.)
			return
		if a.hp>0:a.blocked=true
		var side=step.orthogonal()
		if side.dot(p-block.shape.get_center())<0:side=-side
		if not solid(p+side,true):step=side
		elif not solid(p-side,true):step=-side
		else:return
	# Avoid stepping inside a squadmate when leaving a firing position
	# or returning to the column. Defeated troops can run straight through.
	if a.hp>0 and not a.column_lane:
		for mate in (foes if a.enemy else friends):
			if mate==a or mate.tower or mate.hp<=0:continue
			var away=p-planar(mate.position)
			if (away+step).length_squared()>=.81 or away.dot(step)>=0.:continue
			if step!=planar(a.velocity)*dt:return
			var tangent=away.normalized().orthogonal()
			if tangent.dot(step)<0.:tangent=-tangent
			step=tangent*step.length()
			if solid(p+step,not a.enemy):return
	a.position=ground(p+step)

func sheltered(a):
	if a.hero and (shooter.crouching or shooter.tucked):return true
	for t in traps:
		if t.kind=="trench" and g.pos(t).distance_to(planar(a.position))<2:return true
	return false

# Standing up to aim does not make a sound. Once spotted, break the
# soldier's line of sight before sneaking past them again.
func notices_founder(a):
	if hp<=0:return false
	var delta=player.position-a.position
	var low=shooter.crouching or shooter.cover!=null
	var distance=delta.length()
	if not low and Founder.owned(g.s,15):distance*=2.
	var facing=planar(-a.global_basis.z).dot(planar(delta).normalized())
	var noise=planar(player.velocity).length()
	if not a.tracking_founder and not Soldier.notices_motion(distance,facing,noise,low):
		return false
	a.tracking_founder=not obstructed(a.position,player.position,player.tower)
	return a.tracking_founder

const RIFLE_RANGE=45.
const RIFLE_INTERVAL=1.
const RIFLE_ACCURACY=.33

func alert_escort():
	if not site or mode!="cart":return
	if not site.alerted:
		site.alerted=true
		g.note("The escort is alerted   •   Break their line of sight behind rocks and trees.")
		for a in foes:
			if a.hp<=0:continue
			a.label.show()
			a.cooldown=maxf(a.cooldown,.45)
			a.face(player.position)
	site.last_seen=player.position

func decide_enemy(a):
	if mode=="cart" and not site.alerted:
		# Sentries watch the road ahead. A crouched approach from the
		# rear is silent under the old patrol sight and hearing rules.
		var d=a.position.distance_to(player.position)
		if d>36. or (d>2.5 and not notices_founder(a)) or obstructed(a.position,player.position):
			a.velocity=Vector3.ZERO
			return
		alert_escort()
	for t in traps:
		if t.hp<=0 or t.kind=="trench" or g.pos(t).distance_to(planar(a.position))>1.7:continue
		if t.kind=="mine_trap":
			blast(a.position,5.,4)
		else:a.slow=5.
		break_site(t,100.)
		if a.hp<=0:return
	if a.captive or a.carrying_crate:
		Party.escape(self,a)
		return
	if mode=="thieves" and a.support and not foes.any(func(other):return other.hp>0 and not other.support):
		Party.withdraw(self,a)
		return
	var victim=closest(a.position,friends.filter(func(ally):return ally.armed) if mode=="thieves" else friends)
	var regular=mode not in ["thieves","saboteurs","palace"]
	var reach=RIFLE_RANGE if regular else 19.+a.slot%4
	# Split the two files' fire when the founder is visible. Otherwise a
	# pair of guards slightly farther forward takes every shot in the raid.
	if notices_founder(a):
		if mode=="cart":site.last_seen=player.position
		var player_range=a.position.distance_to(player.position)
		var focus=regular and player_range<=reach and (a.slot%2==0 or (victim and obstructed(a.position,victim.position,victim.tower)))
		if focus or not victim or player_range<a.position.distance_to(victim.position):victim=player
	if a.column_lane!=0.:
		var close=victim and a.position.distance_squared_to(victim.position)<reach*reach and not obstructed(a.position,victim.position,victim.tower)
		# Keep the file on the road between volleys. Cutting straight
		# across the ridge after firing would lose sight of the player.
		if a.position.z<Pass.MOUTH:
			var z=a.position.z+1.9
			var gradient=Pass.slope(z)
			var x=Pass.lane(z)+a.column_lane*sqrt(1.+gradient*gradient)
			seek(a,ground(Vector2(x,z)),3.85)
			if close and a.cooldown<=0.:fire_enemy(a,victim,regular)
			return
		a.column_lane=0.
	# The rear section holds a firing position. Assault troops keep
	# moving even while their rifle is cycling or they are under fire.
	var advance=mode in ["infantry","pincer","naval","thieves","village"]
	var covering=a.support if advance else regular and (a.slot%2==0 or a.hp<2)
	if covering and a.column_lane==0.:
		if a.tactics.step(self,a,victim,reach):return
		if a.tactics.phase=="fire":victim=a.tactics.mark
	var moving=advance and not covering
	if moving and not raid.get("tutorial",false):
		if Party.advance(self,a,victim):return
		if not victim or a.position.distance_to(victim.position)>reach or obstructed(a.position,victim.position,victim.tower):return
	if not site and not covering and raid.get("tutorial",false):
		# Use the same range as other patrols. Press on to the warehouse between shots.
		var point=Course.next_point(planar(a.position),Course.warehouse(g))
		# Fan out across the barricade and leave a rank of space behind
		# the first pair, even when a post stops the column completely.
		var can_shoot=victim and a.position.distance_to(victim.position)<=reach and a.cooldown<=0. and not obstructed(a.position,victim.position,victim.tower)
		if point==Course.ROAD and not can_shoot:
			point.x+=(-1. if (a.slot-batch)%2==0 else 1.)
			for other in foes:
				if other==a or other.hp<=0 or other.slot>=a.slot or other.slot%2!=a.slot%2:continue
				var gap=planar(other.position)-planar(a.position)
				if gap.y>=0 and gap.length_squared()<2.25:
					a.velocity=Vector3.ZERO
					a.face(ground(point))
					return
		if planar(a.position).distance_to(Course.warehouse(g))<8.:
			if Party.advance(self,a,victim):return
		else:seek(a,ground(point),3.4)
		if not can_shoot:return
	var building=nearest_asset(planar(a.position)) if not site and mode=="saboteurs" else null
	if building and (not victim or a.position.distance_to(victim.position)>10.):
		seek(a,ground(g.pos(building)),4.3)
		return
	if not victim:
		# Keep advancing on the objective even if the last defender is hidden.
		var rally=Vector2.ZERO if site else office_pos()+Vector2(0,9)
		if mode=="cart":rally=planar(site.last_seen)
		if planar(a.position).distance_to(rally)>2.:seek(a,ground(rally),3.25)
		else:a.velocity=Vector3.ZERO
		return
	var gap=a.position.distance_to(victim.position)
	if gap>reach or obstructed(a.position,victim.position,victim.tower):
		seek(a,victim.position,3.25+a.slot%5*.25)
		return
	if not moving:a.velocity=Vector3.ZERO
	fire_enemy(a,victim,regular)

func fire_enemy(a,victim,regular):
	a.face(victim.position)
	if a.cooldown>0.:return
	a.cycling_rifle=regular
	a.cooldown=RIFLE_INTERVAL if regular else rng.randf_range(1.8,2.9)
	a.recoil=.2
	var accuracy=RIFLE_ACCURACY if regular else (.37 if victim.tower else .57)
	var hit=rng.randf()<(.19 if sheltered(victim) else accuracy)
	var target=a.aim if hit else a.aim+Vector3(1.3,1.,0)
	Fruit.shot(self,a.position+Vector3.UP*1.4,target)
	if a.tactics.phase=="fire":a.tactics.bursts-=1
	if hit:damage(victim,14 if mode=="palace" else 11,a)

func decide_friend(a):
	if not a.armed:return
	if a.turret and a.turret.hp<=0:
		a.tower=false
		a.turret={}
	var enemy=closest(a.position,foes)
	if not enemy:
		a.velocity=Vector3.ZERO
		return
	# Hold the mouth of the pass instead of charging over the blind ridge.
	var reach=55. if a.tower else (34. if sight_bonus else 27.)
	if a.tactics.step(self,a,enemy,reach):return
	if a.tactics.phase=="fire":enemy=a.tactics.mark
	var gap=a.position.distance_to(enemy.position)
	if mode=="village" and gap>reach and planar(a.position).distance_to(Site.FLAG)>27.:
		a.velocity=Vector3.ZERO
		a.face(enemy.position)
		return
	if gap>reach or obstructed(a.position,enemy.position,a.tower):
		if not a.tower:
			if enemy.column_lane!=0. and a.person.get("watch","")!="dock":
				a.velocity=Vector3.ZERO
				a.face(enemy.position)
			elif not site and enemy.position.z>76. and a.position.z>=69.:a.velocity=Vector3.ZERO
			else:seek(a,enemy.position,3.8)
		return
	a.velocity=Vector3.ZERO
	a.face(enemy.position)
	if a.cooldown>0.:return
	if a.turret:
		if a.turret==mount or g.s.ammo<1:return
		g.s.ammo-=1
	var skill=a.person.level if a.person.role=="guard" else 1
	a.cooldown=.4 if a.turret else rng.randf_range(1.6,2.4)*(.86 if drills else 1.)
	a.recoil=.2
	var chance=Perks.guard_accuracy(g.s,skill) if a.person.role=="guard" else 25
	var hit=rng.randf()<chance*.01
	Fruit.shot(self,a.position+Vector3.UP*1.3,a.aim if hit else a.aim+Vector3(1.4,1.,0))
	Sfx.play(self,"shot",a.position,-14.)
	if a.tactics.phase=="fire":a.tactics.bursts-=1
	if hit:
		var repeater=a.person.get("gun","")=="hunting_rifle" if a.person.has("gun") else has_repeater() and a.person.role=="guard"
		damage(enemy,enemy.hp if rng.randf()<.25 else (2 if repeater and not a.turret else 1))

func auto_fire():
	for b in posts:
		if b.kind!="auto" or b.hp<=0 or gun_cool.get(b.id,0.)>elapsed or g.s.ammo<=0:continue
		var at=ground(g.pos(b))+Vector3.UP*2.2
		var a=closest(at,foes,46.)
		if not a or terrain_blocks(at,a.position+Vector3.UP*1.3):continue
		gun_cool[b.id]=elapsed+.51
		g.s.ammo-=1
		Fruit.shot(self,at,a.position+Vector3.UP)
		if rng.randf()<.77:damage(a,1)

func rescue_clock(a,dt):
	if a.person.status!="down" or a.carrier:return
	a.down+=dt
	# There is no automatic capture. A light under the name warns that
	# soldiers can now attempt a pickup, even if nobody is close enough yet.
	if a.down>=Party.PICKUP_GRACE:
		a.label.modulate=Color("ff9360")

func resolve(won):
	var count=0
	var names=[]
	for a in friends:
		if a.person.status=="down":a.person.status="active"
		elif a.person.status=="captured":
			count+=1
			names.append(a.person.name+" • "+a.person.role.capitalize()+" L%d"%a.person.level)
	var left=remaining()
	var result=NAMES.get(mode,mode)+"   •   "+("Repelled" if won else "Overrun")
	if raid.stolen:result+="   •   %d crates lost"%raid.stolen
	if count:result+="   •   %d captured"%count
	var health=maxi(35,hp)
	clear_units()
	hp=health
	raid.hp=health
	if not site:
		if won and count==0:g.s.clean_defenses=g.s.get("clean_defenses",0)+1
		raid.last=result
		schedule()
		if not won and mode!="thieves" and not raid.get("tutorial",false):
			var damage_target=nearest_asset(Vector2.ZERO)
			if damage_target:break_site(damage_target,mini(100,left*20))
	g.note(result)
	if names:g.note("%s   •   $%d each to recover in Defense."%[", ".join(names),RANSOM_COST])
	g.finish_battle(won)

# Defeated soldiers leave the fight immediately, but finish the physical gag
# even if the next wave is already marching. No collision damage on the way out.
func retreat(a,dt):
	if a.knockout:
		a.stagger(dt)
		return
	if not a.fleeing:return
	a.escape_time+=dt
	if a.escape_time>9.:a.rig.fabric.transparency=smoothstep(9.,10.,a.escape_time)
	if a.escape_time>10.:
		a.hide()
		return
	var p=planar(a.position)
	var target=Vector2(p.x,-49.)
	if not site:
		if mode in ["saboteurs","thieves"] or (mode=="pincer" and p.x < -20.):
			target=Vector2(-95.,p.y)
		elif p.y>Course.ROAD.y+2.:
			target=Course.ROAD
			for corner in Course.CORNERS:
				if p.y>corner.y+2.:target=corner
		else:
			var z=p.y-2.5
			target=Vector2(Pass.lane(z)+.65*(a.slot%3-1),z)
	seek(a,ground(target),Soldier.RUN_HOME)
	march(a,dt)
	a.pose(dt,g.camera)

func frame(dt):
	if cache_size!=g.s.buildings.size() or structures_revision!=g.land.revision:
		rebuild()
		if not motion.traversal.active() and not can_walk(planar(player.position)):player.position=free_spot(planar(player.position))
	overlay.visible=player.armed and not shooter.riding and not shooter.burdened and not player_down and not g.build.selected and g.third and not g.page and not g.paused
	if overlay.visible:
		overlay.hit=maxf(0.,overlay.hit-dt)
		overlay.hurt=maxf(0.,overlay.hurt-dt)
		overlay.queue_redraw()
	step_hero(dt)
	if scope.shells:scope.tick_shells(self,dt)
	if site and site.chair and site.chair.visible:site.chair.pose(dt,g.camera)
	if not running:
		if player_down>0.:
			player_down=maxf(0.,player_down-dt)
			if player_down==0.:
				player.revive()
				raid.hp=hp
				motion.reset()
				player.position=free_spot(office_pos()+Vector2(0,10))
		return
	elapsed+=dt
	if active_ship:
		active_ship.position.z=move_toward(active_ship.position.z,82.,dt*3)
		active_ship.rotation.z=.03*sin(elapsed*2.7)
	if player_down>0.:
		player_down=maxf(0.,player_down-dt)
		if player_down==0.:
			if site:
				resolve(false)
				return
			player.revive()
			player.position=free_spot(office_pos()+Vector2(0,10))
	for a in departing:
		if a.visible:retreat(a,dt)
	var think=elapsed>=next_ai
	if think:next_ai=elapsed+.14
	var live=0
	for a in foes:
		if a.hp>0:
			live+=1
			if a.has_meta("deck"):
				a.position=active_ship.to_global(a.get_meta("deck"))
				if active_ship.position.z<=82.:
					var landing=a.get_meta("landing")
					var dist=a.position.distance_to(ground(landing))
					a.set_meta("deck",active_ship.to_local(a.position.move_toward(ground(landing),6.*dt)))
					a.velocity=Vector3.FORWARD*6
					if dist<.3:
						a.remove_meta("deck")
						a.remove_meta("landing")
			else:
				# Only the next rifle shot bypasses the normal AI tick.
				if think or (a.cycling_rifle and a.cooldown<=0.):
					if a.cooldown<=0.:a.cycling_rifle=false
					decide_enemy(a)
				if a.hp>0:march(a,dt)
			if a.hp>0:
				a.pose(dt,g.camera)
				if a.captive:Party.attach(self,a)
		elif a.visible:retreat(a,dt)
	if live==0 and not pending:
		# Keep control of the camera while the last soldier gets up and runs.
		# Nobody takes damage or gets captured during the victory animation.
		if shooter.focus.active:shooter.focus.stop()
		for ally in friends:
			ally.velocity=Vector3.ZERO
			if ally.visible:ally.pose(dt,g.camera)
		var waiting=false
		for a in foes+departing:
			if a.knockout or (a.fleeing and a.escape_time<2.):waiting=true
			if a.fleeing:a.rig.fabric.transparency=smoothstep(1.45,2.,a.escape_time)
		if waiting:return
		resolve((mode!="thieves" and not raid.get("tutorial",false)) or raid.stolen==0)
		return
	for a in friends:
		if a.hp>0:
			if think:decide_friend(a)
			march(a,dt)
		else:rescue_clock(a,dt)
		if a.visible:a.pose(dt,g.camera)
	if think:auto_fire()
	if live==0:
		for a in foes:
			if a.visible:departing.append(a)
			else:a.queue_free()
		foes.clear()
		send_wave()
	elif pending and elapsed>=next_wave and live<12:send_wave()
	if mode!="cart" and elapsed>150.+batch*18.:resolve(false)
