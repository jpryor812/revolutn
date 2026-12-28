extends Node3D
const Founder=preload("res://scripts/town/founder.gd")
## Campaign hours trigger warnings. Movement, volleys and rescues use real seconds.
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
const CAPTURE_TIME=25.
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
var shooter=preload("res://scripts/hq/estate_shooter.gd").new()
var motion=preload("res://scripts/hq/founder_motion.gd").new()
var foes=[]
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

func restore():
	motion.stamina=100.
	clear_units()
	arena("")
	if not g.s.has("defense"):
		g.s.defense={"hp":100,"rifle":false,"raids":0,"due":g.now()+54.,"warned":false,"kind":"infantry","size":6,"rescue":0,"last":"No raid yet."}
	hp=int(raid.hp)
	shooter.reset_gun()
	shooter.focus.energy=shooter.focus.MAX
	player.rig.set_gun("hunting_rifle" if raid.rifle else "38_revolver")
	raid.rescue=0
	for p in g.s.people:
		if p.status=="down":p.status="active"
	player.position=g.land.ground(Vector2(0,12))
	cache_size=-1
	rng.seed=int(g.s.seed)+int(raid.raids)*977

# Use the normal home patrol, including its casualties, XP and rescheduling.
# This flag belongs to the save so a player can save while planning.
func first_warning():
	raid.tutorial=true
	raid.warned=true
	raid.due=g.now()+1.
	g.pause_event("Doña Remedios   /   The first collection",
		"“Six soldiers are coming around the ridge on the north road. The General still thinks this harvest belongs to him. Lupe and Beto are heading up there now.”\n\nYou have one game hour to prepare. Join the guards now or pause to review your crew. Your revolver and the guards share "+str(g.s.ammo)+" bananas.",
		[["Join the guards now",join_patrol],["Review defenses   •   Pause time",plan_patrol]])

func plan_patrol():
	g.set_third(false)
	g.center=Vector2(0,-12)
	prepare_defenses()

func join_patrol():
	if raid.get("tutorial",false) and not running:
		g.start_home(raid.kind,int(raid["size"]))

func warning_hours():
	if g.sites("radio"):return 24 if g.power("scout")>=5 else 12
	if g.sites("scout") and g.power("scout")>0:return 6
	if g.sites("tower"):return 2
	return .5

func summary():
	if running:return "%s   •   %d left   •   HP %d   •   %d bananas"%[NAMES.get(mode,mode),remaining(),hp,g.s.ammo]
	if not raid.warned:return "No sighting   •   %d bananas"%g.s.ammo
	return "%s   •   %d troops in %d min"%[NAMES[raid.kind],raid["size"],ceili(maxf(0.,raid.due-g.now())*60.)]

func schedule():
	raid.raids+=1
	var major=int(raid.raids)%2==0
	raid.warned=false
	raid.due=g.now()+rng.randf_range(55.,112.)
	var options=["infantry","pincer","naval"] if major else ["naval","thieves","saboteurs"]
	raid.kind=options[rng.randi_range(0,options.size()-1)]
	raid["size"]=mini(100,9+int(g.s.week*1.6)) if major else mini(32,5+int(g.s.week*.56))

func tick(hours):
	if running:return
	recovered+=hours
	if recovered>=1.:
		hp=mini(100,hp+floori(recovered)*(5 if g.sites("clinic") else 2))
		recovered-=floori(recovered)
		raid.hp=hp
	if g.mission!="" or g.battle:return
	if not raid.warned and g.now()+warning_hours()>=raid.due:
		raid.warned=true
		g.pause_event("Government wire",summary()+"\n"+intel()+"\nAssign guards or prepare your own weapon. E operates field guns and revives a downed citizen.",[["Prepare defenses",prepare_defenses],["Stay on watch",func():pass]])
	elif raid.warned and g.now()>=raid.due:
		g.start_home(raid.kind,int(raid["size"]))

func prepare_defenses():
	g.paused=true
	g.show_page("Defense")
	g.note("Defense planning paused   •   Press Space to resume")

func intel():
	if not raid.warned:return "Lookouts will warn you when the next force is sighted."
	return {"infantry":"They will march south down the main road.","naval":"Troops are landing at the southern dock.","thieves":"They plan to take fruit from the warehouse. They will leave residents alone.","saboteurs":"They are coming from the west to destroy infrastructure.","pincer":"Two columns approach from the north and west."}.get(raid.kind,"")

func equip(which):
	match which:
		"ammo":
			if g.economy.consume_crates(1)==1:
				var rounds=50 if g.sites("ammo") else 30
				g.s.ammo+=rounds
				g.note("One crate opened   •   +%d rounds"%rounds)
			else:g.note("No crates in the warehouse.")
		"hale":
			if g.pay(30):g.s.ammo+=60
		"rifle":
			if not raid.rifle and g.sites("armory") and g.s.metal>=8 and g.s.wood>=5:
				g.s.metal-=8
				g.s.wood-=5
				raid.rifle=true
				shooter.reset_gun()
				player.rig.set_gun("hunting_rifle")

func ransom(id):
	for p in g.s.people:
		if p.id==id and p.status=="captured" and g.pay(200):
			p.status="active"
			g.note(p.name+" returned after a prisoner exchange.")

func panel(ui,key):
	if raid.get("tutorial",false) and not running:
		ui.heading("First defense   /   Hold the north road")
		ui.text("Guards fire automatically. Keep a few bananas for yourself. Press Space to run the countdown or join the fight now.")
		ui.action("Join the guards now",join_patrol)
	ui.heading("Government watch")
	if g.paused and not raid.get("tutorial",false):ui.text("Time is paused. Press Space to resume the countdown and construction.")
	ui.row("Incoming",summary())
	ui.text(intel())
	ui.row("Normal warning time","%d minutes"%int(warning_hours()*60))
	ui.text("A tower gives 2 hours, a staffed scout office 6 hours and a radio 12 hours. With a radio and 5 scout levels you get a full day.")
	ui.row("Last action",raid.last)
	ui.heading("Defense roster")
	ui.table(["Post","Available","Effect"],[
		["Guards",g.workers("guard").size(),"Automatic patrol"],
		["Towers",g.sites("tower").size(),"One guard each • extra range"],
		["Auto turrets",g.sites("auto").size(),"Fire within 46 m"],
		["Gatlings / mortars",g.sites("gatling").size()+g.sites("mortar").size(),"E to operate in battle"]])
	ui.buttons([["Assign guards",g.show_page.bind("Hiring")],["Build defenses",g.show_page.bind("Build")]])
	ui.heading("Shared ammunition   •   %d bananas"%g.s.ammo)
	ui.buttons([["Open 1 crate  +%d"%(50 if g.sites("ammo") else 30),equip.bind("ammo")],["Hale  +60   $30",equip.bind("hale"),g.s.cash<30]])
	if raid.rifle:ui.row("Equipped","Banana rifle   •   Double damage")
	else:ui.action("Craft rifle   •   Armory, 5 wood and 8 metal",equip.bind("rifle"),not g.sites("armory") or g.s.metal<8 or g.s.wood<5)
	ui.text("Hold right click to aim. Click to fire. R reloads. Q slows time, E marks, click fires the volley. X takes cover, C crouches and H heals. Revive a downed resident with E before troops take them.")
	for p in g.s.people:
		if p.status=="captured":ui.action("Exchange $200 for "+p.name,ransom.bind(p.id),g.s.cash<200)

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
		site.make(which,district)
		player.position=Vector3(0,0,10)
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
		field.region=Rect2i(-55,-52,111,105)
		field.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		field.update()
		for shape in site.shapes:
			add_obstacle(shape,{})
			var pad=shape.grow(.65)
			var corner=Vector2i(pad.position.ceil())
			var bounds=Rect2i(corner,Vector2i(pad.end.floor())-corner+Vector2i.ONE)
			field.fill_solid_region(bounds.intersection(field.region))
		return
	for b in g.s.buildings:
		if b.progress<1. or b.hp<=0:continue
		if b.kind in ["trench","peel","mine_trap"]:traps.append(b)
		if b.kind in ["gatling","auto","mortar"]:posts.append(b)
		if b.kind in ["dirt","gravel","paved","bridge","rail","trench","peel","mine_trap","farm","field","park","dock","pool"]:continue
		var size=Catalog.size_of(b)
		add_obstacle(Rect2(g.pos(b)-size*.5,size),b)
		if b.kind=="office":
			add_obstacle(Rect2(g.pos(b)+Vector2(.7,5.),Vector2(2.2,.86)),b)

# Broad phase for character movement and the shoulder camera in crowded towns.
func add_obstacle(shape:Rect2,building):
	var area=shape.grow(.3)
	var o={"shape":shape,"building":building,"area":area}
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
		if o and (o.shape.size.y>1. or o.building.get("kind","")!=""):break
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
		if o.building and o.building.kind=="barricade" and rect.grow(2.).has_point(p):continue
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
	for a in foes+friends:a.queue_free()
	foes.clear()
	friends.clear()
	if active_ship:
		active_ship.queue_free()
		active_ship=null
	pending=0
	running=false
	mount={}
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
	rebuild()
	running=true
	hp=maxi(45,raid.hp)
	elapsed=0.
	next_ai=0.
	batch=0
	next_wave=0.
	pending=maxi(1,int(strength))
	if not site and Founder.owned(g.s,34):pending=maxi(1,pending-g.s.villages.filter(func(v):return v.partner).size())
	var towers=g.sites("tower") if not site else []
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
		if p.status!="active":continue
		var guard=p.role=="guard"
		if site and mode!="palace" and (not guard or guards>=(4 if Founder.owned(g.s,18) else 3)):continue
		var i=friends.size()
		var a=Actor.new()
		add_child(a)
		var armed=guard or mode=="palace"
		a.outfit("guard" if armed else "villager",i,p)
		var pt=base+Vector2((i%8-3.5)*2,2.5*floorf(i/8.))
		if guard and guards<towers.size():
			pt=g.pos(towers[guards])
			a.tower=true
		elif not armed:pt=Vector2((i%9-4)*3,7+2*floorf(i/9.))
		if guard:guards+=1
		a.position=ground(pt)+Vector3.UP*4. if a.tower else free_spot(pt)
		a.cooldown=rng.randf_range(.15,1.)
		friends.append(a)
	if mode=="naval":
		active_ship=Node3D.new()
		add_child(active_ship)
		active_ship.position=Vector3(-9,0,105)
		Coast.launch(active_ship,1)
	g.note("%s   •   %d soldiers approaching"%[NAMES.get(mode,mode),pending])
	Sfx.play_ui(self,"bugle",-13.)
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
	for i in count:
		var lateral=(i%9-4)*2.8+rng.randf_range(-.9,.9)
		var depth=4.*floorf(i/9.)+rng.randf_range(0.,2.)
		var pt=Vector2(lateral,-76-depth)
		var lane=0.
		if site:
			pt=Vector2(lateral,-39-depth)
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
			a.position=active_ship.to_global(a.get_meta("deck"))
		a.outfit("soldier",i+batch)
		a.column_lane=lane
		a.face(Vector3.ZERO)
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
		if absf(pt.x)>55. or absf(pt.y)>52.:return false
	elif pt.x< -399 or pt.x>399 or pt.y< -679 or pt.y>119:return false
	elif g.land.ground(pt).y<.05:return false
	return not solid(pt,true)

func step_hero(dt):
	if not g.third:player.show()
	player.velocity=Vector3.ZERO
	var duck=(shooter.crouch_toggled or Input.is_key_pressed(KEY_CTRL)) and not mount
	if mount and (mount.hp<=0 or not g.third):mount={}
	if not g.third or player_down or mount:
		motion.reset()
		motion.fatigue(dt,false)
	if g.third and not g.page and not player_down:
		player.rotation.y=g.yaw
		shooter.advance(dt)
		duck=duck or (shooter.tucked and not shooter.aiming)
		if not mount:motion.move(self,dt,duck)
		shooter.view(dt,duck)
		if g.has_method("update_camera"):g.update_camera()
		var forward=-g.camera.global_basis.z
		player.aim=player.position+Vector3.UP*1.5+forward*50
		if running and mount and not g.build.selected and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):fire()
	player.pose(dt,g.camera,duck,motion)
	if g.third and not motion.air and player.rig.footfall and player.velocity.length_squared()>1.:
		Sfx.play(self,"step",player.position,-14.)

func context_hint():
	if shooter.focus.active or not running:return ""
	if player_down:return "Knocked out   •   Recovering in %d s"%ceili(player_down)
	if mount:return ("Mortar   •   Five bananas per blast" if mount.kind=="mortar" else "Gatling   •   Hold fire")+"     E   Leave gun"
	var downed=aid_target()
	if downed:return "E   Revive %s   •   %d seconds left"%[downed.person.name,ceili(CAPTURE_TIME-downed.down)]
	if g.s.ammo==0:return "No ammunition   •   Defense → Open a crate or buy from Hale"
	if raid.get("tutorial",false) and not site:
		if hp<=65:return "H   Eat a banana for 10 HP    •    C   Crouch to reduce incoming hits"
		for a in friends:
			if a.person.status=="down":return "Run to %s with Shift   •   Press E nearby to revive before capture"%a.person.name
		if elapsed<4.:return "Watch the bend on the right   •   Aim with the mouse"
		if elapsed<12.:return "Hold the north road   •   Aim with right click   •   Click to fire   •   Q Split Second"
		if elapsed<16.:return "Two body hits or one headshot   •   Your guards fire automatically"
	var gun=near_post()
	if gun:return "E   Operate "+Catalog.ITEMS[gun.kind].title
	return "Left click   Fire     •     C   Crouch     •     H   Heal     •     E   Revive"

func aid_target():
	for a in friends:
		if a.person.status=="down" and player.position.distance_to(a.position)<5.:return a
	return null

func near_post():
	for b in posts:
		if b.hp>0 and b.kind!="auto" and planar(player.position).distance_to(g.pos(b))<5.:return b
	return {}

func input(event):
	if not g.third or g.page or player_down or g.build.selected or g.paused:return false
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_C and not mount:
		shooter.crouch_toggled=not shooter.crouch_toggled
		return true
	if player.armed and not mount and shooter.input_event(event):return true
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_H:
			if hp<100 and g.s.ammo>0:
				g.s.ammo-=1
				hp=mini(hp+10,100)
				raid.hp=hp
				Sfx.play_ui(self,"pluck",-10.)
			return true
		if running and event.keycode==KEY_E:
			if mount:mount={}
			else:
				var citizen=aid_target()
				if citizen:
					citizen.revive()
					g.note("Back on their feet   •   "+citizen.person.name)
				else:mount=near_post()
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
	else:release_shot({})

func release_shot(mark):
	var mortar=mount and mount.kind=="mortar"
	var cost=5 if mortar else 1
	player.cooldown=1.55 if mortar else ((.104 if Founder.owned(g.s,9) else .13) if mount else 1./shooter.weapon.rate)
	if g.s.ammo<cost:
		Sfx.play_ui(self,"empty",-9.)
		return
	g.s.ammo-=cost
	player.recoil=.2
	var cam=g.camera
	var ray=-cam.global_basis.z
	var origin=cam.global_position
	var muzzle=player.rig.muzzle_position()
	if mount:muzzle=ground(g.pos(mount))+Vector3.UP*2.2
	var reach=110. if mount else shooter.weapon.range
	var hit=null
	var head=false
	# Camera-based aim, but the projectile may not cross a wall to reach it.
	if mark:
		if not obstructed(muzzle,mark.point-Vector3.UP*1.35,false,true):
			hit=mark.alien
			head=mark.head
	for foe in ([] if mark else foes):
		if foe.hp<=0:continue
		var to=foe.position+Vector3.UP-origin
		var along=to.dot(ray)
		if along>reach or along<.05:continue
		var delta=origin+ray*along-foe.position
		var tolerance=.52+along*.012
		if delta.y<-.18 or delta.y>2.18+tolerance*.2 or planar(delta).length()>tolerance:continue
		if not mortar and obstructed(muzzle,foe.position,not mount.is_empty(),true):continue
		reach=along
		hit=foe
		head=delta.y>1.56
	var end=hit.position+Vector3.UP*(1.75 if head else 1.2) if hit else g.aim_point()
	if mark:end=mark.point
	if mortar and not hit:end=mortar_landing(origin,ray,reach)
	Fruit.shot(self,muzzle,end,Callable(),1.5 if mount else 1.)
	Sfx.play(self,"rifle" if mount or raid.rifle else "shot",muzzle,-6.)
	if mortar:blast(end,6.,3)
	elif hit:
		var opening=not hit.has_meta("founder_hit")
		hit.set_meta("founder_hit",true)
		if opening and Founder.owned(g.s,7):hit.slow=2.
		var multiplier=2 if opening and Founder.owned(g.s,30) else 1
		damage(hit,multiplier*(2 if head or raid.rifle else 1))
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

func damage(a,points):
	if a.hp<=0:return
	if a.hero and hp<25 and Founder.owned(g.s,8):points=roundi(points*.6)
	a.hp=maxi(0,a.hp-points)
	if a.enemy:
		overlay.hit=.17
		a.rig.set_mood("hurt",.28)
		if a.hp==0:
			a.knock()
			g.s.kills+=1
			g.earn(1)
			Sfx.play(self,"splat",a.position,-13.)
	elif a.hero:
		overlay.hurt=.36
		Sfx.play(self,"hurt",a.position,-10.)
		if hp==0:
			player_down=5. if Founder.owned(g.s,19) else 10.
			shooter.cancel()
			player.knock()
			mount={}
			g.note("Knocked out   •   Use the armory to improve your rifle and bring guards.")
	else:
		if a.hp==0:
			a.knock()
			if a.tower:
				a.tower=false
				a.position=free_spot(planar(a.position))
			g.note(a.person.name+" is down! Reach them and press E within 25 seconds.")

func break_site(b,points):
	if not b or b.hp<=0:return
	var resist=WALLS.get(b.kind,1.)
	b.hp=maxf(0.,b.hp-points*resist)
	if b.hp==0:
		cache_size=-1
		g.land.refresh()
		if b.kind not in ["mine_trap","peel"]:g.note("Ruined   •   "+Catalog.ITEMS[b.kind].title+"   •   Repair in Works")

func nearest_asset(pt):
	var target=null
	var distance=INF
	for o in obstacles:
		var b=o.building
		if not b or b.hp<=0 or b.kind in WALLS:continue
		if mode=="thieves" and b.kind not in ["warehouse","cold"]:continue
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

func seek(a,to,speed):
	var p=planar(a.position)
	var target=planar(to)
	if field and a.blocked:
		a.blocked=false
		a.route=field.get_point_path(nav_cell(p),nav_cell(target))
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
		if a.enemy and block.building:
			# Direct assault orders. A wall buys time proportional to its material.
			a.velocity=Vector3.ZERO
			if a.cooldown<=0:
				a.cooldown=1.35
				a.recoil=.2
				var b=block.building
				if mode=="thieves" and b.kind in ["warehouse","cold"]:
					var amount=g.economy.consume_crates(1)
					raid.stolen+=amount
					a.hp=0
					a.hide()
				else:
					break_site(b,38 if mode=="saboteurs" else 17)
					Sfx.play(self,"impact_wood",a.position,-11.)
			return
		if field:a.blocked=true
		var side=step.orthogonal()
		if side.dot(p-block.shape.get_center())<0:side=-side
		if not solid(p+side,true):step=side
		elif not solid(p-side,true):step=-side
		else:return
	a.position=ground(p+step)

func sheltered(a):
	if a.hero and (shooter.crouch_toggled or Input.is_key_pressed(KEY_CTRL) or (shooter.tucked and not shooter.aiming)):return true
	for t in traps:
		if t.kind=="trench" and g.pos(t).distance_to(planar(a.position))<2:return true
	return false

func decide_enemy(a):
	for t in traps:
		if t.hp<=0 or t.kind=="trench" or g.pos(t).distance_to(planar(a.position))>1.7:continue
		if t.kind=="mine_trap":
			blast(a.position,5.,4)
		else:a.slow=5.
		break_site(t,100.)
		if a.hp<=0:return
	var victim=closest(a.position,friends)
	if hp>0 and (not victim or a.position.distance_to(player.position)<a.position.distance_to(victim.position)):victim=player
	if a.column_lane!=0.:
		var close=victim and a.position.distance_squared_to(victim.position)<19.*19. and not obstructed(a.position,victim.position,victim.tower)
		if a.position.z<Pass.MOUTH and not close:
			var z=a.position.z+1.9
			var gradient=Pass.slope(z)
			var x=Pass.lane(z)+a.column_lane*sqrt(1.+gradient*gradient)
			seek(a,ground(Vector2(x,z)),3.85)
			return
		a.column_lane=0.
	var building=nearest_asset(planar(a.position)) if not site and (mode in ["thieves","saboteurs"] or a.slot%5==0) else null
	if building and (mode=="thieves" or not victim or a.position.distance_to(victim.position)>10.):
		seek(a,ground(g.pos(building)),4.3)
		return
	if not victim:
		a.velocity=Vector3.ZERO
		return
	if mode=="thieves":
		a.hp=0
		a.hide()
		return
	var gap=a.position.distance_to(victim.position)
	if gap>19.+a.slot%4 or obstructed(a.position,victim.position,victim.tower):
		seek(a,victim.position,3.25+a.slot%5*.25)
		return
	a.velocity=Vector3.ZERO
	a.face(victim.position)
	if a.cooldown>0.:return
	a.cooldown=rng.randf_range(1.8,2.9)
	a.recoil=.2
	var hit=rng.randf()<(.19 if sheltered(victim) else (.37 if victim.tower else .57))
	var target=a.aim if hit else a.aim+Vector3(1.3,1.,0)
	Fruit.shot(self,a.position+Vector3.UP*1.4,target)
	Sfx.play(self,"alien_shot",a.position,-15.)
	if hit:damage(victim,14 if mode=="palace" else 11)

func decide_friend(a):
	if not a.armed:return
	var enemy=closest(a.position,foes)
	if not enemy:
		a.velocity=Vector3.ZERO
		return
	# Hold the mouth of the pass instead of charging over the blind ridge.
	var reach=55. if a.tower else (34. if sight_bonus else 27.)
	var gap=a.position.distance_to(enemy.position)
	if gap>reach or obstructed(a.position,enemy.position,a.tower):
		if not a.tower:
			if enemy.column_lane!=0.:
				a.velocity=Vector3.ZERO
				a.face(enemy.position)
			elif not site and enemy.position.z>76. and a.position.z>=69.:a.velocity=Vector3.ZERO
			else:seek(a,enemy.position,3.8)
		return
	a.velocity=Vector3.ZERO
	a.face(enemy.position)
	if a.cooldown>0. or g.s.ammo<1:return
	g.s.ammo-=1
	var skill=a.person.level if a.person.role=="guard" else 1
	a.cooldown=rng.randf_range(1.6,2.4)*(.86 if drills else 1.)
	a.recoil=.2
	var hit=rng.randf()<minf(.94,.35+skill*.07+(.18 if a.tower else 0.))
	Fruit.shot(self,a.position+Vector3.UP*1.3,a.aim if hit else a.aim+Vector3(1.4,1.,0))
	Sfx.play(self,"shot",a.position,-14.)
	if hit:damage(enemy,2 if raid.rifle and a.person.role=="guard" else 1)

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
	if a.person.status!="down":return
	var before=ceili(CAPTURE_TIME-a.down)
	a.down+=dt
	if before!=ceili(CAPTURE_TIME-a.down) or a.down==dt:
		a.label.text="E   •   %s   %ds"%[a.person.name,ceili(CAPTURE_TIME-a.down)]
	if a.down>=CAPTURE_TIME:
		a.person.status="captured"
		a.hide()
		g.note(a.person.name+" taken   •   Arrange an exchange in Defense.")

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
		raid.last=result
		schedule()
		if not won and mode!="thieves":
			var damage_target=nearest_asset(Vector2.ZERO)
			if damage_target:break_site(damage_target,mini(100,left*20))
	g.note(result)
	if names:g.note(", ".join(names)+"   •   $200 each to recover in Defense.")
	g.finish_battle(won)

func frame(dt):
	if cache_size!=g.s.buildings.size() or structures_revision!=g.land.revision:
		rebuild()
		if not can_walk(planar(player.position)):player.position=free_spot(planar(player.position))
	overlay.visible=(running or shooter.aiming or player.recoil>0.) and g.third and not g.page and not g.paused
	if overlay.visible:
		overlay.hit=maxf(0.,overlay.hit-dt)
		overlay.hurt=maxf(0.,overlay.hurt-dt)
		overlay.queue_redraw()
	step_hero(dt)
	if site and site.chair and site.chair.visible:site.chair.pose(dt,g.camera)
	if not running:return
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
			player.position=free_spot(Vector2(0,10))
	var think=elapsed>=next_ai
	if think:next_ai=elapsed+.14
	var live=0
	for a in foes:
		if a.hp>0:
			live+=1
			if a.has_meta("deck"):
				a.position=active_ship.to_global(a.get_meta("deck"))
				if active_ship.position.z<=82.:
					var landing=Vector2(-9+a.get_meta("deck").x*2,72.)
					var dist=a.position.distance_to(ground(landing))
					a.set_meta("deck",active_ship.to_local(a.position.move_toward(ground(landing),6.*dt)))
					a.velocity=Vector3.FORWARD*6
					if dist<.3:a.remove_meta("deck")
			else:
				if think:decide_enemy(a)
				if a.hp>0:march(a,dt)
		else:
			a.down+=dt
			if a.down>2.8:a.hide()
		if a.visible:a.pose(dt,g.camera)
	for a in friends:
		if a.hp>0:
			if think:decide_friend(a)
			march(a,dt)
		else:rescue_clock(a,dt)
		if a.visible:a.pose(dt,g.camera)
	if think:auto_fire()
	if live==0:
		for a in foes:a.queue_free()
		foes.clear()
		if pending:send_wave()
		else:
			resolve(mode!="thieves" or raid.stolen==0)
			return
	elif pending and elapsed>=next_wave and live<12:send_wave()
	if elapsed>150.+batch*18.:resolve(false)
