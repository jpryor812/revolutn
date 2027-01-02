extends CanvasLayer
const Paper=preload("res://scripts/ui/paper.gd")
const Construction=preload("res://scripts/island/construction.gd")
const CREAM=Color("fff6dc")
const GOLD=Color("ffdc74")
const MINT=Color("abe8cb")
const INK=Color("123b34")
const RED=Color("ff9475")
var g
var canvas=Control.new()
var boards=[false,false,false]
var damage_vignette=ColorRect.new()
var focus_overlay=preload("res://scripts/ui/focus_overlay.gd").new()
var hit=0.
var hit_tint=CREAM
var banner=""
var until=0
var bearing=0.
var hurt=0.
var face=ThemeDB.fallback_font
var panel=Paper.sheet(Color("082e29e9"),Color("68877a99"),1,0,6)
var slip=Paper.sheet(Color("fff7e5f5"),Color("19352d"),1,0,4)
var task=[]
var history=[]
var orders=[]
var previous=0
var ranks=[]
var outlook=[]
var vitals=preload("res://scripts/ui/vitals.gd").new()
var gun_bar=preload("res://scripts/ui/gun_bar.gd").new()
var ammo_label=preload("res://scripts/ui/palette.gd").label("",18)

func set_health(hp,max_hp,armor,max_armor):
	vitals.hp=hp
	vitals.max_hp=max_hp
	vitals.armor=armor
	vitals.max_armor=max_armor

func set_stamina(fraction,winded):
	vitals.stamina=fraction
	vitals.winded=winded

func set_weapon(title,mag,spare,reloading):
	ammo_label.text=title.to_upper()+"\n"+("RELOADING" if reloading else "%d  /  %d"%[mag,spare]) if mag>=0 else ""

func set_guns(favorites,in_hand,rounds):
	gun_bar.show_guns(favorites,in_hand,rounds)

func bottom_bars():
	var icons=preload("res://scripts/ui/gun_icons.gd").new()
	add_child(icons)
	gun_bar.icons=icons
	canvas.add_child(vitals)
	vitals.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	vitals.offset_left=-192
	vitals.offset_right=192
	vitals.offset_top=-118
	vitals.offset_bottom=-60
	canvas.add_child(ammo_label)
	ammo_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	ammo_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.add_theme_constant_override("outline_size",4)
	ammo_label.add_theme_color_override("font_outline_color",Color("15211c"))
	ammo_label.add_theme_font_size_override("font_size",20)
	ammo_label.offset_left=-360
	ammo_label.offset_right=-28
	ammo_label.offset_top=-190
	ammo_label.offset_bottom=-134
	canvas.add_child(gun_bar)
	gun_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	gun_bar.grow_horizontal=Control.GROW_DIRECTION_BEGIN
	gun_bar.grow_vertical=Control.GROW_DIRECTION_BEGIN
	gun_bar.offset_right=-28
	gun_bar.offset_bottom=-56

func setup(game):
	g=game
	layer=4
	for c in [damage_vignette,focus_overlay,canvas]:
		add_child(c)
		c.mouse_filter=Control.MOUSE_FILTER_IGNORE
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	damage_vignette.modulate.a=0
	canvas.draw.connect(render)
	bottom_bars()

func handle(e):
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode in [KEY_F1,KEY_F2,KEY_F3]:
		var i=e.physical_keycode-KEY_F1
		boards[i]=not boards[i]
		refresh()
		return true
	return false

func damage_flash(): hurt=.48
func damage_from(angle): bearing=angle
func hitmarker(kind):
	hit=.19
	hit_tint=RED if kind=="kill" else GOLD if kind=="head" else CREAM
func toast(words):
	banner=words
	until=Time.get_ticks_msec()+3300

func refresh():
	task=[g.turns.guide()]
	var f=g.firms[0]
	ranks=g.firms.duplicate()
	ranks.sort_custom(func(a,b):return g.value(a)>g.value(b))
	outlook.clear()
	var upcoming=[]
	var available=f.dock_crates
	var departures=f.orders.duplicate()
	departures.sort_custom(func(a,b):return a.sail<b.sail)
	for o in departures:
		if o.state=="sailing":
			upcoming.append([o.due*1440.,"D%d    %s pays %s–%s"%[o.due,o.city,Paper.dollars(roundi(o.low*o.crates)),Paper.dollars(roundi(o.high*o.crates))],MINT])
		elif o.state=="signed":
			upcoming.append([o.sail*1440.,"D%d    %s   •   %d / %d at pier"%[o.sail,o.city,mini(available,o.crates),o.crates],GOLD])
			available=maxi(0,available-o.crates)
	for lot in f.bids:
		if lot.discount<0: continue
		var competing=g.market.rivals_on(lot).size()
		var detail="No free ship" if g.market.problem(f,lot) else ("%d rival"%competing+("s" if competing!=1 else ""))
		var close=(lot.sail-2)*1440.+g.market.CLOSE
		upcoming.append([close,"%s bid   •   %s   •   %s"%[lot.city,detail,"Day %d"%(lot.sail-1)],GOLD])
	if f.research>=0:
		var eta=g.outreach.research_eta(f)
		if eta>0: upcoming.append([g.now+eta,"%s   •   %s"%[g.outreach.projects[f.research],"Day %d"%(g.day+ceili(eta/1440.))],CREAM])
	for kind in ["village","specialist"]:
		var eta=g.outreach.eta(f,kind)
		if eta>0: upcoming.append([g.now+eta,kind.capitalize()+" report   •   "+"Day %d"%(g.day+ceili(eta/1440.)),CREAM])
	upcoming.sort_custom(func(a,b):return a[0]<b[0])
	if upcoming: outlook.append(upcoming.front())
	for o in upcoming:
		if o[2]!=CREAM and o!=outlook.front():
			outlook.append(o)
			break
	if outlook.size()<2 and ranks[0]!=f:
		var rival=ranks[ranks.find(f)-1]
		var gap=g.value(rival)-g.value(f)
		if gap:outlook.append([0,"%s ahead by %s"%[rival.name,Paper.dollars(gap)],rival.color])
	if boards[0]:
		history=[]
		for i in range(g.day-4,g.day+1):
			var balance=f.get("accounts",{}).get(i,[0,0])
			history.append([i,balance[0],balance[1]])
	if boards[2]:
		orders=f.orders+f.bids.filter(func(o):return o.discount>=0)+f.offers+f.bids.filter(func(o):return o.discount<0)
	canvas.queue_redraw()

func _process(dt):
	if not visible: return
	for bar in [vitals,gun_bar,ammo_label]: bar.visible=not g.builder.active and not g.overlook
	vitals.focus=focus_overlay.energy
	vitals.focus_ready=focus_overlay.ready_to_use or focus_overlay.active
	vitals.queue_redraw()
	hurt=maxf(0.,hurt-dt)
	damage_vignette.modulate.a=hurt
	hit=maxf(0.,hit-dt)
	canvas.queue_redraw()

func txt(x,y,s,pt=16,c=CREAM,w=-1,font=null,align=HORIZONTAL_ALIGNMENT_LEFT):
	canvas.draw_string(font if font else face,Vector2(x,y),str(s),align,w,pt,c)
func box(x,y,w,h):
	canvas.draw_style_box(panel,Rect2(x,y,w,h))
func line(a,b,color,width=1.):
	canvas.draw_line(a,b,color,width,true)
func centered(y,s,color=CREAM,width=420):
	var x=canvas.size.x*.5
	box(x-width/2,y-22,width,32)
	txt(x-width/2+4,y,s,16,color,width-8,null,HORIZONTAL_ALIGNMENT_CENTER)
func sheet(x,y,title,rows):
	var w=385
	var height=43+rows.size()*23
	canvas.draw_style_box(slip,Rect2(x,y,w,height))
	txt(x+12,y+23,title,17,INK,355,Paper.stencil())
	line(Vector2(x+10,y+30),Vector2(x+w-10,y+30),Color("8cb2a0"))
	for i in rows.size():
		var row=rows[i]
		for j in row.size():
			var cell=(w-20)/row.size()
			txt(x+10+j*cell,y+49+23*i,row[j],14,INK,cell-4,null,HORIZONTAL_ALIGNMENT_LEFT if not j else HORIZONTAL_ALIGNMENT_RIGHT)

func ledgers(f):
	if boards[0]:
		var rows=[["Day","Income","Spent","Net"]]
		for d in history:
			if d[0]>0: rows.append([d[0],Paper.dollars(d[1]),Paper.dollars(-d[2]),Paper.dollars(d[1]+d[2])])
		rows.append(["Payroll",Paper.dollars(g.economy.wages(f))+"/day"])
		sheet(18,97,"F1    Cash ledger",rows)
	if boards[1]:
		var n=0
		var waiting=0
		for b in f.buildings:
			if b.key=="dirt" and b.planted and b.hp>0:
				n+=1
				if b.ripe: waiting+=1
		var data=[["Plantation","%d trees   +%d%%"%[n,g.economy.yield_percent(f)]],["Next harvest","At dispatch" if n else "Plant seedlings"],["Today",str(f.today_grown)+" crates"],["Warehouse","%d / %d"%[f.crates+f.dock_crates,g.economy.capacity(f)]],["On cart",f.cart_load],["On pier",f.dock_crates]]
		var problem=g.economy.haul_problem(f)
		if waiting and f.crates+f.dock_crates>=g.economy.capacity(f):
			data[1]=["Storage full","%d tree"%waiting+("s" if waiting>1 else "")+" waiting"]
			if not problem:
				problem="Ship crates or build storage"
				for o in f.orders:
					if o.state=="signed" and not g.market.problem(f,o):
						problem="D%d   •   %d spaces if %s sails"%[o.sail,o.crates,o.city]
						break
		data.append([problem if problem else "Road connected   •   Farmer ready"])
		sheet(18,canvas.size.y-454,"F2    Production",data)
	if boards[2]:
		var rows=[["Market","Crates","Sail","Pay"]]
		for o in orders.slice(0,6):
			rows.append([o.city,o.crates,"D%d"%o.sail,"D%d"%o.due])
			var status="Bid   •   %d%% off"%o.discount if o.state=="bid" and o.discount>=0 else o.state.capitalize()
			rows.append([status,"$%.2f–%.2f"%[o.low,o.high]])
		if not orders: rows.append(["No open contracts"])
		sheet(canvas.size.x-403,97,"F3    Contracts     /     O to review",rows)

func radar(w,h):
	var p=Vector2(107,h-143)
	canvas.draw_circle(p,88,Color("082d27dc"))
	canvas.draw_arc(p,87,0,TAU,80,GOLD,1.5,true)
	for i in g.combat.waves:
		if g.combat.nearby(i):
			raid_radar(p,g.firms[i],g.combat.waves[i])
			return
	for i in 5:
		var here=g.land.center(i)
		var next=g.land.center((i+1)%5)
		line(p+Vector2(here.x,here.z)*.57,p+Vector2(next.x,next.z)*.57,Color("578875"),6.)
	var v=g.survivor
	for f in g.firms:
		var a=g.land.center(f.id)
		var dot=p+Vector2(a.x,a.z)*.57
		canvas.draw_circle(dot,10,f.color)
		txt(dot.x-5,dot.y+5,str(f.id+1),14,INK)
		if f.id in g.combat.waves: canvas.draw_arc(dot,15,0,TAU,32,RED,3.)
	txt(p.x-24,p.y+4,"PALACE",11,MINT)
	var me=p+Vector2(v.position.x,v.position.z)*.57
	var d=Vector2.UP.rotated(-v.orbit.rotation.y)
	canvas.draw_colored_polygon(PackedVector2Array([me+d*10.,me+d.rotated(2.3)*7.,me+d.rotated(-2.3)*7.]),Color.WHITE)

func raid_radar(p,firm,wave):
	# Turn the chart with the shoulder camera. Only landed soldiers appear.
	var relative=func(pos):
		var delta=pos-g.survivor.position
		return Vector2(delta.x,delta.z).rotated(g.survivor.orbit.rotation.y)*1.92
	canvas.draw_arc(p,45.,0,TAU,48,Color("7ab69f66"),1.)
	for b in firm.buildings:
		if b.key=="dirt" or b.hp<=0:continue
		var off=relative.call(g.land.point(firm,b))
		if off.length()>78:continue
		var radius=1.8+1.4*b.w
		var shade=GOLD if b.key in g.land.STORE_TYPES else Color("78ab91")
		canvas.draw_rect(Rect2(p+off-Vector2.ONE*radius,Vector2.ONE*radius*2),shade)
	for soldier in wave.soldiers:
		if not is_instance_valid(soldier) or soldier.is_queued_for_deletion() or not soldier.is_alive():continue
		var spot=p+relative.call(soldier.position).limit_length(81.)
		canvas.draw_circle(spot,5.,INK)
		canvas.draw_circle(spot,3.8,Color("ff674b"))
	canvas.draw_colored_polygon(PackedVector2Array([p+Vector2(0,-11),p+Vector2(6,7),p+Vector2(-6,7)]),Color.WHITE)
	txt(p.x-95,p.y-96,firm.name,15,firm.color,190,Paper.typed_bold(),HORIZONTAL_ALIGNMENT_CENTER)

func port_label(id,spot):
	var shift=[Vector2(240,69),Vector2(254,0),Vector2(236,-46),Vector2(-236,-46),Vector2(-254,0)][id]
	return Rect2(spot+shift-Vector2(116,30),Vector2(232,60))

func project(b):
	if b.key=="cottage":
		var part=g.land.next_piece(b)
		if not part: return "Finishing house"
		if part==1: return "Building doorway"
		if part==16: return "Fitting roof"
		return "Building wall %d of 3"%(g.land.walls_built(b)+1)
	return "Building "+g.land.title(b).to_lower()

func activity(co):
	if co.id in g.combat.waves: return "Under attack"
	if co.id and co.buildings:
		var b=co.buildings.back()
		if Construction.active(b,g.now):
			if b.key=="dirt": return "Planting bananas" if b.planted else "Preparing soil"
			return project(b)
	if co.cart_progress>0.: return "Hauling to dock" if co.cart_load else "Returning to store"
	return ""

func watch(co,w,h):
	var state=activity(co)
	var title=co.name
	var focus=g.crew.crews.get(Vector2i(co.id,g.watch_worker))
	if focus:
		title=focus.label.text if g.watch_worker else co.name+"   •   Founder"
		state=co.name if g.watch_worker else "Patrolling"
		if focus.build: state=project(focus.build)
		if focus.build and focus.build.key=="dirt": state="Planting bananas"
		if focus.aboard: state="Hauling to dock" if co.cart_load else "Returning to store"
		if focus.down: state="Knocked down"
		elif co.id in g.combat.waves: state="Under attack"
	var clock="Day %d     %s"%[g.day,g.clock_text()]
	box(18,17,324,68)
	txt(32,45,title,18 if focus else 21,co.color,296,Paper.typed_bold())
	txt(32,71,state if state else "%d crew    •    %d at pier"%[co.workers.size(),co.dock_crates],16,CREAM,296)
	box(w-243,17,225,40)
	txt(w-231,43,clock,16,GOLD,201,null,HORIZONTAL_ALIGNMENT_CENTER)
	# Keep the workers easy to pick out without a wall of distant names.
	for key in g.crew.crews:
		if key.x!=co.id: continue
		var a=g.crew.crews[key]
		if a.down or g.panorama.is_position_behind(a.node.position): continue
		var p=g.panorama.unproject_position(a.node.position+Vector3.UP*(3.25 if a.aboard else 2.5))
		if not Rect2(12,90,w-24,h-145).has_point(p): continue
		var color=GOLD if key.y==0 else co.color
		line(p+Vector2(-5,-5),p,INK,6)
		line(p+Vector2(5,-5),p,INK,6)
		line(p+Vector2(-5,-5),p,color,3)
		line(p+Vector2(5,-5),p,color,3)
	var hint="Click ground to reset" if focus else "Click crew to follow"
	centered(h-25,"← / →  Ports      "+hint+"      Scroll  Zoom      Space  Map      Tab  Return",CREAM,765)

func render():
	if not g.started or not task:return
	var f=g.firms[0]
	var w=canvas.size.x
	var h=canvas.size.y
	var mid=canvas.size*.5
	var player=g.survivor
	if g.overlook:
		if g.watched_port>=0:
			watch(g.firms[g.watched_port],w,h)
			return
		centered(40,"FIVE SHORES     /     Day %d     %s"%[g.day,g.clock_text()],GOLD)
		for co in g.firms:
			var spot=g.panorama.unproject_position(g.land.center(co.id))
			var at=port_label(co.id,spot).get_center()
			var shift=at-spot
			line(spot+shift.normalized()*64.,at,co.color,2.)
			canvas.draw_circle(spot+shift.normalized()*64.,5,co.color)
			box(at.x-116,at.y-30,232,60)
			txt(at.x-104,at.y-6,"%d    %s"%[co.id+1,co.name],16,co.color,213,Paper.typed_bold())
			var raid=g.combat.remaining(co.id)
			if raid:
				canvas.draw_arc(spot,68.,0.,TAU,32,RED,3.)
				txt(at.x-104,at.y+17,"Under attack   •   %d left"%raid,15,RED,212)
			else:
				txt(at.x-104,at.y+17,"Lv %d    •    %s   •   %d crew"%[co.level,Paper.dollars(g.value(co)),co.workers.size()],15,CREAM,212)
		var me=g.panorama.unproject_position(player.global_position)
		canvas.draw_circle(me,8.,INK)
		canvas.draw_circle(me,5.,Color.WHITE)
		centered(h-25,"Click a port or press 1–5 to watch      •      Tab to return",CREAM,562)
		return
	if not g.builder.active and not boards.has(true) and not g.combat.remaining(0):
		var slots=[]
		for co in g.firms:
			var spot=g.land.center(co.id)+Vector3.UP*9.
			var cam=player.player_camera
			if cam.is_position_behind(spot) or player.position.distance_to(spot)<44.:continue
			var at=cam.unproject_position(spot)
			if at.x<112 or at.x>w-432: continue
			at.y=156
			for prev in slots:
				if absf(at.x-prev.x)<216.: at.y=maxf(at.y,prev.y+50)
			slots.append(at)
			var label="%d  %s"%[co.id+1,co.name]
			var state=activity(co) if co.id in [1,4] else ""
			box(at.x-106,at.y-19,212,46 if state else 28)
			txt(at.x-101,at.y,label,15,RED if co.id in g.combat.waves else co.color,202,null,HORIZONTAL_ALIGNMENT_CENTER)
			if state: txt(at.x-101,at.y+19,state,14,CREAM,202,null,HORIZONTAL_ALIGNMENT_CENTER)
	box(18,17,411,68)
	txt(33,46,Paper.dollars(f.cash),25,GOLD,136,Paper.stencil())
	txt(174,44,"%d stored   •   %d on pier   •   %d crew"%[f.crates,f.dock_crates,f.workers.size()],15,CREAM)
	txt(33,72,"T   "+task[0],16,MINT,386)
	box(w-315,17,297,68)
	txt(w-301,45,"DAY %d    %s"%[g.day,g.clock_text()],20,CREAM,190,Paper.stencil())
	txt(w-113,44,"Y   Night" if g.turns.phase=="Planning" else "Y   Orders",15,GOLD)
	txt(w-301,70,"Lv %d   %d/%d XP    •    Rank %d of 5"%[f.level,f.xp,f.level*20,ranks.find(f)+1],15,MINT)
	if outlook and not boards[2] and not g.builder.active and not g.combat.remaining(0):
		box(w-315,93,297,13+outlook.size()*23)
		for i in outlook.size():
			txt(w-301,116+23*i,outlook[i][1],15,outlook[i][2],275)
	var pop=f.workers.size()+1
	var e=g.economy
	var warn=e.warning(f)
	var span=w-780.
	box(445,17,span,68)
	txt(452,44,"People %d   Beds %d/%d   Food %d/%d   Water %d/%d"%[pop,e.beds(f),pop,e.food(f),pop,e.water(f),pop],15,CREAM,span-14,null,HORIZONTAL_ALIGNMENT_CENTER)
	txt(452,70,"Happiness %d   •   "%e.happiness(f)+(warn if warn else "Payroll $%d"%e.wages(f)),14,RED if warn else MINT,span-14,null,HORIZONTAL_ALIGNMENT_CENTER)
	if g.combat.remaining(0): centered(115,"UNDER ATTACK    •    %d remaining"%g.combat.remaining(0),RED,354)
	elif g.turns.phase=="Offensive": centered(115,"Raid   •   %d s left   •   Y to return"%ceili((g.turns.return_at-g.turns.elapsed)/1.5),RED)
	elif Time.get_ticks_msec()<until: centered(115,banner,GOLD,minf(span+120,600))
	ledgers(f)
	if not g.builder.active:
		if not boards[1]: radar(w,h)
		var msg=g.combat.prompt()
		if msg: centered(h-165,msg,GOLD,460)
		centered(h-24,"B  Build    T  Next    Y  Night    J  Staff    O  Orders    L  Ledger    M  Scouts    U  Lab    ← →  Neighbors    Tab  Island    Esc  Menu",CREAM,1080)
	for i in 4:
		var d=Vector2.RIGHT.rotated(i*PI*.5)
		line(mid+d*4.,mid+d*10.,Color.BLACK,3.)
		line(mid+d*4.,mid+d*10.,CREAM,1.5)
		if hit>0:
			d=d.rotated(.785)
			line(mid+d*9.,mid+d*16.,hit_tint,2.5)
	if hurt>0: canvas.draw_arc(mid,56,bearing-PI*.5-.36,bearing-PI*.5+.36,24,RED,6.)
	if player.dead: centered(mid.y+95,"Knocked out   •   Enter to return to the dock",RED)
