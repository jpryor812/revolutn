extends "res://tests/test_hq_diplomacy.gd"
const Letters=preload("res://scripts/hq/rival_proposals.gd")

func next_letter():
	g.s.week=g.s.next_letter
	Letters.weekly(g)
	g.ui.frame(0.)
	return Trade.proposal(g.s)

func run():
	seed(372)
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	await process_frame
	var ui=g.ui
	g.town.desk.next=1e6
	g.s.defense.due=1e6
	for week in 2:
		g.turns.advance(g)
		if week==0:
			verify(not Trade.proposal(g.s),"No offer during the opening weeks")
			g.pending.clear()
			ui.pop.hide()
	var letter=Trade.proposal(g.s)
	verify(letter and letter.firm==0 and letter.kind=="Purchase","Puerto Coral requests supplies on a free week")
	if not letter:
		print("SUMMARY 1 errors")
		quit(1)
		return
	verify(g.s.week_review.get("invitation","").contains(Firms.CITIES[0]),"Report identifies the city")
	await shot("post-report")
	g.pending.clear()
	ui.pop.hide()
	g.ui.frame(0.)
	verify(ui.rivals.get_child(0).get_node("Offer").visible and g.turns.task(g)[0]=="Diplomacy","Letter on scoreboard and action button")
	await shot("post-flag")
	var save="user://letter-check.save"
	verify(g.write_save(save) and g.load_game(save) and letter==Trade.proposal(g.s),"The same terms survive a reload")
	var s=g.s
	var wood=s.wood
	var cash=s.cash
	var cost=letter.draft[0].cash
	var qty=letter.draft[1].wood
	verify(Trade.premium(s,0,[{},{"wood":qty-1}])==0 and Trade.premium(s,1,letter.draft)==0,"No bonus for short shipments or other companies")
	g.turns.act(g)
	await shot("post-timber")
	var room=ui.pop.get_node("Diplomacy")
	verify(room.original_offer() and room.index==0 and room.accept.text=="Accept offer","Opens a populated deal")
	var field=room.panel.find_child("cash",true,false)
	field.value=cost+1
	verify(not room.original_offer() and Trade.proposal(s).draft[0].cash==cost,"Editing preserves original terms")
	await click(button(room,"Counteroffer"))
	verify(s.wood==wood and s.cash==cash and Trade.proposal(s),"A failed counteroffer keeps the invitation")
	await click(button(room,"Restore offer"))
	await click(button(room,"Accept offer"))
	verify(s.wood==wood-qty and s.cash==cash+cost and not Trade.proposal(s),"One settlement at the quoted premium")
	verify(not Trade.sign(g,0,letter.draft,letter.term),"No second use of the city premium")
	await key(KEY_ESCAPE)
	Letters.weekly(g)
	verify(not Trade.proposal(s) and s.next_letter in [6,7,8],"No duplicate mail on the same week")
	letter=next_letter()
	verify(letter.firm==1 and letter.kind=="Credit","San Aurelio offers working capital")
	await click(ui.rivals.get_child(1))
	await shot("post-credit")
	room=ui.pop.get_node("Diplomacy")
	var advance=letter.draft[0].cash
	room.panel.find_child("cash",true,false).value=advance-50
	cash=s.cash
	await click(button(room,"Counteroffer"))
	verify(s.cash==cash+advance-50 and s.agreements.size()==1 and not Trade.proposal(s),"An accepted counteroffer uses the edited principal")
	await key(KEY_ESCAPE)
	letter=next_letter()
	verify(letter.firm==2 and letter.kind=="Recruitment","Bahía Palma makes an offer for a named employee")
	var wanted=letter.draft[1].person
	await click(ui.rivals.get_child(2))
	await shot("post-hire")
	await key(KEY_ESCAPE)
	verify(Trade.proposal(s,2).seen,"Leave retains the letter for later planning")
	var p=Trade.person(g,2,true,wanted)
	p.status="missing"
	await click(ui.rivals.get_child(2))
	room=ui.pop.get_node("Diplomacy")
	verify(room.accept.disabled and not Trade.sign(g,2,letter.draft,letter.term),"An unavailable worker cannot be transferred")
	await click(button(room,"Decline"))
	verify(not Trade.proposal(s) and s.people.has(p),"Declining transfers nothing")
	p.status="active"
	await key(KEY_ESCAPE)
	letter=next_letter()
	verify(letter.week==s.week,"A new invitation")
	cash=s.cash
	s.week+=1
	Letters.weekly(g)
	verify(not Trade.proposal(s) and s.cash==cash,"Unanswered mail lapses without a charge")
	s.proposal=Letters.supplies(g,2)
	verify(s.proposal and Trade.premium(s,2,[{"person":7},s.proposal.draft[1]])==0,"A supply discount cannot be used on a worker")
	s.erase("proposal")
	s.week=s.next_letter
	s.attack_pending=true
	Letters.weekly(g)
	verify(not Trade.proposal(s),"No invitation during a raid")
	s.erase("attack_pending")
	s.week+=1
	Letters.weekly(g)
	verify(Trade.proposal(s),"Deferred correspondence resumes")
	var cities=[0,0,0]
	var kinds={}
	var previous=0
	s.agreements=[]
	s.beds=60
	for n in 150:
		s.week+=1
		Letters.weekly(g)
		var o=Trade.proposal(s)
		if not o:continue
		cities[o.firm]+=1
		kinds[o.kind]=true
		if s.week-previous<3 or Trade.reason(g,o.firm,o.draft,o.term):failures+=1
		previous=s.week
	print("CONTACTS ",cities,"   ",kinds.keys())
	verify(cities.min()>=9 and kinds.size()>=5,"Distinct, spaced proposals from all three cities across 150 weeks")
	print("SUMMARY ",failures," errors")
	quit(int(failures>0))
