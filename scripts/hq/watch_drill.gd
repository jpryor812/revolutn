extends RefCounted
## Keep the volunteers in the regular roster. Their issued guns and watch
## assignments travel with each worker and feed the same raid as other guards.
const Posts=preload("res://scripts/hq/guard_posts.gd")
const Card=preload("res://scripts/ui/card.gd")
const Course=preload("res://scripts/hq/collection_route.gd")
const GUN="38_revolver"
const STAGES=["volunteers","guard_workshop","guard_posts"]
var card=Card.new()
var instructions=Label.new()
var g
var marks=[]
var paths=[]

func setup(game):
	g=game
	g.add_child(card)
	card._root.add_child(instructions)
	instructions.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	instructions.add_theme_stylebox_override("normal",g.ui.Paper.sheet(g.ui.CREAM,g.ui.GREEN,2,18,4))
	instructions.add_theme_font_size_override("font_size",17)
	instructions.add_theme_color_override("font_color",g.ui.GREEN)
	instructions.mouse_filter=Control.MOUSE_FILTER_IGNORE
	g.ui.edge(instructions,[.5,.5,1,.5],[14,-112,-28,-112])
	instructions.hide()

func ready(p):
	return p.get("gun","")==GUN and p.get("watch","")=="road"

func remaining():
	return g.workers("guard").filter(func(p):return not ready(p))

func begin():
	# Two regular residents step out of the village and wait at the flags.
	# On a reload after the request, rebuild only the rendezvous.
	paths.clear()
	marks.clear()
	var i=0
	var offset=g.combat.planar(g.combat.player.position)-Course.ROAD
	var rendezvous=Course.ROAD+Vector2(0.,3.5)
	var spacing=Vector2(1.6,0)
	# Both guards must be reachable from one point, even for a founder who
	# placed the barricades from the shoulder or vaulted to the other side.
	if g.landing.stage=="volunteers" and offset.length()<=10.:
		var meet=Course.ROAD+Vector2(offset.x,maxf(2.,offset.y+1.8))
		if g.combat.can_walk(meet-spacing) and g.combat.can_walk(meet+spacing):
			rendezvous=meet
	for p in g.workers("guard"):
		var data=g.land.bodies[p.id]
		var stop=rendezvous+(spacing if i else -spacing)
		var path=[stop]
		if g.landing.stage=="volunteers":
			if data.first:data.body.position=g.land.ground(data.start)
			data.rig.stop_gesture()
			data.gesture=""
			var pos=g.combat.planar(data.body.position)
			if pos.y>3.:
				# Turn around the office instead of walking through it.
				var x=8. if pos.x>0. else -8.
				path.push_front(Vector2(x,0.))
				if pos.y>14.:path.push_front(Vector2(x,16.))
		elif data.first:data.body.position=g.land.ground(stop)
		paths.append(path)
		var mark=g.landing.indicator(stop,2.6)
		mark.font_size=24
		marks.append(mark)
		i+=1

func frame(dt):
	var stage=g.landing.stage
	var guards=g.workers("guard")
	var hero=g.combat.player.position
	var close=true
	var waiting=true
	var i=0
	var nearest=nearby() if stage=="guard_posts" else null
	for p in guards:
		var data=g.land.bodies[p.id]
		var body=data.body
		var path=paths[i]
		var mark=marks[i]
		var to=g.land.ground(path.front())
		var before=body.position
		body.position=before.move_toward(to,dt*4.6)
		var walking=not body.position.is_equal_approx(to)
		if not walking and path.size()>1:path.pop_front()
		var facing=(to if walking else hero)-before
		body.rotation.y=lerp_angle(body.rotation.y,atan2(facing.x,facing.z),minf(1.,dt*10.))
		data.rig.update({"velocity":(body.position-before)/maxf(.001,dt)},minf(.1,dt))
		var distance=body.position.distance_to(hero)
		waiting=waiting and not walking and path.size()==1
		close=close and distance<=6.
		mark.global_position=body.position+Vector3.UP*(2.55+i*.36)
		mark.visible=stage!="guard_workshop" and not ready(p)
		mark.text=("E   " if p==nearest else "")+p.name
		if distance>6.:mark.text+="   •   %d m"%ceili(distance)
		i+=1
	if waiting and not close and stage=="volunteers":
		marks[0].text="Meet the volunteers   •   %d m\n▼"%ceili(g.land.bodies[guards[0].id].body.position.distance_to(hero))
	if waiting and close and stage=="volunteers" and not g.page and not g.frozen():
		g.pause_event("Lupe & Beto   /   Two volunteers",
			"“We’d love to help defend our village, but we have no weapons. Can you make us some? We saved four pieces of metal from an old plow.”\n\nUse the office workbench to craft two Banana Revolvers. Bring them back to the barricades and speak to each guard.",
			[["Take the metal and head to the workshop",accept]])

func accept():
	if g.landing.stage!="volunteers":return
	g.s.metal+=4
	g.landing.set_stage("guard_workshop")
	g.landing.face_goal()

func count():
	return g.s.get("spares",{}).get(GUN,0)

func craft():
	if g.landing.stage!="guard_workshop" or count()>=2:return
	var cost=g.Catalog.GUN_COSTS[GUN]
	if g.s.wood<cost.wood or g.s.metal<cost.metal:return
	g.s.wood-=cost.wood
	g.s.metal-=cost.metal
	if not g.s.has("spares"):g.s.spares={}
	g.s.spares[GUN]=count()+1
	if count()==2:
		g.close_workbench()
		g.landing.set_stage("guard_posts")
		g.landing.face_goal()
		g.note("Two revolvers ready. Meet Lupe and Beto at the barricades.")

func nearby():
	if g.build.selected:return null
	var d=4.5 if g.landing.stage=="guard_posts" else 2.8
	var result=null
	for p in g.workers("guard"):
		if g.landing.stage=="guard_posts" and ready(p):continue
		if not g.land.bodies.has(p.id):continue
		var offset=g.land.bodies[p.id].body.position-g.combat.player.position
		# Call up to a lookout from the foot of the ladder.
		if g.land.bodies[p.id].floor_y!=null:offset.y=0.
		var dist=offset.length()
		if dist<d:
			result=p
			d=dist
	return result

func talk():
	var p=nearby()
	if not p:return false
	orders_card(p)
	return true

func orders_card(p):
	g.combat.shooter.cancel()
	instructions.visible=g.landing.stage=="guard_posts"
	card._centre.anchor_right=.5 if instructions.visible else 1.
	g.ui.flash_time=0.
	card.open(page.bind(p),finish)

func issue(p,id):
	if p.get("gun","")==id or g.s.get("spares",{}).get(id,0)<1:return
	g.combat.return_spare(p)
	g.s.spares[id]-=1
	p.gun=id
	g.land.refresh()

func post(p,where,tower_id=-1):
	if g.landing.opening and where!="road":return
	if p not in g.workers("guard"):return
	if where=="tower":
		if not Posts.towers(g.s.buildings).any(func(b):return b.id==tower_id):return
		if holder(tower_id,p):return
		# A rescued guard must not reclaim a post assigned in their absence.
		for other in g.s.people:
			if other.status!="active" and other.get("post",-1)==tower_id:
				other.erase("post")
				other.erase("watch")
		p.post=int(tower_id)
	else:p.erase("post")
	p.watch=where
	g.town.stats()
	g.land.refresh()

func holder(tower_id,p):
	for other in g.workers("guard"):
		if other.id!=p.id and other.get("watch","")=="tower" and other.get("post",-1)==tower_id:return other
	return {}

# The original campaign post picker shows each tower's position and occupant.
# A guard on Automatic can move to another vacant post if a tower is claimed.
func post_menu(p):
	card.open(tower_choices.bind(p),finish)

func tower_choices(p):
	var items=[]
	var towers=Posts.towers(g.s.buildings)
	var duty=Posts.assignments(g.workers("guard"),g.s.buildings,true)
	for i in towers.size():
		var b=towers[i]
		var taken=holder(b.id,p)
		var who=duty.find_key(b)
		var note="Building" if b.progress<1. else "Ready"
		if who!=null:
			var watcher=g.workers("guard").filter(func(other):return other.id==who).front()
			note+="   •   %s L%d   •   %d defense"%[watcher.name,watcher.level,2+watcher.level]+(" (automatic)" if not watcher.get("watch","") else "")
		items.append({"text":"%sTower %d  •  %d east, %d north"%["✓ " if p.get("post",-1)==b.id else "",i+1,b.x,-b.z],
			"note":note,"off":("%s is assigned"%taken.name) if taken else "","do":post.bind(p,"tower",b.id)})
	items.append({"text":"Other duties","do":orders_card.bind(p)})
	return {"portrait":p,"title":"Where should %s stand guard?"%p.name,"who":"WATCHTOWERS",
		"text":"One lookout per tower. Reserve a post while builders work. A tower adds 2 defense plus its lookout’s level and gives two hours’ warning when staffed.","items":items,"close":"Done"}

func roster(ui):
	var options=[]
	var duty=Posts.assignments(g.workers("guard"),g.s.buildings,true)
	var towers=Posts.towers(g.s.buildings)
	for p in g.workers("guard"):
		var station={"road":"Front path","dock":"Dock","tower":"Off duty","":"Automatic"}.get(p.get("watch",""),"Automatic")
		var b=duty.get(int(p.id))
		if b:
			station="Tower %d"%(towers.find(b)+1) if b.kind=="tower" else "Gatling"
			if b.progress<1.:station+=" (building)"
		options.append([p.name+" • "+station,orders_card.bind(p),false,"Change this guard’s post or weapon"])
	if options:
		ui.text("Choose a guard to assign a post or change weapons.")
		ui.buttons(options)

func page(p):
	var training=g.landing.stage=="guard_posts"
	var guns=[]
	for id in [GUN,"hunting_rifle"]:
		var held=p.get("gun","")==id
		var stock=g.s.get("spares",{}).get(id,0)
		guns.append({"text":"Banana Revolver" if id==GUN else "Banana Repeater","on":held,
			"off":not held and (stock<1 or (training and id!=GUN)),"do":issue.bind(p,id),
			"tip":"Equipped" if held else "%d spare in company stores"%stock})
	var where=p.get("watch","")
	var posts=[
		{"text":"Front path","on":where=="road","do":post.bind(p,"road")},
		{"text":"Dock","on":where=="dock","off":training,"do":post.bind(p,"dock")},
		{"text":"Automatic","on":where=="","off":training,"do":post.bind(p,""),"tip":"Staff an available tower or Gatling, then cover the threatened entrance if all posts are full."}]
	if not training:
		var towers=Posts.towers(g.s.buildings)
		var mine=towers.map(func(b):return b.id).find(p.get("post",-1))
		posts.append({"text":"Tower %d"%(mine+1) if mine>=0 else "Watchtower","on":mine>=0,"off":not towers,"do":post_menu.bind(p),"tip":"Build a watchtower in Defense." if not towers else "Pick a tower or reserve one under construction."})
	var orders="A tower adds 2 defense plus its lookout’s level and gives two hours’ warning when staffed. Automatic duty fills open towers first, then Gatlings (+2). Only turrets use your bananas."
	if training:
		orders="“I’m ready. Which way are they coming?”"
		instructions.text="Front path     •     %d of 2 guards ready\n\n%s   Give %s a Banana Revolver. You keep your own gun. Guards supply their own revolver ammunition. Only turrets draw from your stock.\n\n%s   Choose Front path to cover the barricades. The patrol comes by road. Dock duty opens after orientation."%[2-remaining().size(),"✓" if p.get("gun","")==GUN else "1.",p.name,"✓" if where=="road" else "2."]
	if training and ready(p):
		orders="“I’ll take the front path. I’ve got my revolver.”"
		instructions.text+="\n\n"+("Both guards are ready. Close this card to start the patrol." if not remaining() else "Speak to %s next."%remaining().front().name)
	return {"portrait":p,"title":p.name,"width":clampf(g.get_viewport().get_visible_rect().size.x*.5-112.,410.,770.) if training else 770.,"who":"VILLAGE GUARD   •   LEVEL %d"%p.level,"corner":"%d bananas"%g.s.ammo,"text":orders,
		"items":[{"row":"Weapon","buttons":guns,"note":"%d spare revolvers"%count()},
			{"row":"Guard post","buttons":posts},
			{"say":"Front path   •   Ready" if training and ready(p) else ("Awaiting orders" if training else "Lookouts stay on their towers. Other patrols respond to attacks.")}],
		"close":"Hold the front path" if training and ready(p) else "Back"}

func finish():
	if g.page=="Defense":g.ui.refresh()
	g.cursor()
	g.land.refresh()
	if g.landing.stage!="guard_posts":return
	if remaining():
		g.note("Speak to %s   •   Give a revolver and select Front path"%remaining().front().name)
		return
	g.landing.set_stage("watch")
	g.combat.first_warning()
