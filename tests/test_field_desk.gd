extends SceneTree

var errors=0
var m
var f
func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func _initialize():
	load("res://scripts/fx/sfx.gd").muted=true
	play.call_deferred()

func capture(id):
	for i in 5: await process_frame
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://"+id+".png")

func key(code):
	var event=InputEventKey.new()
	event.physical_keycode=code
	event.keycode=code
	event.pressed=true
	root.push_input(event,true)
	event.pressed=false
	root.push_input(event,true)

func play():
	m=load("res://scenes/standalone.tscn").instantiate()
	m.save_path="user://field_desk_test.json"
	root.add_child(m)
	current_scene=m
	for i in 8: await physics_frame
	m._enter_settlement(true)
	var g=m.estate
	var t=g.t
	var office=m.management
	f=office.field
	office.leave(true)
	key(KEY_B)
	for code in [KEY_F1,KEY_F2,KEY_F3]: key(code)
	await capture("field")
	check(f.visible and m.build_mode.enabled and m.survivor.active and not paused and not office.active and m.survivor.player_camera.current and not office.overhead,"Build uses the character camera")
	check(f.Table.headers(t.day,"Crates")[1]==["Today","Day 2","Day 3","Day 4","Day 5"],"Five dates, starting with today")
	check(f.Table.headers(17,"Crates")[1].back()=="Day 21" and office.panel.ledger_days==7,"Dates roll forward without shortening the full journal")
	check(f.brief.shipping.sails==[0,0,0,0,0] and f.brief.shipping.receipts==[0,0,0,0,0],"Offers do not enter signed totals")
	check(f.get_node("Finances").get_rect().end.y<f.get_node("Production").position.y and f.get_node("Production").get_rect().end.y<f.dock.position.y,"Side ledgers fit above Build")
	for code in [KEY_RIGHT,KEY_DOWN,KEY_RIGHT,KEY_DOWN]: key(code)
	check(f.depth==2 and f.choices[0].key=="small","Arrow keys reach the donkey cart")
	await capture("freight")
	check(f.preview and f.preview.key=="small" and not m.build_mode.ghost.visible,"Cart replaces the construction hologram")
	var cash=t.money
	var price=t.Freight.price(t,"small")
	key(KEY_ENTER)
	check(t.money==cash-price and t.Freight.home_cart(t),"Cart purchased through existing yard")
	for group in f.Catalog.GROUPS.values():
		for category in group:
			f.open(category)
			check(f.choices.size()>0,category+" has choices")
			for option in f.choices:
				check(option.art!="piece" or option.key in f.Catalog.Pieces.pieces().map(func(d):return d.id),option.title)
	f.open("Fleet","schooner")
	check(f.preview and f.preview.key=="schooner","Preview the purchased ship class")
	f.plan()
	var next=f.Brief.target(g,[700,820])
	var later=f.Brief.target(g,[500,700])
	check(next.cost==t.trade.boat_price("schooner") and next.when=="Tomorrow" and later.when=="Est. D3","Projected closing payments fund the next morning")
	f.open("Upgrades","garage")
	var quote=f.Catalog.supplies(t,f.choices[f.index])
	check(quote.missing==t.stock.missing(t.Freight.PROJECTS.garage[2]) and quote.cost>0,"Freight upgrades quote only missing materials")
	f.open("Defense","auto_peel")
	f.plan()
	check("Auto turret" in f.brief.plan and "Builder" in f.brief.plan,"Plan records the real Builder requirement")
	f.open("Production")
	var trees=t.plants().size()
	f.commit()
	check(t.plants().size()==trees+1,"Plant directly")
	f.open("Storage")
	await capture("storage")
	check(not f.preview and m.build_mode.current_def().id=="warehouse","Storage restores the building ghost")
	var need=t.stock.missing(m.build_mode.priced(f.Catalog.Pieces.get_def("warehouse")).cost)
	var total=0
	for key in need: total+=t.material_bill(key,need[key])
	var prior=t.money
	f.buy_supplies(need,total)
	check(t.money==prior-total and t.stock.can_afford(f.Catalog.Pieces.get_def("warehouse").cost),"Buy only the missing supplies")
	var first_offer=f.brief.shipping.cards.filter(func(row):return not row.active)
	check(not first_offer.is_empty(),"Open offers appear at right")
	if first_offer:
		await f.contract(first_offer[0].contract.id)
		check(office.panel.page=="Shipping" and office.panel.scroll.scroll_vertical>0,"Offer jumps to its own contract")
		office.panel.hide()
	f.toggle(0)
	check(f.boards==[false,true,true],"Ledger toggles are independent")
	f.route("Villages")
	check(office.panel.page=="Villages" and not f.visible and m.survivor.player_camera.current,"Villages overlay")
	check(office.panel.village_heading.visible and not office.panel.navigation.visible and not office.panel.journal_heading.visible,"Village popup hides journal navigation")
	var back=InputEventKey.new()
	back.pressed=true
	back.physical_keycode=KEY_ESCAPE
	office._input(back)
	check(f.visible,"Escape returns to Build from Villages")
	f.route("Specialists")
	await process_frame
	check(m.story.card.is_open,"Specialist overlay")
	m.story.card.close()
	f.open("Storage")
	check(m.build_mode.enabled and m.build_mode.current_def().id=="warehouse" and not office.active,"Place selected warehouse on foot")
	m.build_mode.set_enabled(false)
	for i in 3: f.toggle(i)
	m.updates.show_todo()
	await capture("pinned")
	check(f.pins.visible and f.pins.get_child_count()==3,"Walking pins")
	check(f.pins.find_children("*","Button",true,false).is_empty() and f.pins.find_children("*","ScrollContainer",true,false).is_empty(),"Walking panels never capture clicks or scroll input")
	m._show_overview()
	check(office.camera.current and office.overhead,"Tab retains survey")
	office.leave(true)
	var race=g.league.race
	var cm=m.campaign.community
	var card=m.story.card
	check(race.GOALS==race.DAILY_GOALS and race.count(0,2)==0 and race.count(1,2)==0 and race.count(1,4)==int(t.firms[1].grove>=16),"Same milestones and no automatic score for starting fleets")
	cm.gain(12)
	g.Milestones.offer(g)
	check(card.is_open and card.spec.get("founder",false),"Level two offers the skill board")
	cm.improve("10")
	card.close()
	g.Milestones.offer(g)
	await capture("unlock")
	check(card.is_open and card.spec.title!="" and cm.rank("Builder")==1,"Illustrated building reveal after skill")
	card.close()
	m.campaign.open_tab("Hiring")
	var p=t.with_job("farmer")[0]
	office.panel.select_worker(p.id)
	await capture("person")
	check(card.is_open and card.spec.title==p.name,"Employee record from hiring")
	card.close()
	office.leave(true)
	var house=preload("res://scripts/town/auction_house.gd")
	var lot=house._pass(house._offer(t,0,20,700,0,1),2,2)
	t.civic.auctions=[lot]
	check(house.bid(t,lot.id,5),"Submit a sealed bid")
	house._close(t,2)
	check(g.state.auction_wins[0]==1,"A signed auction award counts towards the race")
	g.state.auction_wins[1]=1
	race.record(0)
	race.record(1)
	check(race.count(0,2)==1 and race.count(1,2)==1 and t.firms[1].score==race.count(1),"First auction scores equally")
	var pressure=g.strength(4)
	t.book(60000,"finds","Test capital")
	g.Watch.reassess(g)
	check(g.strength(3)==12 and g.strength(4)>pressure,"Growth raises government interest after the protected nights")
	var scout=t.with_job("farmer").back()
	t.assign(scout.id,"scout")
	g.assign_search(scout.id,"Specialist")
	f.open("Fleet")
	check("specialist report" in f.brief.lead,"Tomorrow includes a real scout return")
	g.Turn.prompt(g)
	check(card.is_open and card.spec.title=="Start Raid","Builder offers the defense confirmation")
	card.close()
	print("FIELD DESK ERRORS ",errors)
	quit(errors)
