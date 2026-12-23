extends RefCounted

# Stored in the league save. All deadlines use the company clock (day one starts at 1440).
const DAY=1440
const FUND=5000
const REQUIRED=20
const GROUPS=["Village development","Military strength","Economic prowess","Company expansion","Agriculture"]
var GOALS=[
	["Citizens",15],["Citizens",30],["Happiness",50],["Specialists",4],["Citizens",50],
	["Soldiers defeated",100],["Army camps cleared",5],["Bandit camps cleared",10],["Garrison attacks repelled",5],["Soldiers defeated by guards or auto turrets",300],
	["Contracts delivered",10],["Competitive orders delivered",5],["Cumulative net profit ($)",5000],["Boats",6],["Best full day profit ($)",1000],
	["Partner villages",1],["Partner villages",2],["Partner villages",3],["Partner villages",4],["Partner villages",5],
	["Planted trees",16],["Planted trees",32],["Crates grown",1000],["Varieties researched",6],["All varieties researched",preload("res://scripts/town/lab_tree.gd").VARIETIES.size()-1]]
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
	if day>=3 and state.day==-1: trade_day(day)

func news(title,body):
	g.print_news(body)
	g.co.main.story.wire.notice(title,body)

func metrics(i):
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
	var profit=0
	var best=0
	if mine:
		var totals={}
		for line in t.ledger:
			profit+=int(line.amount)
			if line.day<day: totals[line.day]=totals.get(line.day,0)+int(line.amount)
		for amount in totals.values(): best=maxi(best,amount)
	return [citizens,citizens,levels[4][1] if mine else f.happy,staff,citizens,
		kos,t.civic.get("Army_cleared",0) if mine else f.army,t.civic.get("Bandits_cleared",0) if mine else f.bandits,
		s.get("garrisons",0) if mine else f.nights,s.get("guard_kos",0) if mine else f.guard_kos,
		orders,t.trade.contracts.filter(func(o):return o.get("competitive",false) and o.state=="done").size() if mine else f.wins,
		profit if mine else f.profit,t.trade.boats() if mine else f.boats,best if mine else f.best,
		n,n,n,n,n,trees,trees,t.crates_grown() if mine else f.grown,bred,bred]

func count(i,group=-1):
	if group<0: return state.marks[i].size()
	return state.marks[i].filter(func(k):return int(k)/5==group).size()

func eligible(i):
	if count(i)<REQUIRED: return false
	for j in 5:
		if count(i,j)<3: return false
	return true

func record(i):
	var was=eligible(i)
	var stats=metrics(i)
	var gained=[]
	for j in GOALS.size():
		if stats[j]>=GOALS[j][1] and not j in state.marks[i]:
			state.marks[i].append(j)
			gained.append("%s • %d"%GOALS[j])
	if i==0 and not gained.is_empty():
		g.co.main.hud.toast("Achievement %d/25   •   "%count(0)+", ".join(gained))
	if not was and eligible(i): news("REVOLUTION WATCH",g.firm(i)+" has the achievements to declare. The campaign costs $5,000.")

func pressure():
	if not g or not g.active or not s.has("race") or s.won: return 0
	return mini(4,int(count(0)/5))

func barrier():
	if s.won: return "The campaign is over."
	if not state.attempt.is_empty(): return "A revolution is underway."
	if not eligible(0): return "Earn 20 achievements with at least three in each category."
	if t.civic.get("sharing",0)<3: return "Restore three active partner villages."
	if g.now()<state.retry[0]: return "Regroup until "+g.ui.when(state.retry[0])
	if g.co.world.raid.active or g.co.front.lost: return "Finish your defense."
	if s.back>0 or g.co.s.owed>0 or t.owed>0 or g.co.s.strike: return "Clear payroll arrears first."
	if t.money<FUND+g.due()+t.wages_due()+g.co.payroll_due(): return "Save $5,000 beyond payroll."
	return ""

func launch(i):
	if s.won or not state.attempt.is_empty() or not eligible(i) or state.retry[i]>g.now(): return
	if i==0:
		if barrier()!="" or not g.spend(FUND,"Revolution fund"): return
	else:
		if g.territories(i)<4 or s.firms[i].cash<FUND+g.upkeep(i): return
		s.firms[i].cash-=FUND
		s.firms[i].profit-=FUND
	state.attempt={"who":i,"end":g.now()+3*DAY,"exports":0,"convoy":false,"council":false,"camp":false,"gate":false,"wave":false}
	news("REVOLUTION DECLARED",g.firm(i)+" committed $5,000. Open L → Revolution. "+("Deliver a contract and capture the palace gate in the final 24 hours." if i==0 else "Complete two challenges in 72 hours to stop them."))

func response():
	var a=state.attempt
	return int(a.exports>=1)+int(a.convoy)+int(a.council)+int(a.camp)

func rally():
	var a=state.attempt
	if a.is_empty() or a.who==0 or a.council or g.territories(0)<2: return
	if g.spend(350,"Council opposition campaign"): a.council=true

func action(key):
	if state.attempt.is_empty(): return
	var a=state.attempt
	if key=="exports": a.exports+=1
	else: a[key]=true
	if a.who!=0 and response()>=2: finish(false)
	elif a.who!=0: g.co.main.hud.toast("Opposition   •   %d / 2 actions"%response())

func finish(success):
	var i=int(state.attempt.who)
	var attempt=state.attempt
	state.attempt={}
	if i==0: world.close_gate()
	if not success:
		state.retry[i]=g.now()+5*DAY
		state.next_challenge=g.now()+2*DAY
		var why="Two opposition challenges succeeded." if s.firms[i].cash>=0 else "The challenger ran out of cash."
		if i==0:
			why="The gate held." if not attempt.gate else ("No contract landed." if attempt.exports==0 else "The settlement fell or wages went unpaid.")
		state.last=g.firm(i)+" failed. "+why+" The $5,000 is lost. Five days to regroup."
		news("REVOLUTION FAILED",state.last)
		return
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
			main.story.card.open(func():return {"title":"Independence!" if state.winner==0 else "A rival takes power","who":"THE PLATANERA GAZETTE","text":state.last+"\n\nYour company earned %d of 25 achievements. Government raids have ended."%count(0),"items":[],"close":"Continue in free play"})
		return
	var a=state.attempt
	if not a.is_empty():
		if g.now()>=a.end:
			if a.who==0: finish(a.gate and a.exports>0 and not g.co.front.lost and t.owed==0 and s.back==0)
			else: finish(response()<2 and s.firms[a.who].cash>=0)
			return
		if a.who==0 and not a.wave and g.now()>=a.end-DAY:
			a.wave=true
			world.open_gate()
			news("PALACE GATE","Final day! Follow the red palace marker on M. Knock out the guard before the deadline.")
	if state.get("checked",-1)==int(g.now()/15): return
	state.checked=int(g.now()/15)
	record(0)
	var ready=[]
	for i in range(1,4):
		record(i)
		if eligible(i) and s.firms[i].cash>=FUND+g.upkeep(i) and g.now()>=state.get("next_challenge",0) and g.now()>=state.retry[i] and state.attempt.is_empty(): ready.append(i)
	if not ready.is_empty(): launch(ready.pick_random())


func discovered(fruit,i,d):
	if fruit=="" or state.discoveries.has(fruit): return
	state.discoveries[fruit]={"owner":i,"due":d+1,"issued":false}
	news("FIRST HARVEST",g.firm(i)+" bred "+fruit+". Buyers open bidding tomorrow. Any grower can compete.")

func morning(d):
	if state.get("simulated",-1)==d: return
	state.simulated=d
	for i in range(1,4):
		var f=s.firms[i]
		var partners=g.territories(i)-1
		# Growers and hulls limit both ordinary sales and outstanding tenders.
		var perks=g.benefits(i)
		var rate=1.+t.productivity_for(f.happy-f.people)/100.
		var grown=floori(f.grove*5*rate)
		var crates=mini(grown+2*int("fruit" in perks),int(f.boats)*((23 if "port" in perks else 20)+int(f.people>=40)))
		f.grown+=grown
		var gross=0
		for load in f.cargo.duplicate():
			if load.due<d:
				f.cargo.erase(load)
				continue
			if t.trade.embargo(load,(d-1)*DAY+600):
				if load.get("daily",0)>0: f.cargo.erase(load)
				continue
			var shipped=mini(crates,int(load.get("daily",0)) if load.get("daily",0)>0 else int(load.left))
			crates-=shipped
			load.left-=shipped
			if shipped<load.get("daily",0):
				f.cargo.erase(load)
				continue
			if load.left==0:
				gross+=load.total
				f.orders+=1
				f.wins+=1
				f.cargo.erase(load)
			elif load.due<=d: f.cargo.erase(load)
		gross+=crates*4
		if crates>=15: f.orders+=1
		var change=gross-ceili(gross*.03*partners)-g.upkeep(i)-int(f.people)-10
		if t.trade.tax(d)>0: change-=roundi(gross*.1)
		f.sales+=gross
		f.income=gross
		f.cash+=change
		var defended=randi_range(5,9)+int(i==1)*3+int(f.people>=40)*2
		f.guard_kos+=defended
		f.kos+=defended+randi_range(2,5)
		f.happy=clampi(int(f.happy)+(2 if f.cash>0 else -8),15,95)
		var costs=0
		if f.cash>=170+g.upkeep(i) and f.boats<6 and f.boats*20<=f.grove*5:
			f.boats+=1
			costs+=128 if "shipyard" in perks else 150
		if f.cash>costs+70 and f.grove<32 and (f.grove*5<f.boats*20 or f.boats==6):
			f.grove+=2
			costs+=40
		if f.cash>costs+60 and f.boats>1:
			f.people=mini(55,f.people+1+int(i==3))
			f.defense+=1+int(i==1)
			costs+=15
			if d>=6 and d%3==0: f.nights+=1
			if randf()<(.48 if i==1 else .38): f.bandits+=1
			if randf()<(.28 if i==1 else .2): f.army+=1
			if d%2==0: f.jobs+=1
			var fruit=g.Lab.advance(f,roundi(([0,7,10,7][i]+g.rival_botany(i)+3*int("lab" in perks))*rate))
			discovered(fruit,i,d)
		f.cash-=costs
		f.profit+=change-costs
		f.best=maxi(f.best,change-costs)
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
	if state.get("market_day",-1)==d: return
	state.market_day=d
	if d>=3 and (d%2==1 or not state.has("first_bid")):
		state.first_bid=true
		invite("",20 if d==3 else (50 if d%4==3 else 30),d)
	if d>=4 and d%5==4: invite("",40,d)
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
	var tr=t.trade
	var cap=(6 if n in [20,50] else 9) if fruit=="" else tr.fruit_limit(fruit)
	var port=tr.port("havana" if n in [20,50] or fruit!="" else "miami")
	var o=tr._offer_from(port,"Growers’ Exchange",n,cap,0.)
	o.price=cap
	o.strain=fruit
	o.bonus=0
	o.competitive=true
	o.award_time=(d-1)*DAY+1080
	o.expires=(d-1)*DAY+1081
	tr.set_ship_by(o,d+5)
	if n==40 and fruit=="":
		o.daily=8
		o.first_day=d+1
		o.buyer="Miami Hotel Association"
	var b={"order":o,"end":d*DAY+1080,"limit":cap,"price":cap,"bids":[0,0,0,0]}
	state.deals.append(b)
	news("CALL FOR BIDS",("8/day × 5 days • " if o.has("daily") else "")+"%d crates of %s • up to $%d each. L → Shipping before 6 pm today."%[n,fruit if fruit!="" else "any variety",cap])

func bid_problem(b):
	if g.now()>=b.end: return "Closed"
	if b.order.strain!="" and not g.Lab.known(s,b.order.strain): return "Research "+b.order.strain+" first."
	return delivery_problem(b.order)

func delivery_problem(order):
	var issue=t.trade.berth_problem(order)
	if issue!="": return issue
	return t.trade.capacity_plan(order)[order.id].reason

func bid(b,delta):
	if not b in state.deals or g.now()>=b.end: return
	if delta==0:
		if b.bids[0]==b.price: b.bids[0]=0
		elif bid_problem(b)=="": b.bids[0]=b.price
	else: b.price=clampi(int(b.price)+delta,1,int(b.limit))

func reputation(i):
	return clampi(int(t.trade.rep if i==0 else s.firms[i].orders),-4,10)

func better(b,i,j):
	if j<0 or b.bids[i]!=b.bids[j]: return j<0 or b.bids[i]<b.bids[j]
	return reputation(i)>reputation(j)

func tenders():
	if g.co.clock.minute>=720 and g.co.clock.minute<1080: open_market(day)
	for b in state.deals.duplicate():
		for i in range(1,4):
			if g.now()<b.end-360+(i-1)*75 or b.bids[i]>0: continue
			var f=s.firms[i]
			if b.order.strain!="" and not g.Lab.known(f,b.order.strain): continue
			if not f.cargo.is_empty() or f.boats*20*(b.order.ship_by-day)<b.order.crates: continue
			var cut=randi_range(0,2)+int(i==1 and b.order.crates>=50)+int(i==2 and b.order.strain!="")+int(i==3 and b.order.crates==30)+int(i==3 and f.people>=30 and b.order.crates==50)
			b.bids[i]=maxi(3,int(b.limit)-cut)
		if g.now()<b.end: continue
		state.deals.erase(b)
		var o=b.order
		var winner=-1
		for i in 4:
			if i>0 and not s.firms[i].cargo.is_empty(): continue
			if b.bids[i]<=0: continue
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
				s.firms[winner].cargo.append({"left":o.crates,"total":o.price*o.crates,"due":o.ship_by,"port":o.port,"daily":o.get("daily",0)})
			result="%s won at $%d each."%[g.firm(winner),o.price]
		if b.bids[0]>0 and winner!=0:
			var reason=t.trade.berth_problem(o)
			result+=" "+(reason if reason!="" else "Your bid was $%d. Reputation breaks price ties."%b.bids[0])
		state.award="%d crates • %s  %s"%[o.crates,o.city,result]
		news("BID RESULT",state.award)

func bid_rows():
	var rows=[]
	if policy()!="": rows.append({"band":policy(),"alert":true})
	for b in state.deals:
		var o=b.order
		var tr=t.trade
		var issue=bid_problem(b)
		if o.has("daily"): rows.append({"band":"5-day supply bid  •  8 each morning from Day %d  •  Miss one and lose the deal"%o.first_day})
		rows.append({"band":"Competitive   /   %d × %s → %s   •   Closes %s"%[o.crates,o.strain if o.strain!="" else "any fruit",o.city,g.ui.when(b.end)]})
		rows.append({"headers":["Company","Price per crate","Reputation"],"rows":range(4).map(func(i):return [g.firm(i),"$%d"%b.bids[i] if b.bids[i]>0 else "No bid",str(reputation(i))])})
		rows.append({"say":"$%d maximum • Lowest eligible price signs automatically at close. Reputation breaks ties, then you have priority."%b.limit})
		rows.append({"line":tr.requirement(o)+" • Ship by Day %d"%o.ship_by,"value":"Fits signed orders" if issue=="" else "Cannot bid"})
		if issue!="": rows.append({"say":issue,"color":Color("aa382c")})
		if state.deals.size()>1: rows.append({"say":"Pending bids share the same stock. Each forecast counts signed orders only."})
		rows.append({"row":"Quote $%d per crate   •   $%d gross if delivered"%[b.price,b.price*o.crates],"buttons":[{"text":"− $1","do":bid.bind(b,-1)},{"text":"+ $1","do":bid.bind(b,1)},{"text":"Withdraw" if b.bids[0]==b.price else "Submit bid","off":issue if b.bids[0]!=b.price else "","do":bid.bind(b,0)}]})
	if state.has("award"): rows.append({"say":"Last award   •   "+state.award})
	return rows


func toggle():
	state.show=not state.show

func standings():
	var out=[{"band":"Race for the republic   /   Ranked by achievements"},{"text":"Hide rival standings" if state.show else "Show rival standings","do":toggle}]
	if state.show:
		var rows=[]
		for i in 4:
			var stats=metrics(i)
			rows.append([g.firm(i),str(count(i))+"/25",str(stats[0]),str(stats[15]),str(stats[3]),str(stats[10]),"$%d"%(t.money if i==0 else s.firms[i].cash)])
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
		if a.who==0:
			out.append({"say":"Keep wages paid. Land a completed export during the campaign and capture the northern palace gate in the last 24 hours. The $5,000 is spent even if you fail."})
			out.append({"line":"Completed export","value":"Done" if a.exports else "L → Shipping"})
			out.append({"line":"Presidential gate","value":"Secured" if a.gate else ("Red marker on M" if a.wave else "Opens "+g.ui.when(a.end-DAY))})
		else:
			out.append({"say":"Stop the takeover by completing two different actions before the deadline. Otherwise a solvent rival wins and you can keep playing."})
			for pair in [["Land a completed contract",a.exports>0],["Intercept a government wagon and claim its cargo",a.convoy],["Clear an army depot",a.camp],["Rally a partner village",a.council]]:
				out.append({"line":pair[0],"value":"✓ Done" if pair[1] else "Pending"})
			if not a.council: out.append({"text":"Rally partners   •   $350","off":"Need a partner and $350" if g.territories(0)<2 or t.money<350 else "","do":rally})
	out.append({"band":"Revolution   /   %d of 25 achieved   •   $%d in treasury"%[count(0),t.money]})
	out.append({"say":"Earn 20 permanent achievements, at least three in every category. Keep three active partners with volunteers welcomed. Commit $5,000, deliver an export and storm the palace gate during the final day. Failure costs the fund and five days before another attempt."})
	if not s.won and a.is_empty():
		out.append({"text":"Declare revolution   •   $5,000","note":barrier(),"off":barrier(),"do":confirm})
	var stats=metrics(0)
	for j in GROUPS.size():
		out.append({"band":"%s   /   %d of 5   •   %s"%[GROUPS[j],count(0,j),"Minimum met" if count(0,j)>=3 else "Need three"]})
		for k in range(j*5,j*5+5):
			out.append({"line":GOALS[k][0],"value":"✓ Earned   •   %d"%GOALS[k][1] if k in state.marks[0] else "%d / %d"%[stats[k],GOALS[k][1]]})
	return out

func confirm():
	if barrier()!="": return
	g.co.main.story.card.open(func():return {"title":"Declare independence?","who":"THE REVOLUTION FUND","text":"Spend $5,000 now. Within 72 hours, complete an export, cover payroll and capture the palace gate. Failure forfeits your fund and blocks a retry for five days.","items":[{"text":"Commit $5,000 and declare","do":commit}],"close":"Keep preparing"})

func commit():
	g.co.main.story.card.close()
	launch(0)


# Agents set out before the daily specialist discovery and before a village's first rival visit.
func send_scout(key,i,arrival,person=""):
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
