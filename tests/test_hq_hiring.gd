extends SceneTree
## Tutorial lessons must leave the real, highlighted hiring table usable on
## the left. Verify both the values and the geometry at the game resolution.
var errors=0
var g

func _initialize():run.call_deferred()

func check(ok,description):
	print("PASS " if ok else "FAIL ",description)
	if not ok:errors+=1

func next_button():
	for b in g.ui.lesson_body.find_children("*","Button",true,false):
		if b.text.begins_with("Next"):return b
	return null

func run():
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	for j in 4:await process_frame
	g.paused=true
	g.landing.opening=true
	g.landing.start_hiring()
	var ui=g.ui
	for i in 7:
		for j in 4:await process_frame
		var role=g.ROLES[i+1]
		var cells=ui.body.find_children("*","Button",true,false).filter(func(b):return b.get_meta("job","")==role)
		check(cells.size()==12,role+" • everyone visible in the hiring sheet")
		if not cells:break
		var grid=cells[0].get_parent()
		var names=grid.get_parent().get_child(0)
		var aligned=true
		for j in cells.size():
			var delta=cells[j].global_position.y-names.get_child(j+1).global_position.y
			if absf(delta)>1.:aligned=false
		for j in 2:
			var total=grid.get_child(grid.get_child_count()-14+i+7*j)
			if absf(total.global_position.y-names.get_child(j-2).global_position.y)>1.:aligned=false
		check(aligned,role+" • names line up with assigned jobs")
		check(cells.all(func(b):return b.get_theme_stylebox("normal").border_width_top==2 and "\n" in b.text and "L" in b.text and "$" in b.text),role+" • highlighted output, level, wage")
		check(ui.lesson_panel.visible and ui.lesson_panel.global_position.x>=ui.sidebar.global_position.x+ui.sidebar.size.x,role+" • explanation stays on map side")
		var tables=ui.lesson_body.find_children("*","GridContainer",true,false).filter(func(t):return t.columns==6)
		check(tables[0].get_child(17).text=="10",role+" • all individual levels")
		if role=="scout":check(tables.size()==1 and tables[0].get_child(23).text=="7½ wk","Independent scouting time")
		elif role in ["guard","recruiter"]:check(tables.size()==1,"No combined-level table for "+role)
		elif role=="salesperson":check(tables[1].get_child(23).text=="14","Storefront capacity by individual skill")
		else:check(tables[1].get_child(17).text=="50",role+" • team examples")
		if role=="recruiter":check(tables[0].get_child(8).text=="6⅔ wk" and tables[0].get_child(23).text=="4 wk","Recruiter training saves a third of a week")
		if role=="botanist":check(tables[0].get_child(23).text=="3 wk","Common variety with a level ten botanist")
		if role=="guard":
			check(tables[0].get_child(23).text=="70%" and tables[0].get_child(7).text=="25%","Individual guard accuracy")
		var b=next_button()
		check(b and ui.lesson_scroll.get_h_scroll_bar().max_value<=ui.lesson_scroll.size.x+1,role+" • readable without horizontal scrolling")
		if not b:break
		check(ui.lesson_scroll.get_global_rect().encloses(b.get_global_rect()),role+" • Next visible on the first screen")
		b.pressed.emit()
	for j in 4:await process_frame
	check(g.s.job_lesson==7 and ui.body.find_children("*","Button",true,false).any(func(b):return b.text.begins_with("Confirm jobs")),"Assignment review follows all seven lessons")
	var plan=ui.sidebar.plan
	var scout=g.workers("scout")[0]
	var extra=g.workers("builder")[0]
	var rejected=g.workers("farmer")[0]
	var sales=g.workers("salesperson")[0]
	plan.assign(g,extra,"scout")
	check(plan.projected(extra).scout_focus=="specialist" and extra.role=="builder","Second scout fills the open assignment in preview only")
	plan.assign(g,rejected,"scout")
	check(plan.projected(rejected).role=="farmer" and plan.message!="","Third scout cannot be assigned")
	plan.toggle(g,scout)
	check(plan.projected(scout).scout_focus=="specialist" and plan.projected(extra).scout_focus=="village","Clicking a scout swaps both searches")
	plan.clear()
	check(plan.projected(extra).role=="builder" and not g.town.locked(extra),"Discard leaves roles and shifts untouched")
	g.town.counts["stand"]=1
	plan.toggle(g,sales)
	var staged=plan.projected(sales)
	check(staged.focus=="stand" and ui.sidebar.job_output("salesperson",staged.level,staged)=="%d cr/wk"%(4+staged.level),"Storefront toggle shows individual weekly crate capacity")
	plan.assign(g,extra,"scout")
	g.town.counts["stand"]=0
	check(not plan.commit(g) and extra.role=="builder","Stale shop availability rejects the entire batch")
	g.town.counts["stand"]=1
	check(plan.commit(g) and extra.role=="scout" and sales.focus=="stand","Assignments and duties committed as a batch")
	check(g.town.locked(extra) and g.town.locked(sales) and not g.town.locked(rejected),"Only changed jobs or duties start a shift")
	plan.toggle(g,scout)
	check(plan.edits.is_empty(),"Swapping cannot bypass another scout's shift")
	g.s.hour+=24.
	check(not g.town.locked(extra) and not g.town.locked(sales),"Shift expires after one week")
	plan.assign(g,extra,"idle")
	check(plan.commit(g) and g.town.locked(extra),"Confirmed idle assignment also starts a shift")
	print("SUMMARY ",errors," errors")
	quit(errors)
