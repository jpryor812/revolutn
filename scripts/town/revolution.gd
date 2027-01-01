extends RefCounted

# Stored in the league save. All deadlines use the company clock (day one starts at 1440).
const DAY=1440
const Markets=preload("res://scripts/town/markets.gd")
const Value=preload("res://scripts/town/valuation.gd")
const FUND=Value.STAKE
const REQUIRED=20
const GROUPS=["Settlement","Defense","Commerce","Partnerships","Agriculture"]
const Trade=preload("res://scripts/town/company_trade.gd")
const WARNING_DAYS=7
const RIVAL_VICTORY=22
const CHARTER_GOALS=[
	["Residents",18],["Residents",30],["Happiness",60],["Active specialists",3],["Completed buildings",30],
	["Knockouts",100],["Successful defenses",5],["Knockouts",300],["Successful defenses",9],["Successful defenses",14],
	["Paid orders",30],["Gross exports ($)",250000],["Ships",4],["Gross exports ($)",750000],["Ships",6],
	["Partner villages",1],["Partner villages",2],["Partner villages",3],["Partner villages",4],["Partner villages",5],
	["Trees",80],["Trees",160],["Crates grown",20000],["New varieties",3],["New varieties",6]]
# The village campaign plays one day per turn. Keep the weekly campaign's
# thresholds intact and keep indices stable for earned marks in old saves.
const DAILY_GOALS=[
	["Residents",15],["Residents",30],["Happiness",60],["Active specialists",1],["Completed buildings",8],
	["Knockouts",25],["Successful defenses",1],["Knockouts",300],["Successful defenses",5],["Successful defenses",14],
	["Paid orders",1],["Auctions won",1],["Ships",2],["Gross exports ($)",250000],["Ships",6],
	["Partner villages",1],["Partner villages",2],["Partner villages",3],["Partner villages",4],["Partner villages",5],
	["Trees",16],["Trees",80],["Crates grown",2000],["New varieties",1],["New varieties",6]]
const TACTICS=["","Volume buyer · bids aggressively","Margin buyer · avoids risky ports","Fast turnaround · favors short routes"]
var charter=false
var GOALS=CHARTER_GOALS
var LEGACY_GOALS=[
	["Citizens",15],["Citizens",30],["Happiness",50],["Specialists",4],["Citizens",50],
	["Soldiers defeated",100],["Army camps cleared",5],["Bandit camps cleared",10],["Garrison attacks repelled",5],["Soldiers defeated by guards or auto turrets",300],
	["Contracts delivered",30],["Competitive orders delivered",10],["Operating profit ($)",750000],["Great White liner",1],["Best full day profit ($)",75000],
	["Partner villages",1],["Partner villages",2],["Partner villages",3],["Partner villages",4],["Partner villages",5],
	["Planted trees",16],["Planted trees",32],["Crates grown",25000],["Varieties researched",6],["All varieties researched",preload("res://scripts/town/lab_tree.gd").VARIETIES.size()-1],
	["Motor trucks",3],["Refrigerated capacity",1000],["Rail cargo delivered",1],["Connected stations",4],["US links financed",2]]
const STYLE=["Founder","Military expansion","Premium exports","Worker welfare"]
var g
var s:
	get:return g.s
var t:
	get:return g.t
var world:
	get:return g.co.main.expedition
var day:
	get:return g.co.clock.day
var state:
	get:return s.race

func init(league):
	g=league
	charter=t.civic.get("charter",false)
	GOALS=CHARTER_GOALS if charter else LEGACY_GOALS
	if daily_race(): GOALS=DAILY_GOALS
	if not s.has("race"):
		s.race={"marks":[[],[],[],[]],"show":true,"winner":0 if s.won else -1,"attempt":{},"retry":[0,0,0,0],"day":-1,"deals":[],"discoveries":{},"last":"","nights":0}
		for fruit in g.Lab.state(s).known:
			if fruit!="Gros Michel": state.discoveries[fruit]={"owner":0,"due":day+1,"issued":false}
		for p in s.get("patents",[]):
			for i in range(1,4):
				if p.progress[i]>=100: g.Lab.state(s.firms[i]).known.append(p.name)
		s.erase("patents")
		s.erase("tender")
	for i in range(1,4):
		var f=s.firms[i]
		f.merge({"guard_kos":0,"best":0,"people":7,"boats":1,"grown":0,"profit":0,"wins":0,"nights":0,"bandits":0,"army":0,"jobs":0,"grove":6,"tasks":0,"sales":0,"income":0,"cargo":[], "defense":8})
		g.Lab.state(f)
		if t.civic.has("estate"): f.driver_grows=true
		if t.civic.get("charter",false): preload("res://scripts/town/rival_ledger.gd").restore(f,i)
	for i in 4: state.marks[i]=state.marks[i].map(func(k):return int(k))
	if not state.get("goals_v2",false):
		# Old indexes represent different goals. Retain only provable equivalences.
		for i in 4:
			var old=state.marks[i]
			state.marks[i]=[]
			for pair in [[1,0],[2,2],[6,5],[11,10],[15,15],[16,16],[16,17]]:
				if pair[0] in old: state.marks[i].append(pair[1])
		for scout in state.get("scouts",[]):
			if scout.key>=10: scout.key+=13
		state.goals_v2=true
	if charter:
		# Only retain real goal IDs; legacy bonus marks cannot substitute for them.
		var seen={}
		for k in state.marks[0]:
			if k>=0 and k<GOALS.size(): seen[k]=true
		state.marks[0]=seen.keys()
		state.deals.clear()
	if daily_race():
		# Reconstruct historic auction wins for existing company saves.
		if not t.civic.estate.has("auction_wins"):
			t.civic.estate.auction_wins=[0,0,0,0]
			for round_data in t.civic.get("bid_history",[]):
				for result in round_data.results:
					if result.winner>=0: t.civic.estate.auction_wins[int(result.winner)]+=1
		for i in range(1,4): record(i)
	t.civic.founder_marks=count(0)
	if day>=3 and state.day==-1: trade_day(day)

func news(title,body):
	g.print_news(body)
	g.co.main.story.wire.notice(title,body)

func finances(i):
	return Value.report(self,i)

func ready_to_fund(i):
	var report=finances(i)
	return report.cash>=FUND and report.value>=Value.GATE

# Use the same residents, services and receipts as the village journal.
# Partner trees live on their own estates, never as duplicate home plots.
func daily_race():
	return charter and t.civic.has("estate")

func daily_rival(i):
	var f=s.firms[i]
	var trees=f.grove+f.remote_trees
	var bred=maxi(0,g.Lab.state(f).known.size()-1)
	var buildings=0
	for key in f.facilities:
		if key not in ["road","bed","workbench","barricade"] and "wall" not in key: buildings+=int(f.facilities[key])
	return [f.people,f.people,f.happy,f.specials,buildings,
		f.kos,f.nights,f.kos,f.nights,f.nights,
		f.orders,t.civic.estate.auction_wins[i],f.boats,f.sales,f.boats,
		f.partners,f.partners,f.partners,f.partners,f.partners,
		trees,trees,f.grown,bred,bred]

func charter_progress():
	var cm=g.co.main.campaign.community
	var citizens=t.present().size()
	var staff=s.heroes.filter(func(h):return h.owner==0 and not g.gone(h)).size()
	var buildings=0
	for id in cm.structures:
		if id in ["road","bed","workbench","barricade"] or "wall" in id: continue
		buildings+=cm.count(id)
	var villages=s.villages.filter(func(v):return v.owner==0 and not v.has("picks") and v.get("trouble","")=="").size()
	if t.civic.get("bay","") in ["home","race"]: villages+=1
	var trees=t.plants().size()
	for farm in t.Freight.active(t).values(): trees+=int(farm.trees)
	var defended=s.get("defended",0)
	var ships=t.trade.boats()
	var bred=g.Lab.state(s).known.size()-1
	return [citizens,citizens,cm.happy(),staff,buildings,
		s.kos,defended,s.kos,defended,defended,
		s.orders,t.civic.estate.auction_wins[0] if daily_race() else s.sales,ships,s.sales,ships,
		villages,villages,villages,villages,villages,
		trees,trees,t.crates_grown(),bred,bred]

func metrics(i):
	if i>0 and daily_race(): return daily_rival(i)
	if charter and i==0: return charter_progress()
	var f=s.firms[i]
	var mine=i==0
	var n=g.territories(i)-1
	var staff=s.heroes.filter(func(h):return h.owner==i and (i!=0 or not g.gone(h))).size()
	var levels=g.co.main.campaign.community.levels() if mine else []
	var kos=s.kos if mine else f.kos
	var orders=s.orders if mine else f.orders
	var bred=g.Lab.state(s if mine else f).known.size()-1
	var citizens=t.present().size() if mine else f.people
	var trees=t.plants().size() if mine else f.grove
	var report=finances(i)
	var fleet=t.trade.fleet() if mine else f.get("fleet",[])
	var trucks=t.Freight.routes(t).values().filter(func(x):return x.kind=="truck").size() if mine else f.get("trucks",0)
	var cold=(t.storage_limit() if t.storage_rate()<=.5 else 0) if mine else f.get("cold",0)
	var moved=t.civic.get("rail_moved",false) if mine else f.get("rail_moved",false)
	var stations=f.get("stations",0)
	var links=f.get("links",0)
	if mine:
		var farms=t.Freight.active(t)
		for v in farms.values(): trees+=v.trees
		stations=farms.keys().filter(func(k):return not t.Freight.Track.path(t,k).is_empty()).size()
		links=t.civic.get("us_links",{}).values().filter(func(x):return x.owner==0).size()
		if "liner" in fleet: cold+=3000*fleet.count("liner")
	else: trees+=int(f.get("remote_trees",0))
	return [citizens,citizens,levels[4][1] if mine else f.happy,staff,citizens,
		kos,t.civic.get("Army_cleared",0) if mine else f.army,t.civic.get("Bandits_cleared",0) if mine else f.bandits,
		s.get("garrisons",0) if mine else f.nights,s.get("guard_kos",0) if mine else f.guard_kos,
		orders,t.trade.contracts.filter(func(o):return o.get("competitive",false) and o.state=="done").size() if mine else f.wins,
		report.profit,int("liner" in fleet),report.best,
		n,n,n,n,n,trees,trees,t.crates_grown()+t.civic.get("partner_grown",0) if mine else f.grown,bred,bred,trucks,cold,int(moved),stations,links]

func count(i,group=-1):
	if charter:
		# Rival progress is one public aggregate, saved after the day's operations.
		# Never infer their treasury, contracts or population from player marks.
		if i>0 and not daily_race(): return clampi(int(s.firms[i].get("score",0)),0,25) if group<0 else 0
		if group<0: return state.marks[i].size()
	if group<0: return state.marks[i].filter(func(k):return k<25).size()+mini(2,count(i,5))
	return state.marks[i].filter(func(k):return int(k)/5==group).size()

func eligible(i):
	if count(i)<REQUIRED: return false
	if charter and i>0 and not daily_race(): return true
	for j in 5:
		if count(i,j)<3: return false
	return true

func record(i):
	if charter and i>0 and not daily_race(): return
	var was=eligible(i)
	var stats=metrics(i)
	var gained=[]
	for j in GOALS.size():
		if stats[j]>=GOALS[j][1] and not j in state.marks[i]:
			state.marks[i].append(j)
			gained.append("%s • %d"%GOALS[j])
	if i>0 and daily_race(): s.firms[i].score=count(i)
	if i==0:t.civic.founder_marks=count(0)
	if i==0 and not gained.is_empty():
		if charter: g.co.main.campaign.community.gain(15*gained.size())
		g.co.main.hud.toast("Achievement %d/%d   •   "%[count(0),25 if charter else 27]+", ".join(gained))
	if not was and eligible(i): news("REVOLUTION WATCH",g.firm(i)+" has the achievements to declare. The campaign costs $100,000.")

func home_defense():
	return t.civic.has("estate")

func pressure():
	if not g or not g.active or not s.has("race") or s.won: return 0
	return mini(4,int(count(0)/5))

func barrier():
	if s.won: return "The campaign is over."
	if state.attempt and (not charter or state.attempt.who==0): return "A revolution is underway."
	if not eligible(0): return "Earn 20 achievements with at least three in each category."
	if not charter and t.civic.get("sharing",0)<3: return "Restore three active partner villages."
	if g.now()<state.retry[0]: return "Regroup until "+g.ui.when(state.retry[0])
	if g.co.world.raid.active or g.co.front.lost: return "Finish your defense."
	if s.back>0 or g.co.s.owed>0 or t.owed>0 or g.co.s.strike: return "Clear payroll arrears first."
	var report=finances(0)
	if report.cash<FUND: return "Save $100,000 beyond payroll and arrears."
	if report.value<Value.GATE: return "Build $1 million in company value."
	return ""

func launch(i):
	if s.won or not eligible(i) or state.retry[i]>g.now(): return
	if state.attempt and (not charter or i!=0 or state.attempt.who==0): return
	if i==0:
		if barrier()!="" or not g.spend(FUND,"Revolution fund"): return
		# An expedition to the palace can race a rival's seven-day warning.
		if state.attempt: state.rival_challenge=state.attempt
	else:
		if (not charter and g.territories(i)<4) or not ready_to_fund(i): return
		s.firms[i].cash-=FUND
		state.rival_commit=g.now()
	var days=WARNING_DAYS if charter and i>0 else 3
	state.attempt={"who":i,"end":g.now()+days*DAY,"exports":0,"convoy":false,"council":false,"camp":false,"gate":false,"wave":false}
	if i==0 and home_defense():
		# Allow the last battle through dawn even for an evening declaration.
		state.attempt.end=(int(g.now()/DAY)+3+int(g.now()%DAY>=1320))*DAY+360
	if charter and i>0:
		news("PALACE CHALLENGE",g.firm(i)+" has committed $100,000. They need 22 of 25 points in seven days. You can still declare your own revolution in L → Republic.")
		return
	news("REVOLUTION DECLARED",g.firm(i)+" committed $100,000. Open L → Revolution. "+(("Complete an export and defend the plaza in the final 24 hours." if home_defense() else "Deliver a contract and capture the palace gate in the final 24 hours.") if i==0 else "Complete two challenges in 72 hours to stop them."))

func response():
	var a=state.attempt
	return int(a.exports>=1)+int(a.convoy)+int(a.council)+int(a.camp)

func rally():
	var a=state.attempt
	if charter or a.is_empty() or a.who==0 or a.council or g.territories(0)<2: return
	if g.spend(700,"Council opposition campaign"): a.council=true

func action(key):
	if state.attempt.is_empty(): return
	var a=state.attempt
	if charter and a.who!=0: return
	if key=="exports": a.exports+=1
	else: a[key]=true
	if a.who!=0 and response()>=2: finish(false)
	elif a.who!=0: g.co.main.hud.toast("Opposition   •   %d / 2 actions"%response())

func finish(success):
	if not state.attempt: return
	var i=int(state.attempt.who)
	var attempt=state.attempt
	state.attempt={}
	if i==0 and not home_defense(): world.close_gate()
	if not success:
		if charter and i>0:
			state.last="%s failed at the palace with %d of 25 points. Another attempt costs $100,000."%[g.firm(i),count(i)]
			state.retry[i]=g.now()+DAY
			news("REVOLUTION FAILED",state.last)
			return
		if state.has("rival_challenge"):
			state.attempt=state.rival_challenge
			state.erase("rival_challenge")
		state.retry[i]=g.now()+3*DAY
		state.next_challenge=g.now()
		var why="Two opposition challenges succeeded." if s.firms[i].cash>=0 else "The challenger ran out of cash."
		if i==0:
			why=("The final defense failed." if home_defense() else "The gate held.") if not attempt.gate else ("No contract landed." if attempt.exports==0 else "The settlement fell or wages went unpaid.")
		state.last=g.firm(i)+" failed. "+why+" The $100,000 is lost. 72 hours to regroup."
		news("REVOLUTION FAILED",state.last)
		return
	state.erase("rival_challenge")
	s.won=true
	state.winner=i
	g.co.front.state.orders.clear()
	g.co.main.day.warned=false
	g.co.main.day.night_warned=false
	t.civic.erase("decree")
	state.last=g.firm(i)+" overthrew Bombardón. "+("You won!" if i==0 else "You lost the campaign.")+" Free play continues."
	news("THE GENERAL RESIGNS",state.last)
	state.show_result=true

func tick():
	if s.won:
		var main=g.co.main
		if state.get("show_result",false) and not main.story.card.is_open and not main.story.sleeping and not g.co.world.raid.active:
			state.show_result=false
			main.story.card.open(func():return {"title":"Independence!" if state.winner==0 else "A rival takes power","who":"THE PLATANERA GAZETTE","text":state.last+"\n\nYour company earned %d of %d qualifying marks. Government raids have ended."%[count(0),25 if charter else 27],"items":[],"close":"Continue in free play"})
		return
	var a=state.attempt
	if state.has("rival_challenge"):
		var other=state.rival_challenge
		# Resolve the earlier deadline first, giving the player exact ties.
		if g.now()>=other.end and other.end<a.end:
			state.erase("rival_challenge")
			var victory=count(other.who)>=RIVAL_VICTORY
			state.attempt=other
			finish(victory)
			if victory:
				world.close_gate()
				return
			state.attempt=a
	if not a.is_empty():
		if g.now()>=a.end:
			if a.who==0:
				finish(a.gate and a.exports>0 and not g.co.front.lost and t.owed==0 and s.back==0 and g.co.s.owed==0 and not g.co.s.strike)
				# A failed expedition restores the rival's pending challenge.
				# Resolve a simultaneous deadline before another day's accounts.
				if charter and state.attempt and g.now()>=state.attempt.end:
					finish(count(state.attempt.who)>=RIVAL_VICTORY)
			elif charter: finish(count(a.who)>=RIVAL_VICTORY)
			else: finish(response()<2 and s.firms[a.who].cash>=0)
			return
		if a.who==0 and not a.wave and g.now()>=a.end-DAY:
			a.wave=true
			if home_defense():
				news("FINAL WATCH","Hold the plaza through the last night of the revolution.")
				return
			world.open_gate()
			news("PALACE GATE","Final day! Follow the red palace marker on M. Knock out the guard before the deadline.")
	if state.get("checked",-1)==int(g.now()/15): return
	state.checked=int(g.now()/15)
	record(0)
	var ready=[]
	for i in range(1,4):
		record(i)
		if (charter or g.territories(i)>=4) and eligible(i) and ready_to_fund(i) and g.now()>=state.get("next_challenge",0) and g.now()>=state.retry[i] and state.attempt.is_empty(): ready.append(i)
	if not ready.is_empty(): launch(ready[0])


func discovered(fruit,i,d):
	if fruit=="" or state.discoveries.has(fruit): return
	state.discoveries[fruit]={"owner":i,"due":d+1,"issued":false}
	if i!=0 and t.learned(28) and g.Lab.VARIETIES.has(fruit) and not g.Lab.known(s,fruit):
		var cost=int(g.Lab.VARIETIES[fruit].cost)
		g.Lab.state(s).progress[fruit]=mini(cost-1,g.Lab.progress(s,fruit)+ceili(.2*cost))
	news("FIRST HARVEST",g.firm(i)+" bred "+fruit+". Look for this variety on future order boards.")

func morning(d):
	if state.get("simulated",-1)==d: return
	state.simulated=d
	for k in 3: preload("res://scripts/town/rivals.gd").morning(self,d,k+1 if t.civic.get("charter",false) else 1+posmod(k+d,3))
	trade_day(d)

func trade_day(d):
	if state.day==d: return
	state.day=d
	# One day of notice. Both the shipping planner and live dispatcher read this calendar.
	if d>=5 and d%5==0 and not s.won:
		var port=["miami","havana","new_orleans","houston"][int(d/10)%4] if d%10==0 else ""
		t.civic.decree={"day":d+1,"port":port}
		news("MINISTRY ORDER",policy())

func open_market(d):
	if charter: return
	if state.get("market_day",-1)==d: return
	state.market_day=d
	if d>=3 and (d%2==1 or not state.has("first_bid")):
		state.first_bid=true
		invite("",20 if d==3 else (50 if d%4==3 else 30),d)
	if d>=14 and d%5==4: invite("",4500,d)
	elif d>=4 and d%5==4: invite("",40,d)
	for fruit in state.discoveries:
		var row=state.discoveries[fruit]
		if not row.issued and d>=row.due and d>=3:
			row.issued=true
			invite(fruit,10,d)

func policy():
	var p=t.civic.get("decree",{})
	if p.is_empty() or p.day<day: return ""
	return "Day %d only   •   "%p.day+("10% export tax on completed orders" if p.port=="" else t.trade.port(p.port).city+" closed to departures")

func invite(fruit,n,d):
	if charter: return
	var tr=t.trade
	var cap=50 if n==4500 else Markets.band(fruit)[1]
	var port=tr.port("havana" if n in [20,50] or fruit!="" else "miami")
	var o=tr._offer_from(port,"Growers’ Exchange",n,cap,0.)
	o.price=cap
	o.strain=fruit
	o.bonus=0
	o.competitive=true
	o.award_time=(d-1)*DAY+1080
	o.expires=(d-1)*DAY+1081
	tr.set_ship_by(o,d+5)
	if n==4500:
		o.daily=900
		o.first_day=d+1
		o.bulk=true
		o.buyer="United Grocers • five-day distributor"
	elif n==40 and fruit=="":
		o.daily=8
		o.first_day=d+1
		o.buyer="Miami Hotel Association"
	var b={"order":o,"end":d*DAY+1080,"limit":cap,"price":cap,"bids":[0,0,0,0]}
	state.deals.append(b)
	news("CALL FOR BIDS",("%d/day × 5 days • "%o.daily if o.has("daily") else "")+"%d crates of %s • up to $%d each. L → Shipping before 6 pm today."%[n,fruit if fruit!="" else "any variety",cap])

func bid_problem(b):
	if g.now()>=b.end: return "Closed"
	if b.order.strain!="" and not g.Lab.known(s,b.order.strain): return "Research "+b.order.strain+" first."
	return delivery_problem(b.order)

func supply(i):
	if i>0: return mini(s.firms[i].get("staples",2147483647),s.firms[i].get("daily_supply",s.firms[i].grove*4))
	var total=0
	for q in t.minded_plants():
		if q.get("strain","") in ["","Gros Michel","Cavendish"]: total+=t.yield_next_day(q)
	for lot in t.Freight.forecast(t,t.trade.now()+1440,true):
		if lot.strain in ["","Gros Michel","Cavendish"]: total+=lot.n
	return total

func preference(o,i):
	return clampi(floori((supply(i)-765)/135.),0,4) if o.get("bulk",false) else 0

func delivery_problem(order):
	var demand=Markets.problem(t,order)
	if demand!="": return demand
	if order.get("bulk",false) and supply(0)<765: return "Need 765 staple crates/day (85%%) • producing %d"%supply(0)
	var issue=t.trade.berth_problem(order)
	if issue!="": return issue
	return t.trade.capacity_plan(order)[order.id].reason

func bid(b,delta):
	if charter: return
	if not b in state.deals or g.now()>=b.end: return
	if delta==0:
		if b.bids[0]==b.price: b.bids[0]=0
		elif bid_problem(b)=="": b.bids[0]=b.price
	else: b.price=clampi(int(b.price)+delta,1,int(b.limit))

func reputation(i):
	return clampi(int(t.trade.rep if i==0 else s.firms[i].orders),-4,10)

func better(b,i,j):
	if j<0: return true
	var ask=b.bids[i]-preference(b.order,i)
	var other=b.bids[j]-preference(b.order,j)
	if ask!=other: return ask<other
	return reputation(i)>reputation(j)

func can_bid(i,o):
	var f=s.firms[i]
	if f.cargo or f.get("cash",0)<0: return false
	if o.strain!="" and not g.Lab.known(f,o.strain): return false
	var cap=f.get("capacity",50)
	var output=supply(i)
	if o.get("bulk",false) and output<765: return false
	var days=maxi(0,int(o.ship_by-day))
	var held=f.get("storage",0)
	return cap>=o.get("daily",1) and mini(cap*days,held+output*days)>=o.crates

func tenders():
	if charter: return
	if g.co.clock.minute>=720 and g.co.clock.minute<1080: open_market(day)
	for b in state.deals.duplicate():
		for i in range(1,4):
			if g.now()<b.end-360+(i-1)*75 or b.bids[i]>0: continue
			var f=s.firms[i]
			if b.order.strain!="" and not g.Lab.known(f,b.order.strain): continue
			if not can_bid(i,b.order): continue
			var cut=randi_range(0,2)+int(i==1 and b.order.crates>=50)+int(i==2 and b.order.strain!="")+int(i==3 and b.order.crates==30)+int(i==3 and f.people>=30 and b.order.crates==50)
			b.bids[i]=maxi(3,int(b.limit)-cut)
		if g.now()<b.end: continue
		state.deals.erase(b)
		var o=b.order
		var winner=-1
		for i in 4:
			if i>0 and not can_bid(i,o): continue
			if b.bids[i]<=0 or Markets.problem(t,o)!="": continue
			if i==0 and delivery_problem(o)!="": continue
			if better(b,i,winner): winner=i
		var result="No eligible bids."
		if winner>=0:
			o.price=int(b.bids[winner])
			if winner==0:
				t.trade.offers.push_front(o)
				if not t.trade.accept(o.id):
					t.trade.offers.erase(o)
					push_error("Bid failed after berth check")
			else:
				if not Markets.reserve(t,o,winner): continue
				s.firms[winner].cargo.append({"inland":o.get("inland",""),"deadline":o.get("deadline",o.ship_by),"first_day":o.get("first_day",day),"booking":o.booking,"strain":o.get("strain",""),"bulk":o.get("bulk",false),"left":o.crates,"total":o.price*o.crates,"due":o.ship_by,"port":o.port,"daily":o.get("daily",0)})
			result="%s won at $%d each."%[g.firm(winner),o.price]
		if b.bids[0]>0 and winner!=0:
			var reason=t.trade.berth_problem(o)
			result+=" "+(reason if reason!="" else "Your bid was $%d. Reputation breaks price ties."%b.bids[0])
		state.award="%d crates • %s  %s"%[o.crates,o.city,result]
		news("BID RESULT",state.award)

func bid_rows():
	if charter: return []
	var rows=[]
	if policy()!="": rows.append({"band":policy(),"alert":true})
	for b in state.deals:
		var o=b.order
		var tr=t.trade
		var issue=bid_problem(b)
		if o.has("daily"): rows.append({"band":"5-day supply bid  •  %d each morning from Day %d  •  Miss one and lose the deal"%[o.daily,o.first_day]})
		rows.append({"band":"Competitive   /   %d × %s → %s   •   Closes %s"%[o.crates,o.strain if o.strain!="" else ("staples" if o.get("bulk",false) else "any fruit"),o.city,g.ui.when(b.end)]})
		rows.append({"headers":["Company","Price per crate","Reputation"],"rows":range(4).map(func(i):return [g.firm(i),"$%d"%b.bids[i] if b.bids[i]>0 else "No bid",str(reputation(i))])})
		if o.get("bulk",false): rows.append({"say":"900 Gros Michel or Cavendish daily × 5  •  Minimum 765/day  •  Supply %d/day discounts your bid score by $%d (max $4). Invoice pays quoted price."%[supply(0),preference(o,0)]})
		rows.append({"say":"$%d maximum • Lowest eligible price signs automatically at close. Reputation breaks ties, then you have priority."%b.limit})
		rows.append({"line":tr.requirement(o)+" • Ship by Day %d"%o.ship_by,"value":"Fits signed orders" if issue=="" else "Cannot bid"})
		if issue!="": rows.append({"say":issue,"color":Color("aa382c"),"bid_issue":o})
		if state.deals.size()>1: rows.append({"say":"Pending bids share the same stock. Each forecast counts signed orders only."})
		rows.append({"row":"Quote $%d per crate   •   $%d gross if delivered"%[b.price,b.price*o.crates],"buttons":[{"text":"− $1","do":bid.bind(b,-1)},{"text":"+ $1","do":bid.bind(b,1)},{"text":"Withdraw" if b.bids[0]==b.price else "Submit bid","off":issue if b.bids[0]!=b.price else "","do":bid.bind(b,0),"preview":["bid",o.id,o,b.price] if b.bids[0]!=b.price and issue=="" else []}]})
	if state.has("award"): rows.append({"say":"Last award   •   "+state.award})
	return rows


func toggle():
	state.show=not state.show

func charter_standings():
	var out=[{"band":"Race for the republic   /   25 points"},{"text":"Hide rival standings" if state.show else "Show rival standings","do":toggle}]
	if not state.show: return out
	var seats=range(4)
	seats.sort_custom(func(a,b):return count(a)>count(b) if count(a)!=count(b) else a<b)
	for i in seats:
		var title=g.firm(i)
		if i>0: title+="   •   "+Trade.LEADERS[i]+("   /   "+TACTICS[i] if daily_race() else "")
		out.append({"line":title,"value":"%d / 25"%count(i)})
		if i>0:
			var report=Trade.briefing(s.firms[i])
			if report: out.append({"say":report,"size":13})
	out.append({"say":"Every company earns the same 25 marks. First auction win earns one point." if daily_race() else "Trade → Informants reveals individual company reports. Rival points reflect alliances, specialists, fleets, paid orders, plantations and time."})
	for fruit in state.discoveries:
		out.append({"line":fruit,"value":"Discovered by "+g.firm(state.discoveries[fruit].owner)})
	return out

func standings():
	if charter: return charter_standings()
	var out=[{"band":"Race for the republic   /   Ranked by achievements"},{"text":"Hide rival standings" if state.show else "Show rival standings","do":toggle}]
	if state.show:
		var rows=[]
		for i in 4:
			var stats=metrics(i)
			rows.append([g.firm(i),str(count(i))+"/27",str(stats[0]),str(stats[15]),str(stats[3]),str(stats[10]),"$%d"%(t.money if i==0 else s.firms[i].cash)])
		rows.sort_custom(func(a,b):return int(a[1].get_slice("/",0))>int(b[1].get_slice("/",0)))
		out.append({"headers":["Company","Earned","People","Allies","Experts","Orders","Cash"],"rows":rows})
		for i in range(1,4):
			var f=s.firms[i]
			out.append({"line":g.firm(i)+"   •   "+STYLE[i],"value":"%d boats   •   $%d sales   •   %d varieties"%[f.boats,f.sales,f.tree.known.size()]})
		out.append({"band":"First discoveries   /   Open to all growers"})
		for fruit in state.discoveries:
			var row=state.discoveries[fruit]
			out.append({"line":fruit+"   •   "+g.firm(row.owner),"value":"Bidding opened" if row.issued else "Bidding Day %d"%maxi(3,row.due)})
	return out

func campaign():
	var out=[]
	var a=state.attempt
	if state.last!="": out.append({"say":state.last})
	if not a.is_empty():
		out.append({"band":g.firm(a.who)+"   /   Deadline "+g.ui.when(a.end),"alert":true})
		var left=ceili(maxf(0,a.end-g.now()))
		out.append({"line":"Time remaining","value":"%dh %02dm"%[left/60,left%60]})
		if state.has("rival_challenge"):
			var other=state.rival_challenge
			out.append({"line":g.firm(other.who)+"   •   %d/25"%count(other.who),"value":"Assault "+g.ui.when(other.end)})
		if a.who==0 and home_defense():
			out.append({"say":"Keep wages paid. Deliver an export and defeat the final assault at home."})
			out.append({"line":"Completed export","value":"Done" if a.exports else "L → Shipping"})
			out.append({"line":"Final defense","value":"Held" if a.gate else "Night %d"%int((a.end-1380)/DAY)})
		elif a.who==0:
			out.append({"say":"Keep wages paid. Land a completed export during the campaign and capture the northern palace gate in the last 24 hours. The $100,000 is spent even if you fail."})
			out.append({"line":"Completed export","value":"Done" if a.exports else "L → Shipping"})
			out.append({"line":"Presidential gate","value":"Secured" if a.gate else ("Red marker on M" if a.wave else "Opens "+g.ui.when(a.end-DAY))})
		elif charter:
			out.append({"say":"%s has %d points and needs 22 at the deadline. Launch your own campaign now to try to finish first."%[g.firm(a.who),count(a.who)]})
		else:
			out.append({"say":"Stop the takeover by completing two different actions before the deadline. Otherwise a solvent rival wins and you can keep playing."})
			for pair in [["Land a completed contract",a.exports>0],["Intercept a government wagon and claim its cargo",a.convoy],["Clear an army depot",a.camp],["Rally a partner village",a.council]]:
				out.append({"line":pair[0],"value":"✓ Done" if pair[1] else "Pending"})
			if not a.council: out.append({"text":"Rally partners   •   $700","off":"Need a partner and $700" if g.territories(0)<2 or t.money<700 else "","do":rally})
	out.append({"band":"Revolution   /   %d qualifying marks • 20 needed   •   $%d in treasury"%[count(0),t.money]})
	if charter:
		var report=finances(0)
		out.append({"line":"Business value / $1,000,000","value":"$%d"%report.value})
		out.append({"line":"Free cash / $100,000 • $%d reserved"%report.reserved,"value":"$%d"%report.cash})
		out.append({"say":"Business value includes free cash, assets and 75 times average daily operating profit over the last five complete days.","size":12})
		out.append({"say":"Earn 20 of 25 achievements, at least three in each group. Pay $100,000, deliver an export and hold the plaza on the final night. Failed attempts lose the fund." if home_defense() else "Earn 20 of 25 achievements, at least three in each group. Pay $100,000, deliver an export and secure the palace gate in the last day of your three-day campaign. Failed attempts lose the fund."})
		out.append({"say":"Active partner estates count toward trees. Only crates picked at home count toward the harvest goal. Each permanent mark grants 15 XP.","size":12})
	else:
		var report=finances(0)
		out.append({"line":"Company value / $1,000,000","value":"$%d"%report.value})
		out.append({"line":"Free cash / $100,000 • $%d reserved"%report.reserved,"value":"$%d"%report.cash})
		out.append({"line":"Productive assets at cost","value":"$%d"%report.assets})
		out.append({"line":"Operating profit • last five full days × 75","value":"$%.2f/day × 75"%report.average})
		out.append({"say":"Earn 20 permanent achievements, at least three in each original category. Keep three active partners with volunteers welcomed. Commit $100,000, deliver an export and storm the palace gate during the final day. Failure costs the fund and 72 hours before another attempt."})
	if not s.won and (a.is_empty() or (charter and a.who!=0)):
		out.append({"text":"Declare revolution   •   $100,000","note":barrier(),"off":barrier(),"do":confirm})
	var stats=metrics(0)
	for j in GROUPS.size():
		out.append({"band":"%s   /   %d of 5   •   %s"%[GROUPS[j],count(0,j),"Minimum met" if count(0,j)>=3 else "Need three"]})
		for k in range(j*5,j*5+5):
			out.append({"line":GOALS[k][0],"value":"✓ Earned   •   %d"%GOALS[k][1] if k in state.marks[0] else "%d / %d"%[stats[k],GOALS[k][1]]})
	if charter: return out
	out.append({"band":"Industrial marks • up to two count toward 20"})
	for k in range(25,30):
		out.append({"line":GOALS[k][0],"value":"Earned" if k in state.marks[0] else "%d / %d"%[stats[k],GOALS[k][1]]})
	return out

func confirm():
	if barrier()!="": return
	g.co.main.story.card.open(func():return {"title":"Declare independence?","who":"THE REVOLUTION FUND","text":"Commit $100,000. Before dawn after the third watch, cover payroll, complete an export and hold the plaza on the final night. Failure costs the fund and delays a retry by three days." if home_defense() else "Spend $100,000 now. Within 72 hours, complete an export, cover payroll and capture the palace gate. Failure forfeits your fund and blocks a retry for 72 hours.","items":[{"text":"Commit $100,000 and declare","do":commit}],"close":"Keep preparing"})

func commit():
	g.co.main.story.card.close()
	launch(0)


# Agents set out before the daily specialist discovery and before a village's first rival visit.
func send_scout(key,i,arrival,person=""):
	if home_defense(): return
	if not state.has("scouts"): state.scouts=[]
	if state.scouts.any(func(q):return q.key==key): return
	var dest=g.place(key)
	var start=g.Road.branch(clampf(dest.x-100*signf(dest.x+1),-210,210),g.Road.FORKS.min() if dest.y< -450 else (-385 if dest.y< -345 else -300))
	state.scouts.append({"key":key,"firm":i,"start":g.now(),"end":arrival,"x":start.x,"z":start.y,"person":person})
	news("SCOUT SIGHTED",g.firm(i)+" is approaching "+("a council" if person=="" else person)+". Check M. Arrive before "+g.ui.when(arrival)+" for first discovery.")

func scout_point(q):
	var ratio=clampf(float(g.co.now()-q.start)/maxf(1,q.end-q.start),0,1)
	return Vector2(q.x,q.z).lerp(g.place(int(q.key)),ratio)

func patrols():
	for q in state.get("scouts",[]).duplicate():
		var village=q.person==""
		var v=s.villages[int(q.key)-3] if village else {}
		var h={} if village else g.at_post(g.post_index(int(q.key)))
		var beaten=v.seen[0] or v.owner!=-1 if village else h.get("name","")!=q.person
		if not beaten and g.now()<q.end: continue
		if not beaten:
			if village: g.find_village(v,int(q.firm))
			else: g.discover(h,int(q.firm))
		state.scouts.erase(q)
