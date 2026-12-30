extends RefCounted
## One packed crate can leave the shared stockroom at a time. Its variety,
## packing time and ground position live with the save, never on the model.
const Art=preload("res://scripts/town/town_art.gd")
const STORES=["small_warehouse","warehouse","cold","depot"]
var model:Node3D

func available(g):
	return g.third and not g.page and not g.mission and not g.paused and not g.build.selected and not g.combat.mount and not g.combat.shooter.riding and not g.combat.player_down and not g.combat.shooter.focus.active and not g.landing.opening and not g.workbench and not g.ui.pop.visible and not g.ui.skills

func near(g,point):
	var found={}
	var closest=2.2
	for b in g.s.buildings:
		if b.hp<=0. or b.progress<1.:continue
		if b.kind not in STORES and b.kind not in ["dock","packing","farm"]:continue
		if b.kind=="dock":
			var local=(point-g.pos(b)).rotated(int(b.get("turn",0))*PI*.5)
			if absf(local.x)<=3. and local.y>=0. and local.y<=28.:return b
		var box=g.build.rect(b)
		var d=point.distance_to(point.clamp(box.position,box.end))
		if d<closest:
			found=b
			closest=d
	return found

func action(g):
	if not available(g) or g.landing.near_bench():return {}
	var held=g.s.get("manual_case",{})
	var p=g.combat.planar(g.combat.player.position)
	if held.has("point"):
		if p.distance_to(held.point)<2.6:return {"key":"lift","name":held.fruit}
		return {}
	var b=near(g,p)
	if held:
		var key="drop"
		if b and (b.kind in STORES or b.kind=="dock"):
			key="store" if g.economy.stockroom()>0 else "full"
			if b.kind=="dock":
				if g.s.econ.signed.any(func(o):return o.fruit==held.fruit and o.sent<o.n):
					if key=="store" and can_queue(g,held.fruit):key="queue"
				else:key="sell"
		return {"key":key,"name":held.fruit}
	if not b or b.kind=="dock" or g.landing.nearby():return {}
	if g.battle and not g.combat.Party.available_crates(g.combat):return {}
	# Groves and packers draw only already packed stock. A pickup must never
	# advance a bloom timer or manufacture a second harvest.
	for lot in g.s.econ.lots:
		if lot.n<=lot.get("ready",0):continue
		if b.kind=="farm" and b.get("strain","Gros Michel")!=lot.fruit:continue
		return {"key":"take","name":lot.fruit,"born":lot.born}
	return {}

func can_queue(g,fruit):
	return g.economy.needs_cart(g.s.econ,g.now(),fruit)

func hint(g):
	var a=action(g)
	if not a:return ""
	var label={"lift":"Pick up","take":"Carry packed","drop":"Put down","store":"Store","queue":"Queue for shipment","full":"Storage full • Set down","sell":"Sell to Hale for $2"}
	var key="F" if a.key=="take" and not g.battle else "E"
	return "%s   %s   •   %s   /   O   Open for %d bananas"%[key,label[a.key],a.name,rounds(g)]

func rounds(g):
	return 50 if g.sites("ammo") else 30

func take(g,a):
	var e=g.s.econ
	if g.economy.remove(e,1,a.name)!=1:return false
	e.today.used+=1
	g.s.manual_case={"fruit":a.name,"born":a.born,"day":e.day}
	g.economy.preview={}
	g.economy.next_display=0.
	return true

func interact(g,take_only=false):
	var a=action(g)
	if not a or (take_only and a.key!="take"):return false
	var e=g.s.econ
	match a.key:
		"take":
			if not take(g,a):return false
		"lift":g.s.manual_case.erase("point")
		"drop","full":drop(g)
		"store","queue":
			var item=g.s.manual_case
			g.economy.put(e,1,item.fruit,item.born,"added")
			# FIFO spoilage walks from the oldest lot. A returned crate must
			# still expire before a younger crate picked while it was away.
			e.lots.sort_custom(func(x,y):return x.born<y.born)
			if a.key=="queue":g.economy.load_cart(e,1,g.now(),item.fruit)
			if item.day==e.day:
				e.today.used-=1
				e.today.added-=1
			g.s.erase("manual_case")
			g.economy.next_display=0.
			g.economy.preview={}
			g.note("Returned to export stock • Ships when the order loads" if a.key=="queue" else "Stored one "+a.name+" crate")
		"sell":
			g.reward("cash",2)
			g.s.erase("manual_case")
			g.note("Hale’s galley bought one "+a.name+" crate • +$2")
	frame(g)
	return true

func open(g):
	# A dropped crate elsewhere or an NPC by the door must not block
	# resupply in battle. A crate already in reach is used first.
	var a=action(g)
	if g.battle and not g.mission and g.third and not g.paused and not g.combat.player_down and not g.ui.pop.visible and not g.combat.mount:
		var store=near(g,g.combat.planar(g.combat.player.position))
		if store and store.kind in STORES and (not a or a.key=="take"):
			g.combat.equip("ammo")
			return true
	if not a:return false
	if a.key=="take" and not take(g,a):return false
	g.s.erase("manual_case")
	var count=rounds(g)
	g.s.ammo+=count
	g.combat.sync_gun()
	g.note("Opened "+a.name+" • +%d bananas"%count)
	frame(g)
	return true

func drop(g):
	var c=g.combat
	var at=c.planar(c.player.position)
	var ahead=at-c.planar(c.player.global_basis.z)*.8
	g.s.manual_case.point=ahead if c.can_walk(ahead) else at

func frame(g):
	var c=g.combat
	var item=g.s.get("manual_case",{})
	if item and item.born+g.economy.shelf_life()<=g.now():
		g.s.econ.lost+=1
		g.s.erase("manual_case")
		item={}
		g.note("The crate outside storage spoiled.")
	var on_site=not g.mission
	var gun=c.shooter
	if item and on_site and not item.has("point") and (c.player_down or c.mount or (g.third and (gun.aiming or gun.intent.aim or gun.intent.fire))):
		drop(g)
	var was_carrying=gun.burdened
	gun.burdened=on_site and not item.is_empty() and not item.has("point")
	if was_carrying and not gun.burdened and gun.rig.gun and not c.player_down:gun.rig.gun.show()
	if not item or not on_site:
		if model:model.hide()
		return
	if not model:
		model=Art.scene(Art.VILLAGE+"banana_crate.glb",Art._crate)
		c.add_child(model)
	if item.has("point"):
		model.show()
		model.position=c.ground(item.point)
	else:
		model.visible=c.player.visible and not g.workbench
		var facing=Basis(Vector3.UP,c.player.rotation.y+PI)
		var offset=Vector3(0,.95-.45*gun.crouch_amount,.46)
		model.transform=Transform3D(facing,c.player.position+facing*offset)
