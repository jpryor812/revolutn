extends SceneTree
const Rules=preload("res://scripts/town/recruiting.gd")
var failures:=0

func check(ok:bool,label:String):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1

func _initialize():
	check(Rules.grade(5,1.)==0 and Rules.grade(5,1.5)==1 and Rules.grade(5,9)==11,"Half research and top variety")
	check(Rules.grade(9,12)==7 and Rules.grade(9,28)==11,"Fleet prestige")
	var cost:=0
	var deposits:=0
	for gift in Rules.PROMISES:
		cost+=gift.cost
		deposits+=Rules.down(gift.id)
	check(cost==350 and deposits==175 and Rules.promise("share").points==90,"Total gift cost and deposits")
	var perks:={}
	check(Rules.teach(perks,"Negotiator") and not Rules.teach(perks,"Accountant") and perks.profession_perks.size()==1,"Same profession teaches only once")
	run.call_deferred()

func visible_scores(card:Node) -> Array:
	var values:=[]
	for label in card._root.find_children("*","Label",true,false):
		if label.text.is_valid_float() and "." in label.text and not label.text.begins_with("+"):
			values.append(label.text)
	return values

func receipt(shares:int):
	var t=preload("res://scripts/town/town.gd").new()
	t.civic.shares=shares
	t.civic.dividend_pct=0
	t.civic.facilities={"warehouse":1,"extension":1,"rack":6}
	var tr=t.trade
	tr.buy_boat("schooner")
	var order=tr._offer_from(tr.port("havana"),"Recruitment test",320,6,4.)
	order.price_cents=625
	order.price=6.25
	order.strain="Gros Michel"
	tr.offers.append(order)
	check(tr.accept(order.id),"Signed specialist share enters convoy accounting")
	var before=t.money
	for i in 320: tr.receive(t._new_crate("rig",t.VL.STOREHOUSE))
	check(tr.voyages.size()==2 and t.money==before,"No share paid at departure")
	t.minute=1439.
	tr.tick()
	tr.tick()
	check(order.get("paid",0)==2000 and order.get("dividend",0)==20 and t.money==before+1980-tr.daily_cost(1439.),"One 1% share on $2,000 gross across two hulls, paid once")

func run():
	var main:Node=load("res://scenes/main.tscn").instantiate()
	main.save_path="user://recruiting_test.json"
	root.add_child(main)
	current_scene=main
	for step in 10: await physics_frame
	main._enter_settlement()
	var co:Node=main.company
	var g:Node=co.competition
	var t:RefCounted=co.home
	var card:Node=main.story.card
	main.story._accept()
	co.s.invited=true
	t.civic.shipping=true
	t.money=5005
	g.launch()
	main.survivor.global_position=co.scene.point(g.place(0))
	g.interact(0)
	var h:Dictionary=g.s.heroes[0]
	check(card.choose("Start talking") and h.by==0,"Walking discovery starts one contest")
	check(card.choose("Tab: Pitch") and card.choose("Pitch Cash on hand"),"Pitch through specialist card")
	var score:float=g.score(h,0)
	check(h.bids[0]==0 and not g.pitch(h,3),"Pitch preserves no salary and cannot repeat")
	check(g.promise(h,"band") and t.money==4995 and g.score(h,0)<score+14,"Deposit lowers cash grade immediately")
	check(g.pitch(h,9) and g.pitch(h,5) and not g.pitch(h,0),"Three topics per day")
	check(g.promise(h,"share") and not g.promise(h,"boat"),"Two promises per day")
	card.close()
	check(card.is_open and card.spec.title=="No salary offered" and card.choose("Offer a salary"),"Warning after showing interest")
	check(g.ui.tab=="Promises" and card.choose("Salary: +1") and h.bids[0]==1,"Offer $1 directly")
	g.offer(h,100)
	check(h.bids[0]==40,"Salary cap")
	card.close()
	var old:float=g.score(h,0)
	co.clock.day+=1
	t.day+=1
	t.civic.fleet.append("liner")
	g.Lab.state(g.s).progress["Cavendish"]=15
	check(g.amount(5)==1.5 and g.score(h,0)>old,"Earlier pitches follow later research and purchases")
	var live:float=g.score(h,0)
	main.save_settlement()
	main.load_settlement()
	h=g.s.heroes[0]
	check(g.score(h,0)==live and h.bids[0]==40 and g.still_owed(h)==10,"Open round, deposits, scores and salary survive reload")
	g.ui.show("Offer",0)
	var displayed:=visible_scores(card)
	check(displayed==g.ranking(h).map(func(i):return "%.2f"%g.score(h,i)),"All four visible standings match the restored contest")
	card.close()
	co.clock.day+=3
	t.day+=3
	check(not g.open(h) and not g.pitch(h,2),"Closed after four rounds")
	g.settle_hero(h)
	check(h.owner==0 and g.score(h,0)==live and t.civic.shares==1,"Frozen final score and one share")
	check(g.salary(h)==40 and t.civic.profession_perks.has(Rules.PROFESSIONS[h.role]),"Fixed negotiated salary and permanent training")
	g.ui.show("Offer",0)
	check(visible_scores(card)==displayed and displayed.front()=="%.2f"%h.final_scores[h.owner],"Winning points on the signing card match the open round")
	card.close()
	receipt(t.civic.shares)
	var paid:int=t.money
	g.settle_hero(h)
	check(t.money==paid and g.still_owed(h)==0,"No duplicate payment")
	var b=g.s.heroes[1]
	b.by=2
	b.found=g.now()
	b.bids=[10,0,5,0]
	g.settle_hero(b)
	check(b.owner==2 and g.score(b,2)==g.score(b,0),"Finder wins exact tie")
	var c=g.s.heroes[2]
	c.by=0
	c.found=g.now()
	g.promise(c,"share")
	c.bids[1]=1
	g.settle_hero(c)
	check(c.owner==1 and c.final_scores[0]>=100 and "No salary" in c.reason,"Missing salary excludes even the leading score")
	var d=g.s.heroes[3]
	d.found=g.now()
	d.by=0
	d.bids=[1,20,0,0]
	t.money=140
	check(g.promise(d,"boat") and t.money==50,"Boat deposit")
	g.ui.show("Offer",3)
	var adjusted:=visible_scores(card)
	check(adjusted.front()=="40.00" and g.score(d,0)==12,"An unfunded boat cannot lead the standings")
	t.money+=90
	check(g.score(d,0)==77 and g.standing(d)==0,"Restoring funds restores promise points")
	t.money-=90
	card.close()
	g.settle_hero(d)
	g.ui.show("Offer",3)
	check(visible_scores(card)==adjusted and g.still_owed(d)==0,"Final standings match the unfunded preview, no outstanding bill")
	card.close()
	check(d.owner==1 and t.money==50 and d.final_scores[0]==12,"Unfunded promise reranks without deposit refund")
	var e=g.s.heroes[4]
	e.found=g.now()
	e.by=2
	e.bids=[0,20,1,0]
	g.s.firms[2].cash=140
	check(g.promise(e,"boat",2),"Rival gift")
	g.settle_hero(e)
	check(e.owner==1 and g.s.firms[2].cash==50,"Rival budget revalidated")
	var unsigned=g.s.heroes[5]
	unsigned.found=g.now()
	unsigned.by=0
	g.ui.show("Offer",5)
	check(card.choose("All specialists") and card.choose("Leave without an offer"),"Deliberately leave the card without offering pay")
	card.close()
	g.settle_hero(unsigned)
	check(unsigned.owner==-2 and unsigned in g.ui.roster() and unsigned.final_scores[0]==10,"No salary from any firm leaves a reviewable result")
	var rival=g.s.heroes[6]
	rival.found=g.now()
	rival.by=1
	rival.bids[1]=1
	g.promise(rival,"share",1)
	g.settle_hero(rival)
	check(g.s.firms[1].shares==1,"Rival owes only its own share promises")
	var duplicate=g.s.heroes[7]
	duplicate.role=h.role
	duplicate.found=g.now()
	duplicate.by=0
	g.offer(duplicate,1)
	g.promise(duplicate,"job")
	g.settle_hero(duplicate)
	check(duplicate.owner==0 and t.civic.profession_perks.size()==1 and not t.assign(duplicate.uid,"farmer" if g.wants(duplicate)!="farmer" else "logger"),"A second specialist keeps their job promise without stacking training")
	var base:int=g.skill_points(0)
	t.civic.owner_level=5
	t.stock.set_counts(Rules.EMBASSY_KIT)
	t.money=Rules.EMBASSY_PRICE
	check(Rules.open_embassy(t) and t.money==0 and t.stock.count("wood")==0 and g.skill_points(0)==base+3,"Embassy bonus and full cost")
	check(not Rules.open_embassy(t),"Embassy cannot stack")
	print("CHARTER RECRUITING FAILURES ",failures)
	quit(failures)
