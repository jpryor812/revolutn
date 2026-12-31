extends Node3D
## Piedra Alta uses the existing council, freight and recruiting systems. Only its
## first service is bespoke. Persist values on the council, never scene objects.
const D=preload("res://scripts/town/district_art.gd")
const Depths=preload("res://scripts/town/mine_depths.gd")
var depths
const Art=preload("res://scripts/town/mine_art.gd")
const Guest=preload("res://scripts/town/bystander.gd")
const Sound=preload("res://scripts/fx/sfx.gd")
const Fruit=preload("res://scripts/fx/banana_fx.gd")
const CREW=["Ofelia Ríos","Jacinto Mora","Pili Robles","Ramón Gil","Rita Cano","José Vidal"]
const DOOR=Vector2(10.,-3.)
const SEAM=Vector3(2.6,1.48,-39.1)
const ENEMIES=[Vector3(-2,.1,-14.5),Vector3(1.24,.1,-20),Vector3(0,.1,-30.4)]
var g
var v:Dictionary:
	get:return g.s.villages[4]
var q:Dictionary:
	get:return v.mine
var p:
	get:return g.co.main.survivor
var inside=false
var yard
var stage
var props={}
var works={}
var guards={}
var miners=[]
var scope
var hint
var windup=0.
var bell=0.
var pulse=0
var throwing=0.
var fruit
var start
var end
var aim
var elapsed=0.
var cart_last=0.
var moving=false
var lookouts=[]
var port_light

func prepare(c):
	if c.has("mine") or c.owner!=-1 or c.has("tasks") or c.has("vote") or c.get("paid",false) or c.get("contested",false) or c.reserve or c.pledged or c.bids[0]:return
	c.entry="service"
	if not c.has("gift"):c.gift="metal"
	c.mine={"sluice":0,"chime":0,"key":false,"steam":false,"slate":false,"rations":0,"until":0,"inside":false,"down":0,"cart":0.,"move":false,"off":false,"powder":false,"ready":false,"signal":false,"open":false,"switch":false,"lift":0.,"crew":0,"saved":false}

func match_crew(list):
	list.resize(mini(6,list.size()))
	for i in list.size():
		list[i].name=CREW[i]
		if i<2:
			list[i].talent="miner"
			list[i].levels={"miner":5 if i==0 else 4,"logger":2}

func tracked(c):
	return g.s.get("tracked_village","")==c.name and g.s.get("tracked_request","")=="mine"

func toggle(c):
	g.toggle_tracking(c,{"done":false,"key":"mine"})

func portal():
	return g.place(7)+DOOR

func target(c):
	return portal() if c.mine.until>0 and not c.mine.saved else g.place(7)

func objective(c):
	var a=c.mine
	if c.get("paid",false) and c.owner==-1:return "Defend the flag • "+g.ui.when(c.defense_at)
	if a.saved:return "Six safe • Return to Marisol"
	if a.until==0:return "Speak to Marisol at the flag"
	if not inside:return "Enter the mine east of the flag"
	var depth_hint=Depths.prompt(a,local())
	if depth_hint:return depth_hint
	if a.lift>=11:return "Ride the lift • E at the cage"
	if a.lift>0:return "Rescuing crew  •  %d / 6 aboard"%a.crew
	if a.open:
		if not a.switch:return "Beyond the breach • divert the ore wagon"
		return "Release the hoist brake" if safe(a) else "Cut the gun feed to protect the miners"
	if a.signal:return "Face the gold seam • E to throw from behind the line"
	if a.ready:return "Three taps • signal the crew at the blue pipe"
	if a.powder:return "Bench • craft with five bananas (lunch box covers any shortage)"
	if local().y>1.:return "Descend two ladders • follow the blue pipe"
	if local().z<-30:return "Find the red locker behind the gun"
	return "Reach the locker • follow the cart or sneak behind the right wall"

func deadline(c):
	if c.mine.saved:return "%d troops • 1 hour to prepare"%g.defense_size(c)
	if not c.mine.until:return "24 h priority on acceptance"
	if c.mine.until<=g.now():return "Open to rival rescue"
	return "Priority until "+g.ui.when(c.mine.until)

func council(ui,items,c):
	var here=g.co.near(g.place(7),6.) and not inside
	items.append(ui.text("Marisol Vega   •   Mine forewoman"))
	items.append(ui.text("“Six names. Six faces. For once my books balance. Help us hold the flag and the first load is yours.”" if c.mine.saved else "“The General says the lower gallery is empty.”   [Three knocks.]   “Empty galleries rarely ask for their supper. Six people are still down there.”"))
	items.append(ui.line("The Missing Shift",objective(c)))
	items.append(ui.line("Mining partnership",g.benefit_text(c)+"   •   %d%% of gross contracts"%g.t.trade.partner_percent()))
	items.append(ui.line("Service • 75 starting loyalty","Choose up to %d workers • one expert"%mini(5,3+g.s.villages.filter(func(x):return x.has("residents")).size())))
	if not c.mine.until:items.append(ui.text("“They took our lift for the ore. Follow the rails under the red roof and take the ladders beside the blue air pipe. I’ll hold off the other companies for a day.”"))
	var buttons=[ui.btn("Untrack" if tracked(c) else "Track",toggle.bind(c),false,tracked(c))]
	if c.mine.saved:buttons.append(ui.btn("Start defense",sign_contract,not here,false,188.))
	elif not c.mine.until:buttons.append(ui.btn("I’ll get them out",accept,not here,false,183.))
	buttons.append(ui.btn("Come back later",g.co.card.close,false,false,175.))
	items.append(ui.row(deadline(c),"Talk in person at the gold flag" if not here else "Marisol Vega",buttons))

func accept():
	if v.owner!=-1 or q.until or not g.co.near(g.place(7),6.):return
	q.until=g.now()+1440
	if not tracked(v):toggle(v)
	g.co.card.close()
	g.co.note("The Missing Shift • East of the flag, enter beneath the red roof")
	knock()

func rival_rescue(c,i):
	var a=c.mine
	if a.saved or g.now()<a.until or c.aid[i]<28 or g.round_for(c)<3:return false
	var f=g.s.firms[i]
	if f.defense<g.battle_size(g.territories(i)-1):return false
	if inside:exit_mine(not p.dead)
	a.saved=true
	a.crew=6
	if tracked(c):toggle(c)
	if c.seen[0]:g.print_news(g.firm(i)+" brought all six miners home.",true)
	return true

func sign_contract():
	if not q.saved or v.owner!=-1 or inside or not g.co.near(g.place(7),6.):return
	if tracked(v):toggle(v)
	if not g.buy_village(v):return
	g.ui.show("Council",4)

func logistics():
	g.co.card.close()
	g.co.main.management.enter()
	if g.co.main.management.active:g.co.main.management.panel.open("Logistics")

func reset():
	unload_stage()
	if is_instance_valid(yard):yard.queue_free()
	yard=null
	works={}

func unload_stage():
	inside=false
	for a in guards.values():
		if is_instance_valid(a):g.co.main.director.despawn(a)
	guards.clear()
	if is_instance_valid(stage):
		stage.get_parent().remove_child(stage)
		stage.queue_free()
	if is_instance_valid(hint):hint.queue_free()
	depths=null
	stage=null
	hint=null
	props={}
	miners=[]
	throwing=0.
	windup=0.
	bell=0.

func resume():
	if g.active and v.has("mine") and q.inside and v.owner==-1:
		var saved=p.global_position
		enter(true)
		var at=saved-stage.position
		if depths and (Depths.room(false,at) or Depths.room(true,at)):p.global_position=saved
		elif absf(at.x)<5.2 and at.z>-48.7 and at.z<11.7 and at.y>-.1 and at.y<9.:p.global_position=saved

func surface_actions(add):
	if not v.has("mine") or v.owner!=-1 or not q.until or q.saved:return
	add.call("shaft","Descend • The Missing Shift",portal()-g.VL.RL.CENTER,3.6,0.,enter,-4.)

func transport(pos):
	p._leave_cover()
	p.climbing=false
	p.mantling=false
	p._fall_speed=0.
	p.velocity=Vector3.ZERO
	p.global_position=pos
	p.orbit.rotation=Vector3.ZERO

func enter(restoring=false):
	if inside or v.owner!=-1 or q.saved or not q.until:return
	if not restoring and not g.co.near(portal(),4.):return
	if g.co.world.carried>0 and not restoring:
		g.co.note("Put down your crates before climbing.")
		return
	if g.co.riding:g.co.mount(false)
	stage=D.node(self,Vector3(portal().x,-53.,portal().y))
	props=Art.gallery(stage,q.has("sluice"))
	stage.add_child(preload("res://scripts/fx/gallery_echoes.gd").new())
	if q.has("sluice"):
		depths=Depths.new()
		depths.build(stage)
	port_light=D.block(stage,Vector3(4.2,3.4,-8),Vector3(.31,.32,1.5),D.GOLD)
	D.signpost(stage,"↑   EXIT",Vector3(-1.6,8,11.65)).rotation.y=PI
	inside=true
	q.inside=true
	transport(stage.position+Vector3(0,6.15,9.8))
	scope=D.signpost(stage,"◎",SEAM,.016)
	scope.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	scope.visible=false
	D.block(stage,Vector3(2.63,.028,-36.3),Vector3(4,.045,.08),D.GOLD)
	var diverted=Art.cart(stage,Vector3(-2,0,-44))
	props["diverted"]=diverted
	hint=Label.new()
	g.co.main.hud.add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	hint.grow_horizontal=Control.GROW_DIRECTION_BOTH
	hint.position.y=92
	hint.add_theme_font_size_override("font_size",18)
	hint.add_theme_color_override("font_color",Color("ffdb88"))
	hint.add_theme_constant_override("outline_size",7)
	hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var posts=ENEMIES+Depths.OUTPOST if depths else ENEMIES
	for i in posts.size():
		if i>=5 and q.steam:continue
		if int(q.down)&(1<<i) or (i==2 and q.off):continue
		var point=stage.position+posts[i]
		var a=g.co.main.director.spawn_squad("assault",1,point,point,0.)[0]
		guards[i]=a
		a.global_position=point
		a.hold=true
		a._look=Vector3.RIGHT if i>=3 else Vector3.BACK
		a.set_meta("gallery",true)
		a.died.connect(fallen.bind(i))
		if i==2:a.set_physics_process(false)
	for i in 6:
		var worker=Guest.new()
		stage.add_child(worker)
		worker.setup(CREW[i],["villager_b","villager_c","villager_a"][i%3],D.GOLD,waiting(i),0.,p)
		miners.append(worker)
	cart_last=q.cart
	moving=false
	if q.open:remove_seal()
	update_props(0.)

func exit_mine(return_to_door=true):
	if not inside:return
	q.inside=false
	unload_stage()
	if return_to_door:
		var offset=Vector2(-1.95,2.95) if q.saved else Vector2(0,2.1)
		transport(g.co.scene.point(portal()+offset)+Vector3.UP*.15)

func _unhandled_input(event):
	if inside and p.active and not p.dead and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_BACKSPACE:
		exit_mine()
		get_viewport().set_input_as_handled()

func local():
	return p.global_position-stage.position

func action(add,key,text,point,fn,r=2.35):
	var spot=stage.position+point
	if absf(p.global_position.y-spot.y)<1.9:
		add.call("mine_"+key,text,Vector2(spot.x,spot.z)-g.VL.RL.CENTER,r,0.,fn,-4.)

func actions(add):
	action(add,"out","Return to daylight",Vector3(0,6,10),exit_mine)
	if depths:depths.actions(self,add)
	if local().y>1.9:return
	action(add,"cart","Recall ore cart" if q.move else "Release ore cart",Vector3(-2,0,-6),lever.bind(0))
	if not safe(q):action(add,"cut","Disable banana gun",Vector3(2.37,0,-28),lever.bind(1))
	if depths and not q.key:
		action(add,"locked","Inspect the locked blasting locker",Vector3(-2.83,0,-34),locked)
	elif not q.powder:action(add,"locker","Take old dynamite powder",Vector3(-2.83,0,-34),lever.bind(2))
	elif not q.ready:action(add,"bench","Craft Banana Grenade • 5 bananas",Vector3(-.7,0,-34),lever.bind(3))
	elif not q.signal:action(add,"pipe","Tap three times • stand clear",Vector3(4.3,0,-36.8),lever.bind(4))
	elif not q.open and throwing<=0:action(add,"toss","Throw at the seam" if valid_aim() else "Adjust aim • stand behind gold line",SEAM,throw_grenade,9.)
	elif q.open:
		if not q.switch:action(add,"points","Divert ore wagon",Vector3(4,0,-43.5),lever.bind(5))
		elif not q.lift:action(add,"brake","Pull hoist brake" if safe(q) else "Cut gun feed before boarding",Vector3(.65,0,-46),lever.bind(6))
		elif q.lift>=11:action(add,"up","Ride up with the crew",Vector3(-2,0,-45),rescue,3.6)

func locked():
	g.co.note("Ofelia scratched an arrow into the lock • West to the bells")
	knock()

func safe(a):
	return a.off or (int(a.down)&4)!=0

func lever(i):
	if not inside:return
	match i:
		0:q.move=not q.move
		1:
			q.off=true
			windup=0.
			if guards.has(2) and is_instance_valid(guards[2]):
				g.co.main.director.despawn(guards[2])
				guards.erase(2)
			g.co.note("Feed cut • Gunner fled")
		2:
			if depths and not q.key:return
			q.powder=true
			g.co.note("Marisol • No charges left.     You • How fresh are the lunches?")
		3:
			if not q.powder or q.ready:return
			var n=mini(5,int(p.ammo.get("bananas",0)))
			p.add_ammo("bananas",-n)
			q.ready=true
			g.co.note("Banana Grenade • %d from pocket + %d from lunch box"%( [n,5-n] ))
		4:
			if not q.ready:return
			q.signal=true
			knock()
			g.co.note("Three taps back • Crew is clear. Stand behind the gold line.")
		5:
			if q.open:q.switch=true
		6:
			if q.switch and safe(q) and not q.lift:q.lift=.01
	Sound.play(stage,"impact_metal",p.global_position)

func knock():
	bell=1.25
	pulse=3

func fallen(_who,i):
	q.down=int(q.down)|(1<<i)
	_who.set_physics_process(true)
	if i==2:windup=0.

func valid_aim():
	if local().z<-36.33 or local().z>-31.95:return false
	var camera=p.player_camera
	var ray=-camera.global_basis.z
	if ray.z>-.12:return false
	var origin=camera.global_position-stage.position
	aim=origin+ray*((SEAM.z-origin.z)/ray.z)
	return true

func hit_seam():
	return absf(aim.x-SEAM.x)<1.5 and aim.y>-.4 and aim.y<3.7

func throw_grenade():
	if not inside or not q.signal or q.open or throwing>0 or not valid_aim():return
	start=local()+Vector3.UP*1.38
	end=aim.clamp(Vector3(-4.,.22,-39.1),Vector3(4.9,3.4,-39.1))
	throwing=.68
	fruit=D.node(stage,start)
	fruit.set_meta("hit",hit_seam())
	for i in 5:D.A._tube(fruit,.055,.04,.36,D.GOLD,.085*Vector3(cos(i*1.26),0,sin(i*1.26)))
	D.block(fruit,Vector3.ZERO,Vector3(.31,.085,.3),Art.RED)

func remove_seal():
	if is_instance_valid(props.seal):
		stage.remove_child(props.seal)
		props.seal.queue_free()

func explode():
	var success=fruit.get_meta("hit")
	fruit.queue_free()
	Fruit.splat(stage,stage.position+end,Vector3.BACK,true)
	Sound.play(stage,"impact_stone",stage.position+end,4.)
	if success:
		q.open=true
		remove_seal()
		g.co.note("Six voices • Divert the wagon, then release the brake")
		var flash=OmniLight3D.new()
		stage.add_child(flash)
		flash.position=end+Vector3.BACK
		flash.light_energy=12
		flash.light_color=Color("ffbc58")
		var tween=stage.create_tween()
		tween.tween_property(flash,"light_energy",0.,.54)
		tween.tween_callback(flash.queue_free)
	else:g.co.note("Missed the seam • Try again free")

func waiting(i):
	return Vector3(1.6+(i%3)*1.06,0,-47.6+(i/3)*2)

func rescue():
	if not inside or q.saved or q.crew!=6 or q.lift<11:return
	q.saved=true
	exit_mine()
	g.print_news("Piedra Alta • All six workers came home. Speak with Marisol at the flag.",true)

func update_props(dt):
	if depths:depths.update(q,dt,elapsed)
	var step=move_toward(q.cart,18. if q.move else 0.,dt*1.84)
	var pos=local()
	if abs(pos.x)>1.52 or abs(pos.z+8+step)>1.57 or abs(pos.z+8+step)>abs(pos.z+8+q.cart):
		q.cart=step
	props.cart.position.z=-8.-q.cart
	var rolling=absf(cart_last-q.cart)>.0001
	if floori(q.cart)!=floori(cart_last):Sound.play(stage,"impact_metal",props.cart.global_position,-13.)
	if moving and not rolling:Sound.play(stage,"impact_wood",props.cart.global_position,-4.)
	cart_last=q.cart
	moving=rolling
	for w in props.cart.get_meta("wheels"):w.rotation.x=-q.cart*3.
	props.gun.rotation.x=.61 if safe(q) else 0.
	var states=[q.move,q.off,q.powder,q.ready,q.signal,q.switch,q.lift>0]
	for i in 7:props.levers[i].rotation.x=move_toward(props.levers[i].rotation.x,-.8 if states[i] else .83,dt*5)
	props.diverted.position.x=move_toward(props.diverted.position.x,-4.5 if q.switch else -2.,dt*2.)
	if q.lift>0 and q.lift<11:
		q.lift=minf(11.,q.lift+dt)
		var count=clampi(floori(q.lift-4),0,6)
		if count==6 and q.crew<6:knock()
		q.crew=count
	props.cage.position.y=maxf(0.,4.4-q.lift*1.47)
	for i in 6:
		var frac=smoothstep(0.,2.,q.lift-3-i)
		miners[i].position=waiting(i).lerp(Vector3(-3.3+(i%3)*1.2,.13,-47+(i/3)*1.32),frac)
		miners[i].visible=q.open
	scope.visible=q.signal and not q.open and throwing<=0 and valid_aim()
	if scope.visible:
		scope.position=aim.clamp(Vector3(-4.,.3,-38.9),Vector3(4.9,3.5,-38.9))
		scope.modulate=Color("95fd86" if hit_seam() else "ff6941")
	if throwing>0:
		throwing-=dt
		var fraction=1-throwing/.68
		fruit.position=start.lerp(end,fraction)+Vector3.UP*sin(PI*fraction)*.85
		fruit.rotation.x=fraction*TAU
		if throwing<=0:explode()

func gunner(dt):
	if safe(q) or not is_instance_valid(guards.get(2)):return
	var a=guards[2]
	var ray=p.aim_point()-a.aim_point()
	if ray.z<.6 or ray.z>26 or abs(ray.x)>ray.z*.42 or not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a.aim_point(),p.aim_point(),1)).is_empty():
		windup=0.
		return
	a._look=ray.normalized()
	a._animate(dt)
	props.gun.rotation.y=atan2(ray.x,ray.z)
	var last=windup
	windup+=dt
	for mark in [1.45,1.72,1.99]:
		if last<mark and windup>=mark:a.fire_at(p.aim_point(),p)
	if windup>4:windup=0.

func _physics_process(dt):
	if not g or not g.active or not g.co.main.exploring or not v.has("mine"):return
	if not inside and g.co.here.distance_to(portal())>165:
		if is_instance_valid(yard):
			yard.queue_free()
			yard=null
		return
	if not is_instance_valid(yard):
		yard=D.node(self,g.co.scene.point(portal()))
		works=Art.surface(yard)
		Art.exposed_seam(yard,g.co.main.world.terrain)
		lookouts=[]
		for i in 2:
			var watcher=Guest.new()
			yard.add_child(watcher)
			var at=g.co.scene.point(portal()+Vector2(-3.1-i*1.05,2.75))-yard.position
			watcher.setup("",["villager_a","villager_c"][i],"db8728",at,.85,p)
			lookouts.append(watcher)
		knock()
	if inside and not p.dead and (p.global_position.y>-15 or p.global_position.y< -58):
		exit_mine(p.global_position.y< -58)
	if not p.active or p.dead:return
	elapsed+=dt
	if bell>0:
		bell-=dt
		if pulse>0 and bell<pulse*.4:
			Sound.play(stage if inside else yard,"impact_metal",p.global_position if inside else yard.position,-3.)
			pulse-=1
	if not inside:
		works.tags.position.x=3.73 if q.saved else 2.74
		works.wagon.visible=q.saved
		for j in 2:lookouts[j].label.text=CREW[j] if q.saved and not v.has("residents") else ""
		if q.saved:
			works.wagon.position.z=3.+sin(elapsed*.54)*2.6
			works.wheel.rotation.x=elapsed
		return
	if fmod(elapsed,9.)<dt and not q.open:knock()
	port_light.visible=bell>0 and fmod(bell,.4)<.2
	port_light.position.z=clampf(local().z-3.,-37.,-5.)
	update_props(dt)
	gunner(dt)
	var cue="  •  ●  ●  ●   Knocking" if bell>0 else ""
	if windup>0 and windup<2.:cue="  •  GUNNER  •  Take cover!"
	hint.text="PIEDRA ALTA    /    "+objective(v)+cue+"\nBackspace • Return to surface"
