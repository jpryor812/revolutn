extends RefCounted
const P=preload("res://scripts/ui/paper.gd")
const Crew=preload("res://scripts/town/crew_book.gd")
const Rules=preload("res://scripts/town/recruiting.gd")
const Face=preload("res://scripts/town/recruit_portrait.gd")
const Pad=preload("res://scripts/core/gamepad.gd")
var game:Node
var s:Dictionary:
	get:return game.s
var page:="Specialists"
var index:=0
var confirm:=""
var tab:="Overview"          ## the open specialist's tab
var pick:=0                 ## the chosen row, for the arrow keys
var _rows:Array=[]          ## what Enter does on each row of the page being shown ("" = nothing)
const TABS:=["Specialists","Map","Lab"]
const FILE_TABS:=["Overview","Pitch","Promises"]
const CHOSEN:=Color("f7dd8c")
const GOLD:=Color("b8860b")
const FLAT:=Color("b98a12")
const PLACES:=["1st","2nd","3rd","4th"]
## A specialist's nickname, by role and by which of the role's three names they carry.
const NICKS:={"Recruiter":["Megaphone","Handshake","Sweet Talk"],"Mercenary":["Moustache","Brass","Knuckles"],
	"Botanist":["Green Thumb","Seedling","Palm Reader"],"Negotiator":["Silver Tongue","Handshake","Small Print"],
	"Agronomist":["Rootdigger","Sunshine","Hoe-Down"],"Engineer":["Cogwheel","Spanner","Boiler"],
	"Doctor":["Bandage","Doc","Smelling Salts"],"Accountant":["Abacus","Pennywise","Ledger"],
	"Architect":["Plumb Line","Blueprint","Cornerstone"],"Scientist":["Test Tube","Eureka","Goggles"],"Chef":["Fry Pan","Sugar","Pinch of Salt"]}
func reset() -> void:
	page="Specialists"
	index=0
	confirm=""
	tab="Overview"
	pick=0

func show(section:String,id:=0) -> void:
	if section=="Lab":   # the lab lives in the business journal now
		game.co.card.close()
		if game.co.main.standalone:
			game.co.main.campaign.open_tab("Lab")
			return
		game.co.main.campaign.open_book()
		game.co.main.campaign.switch_tab("Lab")
		if game.co.main.management.active: game.co.main.management.panel.open("Lab")
		elif game.co.main.story.card.is_open: game.co.main.story.card.refresh()
		return
	if section in ["Gazette","Recruit","Heroes"]: section="Specialists"
	if section=="Villages": section="Map"
	if section in ["Offer","Meet"] and (section!=page or id!=index): tab="Overview"
	if section!=page or id!=index: pick=0
	page=section
	index=id
	confirm=""
	if page=="Meet":
		game.co.main.day.stop_waiting()
		game.co.card.open(sheet,game.discover.bind(s.heroes[index],0))
	elif page=="Offer":
		game.co.main.day.stop_waiting()
		game.co.card.open(sheet,_leave_offer.bind(index,false))
	else: game.co.ui.show(sheet)

# A player can pitch and pay deposits before setting a salary. Check both
# the dossier's back button and closing the entire card with E or Esc.
func _leave_offer(which:int,roster_after:bool) -> void:
	if which<0 or which>=s.heroes.size(): return
	var h:Dictionary=s.heroes[which]
	if not game.open(h) or h.bids[0]>0 or not game.interested(h):
		if roster_after: show("Specialists")
		return
	var leave:=show.bind("Specialists") if roster_after else Callable(game.co.card,"close")
	game.co.card.open(func():return {
		"title":"No salary offered","who":h.name,
		"text":"Your %.2f points stay on file. Offer at least $1 a day by %s to qualify. Deposits are lost if you miss the signing."%[game.score(h,0),when(game.answers(h))],
		"items":[{"text":"Offer a salary","do":_salary.bind(which)},{"text":"Leave without an offer","do":leave}],
		"close":""})

func _salary(which:int) -> void:
	show("Offer",which)
	pick_tab("Promises")
	game.co.card.refresh()

func btn(label:String,action:Callable,off:=false,on:=false,w:=106.) -> Dictionary:
	return {"text":label,"do":action,"off":off,"on":on,"width":w}

func row(title:String,note:String,buttons:Array) -> Dictionary:
	return {"row":title,"note":note,"buttons":buttons}

func text(words:String) -> Dictionary:
	return {"say":words,"size":16}

func lead(words:String) -> Dictionary:
	return {"say":words,"color":P.LABEL_GREEN,"size":18}

func line(title:String,value:String) -> Dictionary:
	return {"line":title,"value":value}

func when(at:float) -> String:
	if game.t.civic.has("estate"): return "Day %d"%floori(at/game.DAY)
	return "Day %d, %s"%[floori(at/game.DAY),game.co.clock.format_time(fposmod(at,game.DAY))]

## K opens Specialists, M opens the Map. Up/down picks a row and Enter uses it. On one
## specialist's page, left/right (or L1/R1) switch between Overview, Pitch and Promises.
func sheet() -> Dictionary:
	var items:Array=[]
	var title:=page
	_rows=[]
	match page:
		"Specialists": specialists(items)
		"Meet","Offer":
			title="Specialist"
			file(items,s.heroes[index])
		"Map": world(items)
		"Council":
			title="Village"
			council(items,s.villages[index])
		"Lab": lab(items)
		"Freedom","Victory":
			title="Freedom"
			freedom(items)
		"Pact":
			title="An agreement"
			pact(items,s.villages[index])
			return {"title":title,"who":s.villages[index].name,"plain":true,"width":620.,"items":items}
	return {"title":title,"map_toggle":page in ["Map","Council"],"plain":true,"width":1180. if page in ["Specialists","Meet","Offer"] else 900.,"items":items,"close":"Finish recruiting" if page=="Offer" else "Back to town","flip":flip,"keys":keys}

func keys(event:InputEvent) -> bool:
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
	game.co.card.refresh()
	return true


func tab_of(p:String) -> String:
	if p in ["Offer","Meet"]: return "Specialists"
	if p=="Council": return "Map"
	return p if p in TABS else ""

## Left/right turns the tabs on a specialist's page.
func flip(d:int) -> void:
	if page=="Offer": pick_tab(FILE_TABS[posmod(FILE_TABS.find(tab)+d,FILE_TABS.size())])

func pick_tab(name:String) -> void:
	tab=name
	pick=0

## Who's on the sheet: races still open, then yours, then the ones who signed elsewhere.
func roster() -> Array:
	var out:Array=s.heroes.filter(game.open)
	out.append_array(s.heroes.filter(func(h):return h.owner==0))
	out.append_array(s.heroes.filter(func(h):return h.owner>0))
	out.append_array(s.heroes.filter(func(h):return h.get("unsigned",false)))
	return out

## The spreadsheet: one row for each specialist.
func specialists(items:Array) -> void:
	if s.back>0: items.append(row("Unpaid salaries   $%d"%s.back,"Personal perks pause until you pay. Company training stays.",[btn("Pay now",game.settle_back,game.t.money<s.back)]))
	var list:=roster()
	if list.is_empty(): items.append(text("No candidates yet." if game.t.civic.has("estate") else "Nobody found yet. Explore the outposts to meet specialists."))
	else: items.append({"custom":table.bind(list)})
	var hidden:=0
	for k in game.POSTS.size():
		if game.at_post(k).is_empty(): continue
		if game.visited(k): items.append(line("Outpost   •   "+game.POSTS[k],"Someone is waiting   •   %d m away"%roundi(game.co.here.distance_to(game.place(game.post_key(k))))))
		else: hidden+=1
	if hidden>0 and game.t.civic.has("estate"): items.append(text("Open M → Scouts to find another specialist. You can make three pitches each day."))
	elif hidden>0: items.append(text("Word in town: %d specialist%s at outposts off the north road. Explore to find them."%[hidden," is" if hidden==1 else "s are"]))
	var embassy:=Rules.embassy_problem(game.t)
	if embassy=="Open": items.append(line("Embassy desk","Open   •   +3 recruiting points"))
	else:
		items.append(row("Embassy desk   •   +3 recruiting points","Office upgrade   •   $340, 12 wood, 8 stone and 5 metal",
			[btn(embassy if embassy else "Open embassy",Rules.open_embassy.bind(game.t),embassy!="",false,195.)]))

const COLS:=[74.,88.,0.,62.,68.,92.,58.]   # open, face, name, pitches, promises, interest, change; then one for each job
const JOB_COL:=60.
func table(act:Callable,list:Array) -> Control:
	var ui:=Crew.new()
	ui.action=act
	var box:=ui.column(4)
	pick=clampi(pick,0,list.size()-1)
	var head:=ui.line(box,6)
	var titles:=["","","Name","Pitches\nleft today","Promises\nleft today","Interest","Change"]
	for k in titles.size(): _cell(ui,head,titles[k],COLS[k],12 if k in [3,4] else 14,P.LABEL_GREEN,true,k>2)
	for job in Rules.JOBS: _cell(ui,head,game.t.JOB_NAMES[job],JOB_COL,12,P.LABEL_GREEN,true,true)
	_cell(ui,head,"Signed with",106.,13,P.LABEL_GREEN,true,true)
	for h in list:
		var i:=_rows.size()
		var go:=show.bind("Offer",s.heroes.find(h))
		_rows.append(go)
		var r:=_row(ui,box,i,56)
		var b:=ui.button(r,"Open",go,i==pick,COLS[0])
		b.set_meta("words","Open "+h.name)
		b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		var face:=ui.column(0)
		face.custom_minimum_size.x=COLS[1]
		r.add_child(face)
		_face(face,h,48)
		_stars(ui,face,h,14).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		var who:=ui.column(0)
		who.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		who.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		r.add_child(who)
		ui.label(who,h.name,17,P.INK,true)
		ui.label(who,game.profession(h)+("   •   %s/day"%game.t.wage_text(game.salary(h)) if h.owner==0 else ("   •   %s"%left_text(h) if h.owner==-1 else "")),13,P.PENCIL)
		for pair in [[mini(game.pitches_left(h),Rules.TOPICS.size()-h.pitches[0].size()),Rules.PITCHES,COLS[3]],[mini(game.promises_left(h),Rules.PROMISES.size()-h.deals[0].size()),Rules.PROMISES_A_DAY,COLS[4]]]:
			var racing:bool=game.open(h)
			_cell(ui,r,"%d/%d"%[pair[0],pair[1]] if racing else "—",pair[2],18 if racing else 14,P.LABEL_GREEN if racing and pair[0]>0 else P.PENCIL,racing and pair[0]>0,true)
		if game.open(h):
			var place:int=game.standing(h)
			var on:bool=h.bids[0]>0
			var rank_text:String=PLACES[place] if on else ("%.2f pts\nNo salary"%game.score(h,0) if game.interested(h) else "Open")
			_cell(ui,r,rank_text,COLS[5],18 if on else 14,[P.LABEL_GREEN,P.INK,P.INK,P.LABEL_RED][place] if on else P.PENCIL,on,true)
			var by:=change(h)
			var arrow:=_cell(ui,r,"▲" if by>0 else ("▼" if by<0 else "▬"),COLS[6],20,P.LABEL_GREEN if by>0 else (P.LABEL_RED if by<0 else FLAT),true,true)
			arrow.tooltip_text="Compared with this morning" if h.has("was") else "Your first day with them"
			arrow.mouse_filter=Control.MOUSE_FILTER_PASS
		elif h.owner==-1: _cell(ui,r,"Answer at\nday close" if game.t.civic.has("estate") else "Answer at\n11:59 pm",COLS[5]+COLS[6]+6,14,P.INK,true,true)
		elif h.get("unsigned",false): _cell(ui,r,"No signing",COLS[5]+COLS[6]+6,14,P.PENCIL,false,true)
		else: _cell(ui,r,"%.2f pts won"%game.score(h,h.owner) if h.has("final_scores") else "Signed",COLS[5]+COLS[6]+6,14,P.PENCIL,false,true)
		for job in Rules.JOBS:
			var lv:=job_level(h,job)
			_cell(ui,r,str(lv),JOB_COL,18 if lv>1 else 15,P.LABEL_GREEN if job==game.wants(h) else (P.INK if lv>1 else P.KRAFT_DARK),lv>1,true)
		_cell(ui,r,game.firm(h.owner) if h.owner>=0 else "—",106.,12,P.PENCIL,true,true)
		if h.owner>=0: r.modulate=Color(.76,.76,.76,.78)
	ui.label(box,"Up and down pick a row. Enter opens it. Green numbers are the job they want.",13,P.PENCIL)
	return box

## A row that lights up when it's the chosen one.
func _row(ui:Crew,box:Control,i:int,height:=0.,pad:=5) -> HBoxContainer:
	var r:=ui.line(ui.panel(box,CHOSEN if i==pick else ui.ROW,pad),6)
	r.custom_minimum_size.y=height
	return r

func _cell(ui:Crew,parent:Control,words:String,width:float,size:int,ink:Color,bold:=false,middle:=false) -> Label:
	var l:=ui.label(parent,words,size,ink,bold)
	if width>0:
		l.custom_minimum_size.x=width
		l.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	if middle: l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	return l

func _face(parent:Control,h:Dictionary,px:float) -> void:
	var pic:=Face.new()
	pic.person=h
	pic.clip_contents=true
	pic.custom_minimum_size=Vector2(px,px)
	pic.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	pic.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	parent.add_child(pic)

func _stars(ui:Crew,parent:Control,h:Dictionary,size:int) -> Label:
	var n:=Rules.stars(int(h.rate))
	return ui.label(parent,"★".repeat(n)+"☆".repeat(5-n),size,GOLD)

## Once they work for you the levels are their real ones.
func job_level(h:Dictionary,job:String) -> int:
	var p:Dictionary=game.t.person(h.get("uid",""))
	return int(h.levels[job]) if p.is_empty() else game.t.level(p,job)

## Places gained since this morning.
func change(h:Dictionary) -> int:
	return int(h.was)-game.standing(h) if h.has("was") and int(h.bids[0])>0 else 0

func left_text(h:Dictionary) -> String:
	if game.deciding(h): return "answers at day close" if game.t.civic.has("estate") else "answers at 11:59 pm"
	var turn:int=game.round_for(h)
	return "day %d of %d"%[turn+1,Rules.RACE_DAYS] if turn<Rules.RACE_DAYS-1 else ("last day" if game.t.civic.has("estate") else "last day, until 11:59 pm")

func nick(h:Dictionary) -> String:
	var names:Array=game.ROLES[h.role]
	var k:int=maxi(0,names.find(h.name)-1)
	return NICKS.get(h.role,["Ace","Ace","Ace"])[k]

func world(items:Array) -> void:
	items.append(lead("The Republic of Platanera   /   Settlements 1–4 are the four companies. Track victory in L → Revolution."))
	items.append({"custom":map_view})
	game.co.main.campaign.travel_rows(items)
	items.append(text("Click a marker to track it on the minimap. Red camps are hostile, pale camps are cleared. Gold lines show reported wagon routes. Switch to Republic for company territory."))
	for k in game.STORIES:
		var v=s.villages[k]
		var delta=game.place(k+3)-game.VL.RL.CENTER
		var bearing=game.bearing(delta)
		items.append(line(v.name+" • "+game.STORIES[k][2],"Marked on map" if v.seen[0] else bearing+" of home"))
	for i in game.posts.places:
		var info=game.posts.metric(i)+" • marked on map" if s.firms[i].get("visited_office",false) else ["","Southeast coast","Northwest coast","Northeast coast"][i]
		items.append(line(game.firm(i)+" HQ",info))
	var ex=game.co.main.expedition
	if is_instance_valid(ex.trail):
		for q in ex.c.get("trails",[]):
			if q.stage in [1,2]:
				items.append(line(ex.trail.JOBS[q.job],"Return for reward" if q.stage==2 else ex.trail.BRIEF[q.job]))
		var guard=game.t.person(ex.c.get("companion",""))
		if not guard.is_empty() and game.t.traveling(guard):
			items.append(line("Traveling guard",guard.name+" • away from village defense"))
		if game.t.count("pack"): items.append(line("Cargo   •   %d / 2"%game.t.count("pack"),"E at dock or storehouse to unload"))
	for k in s.villages.size():
		var v:Dictionary=s.villages[k]
		if not v.seen[0]: continue
		var status:="%d/%d requests"%[game.completed(v),v.get("tasks",[]).size()]
		if v.owner<0:status="One task, then defend the flag"
		if v.has("mine"): status=game.mine.objective(v)
		if v.get("paid",false): status="Troops arrive "+when(v.defense_at)
		if v.owner!=-1: status="Independent" if v.owner<0 else game.firm(v.owner)
		if v.owner==0: status=v.get("trouble","") if v.get("trouble","")!="" else "Partner • supply stop"
		if v.has("picks"):status="Choose volunteers"
		if v.has("vote"):status="Vote closes "+when(v.vote.until)
		items.append(row(v.name,status,[btn("View",show.bind("Council",k))]))

func map_view(_act:Callable) -> Control:
	var m:Control=preload("res://scripts/ui/world_map.gd").new()
	m.game=game
	m.on_village=func(k:int): show("Council",k)
	m.on_north=func(): game.co.ui.show(game.co.ui.hub)
	return m

func release(h:Dictionary) -> void:
	if confirm==h.name:
		game.release(h)
		confirm=""
	else: confirm=h.name

func start_race(h:Dictionary) -> void:
	game.discover(h,0)
	show("Offer",index)

func file(items:Array,h:Dictionary) -> void:
	items.append({"custom":dossier.bind(h)})
	if page=="Meet":
		items.append(text("You found them first, worth %d points. The other three companies hear about it when you leave. Today counts as day 1 of %d."%[Rules.FINDER,Rules.RACE_DAYS]))
		items.append({"text":"Start talking","note":"Pitch your company and make promises","do":start_race.bind(h)})
		return
	if game.open(h): return   # the way back is beside the tabs
	var buttons:=[btn("All specialists",show.bind("Specialists"),false,false,150)]
	if h.owner==0: buttons.append(btn("Confirm" if confirm==h.name else "Let them go",release.bind(h),false,confirm==h.name,130))
	items.append(row("","",buttons))

func request_action(v:Dictionary,q:Dictionary) -> Dictionary:
	var action:Dictionary
	if q.key=="plant":
		action=btn("Plant 3",game.finish_task.bind(v,q,false),game.donation_stock().size()<3 or not game.co.near(game.place(3+game.s.villages.find(v)),14.))
	elif q.key in ["blight","wedding"]:
		action=btn("Send %d"%game.donation_size(q),game.finish_task.bind(v,q,false),game.donation_stock().size()<game.donation_size(q))
	elif q.key=="jobs":
		action=btn("Hire two",game.finish_task.bind(v,q,false))
	else:
		var on:bool=game.tracking(v,q)
		action=btn("Untrack" if on else "Track",game.toggle_tracking.bind(v,q),false,on)
	return action

func council(items:Array,v:Dictionary) -> void:
	if not v.seen[0]: return
	items.append(lead(v.name))
	game.Councils.initialize(game,v)
	if v.has("mine") and v.owner==-1 and not v.get("paid",false):
		game.mine.council(self,items,v)
		return
	if v.name=="San Plátano" and v.owner<0 and not v.get("paid",false):
		items.append(text("Doña Luz   •   Finish the request, then defend our flag. You’ll have one hour to prepare."))
	items.append(text("Alliance • "+game.benefit_text(v)))
	game.Councils.council(self,game,v,items)
	var specialty=["Farming","Sales","Defense","Recruiting","Mining","Logging","Botany"][s.villages.find(v)%7]
	if s.villages.find(v)==8 and v.has("bonus"):specialty="Recruiting"
	if v.has("mine"):
		items.append(text("The Missing Shift   •   All six workers returned safely."))
		if v.owner==0 and not v.has("picks"): items.append(row("Piedra Alta • pickup stop","Collect ore and fruit from the mine warehouse.",[btn("Logistics",game.mine.logistics)]))
	else:items.append(text("Local specialty   •   "+specialty+"   /   An expert can join your workforce after signing."))
	if v.owner>0:
		items.append(text("Partner of "+game.firm(v.owner)))
		return
	if v.owner==0:
		if v.has("picks"):
			volunteers(items,v)
			return
		items.append(text("Supply stop • %d%% of completed sales"%(v.rate if v.rate else game.t.trade.partner_percent())+" • "+str(v.get("residents",[]).size())+" residents"))
		if v.get("trouble","")!="":
			items.append(row(v.trouble,"Residents left. Restore shipments." if v.get("returned",false) else "Shipments on hold. Residents leave Day %d."%(v.since+3),[btn("Help $70",game.resolve.bind(v),game.t.money<70)]))
		return
	if not v.seen[0]: return
	if v.get("paid",false):
		if v.get("contested",false):
			if game.now()<v.defense_at:
				if v.get("checked_in",false): items.append(text("Checked in. Stay to defend the flag."))
				else: items.append(row("Reserve this defense","Check in within 14 m of the flag before the attack.",[btn("Ready to defend",game.check_in.bind(v),not game.co.near(game.place(3+index),14.))]))
			else: items.append(text("Finish the defense to win." if v.get("claim",-1)==0 else "Open defense • First knockout claims the fight."))
		items.append(text("Defend the flag at "+when(v.defense_at)+"   •   "+str(game.defending(index).size())+" fighting   •   They come from the "+game.bearing(game.raid_approach(v)).to_lower()))
		items.append(_defenses_row(v))
		return
	items.append(text("%d/%d completed   •   Track one search on M. All field work counts automatically. Then prepare to defend."%[game.completed(v),v.tasks.size()]))
	for q in v.tasks:
		if q.done:
			items.append(line(game.REQUESTS[q.key],"Complete"))
			continue
		var why=game.needs(v,q)
		var action:=request_action(v,q)
		items.append(row(game.REQUESTS[q.key],why,[action]))
	items.append(_defenses_row(v))
	items.append(row("Defend "+v.name,"%d soldiers arrive in one game hour. Build first if needed."%(game.defense_size(v)),[btn("We're ready",game.buy_village.bind(v),not game.requests_done(v),false,160.)]))

func _defenses_row(v:Dictionary) -> Dictionary:
	var k:int=s.villages.find(v)
	var here:bool=game.co.near(game.place(3+k),game.DEFENSE_RING+6.)
	var n:int=v.get("works",[]).filter(func(w):return w.get("mine",false)).size()
	return row("Build defenses   •   %d up"%n,"Barricades, stone walls, guard towers and turrets around the flag. Or press B there." if here else "Go to the village flag, then press B.",[btn("Build",game.start_defenses.bind(k),not here,false,130.)])

## Who comes home with you after you win a village.
func volunteers(items:Array,v:Dictionary,bay=null) -> void:
	var n:int=game.picked(v)
	items.append(text("Choose two. Each has one level 3 specialty and level 1 in every other job." if bay else "Choose up to %d people to move to your town. Click again to change your mind. One of them can be an expert (★)."%v.seats))
	var expert:bool=v.picks.any(func(p):return p.star and p.on)
	for i in v.picks.size():
		var who:Dictionary=v.picks[i]
		var jobs:Array=who.levels.keys()
		jobs.sort_custom(func(a,b):return int(who.levels[a])>int(who.levels[b]))
		var skills:=", ".join(jobs.map(func(job):return "%s level %d"%[game.t.JOB_NAMES[job],int(who.levels[job])]))
		if bay:skills+="   •   All other jobs level 1"
		items.append(row(("★ " if who.star else "")+who.name,skills,[btn("✓ Chosen" if who.on else "Choose",bay.pick.bind(i) if bay else game.pick.bind(v,i),not who.on and (n>=int(v.seats) or (who.star and expert)),who.on,130.)]))
	items.append(row("%d of %d chosen"%[n,v.seats],"Anyone you don't choose stays home.",[btn("Welcome new citizens",bay.welcome if bay else show.bind("Pact",s.villages.find(v)),n!=2 if bay else n==0,n==2 if bay else n>0,210.)]))

## What the village asks for its people. They move in the moment you say yes.
func pact(items:Array,v:Dictionary) -> void:
	var n:int=game.picked(v)
	if not v.has("picks") or n==0: return
	items.append({"say":"\"We will give you %d of our citizens in exchange for %d%% of your future contract revenue. Do you agree?\""%[n,v.get("rate",0) if v.get("rate",0) else game.t.trade.partner_percent()],"color":P.INK,"size":21})
	items.append({"say":", ".join(v.picks.filter(func(p):return p.on).map(func(p):return p.name)),"size":16})
	var wages=0
	for who in v.picks:
		if who.on:wages+=int(game.t.wage_at(who.levels.get(who.talent,1)))
	items.append(text("New wages • $0 until hired, then $%d per day if all take their preferred jobs."%wages))
	items.append(lead("After the move • available / needed"))
	for r in game.co.main.campaign.community.levels():
		if r[0]=="Citizens":continue
		var needed=int(r[2])+n*(2 if r[0]=="Happiness" else 1)
		items.append(line(r[0],"%d / %d%s"%[r[1],needed,"   •   Short %d"%(needed-r[1]) if needed>r[1] else ""]))
	items.append({"text":"Yes, welcome them","note":"They move in now","do":func():
		game.welcome(v)
		game.co.card.close()})
	items.append({"text":"Not yet","note":"Go back and choose again","do":show.bind("Council",s.villages.find(v))})

## The Lab, after the notebook sketch: research points per day and who makes them, progress toward
## the variety you chose, then the tree. Click a variety to aim the research at it.
func lab(items:Array) -> void:
	var Lab=game.Lab
	var pts:int=game.research_points()
	var tree:Dictionary=Lab.state(s)
	var who:=[]
	for src in Lab.sources(game.t): who.append("%s +%d"%[src[0],src[1]])
	if game.t.civic.get("charter",false):
		items.append(lead("Research team   •   "+(", ".join(who) if who else "Build a research bench and staff it in Hiring")))
		items.append(text("Base time is 20 days plus 10 per research row. Each botanist level above one saves three days. Switching projects preserves progress."))
	else: items.append(lead("+%d research points per day   •   %s"%[pts,", ".join(who) if who else "Hire a Botanist (Hiring tab) to start research"]))
	var target:String=tree.target
	if target!="" and not Lab.known(s,target):
		var cost:int=Lab.VARIETIES[target].cost
		var days:int=Lab.remaining(game.t,s,target) if game.t.civic.get("charter",false) else Lab.days_left(s,target,pts)
		items.append({"custom":progress.bind(target,Lab.progress(s,target),cost,"%s unlocked in %s"%[target,("%d day%s"%[days,"" if days==1 else "s"]) if pts>0 else "— no research yet"])})
	else: items.append(text("Every variety is bred. Replant its fruit to grow another tree."))
	items.append({"custom":lab_view})
	var growing:String=s.strain if s.strain!="" else "Gros Michel"
	items.append(text("Selected • %s. Collect first seeds at the office, then replant a matching crate."%growing))
	for i in range(1,4):
		var tree_ai=Lab.state(s.firms[i])
		if tree_ai.target!="":
			items.append(line(game.firm(i),"%s   •   %d / %d"%[tree_ai.target,Lab.progress(s.firms[i],tree_ai.target),Lab.VARIETIES[tree_ai.target].cost]))

func lab_view(_act:Callable) -> Control:
	var v:Control=preload("res://scripts/ui/lab_view.gd").new()
	v.s=s
	v.points=game.research_points()
	v.on_target=func(name:String):
		game.Lab.choose(s,name)
		game.co.main.campaign.refresh_journal()
	v.on_grow=func(name:String):
		game.grow_variety(name)
		game.co.main.campaign.refresh_journal()
	return v

func progress(_act:Callable,name:String,have:int,need:int,words:String) -> Control:
	var box:=VBoxContainer.new()
	var top:=HBoxContainer.new()
	box.add_child(top)
	var l:=P.label(words,17,P.LABEL_GREEN,P.typed_bold())
	l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	top.add_child(l)
	top.add_child(P.label("%d / %d"%[have,need],17,P.INK,P.typed_bold()))
	var bar:=ProgressBar.new()
	bar.custom_minimum_size.y=14
	bar.show_percentage=false
	bar.max_value=need
	bar.value=have
	bar.add_theme_stylebox_override("background",P.sheet(Color("d7c9ae"),Color.TRANSPARENT,0,0))
	bar.add_theme_stylebox_override("fill",P.sheet(Color("e0a420"),Color.TRANSPARENT,0,0))
	box.add_child(bar)
	box.set_meta("words",name)
	return box

func freedom(items:Array) -> void:
	items.append(lead("The race for the republic"))
	if game.t.civic.get("charter",false):
		items.append(text("Earn 20 of 25 marks with at least three from each group. Reach $1M in business value and stake $100,000 to start a three-day campaign. See L → Republic → Revolution."))
	else:
		items.append(text("Earn 20 marks, reach $1M in value and stake $100,000 for three days. See L → Revolution."))
	items.append({"text":"Open Revolution","do":game.co.main.management.panel.open.bind("Revolution")})

## One specialist: face, stars, job levels and bonus across the top, then the three tabs.
func dossier(act:Callable,h:Dictionary) -> Control:
	var ui:=Crew.new()
	ui.action=act
	var box:=ui.column(8)
	var head:=ui.line(box,14)
	var left:=ui.column(2)
	head.add_child(left)
	_face(left,h,104)
	_stars(ui,left,h,20).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var bio:=ui.column(3)
	bio.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	bio.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	head.add_child(bio)
	ui.label(bio,h.name,27,P.LABEL_GREEN,true)
	ui.label(bio,"“%s”   •   %s"%[nick(h),game.profession(h)],17,P.INK)
	var perk:String=Rules.PROFESSIONS[h.role]
	var perk_label:="Learned" if game.t.civic.get("profession_perks",{}).has(perk) else "First hire"
	ui.label(bio,perk_label+"   •   "+Rules.EFFECTS[perk],15,P.INK,false,true)
	ui.label(bio,"Bonus   "+Rules.BONUS[h.bonus],15,P.INK,false,true)
	var jobs:=ui.panel(head,ui.ROW,10)
	jobs.get_parent().size_flags_horizontal=Control.SIZE_SHRINK_END
	jobs.get_parent().custom_minimum_size.x=330
	ui.label(jobs,"JOB LEVELS",14,P.LABEL_GREEN,true)
	var grid:=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",18)
	jobs.add_child(grid)
	for job in Rules.JOBS:
		var own:bool=job==game.wants(h)
		ui.label(grid,"%s   %d%s"%[game.t.JOB_NAMES[job],job_level(h,job),"   ♥" if own else ""],15,P.LABEL_GREEN if own else P.INK,own)
	ui.label(jobs,"♥ The job they want",12,P.PENCIL)
	if page=="Meet": return box
	if h.owner!=-1:
		var where:String="Works for you   •   %s a day"%[game.t.wage_text(game.salary(h))] if h.owner==0 else ("Signed by "+game.firm(h.owner) if h.owner>0 else "No signing")
		if h.owner==0 and game.gone(h): where="Away from town. Pay and revenue share pause. The company keeps its training."
		ui.label(box,where,19,P.LABEL_GREEN,true)
		if h.has("reason"): ui.label(box,h.reason,15,P.PENCIL,false,true)
		if h.owner!=0:
			var lost:=0
			for d in h.deals[0]: lost+=int(d.down)
			if lost: ui.label(box,"Deposits forfeited   •   $%d"%lost,15,P.LABEL_RED)
		elif not game.promised(h,"share").is_empty():
			ui.label(box,"1% of gross contract payments while they are in town.",15,P.PENCIL)
		if h.has("final_scores"): _ranking(ui,box,h)
		else: ui.label(box,"Final points unavailable for this earlier signing.",15,P.PENCIL)
		return box
	if game.deciding(h):
		ui.label(box,("The race is over. %s answers at day close." if game.t.civic.has("estate") else "The race is over. %s answers at 11:59 pm.")%String(h.name).get_slice(" ",0),19,P.LABEL_GREEN,true)
		_ranking(ui,box,h)
		_owed(ui,box,h)
		return box
	var bar:=ui.line(box,6)
	ui.button(bar,"‹ All",_leave_offer.bind(index,true),false,70).set_meta("words","All specialists")
	for name in FILE_TABS:
		var b:=ui.button(bar,name,pick_tab.bind(name),tab==name,130)
		b.set_meta("words","Tab: "+name)
	var on:bool=h.bids[0]>0
	var rank_text:String=PLACES[game.standing(h)] if on else "No salary"
	var sum:=ui.label(bar,"%s     %.2f points"%[rank_text,game.score(h,0)],19,P.LABEL_GREEN if on else P.LABEL_RED,true)
	sum.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	match tab:
		"Pitch": pitch_tab(ui,box,h)
		"Promises": promise_tab(ui,box,h)
		_: overview_tab(ui,box,h)
	return box

func _ranking(ui:Crew,box:Control,h:Dictionary) -> void:
	var list:=ui.panel(box,ui.ROW,10)
	var order:Array=game.ranking(h)
	for place in 4:
		var i:int=order[place]
		var mine:bool=i==0
		var points:float=game.score(h,i)
		var entry:=ui.line(ui.panel(list,Color("cfe3c4") if mine else ui.LIGHT,7))
		var position:String=PLACES[place] if h.bids[i]>0 else "—"
		var note:String="   •   Finder" if h.by==i else ""
		if h.bids[i]<=0: note+="   •   No salary"
		ui.label(entry,"%s    %s%s"%[position,game.firm(i),note],16,P.LABEL_GREEN if mine else P.INK,mine,true)
		_cell(ui,entry,"%.2f"%points,80,17,P.INK if points>0 else P.PENCIL,true).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT

## Where everybody stands, and what your points are made of.
func overview_tab(ui:Crew,box:Control,h:Dictionary) -> void:
	var turn:int=game.round_for(h)
	ui.label(box,("Day %d of %d   •   Closes Day %d   •   %s answers %s" if game.t.civic.has("estate") else "Day %d of %d   •   Closes Day %d, 11:59 pm   •   %s answers %s")%[turn+1,Rules.RACE_DAYS,game.closes(h)/game.DAY,String(h.name).get_slice(" ",0),when(game.answers(h))],16,P.INK,true)
	var halves:=ui.line(box,12)
	var left:=ui.column(4)
	var right:=ui.column(4)
	for side in [left,right]:
		side.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		halves.add_child(side)
	_ranking(ui,left,h)
	var sheet:=ui.panel(right,ui.LIGHT,12)
	ui.label(sheet,"YOUR POINTS",14,P.LABEL_GREEN,true)
	if h.bids[0]==0: ui.label(sheet,"Open Promises to offer a salary of $1–$40 per day.",14,P.PENCIL)
	_sum(ui,sheet,"Pitches   (%d of %d topics)"%[h.pitches[0].size(),Rules.TOPICS.size()],game.pitch_total(h,0))
	_sum(ui,sheet,"Promises",game.promise_total(h,0))
	_sum(ui,sheet,"Salary   ($%d a day)"%h.bids[0],Rules.PER_DOLLAR*int(h.bids[0]))
	if h.by==0: _sum(ui,sheet,"You found them",Rules.FINDER)
	var village_points=5*game.t.perk("talent")
	if game.skill_points(0)>village_points: _sum(ui,sheet,"Recruiters & skills",game.skill_points(0)-village_points)
	if village_points: _sum(ui,sheet,"Village recommendation",village_points)
	var next:=ui.panel(right,ui.ROW,10)
	var todo:=[]
	if game.pitches_left(h)>0 and h.pitches[0].size()<Rules.TOPICS.size(): todo.append("%d pitch%s"%[game.pitches_left(h),"" if game.pitches_left(h)==1 else "es"])
	if game.promises_left(h)>0 and h.deals[0].size()<Rules.PROMISES.size(): todo.append("%d promise%s"%[game.promises_left(h),"" if game.promises_left(h)==1 else "s"])
	ui.label(next,("Left today: "+" and ".join(todo)) if todo else "Nothing left to do today.",15,P.INK,true)
	if turn<Rules.RACE_DAYS-1: ui.label(next,"More tomorrow, from midnight.",14,P.PENCIL)
	_owed(ui,next,h)

func _owed(ui:Crew,box:Control,h:Dictionary) -> void:
	var rest:int=game.still_owed(h)
	var deposit:=0
	for d in h.deals[0]: deposit+=int(d.down)
	if deposit: ui.label(box,"Deposits paid   •   $%d"%deposit,14,P.INK,true)
	if rest<=0: return
	var short:bool=game.t.money<rest
	ui.label(box,"You owe $%d more if they sign.%s"%[rest,"  You only have $%d. Unfunded gifts score zero until you can pay."%maxi(0,game.t.money) if short else ""],14,P.LABEL_RED if short else P.PENCIL,short,true)

func _sum(ui:Crew,box:Control,name:String,value:float) -> void:
	var r:=ui.line(box)
	ui.label(r,name,15,P.INK)
	_cell(ui,r,"%+.2f"%value if value!=0 else "0",80,15,P.INK,true).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT

## Twelve topics. Interest stays unknown until you pitch. Unpitched ones come first, your best
## grades at the top.
func topics(h:Dictionary) -> Array:
	var grades:={}
	for k in Rules.TOPICS.size(): grades[k]=game.grade(0,k)
	var fresh:Array=range(Rules.TOPICS.size()).filter(func(k):return game.pitched(h,k).is_empty())
	fresh.sort_custom(func(a,b):return grades[a]>grades[b] if grades[a]!=grades[b] else a<b)
	var done:Array=h.pitches[0].map(func(x):return x[0])
	done.sort_custom(func(a,b):return game.pitched(h,a)[2]>game.pitched(h,b)[2])
	return fresh+done

func pitch_tab(ui:Crew,box:Control,h:Dictionary) -> void:
	var left:int=game.pitches_left(h)
	ui.label(box,"%d of %d pitches left today. Interest stays fixed. Every revealed topic uses the latest grade, even at signing."%[left,Rules.PITCHES],15,P.INK,true)
	var wide:=[0.,170.,250.,150.]
	var head:=ui.line(box,6)
	var titles:=["Category","Interest",game.firm(0),""]
	for k in 4: _cell(ui,head,titles[k],wide[k],14,P.LABEL_GREEN,true,k>0)
	var list:=ui.column(1)
	box.add_child(list)
	for k in topics(h):
		var i:=_rows.size()
		var was:Array=game.pitched(h,k)
		var grade:int=game.grade(0,k)
		var have:float=game.amount(k)
		var can:bool=was.is_empty() and left>0
		var go:=_pitch.bind(h,k)
		_rows.append(go if can else Callable())
		var r:=_row(ui,list,i,0.,3)
		_cell(ui,r,"  "+Rules.TOPICS[k].name,wide[0],16,P.INK,was.is_empty())
		var like:int=h.likes[k]
		_cell(ui,r,"Unknown" if was.is_empty() else Rules.INTEREST[like],wide[1],16,P.KRAFT_DARK if was.is_empty() else [P.INK,P.LABEL_RED,P.LABEL_RED,P.INK,P.LABEL_GREEN,P.LABEL_GREEN][like],not was.is_empty() and like!=3,true)
		_cell(ui,r,"%s   •   %s"%[Rules.GRADES[grade],Rules.amount_text(k,have)],wide[2],14,P.INK,true,true)
		if was.is_empty():
			var b:=ui.button(r,"Pitch",go,can and i==pick,wide[3])
			b.set_meta("words","Pitch "+Rules.TOPICS[k].name)
			b.custom_minimum_size.y=26
			b.disabled=not can
		else: _cell(ui,r,"%+.2f"%was[2],wide[3],18,P.LABEL_GREEN,true,true).custom_minimum_size.y=26

func _pitch(h:Dictionary,k:int) -> void:
	game.pitch(h,k)

func _promise(h:Dictionary,id:String) -> void:
	game.promise(h,id)

## What you'd give them. Prices and points are always in plain sight.
func promise_tab(ui:Crew,box:Control,h:Dictionary) -> void:
	var left:int=game.promises_left(h)
	var bid:int=h.bids[0]
	var pay:=ui.line(ui.panel(box,ui.LIGHT,9),6)
	var words:=ui.column(0)
	words.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	pay.add_child(words)
	ui.label(words,"Salary   $%d a day"%bid,19,P.INK,true)
	ui.label(words,"Offer $1–$40 per day. Each dollar earns %d points. Pay stays fixed after signing, even if their job or level changes."%Rules.PER_DOLLAR,13,P.PENCIL)
	for d in [-5,-1,1,5]:
		var b:=ui.button(pay,"%+d"%d,game.offer.bind(h,d),false,52)
		b.set_meta("words","Salary: %+d"%d)
		b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		b.disabled=bid+d>Rules.MAX_SALARY or (d<0 and bid==0)
	_cell(ui,pay,"+%d"%(bid*Rules.PER_DOLLAR),70,19,P.LABEL_GREEN,true,true)
	ui.label(box,"%d of %d promises left today. You pay half now and half when they sign. If they sign with someone else, the first half is gone."%[left,Rules.PROMISES_A_DAY],15,P.INK,true,true)
	var list:=ui.column(3)
	box.add_child(list)
	for p in Rules.PROMISES:
		var i:=_rows.size()
		var deal:Dictionary=game.promised(h,p.id)
		var made:bool=not deal.is_empty()
		var short:bool=made and deal in game.unfunded(h,0)
		var down:=Rules.down(p.id)
		var can:bool=not made and left>0 and game.t.money>=down
		var go:=_promise.bind(h,p.id)
		_rows.append(go if can else Callable())
		var r:=_row(ui,list,i,44)
		var what:=ui.column(0)
		what.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		what.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		r.add_child(what)
		ui.label(what,"  "+p.name,17,P.INK,true)
		ui.label(what,"  "+(p.note%String(game.t.JOB_NAMES[game.wants(h)]).to_lower() if p.id=="job" else p.note),13,P.PENCIL)
		_cell(ui,r,"Free" if p.id=="job" else ("1% of contracts" if p.id=="share" else "$%d\n$%d now, $%d later"%[p.cost,down,Rules.rest(p.id)]),190,15,P.INK,false,true)
		_cell(ui,r,"+0" if short else "+%d"%int(deal.points if made else p.points),70,19,P.LABEL_RED if short else P.LABEL_GREEN,true,true)
		var b:=ui.button(r,"✓ Promised" if made else "Promise",go,can and i==pick,130)
		b.set_meta("words","Promise "+p.name)
		b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		b.disabled=not can
	_owed(ui,box,h)
