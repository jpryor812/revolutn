extends SceneTree
const VL=preload("res://scripts/world/village_layout.gd")
var errors:=0
func check(ok:bool,title:String) -> void:
	print("PASS " if ok else "FAIL ",title)
	if not ok: errors+=1

func _initialize() -> void:
	play.call_deferred()

func play() -> void:
	var main:Node=load("res://scenes/main.tscn").instantiate()
	main.save_path="/tmp/community_%d.json"%OS.get_process_id()
	root.add_child(main)
	current_scene=main
	for i in 10: await physics_frame
	main._enter_settlement()
	var p:Node3D=main.survivor
	var world:Node=main.town_world
	var t:RefCounted=world.town
	var clock:Node=main.day.clock
	var g:Node=main.campaign
	var a:Node=g.community
	var panel=main.management.panel
	t.plot_owned=true
	t.civic.shipping=true
	t.civic.accepted=true
	main.story.beats.raid_1=true
	t.civic.briefed=true
	t.money=200
	g.journal_map()
	check(main.management.active and not paused,"L opens live overhead journal")
	for tab in ["Settlement","Hiring","Shipping","Skills","Ledger"]:
		check(click_panel(main.management.panel,tab) and g.section==tab,"Open "+tab)
		await process_frame
		check(panel.visible and not paused and panel.position.x<20 and absf(panel.size.x/root.get_visible_rect().size.x-.65)<.02,tab+" is a window over the map")
	var before=clock.minute
	for i in 15: await physics_frame
	check(clock.minute>before,"Clock advances with journal visible")
	main.management.set_speed(0)
	before=clock.minute
	for i in 15: await physics_frame
	check(clock.minute==before,"Clock holds when manually paused")
	main.management.set_speed(.5)
	click_panel(panel,"Shipping")
	g.sign_lesson()
	check(main.story.card.is_open and main.story.card.spec.title=="Contract signed" and paused,"Review the signed order before resuming")
	main.story.card.close()
	panel.refresh()
	check(not paused and Engine.time_scale==.5 and not t.trade.open_contracts().is_empty(),"Live order at half speed")
	click_panel(main.management.panel,"Settlement")
	check(not click_panel(main.management.panel,"Radio tower"),"Settlement tab shows stats, no build buttons")
	check(click_panel(main.management.panel,"Build") and main.management.building,"Village Build button opens build mode over the map")
	g.map_action("radio_post")
	check(main.management.building and main.build_mode.current_def().id=="radio_post","Pick the radio tower in the selector")
	main.management.leave(true)
	check(Engine.time_scale==1.,"Normal speed on foot")
	await create_timer(.25).timeout
	var index:=0
	for id in main.build_mode.Catalog.Services:
		var obj=main.build_mode.spawn_by_id(id,"furniture",Vector3i(-12+index*2,-22,0))
		a.scan()
		check(obj!=null and a.built(id)==1,"Register "+id)
		index+=1
	a.scan()
	a.scan()
	check(a.count("radio_post")==1 and a.count("auto_peel")==1 and a.count("peeler")==0,"Only machines within the wire's reach get power")
	main.build_mode.spawn_by_id("generator","furniture",Vector3i(4,-20,0))   # a second one beside the peeler and purifier
	a.scan()
	check(a.count("radio_post")==1 and a.count("peeler")==1 and a.count("auto_peel")==1 and a.count("purifier")==1,"Machines in reach of the generator get power")
	check(main.build_grid.find_child("PowerWires",true,false)!=null and main.build_grid.find_child("PowerWires",true,false).get_child_count()>=40,"A wire runs to each powered machine")
	t.hire("beto","recruiter")
	check(a.gap()==64 and is_equal_approx(a.rate(),72./64.),"Level two recruiter: a settler every 64 hours")
	t.civic.broadcast=4319.
	t.civic.survey_at=a.now()-1.
	a._physics_process(1.)
	check(a.arrival()!="","Arrival from broadcast")
	a.welcome(false)
	check(t.present().size()==5 and world.bodies.has("new8"),"New worker lives at capital")
	t.civic.broadcast=4320.
	main.company.s.signed=true
	a.welcome(true)
	check(main.company.north.present().size()==7,"Northern arrival")
	# Knock out the generator: every machine loses power and new ones can't be placed.
	for gen in a.structures["generator"]:
		main.build_grid.unregister(gen)
		gen.queue_free()
	await process_frame
	a.scan()
	check(a.built("radio_post")==1 and a.count("radio_post")==0 and a.rate()==0 and a.count("peeler")==0,"No generator, no power")
	check(a.wire_problem(Vector3.ZERO)!="","Powered machines need a generator to be placed")
	# Parts come from salvage; the Banana Repeater from Captain Hale.
	t.civic.watch=1
	t.civic.necklace=1
	check(t.salvage("watch") and t.salvage("necklace") and int(t.civic.gear)==1 and int(t.civic.crystal)==1 and not t.salvage("watch"),"Watches give gears, necklaces crystals")
	var cash:int=t.money
	t.money=maxi(t.money,25)
	cash=t.money
	main.story.buy_repeater()
	check(t.crafted.has("hunting_rifle") and t.money==cash-20 and main.survivor.has_weapon("hunting_rifle"),"Captain Hale sells the Banana Repeater for $20")
	var lying: Dictionary = t._new_crate("loose", Vector2(3, 3))
	var shots: int = int(main.survivor.ammo.get("bananas", 0))
	main.story.open_crate(int(lying.id))
	check(t.crate(int(lying.id)).at == "fired" and int(main.survivor.ammo.get("bananas", 0)) == shots + 30, "O opens a crate on the ground for 30 bananas")
	# Batch 1: Hale buys materials, wages rise 50 cents a level, sleep heals, specialists pay XP.
	root.get_node("Inventory").add("wood", 3 - root.get_node("Inventory").count("wood"))
	var cash_before: int = t.money
	check(main.story.sell_material("wood") and not main.story.sell_material("wood") and t.money == cash_before + 1, "Hale buys two wood for $1")
	check(t.wage_at(1) == 1.0 and t.wage_at(2) == 1.5 and t.wage_at(3) == 2.0 and t.wage_text(1.5) == "$1.50", "A level adds 50 cents to the day's wage")
	p.health.health = 20.0
	p.global_position = world._on_ground(preload("res://scripts/world/village_layout.gd").PLAZA)
	await physics_frame
	main.story.sleep_now(6)
	await create_timer(.2).timeout
	check(is_equal_approx(p.health.health, p.health.max_health) or main.day.imminent(), "Six hours of sleep heals fully")
	var xp_before: float = float(t.civic.get("xp_total", 0))
	var league = main.company.competition
	if not league.s.heroes.is_empty():
		league.discover(league.s.heroes[0], 0)
		check(is_equal_approx(float(t.civic.get("xp_total", 0)), xp_before + 5.0), "Finding your first specialist: +5 XP")
	p.mag = 0
	p._handle_weapon()
	check(p.reloading() or p.reserve <= 0, "An empty gun reloads itself")
	var earned=a.progress().xp
	a.gain(.5)
	check(a.progress().xp==earned+.5,"Half XP preserved")
	a.gain(19.5-earned)
	check(a.progress().level==2 and a.progress().goal==30,"Level two at 20 XP")
	a.earn("test",30)
	a.improve("Negotiation")
	a.improve("Builder")
	check(a.rank("Builder")==1 and a.points()==0,"Spend two points")
	t.civic.ration=1
	t._new_crate("store",VL.STOREHOUSE)
	t.tick(.1,.1)
	check(t.civic.meals==1,"Feed residents before sales")
	for id in ["coop","dairy","butcher"]:   # leave only the starting coop: 4 food for 5 residents
		for obj in a.structures.get(id,[]).duplicate(): main.build_mode.destroy_piece(obj)
	a.scan()
	t.civic.meals=0
	a.check_needs()
	check(t.civic.has("leave_by"),"Shortage deadline")
	main.save_settlement()
	main.load_settlement()
	await create_timer(.4).timeout
	check(main.company.north.people.size()==7 and t.present().size()==5 and a.rank("Builder")==1,"Residents and perks persist")
	t.civic.leave_by=a.now()-.1
	a.check_needs()
	check(t.present().size()==4,"Unresolved shortage costs one resident")
	print("COMMUNITY FAILURES ",errors)
	quit(errors)

func click_panel(panel, words:String) -> bool:
	for b in panel.find_children("*","Button",true,false):
		if b.text.strip_edges().begins_with(words) and not b.disabled:
			b.pressed.emit()
			return true
	return false
