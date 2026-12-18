extends RefCounted
const P=preload("res://scripts/ui/paper.gd")
const Crew=preload("res://scripts/town/crew_book.gd")
var game:Node
var s:Dictionary:
	get:return game.s
var page:="Heroes"
var index:=0
var confirm:=""
var hero_tab:="Overview"   ## the dossier's two tabs: Overview and Selling Points
const TABS:=["Heroes","Map","Lab"]
const HERO_TABS:=["Overview","Selling Points"]
## A hero's nickname, by role and by which of the role's three names they carry.
const NICKS:={"Recruiter":["Megaphone","Handshake","Sweet Talk"],"Mercenary":["Moustache","Brass","Knuckles"],
	"Botanist":["Green Thumb","Seedling","Palm Reader"],"Shipper":["Boatman","Harbor Pig","Deckhand"],
	"Agronomist":["Rootdigger","Sunshine","Hoe-Down"],"Engineer":["Cogwheel","Spanner","Boiler"],
	"Doctor":["Bandage","Doc","Smelling Salts"],"Accountant":["Abacus","Pennywise","Ledger"],
	"Architect":["Plumb Line","Blueprint","Cornerstone"],"Scientist":["Test Tube","Eureka","Goggles"],"Chef":["Fry Pan","Sugar","Pinch of Salt"]}
const SKILLS:=["Farming","Recruiting","Guarding","Shipping"]
const MAIN_SKILL:={"Recruiter":1,"Mercenary":2,"Botanist":0,"Shipper":3,"Agronomist":0,"Engineer":3,"Doctor":2,"Accountant":1,"Architect":0,"Scientist":0,"Chef":1}
## What each trait counts, said the way the dossier's hover explains it.
const TRAIT_UNITS:=["village you control","village short of four","happy citizen","contract completed","contract in progress","village found","soldier knocked out","rare banana bred"]

func reset() -> void:
	page="Heroes"
	index=0
	confirm=""
	hero_tab="Overview"

func show(section:String,id:=0) -> void:
	if section=="Lab":   # the lab lives in the business journal now
		game.co.card.close()
		game.co.main.campaign.open_book()
		game.co.main.campaign.switch_tab("Lab")
		if game.co.main.management.active: game.co.main.management.panel.open("Lab")
		elif game.co.main.story.card.is_open: game.co.main.story.card.refresh()
		return
	if section in ["Gazette","Recruit"]: section="Heroes"
	if section=="Villages": section="Map"
	if section in ["Offer","Meet"] and (section!=page or id!=index): hero_tab="Overview"
	page=section
	index=id
	confirm=""
	if page=="Meet":
		game.co.main.day.stop_waiting()
		game.co.card.open(sheet,game.discover.bind(s.heroes[index],0))
	else: game.co.ui.show(sheet)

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
	return "Day %d, %s"%[floori(at/game.DAY),game.co.clock.format_time(fposmod(at,game.DAY))]

## K opens Heroes, M opens the Map. Inside a hero's dossier, left/right (or L1/R1) switch between
## Overview and Selling Points.
func sheet() -> Dictionary:
	var items:Array=[]
	var title:=page
	match page:
		"Heroes": heroes(items)
		"Meet","Offer":
			title="Hero dossier"
			hero(items,s.heroes[index])
		"Map": world(items)
		"Council":
			title="Village"
			council(items,s.villages[index])
		"Lab": lab(items)
		"Exports": exports(items)
		"Freedom","Victory":
			title="Freedom"
			freedom(items)
	return {"title":title,"plain":true,"width":900.,"items":items,"close":"Back to town","flip":flip}

func tab_of(p:String) -> String:
	if p in ["Offer","Meet"]: return "Heroes"
	if p=="Council": return "Map"
	return p if p in TABS else ""

## Left/right: hero dossier tabs inside a dossier, the K tabs everywhere else.
func flip(d:int) -> void:
	if page in ["Offer","Meet"]:
		hero_tab=HERO_TABS[posmod(HERO_TABS.find(hero_tab)+d,HERO_TABS.size())]
		return
	pass

## Heroes: everyone you've found, the auctions you're in, your own heroes and the rivals'.
func heroes(items:Array) -> void:
	if s.back>0: items.append(row("Arrears   $%d"%s.back,"Hero perks and village income paused until paid",[btn("Pay now",game.settle_back,game.t.money<s.back)]))
	var any:=false
	for h in s.heroes:
		if not game.open(h): continue
		any=true
		var rank:=standing(h)
		items.append(row("“%s”  %s   /   %s"%[nick(h),h.name,h.role],"Closes %s   •   Your offer $%d/day   •   %s"%[when(h.found+5*game.DAY),h.bids[0],"No offer yet" if h.bids[0]==0 else "You are %s"%["1st","2nd","3rd","4th"][rank]],[btn("Dossier",show.bind("Offer",s.heroes.find(h)))]))
	if not any: items.append(text("No auctions open. Explore the outposts to find more heroes."))
	for h in s.heroes:
		if h.owner==0:
			items.append(row("Yours   •   “%s”  %s   •   $%d/day"%[nick(h),h.name,h.bids[0]],game.ROLES[h.role][0],[btn("Confirm" if confirm==h.name else "Release",release.bind(h))]))
	for h in s.heroes:
		if h.owner>0: items.append(line("“%s”  %s   •   %s"%[nick(h),h.name,h.role],"Signed by "+game.firm(h.owner)))
	var hidden:=0
	for k in 3:
		var h:Dictionary=game.at_post(k)
		if h.is_empty(): continue
		if game.visited(k): items.append(line("Outpost   •   "+game.POSTS[k],"Someone is waiting   •   %d m away"%roundi(game.co.here.distance_to(game.place(k)))))
		else: hidden+=1
	if hidden>0: items.append(text("Word in town: %d hero%s hiding at outposts off the north road. Explore to find them."%[hidden,"" if hidden==1 else "es"]))

## Our place among the four companies for this hero (0 = first).
func standing(h:Dictionary) -> int:
	var mine:float=game.score(h,0)
	var ahead:=0
	for i in range(1,4):
		if game.score(h,i)>mine: ahead+=1
	return ahead

func nick(h:Dictionary) -> String:
	var names:Array=game.ROLES[h.role]
	var k:int=maxi(0,names.find(h.name)-1)
	return NICKS.get(h.role,["Ace","Ace","Ace"])[k]

## Skill levels 1-9: the role's own skill tracks the hero's market level, the rest are set by name.
func skill(h:Dictionary,k:int) -> int:
	if MAIN_SKILL.get(h.role,-1)==k: return clampi(int(h.rate),1,9)
	return 1+absi(hash(h.name+SKILLS[k]))%4

## Bronze, silver or gold by where the hero's rate sits in that trait's range.
func tier(h:Dictionary,k:int) -> int:
	var options:Array=game.RATES[k]
	var at:int=maxi(0,options.find(int(h.rates[k])))
	return mini(2,at*3/options.size())

func world(items:Array) -> void:
	items.append(lead("The Republic of Platanera   /   Settlements 1–4 are the four companies. Take the palace to win."))
	items.append({"custom":map_view})
	game.co.main.campaign.travel_rows(items)
	items.append(text("Clouds hide what you haven't explored. Hover for details. Click a village you've found to court it."))
	for k in 2:
		var v:Dictionary=s.villages[k]
		if not v.seen[0] and v.owner<0: continue
		var status:="Price $%d"%game.village_price()
		if v.get("paid",false): status="Troops arrive "+when(v.defense_at)
		if v.owner!=-1: status="Independent" if v.owner<0 else game.firm(v.owner)
		items.append(row(v.name,status,[btn("Court",show.bind("Council",k))]))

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

func publish(h:Dictionary) -> void:
	game.discover(h,0)
	show("Offer",index)

func direct(h:Dictionary) -> void:
	if confirm!="buy":
		confirm="buy"
		return
	game.sign_now(h)
	show("Recruit")

func hero(items:Array,h:Dictionary) -> void:
	items.append({"custom":dossier.bind(h)})
	if page=="Meet" and hero_tab=="Overview":
		items.append(text("A public auction starts when you leave or announce the discovery. All four companies can bid. Only the finder gets a $5/day scoring bonus."))
		items.append({"text":"Open public auction","note":"Five full days to bid. You may decline to bid.","do":publish.bind(h)})
		var fee:int=game.buyout(h)
		items.append({"text":("Confirm signing" if confirm=="buy" else "Sign privately")+"   •   $%d now + $%d/day"%[fee,ceili(1.5*h.rate)],"note":"Skip bidding. Salary locks on signing. First payment tomorrow.","off":"Not enough cash" if game.t.money<fee else "","do":direct.bind(h)})
		return
	if page=="Offer": items.append(row("","",[btn("All heroes",show.bind("Heroes"),false,false,130)]))

func council(items:Array,v:Dictionary) -> void:
	if v.owner==-1 and not v.seen[0]:
		items.append(lead(v.name))
		items.append(text("You haven't been here yet. Walk up to the village to start courting it."))
		return
	if v.owner==0:
		items.append(lead(v.name+"   •   Yours   •   $%d exports each dawn"%(18+4*v.built.size())))
		for k in game.WORKS.size():
			var w:Array=game.WORKS[k]
			if k in v.built: items.append(row(w[0],"Built",[]))
			else: items.append(row(w[0]+"   $%d"%game.cost(k),"+$4 exports a day",[btn("Build",game.project.bind(v,k,false),game.t.money<game.cost(k) or not game.co.near(game.place(index+3),6.))]))
		return
	if not game.open(v):
		items.append(lead(v.name+"   •   "+(game.firm(v.owner) if v.owner>=0 else "Independent")))
		items.append(text("This village has chosen. Improvements remain here."))
		return
	var k_here:int=game.s.villages.find(v)
	if not v.get("paid",false):
		var price:int=game.village_price()
		items.append(lead("%s    /    Price $%d"%[v.name,price]))
		items.append(text("Pay them and the General sends troops to punish the village about an hour later. Beat the troops off and %s joins your company: $18 in exports each dawn, plus $4 for each repair below. Each village after this costs half as much again."%v.name))
		items.append(row("Take %s under your wing"%v.name,"Rival companies are courting them too. If one wins them over first, you get your money back.",[btn("Pay $%d"%price,game.buy_village.bind(v),game.t.money<price,false,150.)]))
	elif game._fights.has(k_here):
		items.append(lead("%s    /    UNDER ATTACK"%v.name))
		items.append(text("%d soldiers left. Knock them all down to win the village. If you go down, they'll try again tomorrow."%game.defending(k_here).size()))
	else:
		items.append(lead("%s    /    Troops arrive %s"%[v.name,when(v.defense_at)]))
		items.append(text("Paid $%d. Be here with your gun before the troops arrive. Bring bananas: O opens a crate for 30."%int(v.paid)))
	items.append(text("Repairs make the village worth more once it's yours. A deposit is built when you win, or refunded if a rival does."))
	for k in game.WORKS.size():
		var a:Array=game.WORKS[k]
		var locked:bool=k in v.built or k in v.pledged
		var cost:int=game.cost(k)
		var off:bool=locked or game.t.money<cost
		var status:="Built" if k in v.built else ("Reserved" if locked else "+%d now or +%d on deposit"%[a[2],int(a[2])*2/3])
		items.append(row(a[0]+"   $%d"%cost,status,[btn("Build",game.project.bind(v,k,false),off or not game.co.near(game.place(index+3),6.)),btn("Deposit",game.project.bind(v,k,true),off)]))
	var net:int=18+4*(v.built.size()+v.pledged.size())
	items.append(lead("$%d held on deposit   •   Daily exports once it's yours   %s"%[v.reserve,P.dollars(net)]))

func set_bid(d:int) -> void:
	s.tender.bids[0]=clampi(int(s.tender.bids[0])+d,0,14)

func exports(items:Array) -> void:
	var b:Dictionary=s.tender
	items.append(lead("National hotel   •   %s   /   %d crates   /   Award %s"%[game.t.trade.port(b.port).city,b.total,when(b.end)]))
	items.append(text("Quote a lower price to win more points. Each $1 below $14 earns five, plus up to ten reputation points. Highest total wins. $0 withdraws."))
	items.append(row("Live quote   $%d/crate"%b.bids[0],"Gross on delivery $%d"%(b.bids[0]*b.total),[btn("− $1",set_bid.bind(-1)),btn("+ $1",set_bid.bind(1)),btn("+ $5",set_bid.bind(5))]))
	for i in 4: items.append(line(game.firm(i),"$%d per crate    •    %d points"%[b.bids[i],game.tender_score(i)] if b.bids[i]>0 else "No bid"))
	items.append(text("The winner gets an exclusive two-day offer. Sign in O, then check LOADING. These orders use capital fruit. Galley sales and regular orders remain available."))
	for o in game.t.trade.offers:
		if o.get("exclusive",false): items.append(line(o.buyer,"$%d   •   Sign by %s"%[o.price*o.crates,when(o.expires+game.DAY)]))
	items.append(row("Cable Office","Sign and deliver to get paid.",[btn("Open O",game.co.main.cables.open.bind("cables"))]))

## The Lab, after the notebook sketch: research points per day and who makes them, progress toward
## the variety you chose, then the tree. Click a variety to aim the research at it.
func lab(items:Array) -> void:
	var Lab=game.Lab
	var pts:int=game.research_points()
	var tree:Dictionary=Lab.state(s)
	var who:=[]
	for src in Lab.sources(game.t,game.count_role("Botanist"),game.count_role("Scientist")): who.append("%s +%d"%[src[0],src[1]])
	items.append(lead("+%d research points per day   •   %s"%[pts,", ".join(who) if who else "Hire a Botanist (Hiring tab) to start research"]))
	var target:String=tree.target
	if target!="" and not Lab.known(s,target):
		var cost:int=Lab.VARIETIES[target].cost
		var days:int=Lab.days_left(s,target,pts)
		items.append({"custom":progress.bind(target,Lab.progress(s,target),cost,"%s unlocked in %s"%[target,("%d day%s"%[days,"" if days==1 else "s"]) if pts>0 else "— no research yet"])})
	else: items.append(text("Every variety is bred. Click any of them to choose what new harvests grow."))
	items.append({"custom":lab_view})
	var growing:String=s.strain if s.strain!="" else "Gros Michel"
	items.append(text("New harvests grow %s (green ring)."%growing))
	for p in s.patents:
		var best:=1
		for i in [2,3]:
			if p.progress[i]>p.progress[best]: best=i
		if p.progress[best]>0 and not Lab.known(s,p.name): items.append(line("Rival lab   •   "+p.name,"%s %d / 100"%[game.firm(best),p.progress[best]]))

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
	if game.won:
		items.append(lead("BOMBARDÓN RESIGNS   /   The republic is free"))
		items.append(text("The docks fell silent. Growers refused to surrender another bunch. By sunset the General had boarded the last steamer with one suitcase and a very small pineapple."))
		items.append(text("Victory! Keep trading, recruiting and exploring. Government raids have ended."))
		return
	items.append(lead("One victory   /   Overthrow General Bombardón"))
	items.append(text("Unite the two towns and fund a national strike. Rare harvests and competitive contracts build the reserve. Clear strikes and unpaid wages before meeting Remedios at the capital plaza."))
	items.append(line("San Plátano","Chartered" if game.co.s.signed else "Seek a charter"))
	items.append(line("Completed export income","$%d / $300"%s.sales))
	items.append(line("Strike fund after payroll","$%d / $200"%(game.t.money-game.due()-game.t.wages_due()-game.co.payroll_due())))
	items.append({"text":"Fund national strike   •   $200","note":"Overthrow the General and continue playing.","off":game.barrier(),"do":game.liberate})

## The hero dossier, after the notebook sketch: portrait, nickname, name and role, stars, skills and
## traits on top; then two tabs. Overview ranks the four companies' pitches; Selling Points shows
## how ours adds up (interest bonuses, salary, commitments).
func dossier(act:Callable,h:Dictionary) -> Control:
	var ui:=Crew.new()
	ui.action=act
	var box:=ui.column(9)
	var head:=ui.line(box,14)
	var pic:=preload("res://scripts/town/recruit_portrait.gd").new()
	pic.person=h
	pic.clip_contents=true
	pic.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	pic.custom_minimum_size=Vector2(150,150)
	head.add_child(pic)
	var bio:=ui.column(3)
	bio.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	head.add_child(bio)
	ui.label(bio,"“%s”"%nick(h),27,P.LABEL_GREEN,true)
	ui.label(bio,h.name+"   •   "+h.role,18,P.INK,true)
	var stars:=int(h.rate)-3
	var star:=ui.label(bio,"★".repeat(stars)+"☆".repeat(6-stars)+"   $%d/day market salary"%h.rate,17,Color("b8860b"))
	star.tooltip_text="Market level %d of 6"%stars
	star.mouse_filter=Control.MOUSE_FILTER_PASS
	var grid:=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",14)
	bio.add_child(grid)
	for k in SKILLS.size():
		var main:bool=MAIN_SKILL.get(h.role,-1)==k
		ui.label(grid,"%s   lvl %d"%[SKILLS[k],skill(h,k)],15,P.LABEL_GREEN if main else P.INK,main)
	ui.label(bio,"Perk   •   "+game.ROLES[h.role][0],15,P.INK,false,true)
	var traits:=ui.panel(head,ui.ROW,10)
	traits.get_parent().custom_minimum_size.x=300
	ui.label(traits,"TRAITS",15,P.LABEL_GREEN,true)
	for k in h.traits:
		var t:=tier(h,k)
		var trait_row:=ui.line(traits,6)
		var medal:=ui.label(trait_row,"●",18,[Color("b0703a"),Color("9ea4a8"),Color("d4a017")][t])
		medal.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
		var words:=ui.label(trait_row,"%s   (%s)"%[game.TRAITS[k],["bronze","silver","gold"][t]],15,P.INK)
		words.tooltip_text="Likes companies with lots of these: +%.1f selling points for each %s."%[float(h.rates[k])/10.,TRAIT_UNITS[k]]
		words.mouse_filter=Control.MOUSE_FILTER_PASS
	ui.label(traits,"Gold traits are worth the most selling points. Hover a trait for its rate.",12,P.PENCIL,false,true)
	var bar:=ui.line(box,6)
	for name in HERO_TABS:
		var b:=ui.button(bar,name,pick_tab.bind(name),hero_tab==name,190)
		b.set_meta("words","Tab: "+name)
	var sum:=ui.label(bar,"TOTAL SELLING POINTS   %.1f"%(game.score(h,0) if h.bids[0]>0 else 0.),18,P.LABEL_GREEN,true)
	sum.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	sum.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if hero_tab=="Overview": overview_tab(ui,box,h)
	else: points_tab(ui,box,h)
	return box

func pick_tab(name:String) -> void:
	hero_tab=name

## Overview: the four companies ranked by selling points, ours highlighted.
func overview_tab(ui:Crew,box:VBoxContainer,h:Dictionary) -> void:
	var open:bool=game.open(h)
	if open:
		var turn:int=game.round_for(h)
		var banner:=ui.line(box)
		ui.label(banner,"ROUND %d / 5    •    Auction closes %s"%[turn+1,when(h.found+5*game.DAY)],16,P.LABEL_GREEN,true)
		ui.label(banner,"Next round "+when(h.found+(turn+1)*game.DAY) if turn<4 else "FINAL ROUND",16,P.LABEL_RED,true).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	elif h.owner>=0:
		ui.label(box,"Signed by "+game.firm(h.owner)+(" (you)" if h.owner==0 else ""),17,P.LABEL_GREEN,true)
		return
	var list:=ui.panel(box,ui.ROW,12)
	ui.label(list,"SELLING POINTS RANKING",16,P.LABEL_GREEN,true)
	var order:=[0,1,2,3]
	order.sort_custom(func(a,b):return game.score(h,a)>game.score(h,b))
	for place in order.size():
		var i:int=order[place]
		var mine:bool=i==0
		var holder:=ui.panel(list,Color("cfe3c4") if mine else Color("f6efda"),8)
		var entry:=ui.line(holder)
		ui.label(entry,"%d.   Settlement %d   •   %s%s"%[place+1,i+1,game.firm(i),"   (you)" if mine else ""],16,P.LABEL_GREEN if mine else P.INK,mine)
		ui.label(entry,"%.1f"%game.score(h,i),18,P.INK,true).size_flags_horizontal=Control.SIZE_SHRINK_END
	if not open:
		ui.label(box,"Open the auction to start pitching. The company that found the hero gets +7.5 selling points.",15,P.INK,false,true)
		return
	var diff:float=game.score(h,0)-game.leading_rival(h)
	var result:="Make an offer in Selling Points to enter." if h.bids[0]==0 else ("You lead by %.1f. The highest total when the auction closes signs the hero."%diff if diff>0 else ("Behind by %.1f. Raise the salary or send a commitment in Selling Points."%-diff if diff<0 else "Tied for first."))
	ui.label(box,result,15,P.INK,false,true)

func _sum_row(ui:Crew,sheet:VBoxContainer,name:String,value:float,tip:="",bold:=false) -> void:
	var r:=ui.line(sheet)
	var l:Label=ui.label(r,("" if bold else "     ")+name,15,P.INK if bold else P.PENCIL,bold)
	var v:Label=ui.label(r,"%+.1f"%value,15,P.INK,true)
	v.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	v.size_flags_horizontal=Control.SIZE_SHRINK_END
	v.custom_minimum_size.x=80
	if tip!="":
		l.tooltip_text=tip
		l.mouse_filter=Control.MOUSE_FILTER_PASS

## Selling Points: interest bonuses (hover for the sums), salary × 1.5, then commitments (one a
## round; each adds to the total for good), then the total.
func points_tab(ui:Crew,box:VBoxContainer,h:Dictionary) -> void:
	var open:bool=game.open(h)
	var sheet:=ui.panel(box,ui.LIGHT,12)
	ui.label(sheet,"INTEREST BONUSES",16,P.LABEL_GREEN,true)
	var interest:=0.
	for k in h.traits:
		var n:int=game.units(0,k)
		var rate:=float(h.rates[k])/10.
		interest+=n*rate
		_sum_row(ui,sheet,"%s   (%d × %.1f)"%[game.TRAITS[k],n,rate],n*rate,"Each %s = +%.1f, so %d = +%.1f"%[TRAIT_UNITS[k],rate,n,n*rate])
	var skill_pts:=3*int(game.t.civic.get("skills",{}).get("Recruiting",0))
	if skill_pts>0:
		interest+=skill_pts
		_sum_row(ui,sheet,"Your Recruiting skill",skill_pts,"+3 per rank of your Recruiting skill")
	if h.by==0:
		interest+=7.5
		_sum_row(ui,sheet,"You found them first",7.5,"The company that discovers a hero gets +7.5")
	_sum_row(ui,sheet,"Total interest",interest,"",true)
	sheet.add_child(HSeparator.new())
	ui.label(sheet,"SALARY   (× 1.5)",16,P.LABEL_GREEN,true)
	var bid:int=h.bids[0]
	var controls:=ui.line(sheet,4)
	ui.label(controls,"     $%d/day   →   %+.0f"%[bid,bid*1.5],17,P.INK,true)
	for d in [-5,-1,1,5]:
		var b:=ui.button(controls,"%+d"%d,game.offer.bind(h,d),d>0,52)
		b.set_meta("words","Salary: %+d"%d)
		b.disabled=not open or bid+d<0 or bid+d>99
	sheet.add_child(HSeparator.new())
	var turn:int=game.round_for(h) if open else -1
	var spent:bool=open and h.acts[0]==turn
	ui.label(sheet,"COMMITMENTS",16,P.LABEL_GREEN,true)
	var choices:=ui.line(sheet,7)
	for k in game.ACTIONS.size():
		var a:Array=game.ACTIONS[k]
		var used:bool=k in h.used[0]
		var choice:=ui.button(choices,a[0]+"\n"+("✓ Sent   +%d"%a[2] if used else "$%d   +%d"%[a[1],a[2]]),game.action.bind(h,k),used,0)
		choice.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		choice.disabled=used or spent or not open or game.t.money<a[1]
	_sum_row(ui,sheet,"Commitments so far",float(h.points[0]),"Every commitment you send stays in the total. $%d spent, no refunds."%h.spent)
	sheet.add_child(HSeparator.new())
	var total:=interest+bid*1.5+float(h.points[0]) if bid>0 else 0.
	var tr:=ui.line(sheet)
	ui.label(tr,"TOTAL SELLING POINTS",18,P.LABEL_GREEN,true)
	var tv:Label=ui.label(tr,"%.1f"%total,20,P.LABEL_GREEN,true)
	tv.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	tv.size_flags_horizontal=Control.SIZE_SHRINK_END
	if bid==0: ui.label(sheet,"Offer a salary above $0 for these to count.",13,P.LABEL_RED)

func bonus(h:Dictionary) -> float:
	var total:=0.
	for k in h.traits: total+=game.units(0,k)*float(h.rates[k])/10.
	return total

