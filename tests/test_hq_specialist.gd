extends "res://tests/test_hq_controls.gd"

var file

func shot(label):
	for i in 6:await process_frame
	if DisplayServer.get_name()=="headless":return
	RenderingServer.force_draw()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	root.get_texture().get_image().save_jpg("res://shots/"+label+".jpg",.95)

func count_text(value):
	var n=0
	for child in file.find_children("*","Label",true,false):
		if child.text==value:n+=1
	return n

func act(prefix):
	for b in file.find_children("*","Button",true,false):
		if b.get_meta("words","").begins_with(prefix):
			file._scroll.ensure_control_visible(b)
			for i in 3:await process_frame
			await click(b)
			return
	verify(false,"No action "+prefix)

func run():
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	g.paused=true
	for i in 8:await process_frame
	g.race.open_contest(false)
	var c=g.s.race.cards[0]
	# D+ at average interest earns 3.75 points.
	c.likes[3]=3
	g.s.cash=9200
	g.s.hour+=26.
	g.race.advance_rivals(c)
	g.ui.frame(.033)
	file=g.race.specialists.card
	g.show_page("Recruiting")
	await shot("Overview")
	verify(file.is_open and count_text("Arturo Casa")==1 and count_text("YOUR POINTS")==1,"Classic profile and points")
	verify(count_text("10.0")>0 and count_text("Not in")==0,"Finder points are visible without salary")
	await act("Tab: Pitch")
	await shot("Pitch")
	verify(count_text("Unknown")==12,"All interests hidden")
	await act("Pitch Cash")
	await shot("Pitched")
	verify(c.pitches.size()==1 and count_text("Unknown")==11 and count_text(g.race.Classic.INTEREST[c.likes[3]])==1,"Pitch reveals only that category")
	verify(count_text("+3.75") and file.find_children("*","Label",true,false).any(func(l):return "13.75 points" in l.text and "Salary needed" in l.text),"Live total includes every quarter point before a salary offer")
	await act("Tab: Overview")
	verify(count_text("+3.75") and count_text("13.75"),"Breakdown and standings match the pitch")
	await act("Tab: Pitch")
	var original=g.s.cash
	var original_points=c.pitches[0].points
	g.s.cash=600000
	file.refresh()
	for i in 4:await process_frame
	verify(not c.daily and c.pitches[0].points>original_points and count_text("%+.1f"%c.pitches[0].points)>0,"Pitch panel refreshes scores even before a salary bid")
	g.s.cash=original
	await act("Tab: Promises")
	await shot("Promises")
	verify(count_text("  1% of every contract")==1 and count_text("+90")==1,"Share terms and highest promise score appear together")
	var promise_names=[]
	for b in file.find_children("*","Button",true,false):
		var words=b.get_meta("words","")
		if words.begins_with("Promise "):promise_names.append(words.trim_prefix("Promise "))
	var offers=g.race.Classic.PROMISES.map(func(deal):return g.race.Rules.promise(deal.id))
	offers.sort_custom(func(a,b):return a.points<b.points)
	verify(promise_names==offers.map(func(p):return p.name) and offers.back().id=="share","Promises appear in score order with revenue share last")
	var cash=g.s.cash
	await act("Promise A brass band")
	verify(file.find_children("*","Label",true,false).any(func(l):return "27.75 points" in l.text),"Deposit and current grade count before qualification")
	await key(KEY_ESCAPE)
	verify(file.is_open and file.spec.title=="Offer a salary?" and file.choose("Offer salary"),"Escape warns before leaving a zero salary")
	verify(g.race.specialists.tab=="Promises","Salary reminder returns to salary controls")
	await act("Salary: +5")
	verify(c.daily==5 and c.promises.size()==1 and g.s.cash==cash-150 and g.race.owed(c)==150,"Salary and half deposit applied")
	await act("Promise 1%")
	verify(c.promises.size()==2 and g.race.promise_total(c)==104 and g.s.cash==cash-150,"Add the 90-point share without spending more cash")
	await click(button(file,"‹ All"))
	await shot("All")
	verify(file.is_open and g.race.specialists.page=="Specialists","Return to All specialists")
	await act("Open Arturo")
	verify(file.is_open,"Return to profile from list")
	file.close()
	verify(not paused and g.page=="","Back to town")
	g.race.adjust(c,35)
	g.race.decide(c)
	var resident=g.s.people.back()
	verify(resident.name==c.name and resident.skills==c.skills and resident.get("gun","")=="hunting_rifle","Winning the bid grants the previewed job levels and Banana Repeater")
	var population=g.population()
	g.race.decide(c)
	verify(population==g.population(),"Move-in rewards cannot be repeated")
	g.ui.pop.hide()
	g.race.open_contest(false)
	c=g.race.r.cards.front()
	g.race.promise(c,"share")
	var provisional=g.race.score(c)[0]
	g.race.specialists.present(c)
	for i in 4:await process_frame
	await click(button(file,"‹ All"))
	verify(file.is_open and file.choose("Leave without a salary") and g.race.specialists.page=="Specialists","Leaving a provisional offer returns to the roster")
	file.close()
	g.race.decide(c)
	verify(c.winner!="Your company" and c.scores[0]==provisional and c.winner_index!=0 and "did not qualify" in c.reason,"Zero salary retains earned points but cannot win on a tie or lead")
	print("SUMMARY ",failures," errors")
	quit(failures)
