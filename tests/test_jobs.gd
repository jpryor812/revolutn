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
	main.save_path="/tmp/jobs_%d.json"%OS.get_process_id()
	root.add_child(main)
	current_scene=main
	for i in 10: await physics_frame
	main._enter_settlement()
	var t:RefCounted=main.town_world.town
	var story:Node=main.story
	var card:Node=story.card
	var book:RefCounted=story.crew_book
	story._accept()
	var chencho=t.person("chencho")
	var tomas=t.person("tomas")
	check(t.job_output(chencho,"farmer")=="5 trees" and t.job_output(tomas,"farmer")=="4 trees","Preview tree capacity before hiring")
	check(t.job_output(tomas,"shipper")=="1 crate" and t.walk_bonus(tomas)==10,"Level 2 shipper: one crate, 10% faster")
	check(t.job_output(t.person("lupe"),"guard")=="20% aim","Guard preview includes skill")
	check(t.job_output(chencho,"logger")=="10 wood" and t.job_output(t.person("beto"),"recruiter")=="2 pts","Timber and radio output")
	var key=tomas.id+"shipper"
	t.civic.xp[key]=8
	check(t.carry_capacity(tomas)==2 and t.walk_bonus(tomas)==10 and "faster" in story._job_tip(tomas,"shipper"),"Level 3 shipper: two crates")
	t.civic.xp[key]=16
	check(t.carry_capacity(tomas)==2 and t.walk_bonus(tomas)==20,"Level 4 shipper: two crates, 20% faster")
	t.civic.xp[key]=32
	check(t.level(tomas,"shipper")==6 and t.carry_capacity(tomas)==3 and t.walk_bonus(tomas)==30,"Level 6 shipper: three crates, 30% faster")
	t.civic.xp[key]=8
	t.civic.xp.erase(key)
	story.crew_book.open(story)
	var cash:int=t.money
	check(paused and book.recommended(t.person("lupe"),"guard"),"Opening J pauses and highlights a first guard")
	for name in ["Lupe Mirabal", "Beto Salcedo"]:
		check(card.choose(name+": Guard"),"Assign "+name)
	check(t.money==cash-4 and book.daily()==4 and t.wages_due()==0,"Two level 2 hires paid now, no double charge tonight")
	story.beats.raid_1=true
	check("Don Chencho" in book.next_step()[0],"Direct the player to the locked dock quest")
	main.campaign.quests.state()["chencho"]="heard"
	check(not card.choose("Don Chencho: Farmer") and "Restore" in book.next_step()[0],"Farmers wait until both plantings")
	for i in 2:
		t._new_crate("store",VL.STOREHOUSE)
		t.earmark()
		t.plant_at(t.next_free_plot())
	card.refresh()
	check(card.choose("Don Chencho: Farmer") and card.choose("Tomás Rivero: Farmer"),"Staff the grove")
	check(t.minds(chencho)+t.minds(t.person("tomas"))>=t.plants().size(),"Two farmers share every tree")
	check(t.plants().size()==4 and book.daily()==7,"Replanting and day rate")
	check(t._deliver(t.person("tomas")).into=="store" and t.send_problem().contains("grove"),"Closed dock protects planting stock")
	t.civic.shipping=true
	t.set_reserve(0)
	check("Tomás" in book.next_step()[0],"Suggest a switch when the dock opens")
	check(card.choose("Tomás Rivero: Shipper") and t.money==cash-7,"Switch without another upfront fee")
	check(t._arms(tomas)==t.carry_capacity(tomas),"Shipper preview matches assignment")
	var columns=["farmer","shipper","guard","logger"]
	var sums=book.staffing_totals(columns)
	check(sums[0]==["Totals","5 trees","1 crate","20% avg","0 wood"],"Output only includes assigned workers")
	check(sums[1]==["Wages  $8/day","$2","$2","$4","$0"],"Daily job payroll includes prepaid staff")
	t.assign("tomas","idle")
	check(book.staffing_totals(columns)[1]==["Wages  $7/day","$2","$0","$4","$0"],"Idle wage stays in total")
	t.assign("tomas","shipper")
	check(book.daily()==8 and book.balance()==0,"Eight dollars of wages use the full galley income")
	check(card.choose("Sales & profit") and book.page=="Sales & profit","Open sales from J")
	check(card.choose("Auto delivery") and not t.auto_cart and "paused" in book.next_step()[0],"Explain stopped delivery")
	check(card.choose("Auto delivery") and card.choose("+ 1") and t.reserve==1,"Resume and reserve one crate")
	check(card.choose("Keep none") and t.reserve==0,"Release reserves")
	for i in 5: t._sell(t._new_crate("store",VL.STOREHOUSE))
	check(t.money==cash+1 and t.count("ship")==1 and "full" in book.next_step()[0],"Four immediate payouts, fifth waits at pier")
	var offer:Dictionary=t.trade.offers[0]
	check(t.trade.accept(offer.id),"Sign starter order")
	for i in int(offer.crates)-1: t._sell(t._new_crate("store",VL.STOREHOUSE))
	card.refresh()
	check(book.ready(offer)==offer.crates and t.money==cash+1,"Full cargo, no premature contract payment")
	check(card.choose("Resume galley") and t.trade.loading==0 and offer.state=="open","Pause loading without cancelling")
	check(card.choose("Payroll") and book.page=="Payroll","Open payroll")
	check(card.choose("Jobs") and card.choose("Lupe") and card.choose("Release worker") and book.daily()==6,"Release via worker details")
	print("JOBS FAILURES ",errors)
	quit(errors)
