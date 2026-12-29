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
	g.s.hour+=26.
	g.race.advance_rivals(c)
	g.ui.frame(.033)
	file=g.race.specialists.card
	g.show_page("Recruiting")
	await shot("Overview")
	verify(file.is_open and count_text("Arturo Casa")==1 and count_text("YOUR POINTS")==1,"Classic profile and points")
	await act("Tab: Pitch")
	await shot("Pitch")
	verify(count_text("Unknown")==12,"All interests hidden")
	await act("Pitch Cash")
	await shot("Pitched")
	verify(c.pitches.size()==1 and count_text("Unknown")==11 and count_text(g.race.Classic.INTEREST[c.likes[3]])==1,"Pitch reveals only that category")
	await act("Tab: Promises")
	await shot("Promises")
	await act("Salary: +5")
	var cash=g.s.cash
	await act("Promise A brass band")
	verify(c.daily==5 and c.promises.size()==1 and g.s.cash==cash-100 and g.race.owed(c)==100,"Salary and half deposit applied")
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
	print("SUMMARY ",failures," errors")
	quit(failures)
