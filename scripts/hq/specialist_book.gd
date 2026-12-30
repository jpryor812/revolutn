extends "res://scripts/town/competition_cards.gd"
const Perks=preload("res://scripts/hq/specialist_perks.gd")
## The town's Specialist file, with the estate's jobs, four weekly rounds
## and company accounts. Use the original Card, portrait and Crew controls.
const Estate=preload("res://scripts/hq/estate_recruiting.gd")
const Legacy=preload("res://scripts/town/competition.gd")
const PROFESSIONS={"builder":"Architect","guard":"Mercenary","farmer":"Agronomist","salesperson":"Negotiator","botanist":"Botanist","scout":"Engineer","recruiter":"Recruiter"}
const OUTPUT={"builder":"Build speed","guard":"Defense and aim","farmer":"Crates picked","salesperson":"Contract price and volume","botanist":"Research time","scout":"Survey time","recruiter":"Time per arrival"}
var card=preload("res://scripts/ui/card.gd").new()
var current:Dictionary
var to_list:=false
var leaving:=""

func setup(race):
	game=race
	game.add_child(card)
	card.layer=100

func candidate(job,n):
	var person=Legacy.ROLES[PROFESSIONS[job]][1+int(n/7)%3]
	return person+(" "+str(1+int(n/21)) if n>=21 else "")

func prepare(c):
	if c.winner=="Your company" and not c.has("uid"):
		# Earlier contracts recorded the hire by name only.
		for resident in game.g.s.people:
			if resident.get("special",false) and resident.name==c.name:
				c.uid=resident.id
				break
	if not c.has("bonus") and not c.winner:c.bonus=Rules.BONUS.keys()[int(c.id)%Rules.BONUS.size()]
	if c.has("skills"):return
	var jobs=game.JOBS.duplicate()
	jobs.erase(c.role)
	c.skills={"idle":1}
	for job in jobs:c.skills[job]=1
	c.skills[jobs[int(c.id)%jobs.size()]]=2
	c.skills[c.role]=c.level

# Apply the original move-in bonuses once, at signing. A gun belongs to
# the new resident and follows the same return-to-spares rules as other arms.
func move_in(c,p):
	prepare(c)
	c.uid=p.id
	p.look=Face.look(c)
	p.skills.merge(c.skills,true)
	match c.bonus:
		"repeater","revolver":p.gun="hunting_rifle" if c.bonus=="repeater" else "38_revolver"
		"savings":game.g.reward("cash",40)
		"toolbox":
			game.g.reward("wood",15)
			game.g.reward("metal",15)
		"cousin":game.g.add_worker("Lupita "+String(c.name).get_slice(" ",1),"idle",1)

func levels_for(c):
	for p in game.g.s.people:
		if p.id==c.get("uid",-1):return p.skills
	return c.skills

func open_selected():
	var active=game.r.cards.filter(func(c):return not c.winner)
	if not active:return
	for c in active:
		if c.id==game.selected:
			present(c)
			return
	present(active.front())

func present(c):
	prepare(c)
	game.choose(c.id)
	current=c
	leaving=""
	page="Offer"
	to_list=false
	pick_tab(FILE_TABS[game.g.s.launch_week.lesson] if guiding() else "Overview")
	card.open(provide,closed)

func guiding():
	return not current.is_empty() and not current.winner and game.g.s.get("launch_week",{}).get("lesson",-1)>=0

func all_files():
	if needs_salary():
		ask_salary("roster")
		return
	to_list=false
	page="Specialists"
	pick=0
	current={}
	card._scroll.scroll_vertical=0
	card.open(provide,closed)

func back_list():
	to_list=true
	card.close()

func closed():
	if not to_list and needs_salary():
		ask_salary("town")
		return
	current={}
	if to_list:game.g.ui.refresh()
	else:game.g.close_page()

func needs_salary():
	return current and not current.winner and not current.daily and game.interested(current) and game.g.now()<current.close

func ask_salary(destination):
	leaving=destination
	card._scroll.scroll_vertical=0
	card.open(provide,closed)

func offer_salary():
	leaving=""
	pick_tab("Promises")

func salary_keys(event):
	if not event.is_pressed():return false
	if (event is InputEventKey and (event.keycode in [KEY_ESCAPE,KEY_K,KEY_E] or event.physical_keycode in [KEY_ESCAPE,KEY_K,KEY_E])) or (event is InputEventJoypadButton and event.button_index==Pad.CIRCLE):
		offer_salary()
		card.refresh()
		return true
	return false

func leave_unqualified():
	var destination=leaving
	leaving=""
	current={}
	if destination=="roster":all_files()
	elif destination=="finish":finish()
	else:card.close()

func provide():
	if leaving:
		return {"title":"Offer a salary?","plain":true,"width":620.,"keys":salary_keys,
			"text":"You have %s points with %s. They can only sign if you offer at least $1 per week by the end of Week %d. Your points and promises stay on file."%[points_text(game.score(current)[0]),current.name,int(current.close/24.)],
			"items":[{"text":"Offer salary   →   Promises","do":offer_salary},{"text":"Leave without a salary","do":leave_unqualified,"quiet":true}]}
	var listing=page=="Specialists"
	var items=[{"custom":table.bind(roster())},{"text":"Radio office","do":back_list}] if listing else [{"custom":render.bind(current)}]
	return {"title":"Specialists" if listing else "Specialist","plain":true,"width":minf(1180.,card.get_viewport().get_visible_rect().size.x-120.),
		"items":items,"close":"Back to town","keys":keys,"flip":flip}

func pick_tab(name:String) -> void:
	super.pick_tab(name)
	card._scroll.scroll_vertical=0
	if guiding():game.g.s.launch_week.lesson=FILE_TABS.find(tab)

func finish():
	if needs_salary():
		ask_salary("finish")
		return
	game.g.s.launch_week.lesson=-1
	card.close()

func guide(ui,box):
	var n=FILE_TABS.find(tab)
	var panel=ui.panel(box,ui.LIGHT,7)
	var line=ui.line(panel,10)
	ui.label(line,"Specialists   %d / 3"%(n+1),16,P.LABEL_GREEN,true)
	if n:ui.button(line,"Back",flip.bind(-1),false,76)
	if n<2:ui.button(line,"Next   •   "+FILE_TABS[n+1],flip.bind(1),true,155)
	else:ui.button(line,"Finish recruiting",finish,true,176)
	ui.label(panel,game.g.launch_week.lesson_text(n),15,P.INK,false,true)

# D+, C+ and B+ grades can earn quarter points. Show the exact score used
# for signing so the individual pitches add up to the total on every tab.
func points_text(value):
	return "%.1f"%value if is_equal_approx(value*2.,roundf(value*2.)) else "%.2f"%value

func _sum(ui:Crew,box:Control,name:String,value:float) -> void:
	var row:=ui.line(box)
	ui.label(row,name,15,P.INK)
	_cell(ui,row,"+"+points_text(value) if value else "0",80,15,P.INK,true).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT

func result_text(c):
	if c.get("scores",[]).size()!=4:return "Final points unavailable"
	var winner=c.get("winner_index",c.scores.find(c.scores.max()))
	return "%s / %s points"%[points_text(c.scores[0]),points_text(c.scores[winner])]

func order_for(c):
	var points=game.score(c).duplicate()
	var finder=c.get("finder",-1)
	if (c.winner and c.get("daily",-1)==0) or (not c.winner and not game.interested(c)):points[0]=-1
	var order=[0,1,2,3]
	order.sort_custom(func(a,b):
		if points[a]!=points[b]:return points[a]>points[b]
		if a==finder or b==finder:return a==finder
		return a<b)
	return order

func amount_text(k,amount):
	return ("$" if k==3 else "")+str(amount)

func pitched(c,k):
	for entry in c.pitches:
		if entry.id==k:return entry
	return {}

func keys(event:InputEvent) -> bool:
	if event is InputEventKey and event.pressed and (event.keycode in [KEY_K,KEY_ESCAPE] or event.physical_keycode in [KEY_K,KEY_ESCAPE]):
		card.close()
		return true
	if page not in ["Specialists","Offer"] or _rows.is_empty() or not event.is_pressed(): return false
	var move:=0
	var go:=false
	if event is InputEventKey:
		move=int(event.physical_keycode in [KEY_DOWN,KEY_S])-int(event.physical_keycode in [KEY_UP,KEY_W])
		go=event.physical_keycode in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]
	elif event is InputEventJoypadButton:
		move=int(event.button_index==JOY_BUTTON_DPAD_DOWN)-int(event.button_index==Pad.DPAD_UP)
		go=event.button_index==Pad.CROSS
	if move==0 and not go: return false
	pick=mini(pick,_rows.size()-1)
	if move!=0: pick=posmod(pick+move,_rows.size())
	elif event is InputEventKey and event.echo: return true
	elif _rows[pick].is_valid(): _rows[pick].call()
	card.refresh()
	return true


func render(act:Callable,h:Dictionary) -> Control:
	_rows.clear()
	var profession=PROFESSIONS.get(h.role,"Architect")
	var portrait={"name":h.name,"role":profession,"rate":h.level,"special":true}
	var ui:=Crew.new()
	ui.action=act
	var box:=ui.column(8)
	var head:=ui.line(box,14)
	var left:=ui.column(2)
	head.add_child(left)
	_face(left,portrait,104)
	_stars(ui,left,portrait,20).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var bio:=ui.column(3)
	bio.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	bio.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	head.add_child(bio)
	ui.label(bio,h.name,27,P.LABEL_GREEN,true)
	ui.label(bio,"“%s”   •   %s"%[NICKS[profession][int(h.id/7)%3],profession],17,P.INK)
	var levels=levels_for(h)
	ui.label(bio,"Job     "+OUTPUT[h.role]+"   "+game.g.ui.sidebar.job_output(h.role,levels[h.role],{"role":""}),15,P.INK,false,true)
	var unlocked=Perks.has(game.g.s,h.role)
	var perk_label="Active" if h.winner=="Your company" else ("Already active" if unlocked else "Permanent perk")
	ui.label(bio,perk_label+"   •   "+Perks.EFFECTS[h.role],15,P.LABEL_GREEN,true,true)
	if h.has("bonus"):ui.label(bio,"Bonus   "+Rules.BONUS[h.bonus],15,P.INK,false,true)
	var jobs:=ui.panel(head,ui.ROW,10)
	jobs.get_parent().size_flags_horizontal=Control.SIZE_SHRINK_END
	jobs.get_parent().custom_minimum_size.x=330
	ui.label(jobs,"JOB LEVELS",14,P.LABEL_GREEN,true)
	var grid:=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",18)
	jobs.add_child(grid)
	for job in game.JOBS:
		var own:bool=job==h.role
		ui.label(grid,"%s   %d%s"%[job.capitalize(),levels[job],"   ♥" if own else ""],15,P.LABEL_GREEN if own else P.INK,own)
	ui.label(jobs,"♥ The job they want",12,P.PENCIL)
	var bar:=ui.line(box,6)
	ui.button(bar,"‹ All",all_files,false,70)
	if h.winner:
		var status="Signed by "+h.winner
		if h.winner=="Your company" and h.get("daily",0):status+="   •   $%d a week"%h.daily
		ui.label(bar,status,18,P.LABEL_GREEN,true)
		if h.get("reason",""):ui.label(box,h.reason,15,P.PENCIL)
		if h.get("scores",[]).size()==4:_ranking(ui,box,h)
		else:ui.label(box,"Final points unavailable for this earlier signing.",15,P.PENCIL)
		return box
	for name in FILE_TABS:
		var b:=ui.button(bar,name,pick_tab.bind(name),tab==name,130)
		b.set_meta("words","Tab: "+name)
	var on:bool=game.interested(h)
	var score=game.score(h)[0]
	var place=PLACES[order_for(h).find(0)] if on else "Open"
	var standing="%s   •   %s points"%[place,points_text(score)]
	if not h.daily:standing+="   •   Salary needed"
	var sum:=ui.label(bar,standing,16,P.LABEL_GREEN if h.daily else P.PENCIL,true,true)
	sum.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	if guiding():guide(ui,box)
	match tab:
		"Pitch": pitch_tab(ui,box,h)
		"Promises": promise_tab(ui,box,h)
		_: overview_tab(ui,box,h)
	return box

func _ranking(ui:Crew,box:Control,h:Dictionary) -> void:
	var list:=ui.panel(box,ui.ROW,10)
	var order=order_for(h)
	var scores=game.score(h)
	for place in 4:
		var i:int=order[place]
		var mine:bool=i==0
		var points:float=scores[i]
		var qualified=not mine or h.get("daily",-1)!=0
		var rank=PLACES[place] if points>0 else "—"
		if not qualified and (h.winner or not game.interested(h)):rank="—"
		var entry:=ui.line(ui.panel(list,Color("cfe3c4") if mine else ui.LIGHT,7))
		var label="Your company" if mine else game.g.s.rivals[i-1].name
		if not qualified:label+="   •   "+("No salary" if h.winner else "Provisional")
		ui.label(entry,"%s    %s"%[rank,label],16,P.LABEL_GREEN if mine else P.INK,mine,true)
		_cell(ui,entry,points_text(points),90,18,P.INK if points>0 else P.PENCIL,true).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT

## Where everybody stands, and what your points are made of.
func overview_tab(ui:Crew,box:Control,h:Dictionary) -> void:
	var turn:int=game.week(h)
	ui.label(box,"Round %d of 4   •   Through Week %d   •   %s answers at week’s end"%[turn+1,int(h.close/24.),String(h.name).get_slice(" ",0)],16,P.INK,true)
	var halves:=ui.line(box,12)
	var left:=ui.column(4)
	var right:=ui.column(4)
	for side in [left,right]:
		side.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		halves.add_child(side)
	_ranking(ui,left,h)
	var sheet:=ui.panel(right,ui.LIGHT,12)
	ui.label(sheet,"YOUR POINTS",14,P.LABEL_GREEN,true)
	if h.daily==0: ui.label(sheet,"Offer at least $1 a week under Promises to qualify.",14,P.PENCIL)
	_sum(ui,sheet,"Pitches   (%d of %d topics)"%[h.pitches.size(),Estate.TOPICS.size()],game.pitch_total(h))
	_sum(ui,sheet,"Promises",game.promise_total(h))
	_sum(ui,sheet,"Salary   ($%d a week)"%h.daily,Rules.PER_DOLLAR*int(h.daily))
	if h.finder==0: _sum(ui,sheet,"You found them",Rules.FINDER)
	_sum(ui,sheet,"Recruiters and perks",game.recruit_bonus())
	var next:=ui.panel(right,ui.ROW,10)
	ui.label(next,"Left this week   •   %d pitches and %d promises"%[game.pitches_left(h),game.promises_left(h)],15,P.INK,true)
	if turn<3:ui.label(next,"Next round in "+game.EstateTime.days(h.start+(turn+1)*Estate.ROUND-game.g.now()),14,P.PENCIL)
	_owed(ui,next,h)

func _owed(ui:Crew,box:Control,h:Dictionary) -> void:
	var rest:int=game.owed(h)
	if rest<=0: return
	var short:bool=game.g.s.cash<rest
	ui.label(box,"You owe $%d more if they sign.%s"%[rest,"  You only have $%d. Any promise you can't finish loses its points."%maxi(0,game.g.s.cash) if short else ""],14,P.LABEL_RED if short else P.PENCIL,short,true)

## Twelve topics. Interest stays unknown until you pitch. Unpitched ones come first, your best
## grades at the top.
func topics(h:Dictionary) -> Array:
	# Refresh before sorting so a newly changed grade can move its topic.
	game.refresh_pitches(h)
	var amounts=Estate.amounts(game.g)
	var grades:={}
	for k in Estate.TOPICS.size(): grades[k]=Estate.grade(k,amounts[k])
	var fresh:Array=range(Estate.TOPICS.size()).filter(func(k):return pitched(h,k).is_empty())
	fresh.sort_custom(func(a,b):return grades[a]>grades[b] if grades[a]!=grades[b] else a<b)
	var done:Array=h.pitches.map(func(x):return x.id)
	done.sort_custom(func(a,b):return pitched(h,a).points>pitched(h,b).points)
	return fresh+done

func pitch_tab(ui:Crew,box:Control,h:Dictionary) -> void:
	var left:int=game.pitches_left(h)
	ui.label(box,"%d of %d pitches left this week. Pitch once per topic to reveal interest. All pitches follow your grades until signing."%[left,Rules.PITCHES],15,P.INK,true)
	var amounts=Estate.amounts(game.g)
	var wide:=[0.,155.,175.,120.]
	var head:=ui.line(box,6)
	var titles:=["Category","Interest","Your grade",""]
	for k in 4: _cell(ui,head,titles[k],wide[k],14,P.LABEL_GREEN,true,k>0)
	var list:=ui.column(1)
	box.add_child(list)
	for k in topics(h):
		var i:=_rows.size()
		var was:Dictionary=pitched(h,k)
		var grade:int=Estate.grade(k,amounts[k])
		var have=amounts[k]
		var can:bool=was.is_empty() and left>0
		var go:=_pitch.bind(h,k)
		_rows.append(go if can else Callable())
		var r:=_row(ui,list,i,0.,3)
		r.get_parent().get_parent().tooltip_text="You have %s. Next grade: %s"%[amount_text(k,have),"Top grade" if grade==11 else Rules.GRADES[grade+1]+" at "+amount_text(k,Estate.targets(k)[grade+1])]
		_cell(ui,r,"  "+Estate.TOPICS[k][0],wide[0],16,P.INK,was.is_empty()).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		var like:int=0 if was.is_empty() else h.likes[k]
		_cell(ui,r,"Unknown" if was.is_empty() else Rules.INTEREST[like],wide[1],16,P.PENCIL if was.is_empty() else [P.INK,P.LABEL_RED,P.LABEL_RED,P.INK,P.LABEL_GREEN,P.LABEL_GREEN][like],not was.is_empty() and like!=3,true)
		_cell(ui,r,"%s     (%s)"%[Rules.GRADES[grade],amount_text(k,have)],wide[2],16,P.INK,true,true)
		if was.is_empty():
			var b:=ui.button(r,"Pitch",go,can and i==pick,wide[3])
			b.set_meta("words","Pitch "+Estate.TOPICS[k][0])
			b.custom_minimum_size.y=26
			b.disabled=not can
		else: _cell(ui,r,"+"+points_text(was.points),wide[3],18,P.LABEL_GREEN,true,true).custom_minimum_size.y=26

## What you'd give them. Prices and points are always in plain sight.
func promise_tab(ui:Crew,box:Control,h:Dictionary) -> void:
	var left:int=game.promises_left(h)
	var bid:int=h.daily
	var pay:=ui.line(ui.panel(box,ui.LIGHT,9),6)
	var words:=ui.column(0)
	words.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	pay.add_child(words)
	ui.label(words,"Salary   $%d a week"%bid,19,P.INK,true)
	ui.label(words,"$1–$40 a week   •   %d points per $1   •   Regular L%d pay $%d/week"%[Rules.PER_DOLLAR,h.level,game.Payroll.regular(h.level)],13,P.PENCIL,false,true)
	for d in [-5,-1,1,5]:
		var b:=ui.button(pay,"%+d"%d,game.adjust.bind(h,d),false,52)
		b.set_meta("words","Salary: %+d"%d)
		b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		b.disabled=bid+d>40 or (d<0 and bid==0)
	_cell(ui,pay,"+%d"%(bid*Rules.PER_DOLLAR),70,19,P.LABEL_GREEN,true,true)
	ui.label(box,"%d of %d promises left this week. Cash promises cost half now and half at signing. You lose the deposit if a rival wins."%[left,Rules.PROMISES_A_DAY],15,P.INK,true,true)
	var list:=ui.column(3)
	box.add_child(list)
	var offers=Rules.PROMISES.map(func(deal):return Estate.promise(deal.id))
	offers.sort_custom(func(a,b):return a.points<b.points)
	for p in offers:
		if p.id=="job" and h.role=="scout":continue
		var i:=_rows.size()
		# Existing offers keep the deposit and balance recorded when pledged.
		var entry=h.promises.filter(func(deal):return deal.id==p.id)
		var made:bool=not entry.is_empty()
		var down:int=entry[0].rest if made else Estate.promise_cost(p)
		var can:bool=not made and left>0 and game.g.s.cash>=down
		var go:=_promise.bind(h,p.id)
		_rows.append(go if can else Callable())
		var r:=_row(ui,list,i,44)
		var what:=ui.column(0)
		what.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		what.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		r.add_child(what)
		ui.label(what,"  "+p.name,17,P.INK,true)
		ui.label(what,"  "+(p.note%h.role if p.id=="job" else p.note),13,P.PENCIL,false,true)
		_cell(ui,r,"Free" if p.id=="job" else ("%d%% of gross sales"%Estate.SHARE_PERCENT if p.id=="share" else "$%d\n$%d now, $%d later"%[2*down,down,down]),190,15,P.INK,false,true)
		_cell(ui,r,"+%d"%p.points,70,19,P.LABEL_GREEN,true,true)
		var b:=ui.button(r,"✓ Promised" if made else "Promise",go,can and i==pick,130)
		b.set_meta("words","Promise "+p.name)
		b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		b.disabled=not can
	_owed(ui,box,h)

func roster() -> Array:
	var cards=game.r.cards
	var out=cards.filter(func(h):return not h.winner)
	out.append_array(cards.filter(func(h):return h.winner=="Your company"))
	out.append_array(cards.filter(func(h):return h.winner and h.winner!="Your company"))
	return out

func table(act:Callable,list:Array) -> Control:
	_rows.clear()
	var ui:=Crew.new()
	ui.action=act
	var box:=ui.column(4)
	pick=clampi(pick,0,list.size()-1)
	var head:=ui.line(box,6)
	var titles:=["","","Name","Pitches\nthis week","Promises\nthis week","Standing","Change"]
	for k in titles.size(): _cell(ui,head,titles[k],COLS[k],12 if k in [3,4] else 14,P.LABEL_GREEN,true,k>2)
	for job in game.JOBS: _cell(ui,head,job.capitalize(),JOB_COL,11,P.LABEL_GREEN,true,true)
	_cell(ui,head,"Signed with",106.,13,P.LABEL_GREEN,true,true)
	for h in list:
		var i:=_rows.size()
		prepare(h)
		var go:=present.bind(h)
		_rows.append(go)
		var r:=_row(ui,box,i,56)
		var b:=ui.button(r,"Open",go,i==pick,COLS[0])
		b.set_meta("words","Open "+h.name)
		b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		var face:=ui.column(0)
		face.custom_minimum_size.x=COLS[1]
		r.add_child(face)
		var profile={"name":h.name,"rate":h.level,"role":PROFESSIONS[h.role],"special":true}
		_face(face,profile,48)
		_stars(ui,face,profile,14).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		var who:=ui.column(0)
		who.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		who.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		r.add_child(who)
		ui.label(who,h.name,17,P.INK,true)
		var subtitle=profile.role
		if not h.winner:subtitle+="  •  Week %d / 4"%(game.week(h)+1)
		elif h.winner=="Your company" and h.get("daily",0):subtitle+="  •  $%d/week"%h.daily
		ui.label(who,subtitle,13,P.PENCIL)
		if not h.winner:
			_cell(ui,r,"%d/3"%game.pitches_left(h),COLS[3],16,P.LABEL_GREEN,true,true)
			_cell(ui,r,"%d/2"%game.promises_left(h),COLS[4],16,P.LABEL_GREEN,true,true)
			var place=order_for(h).find(0)
			var active=game.interested(h)
			_cell(ui,r,PLACES[place] if h.daily else (points_text(game.score(h)[0])+" pts\nNo salary" if active else "Open"),COLS[5],14,P.INK,true,true)
			var by=h.get("was",place)-place if active else 0
			_cell(ui,r,"▲" if by>0 else ("▼" if by<0 else "▬"),COLS[6],18,P.LABEL_GREEN if by>0 else (P.LABEL_RED if by<0 else FLAT),true,true)
		else:
			_cell(ui,r,result_text(h),COLS[3]+COLS[4]+COLS[5]+COLS[6]+18,14,P.PENCIL,false,true)
		var levels=levels_for(h)
		for job in game.JOBS:
			var lv=levels[job]
			_cell(ui,r,str(lv),JOB_COL,18 if lv>1 else 15,P.LABEL_GREEN if job==h.role else P.PENCIL,lv>1,true)
		_cell(ui,r,h.winner if h.winner else "—",106.,12,P.PENCIL,true,true).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	return box
