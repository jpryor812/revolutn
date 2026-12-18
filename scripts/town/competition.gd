extends Node
## All clocks are game minutes. The company save owns the persistent state.
const Road=preload("res://scripts/world/north_road.gd")
const Art=preload("res://scripts/town/town_art.gd")
const Lab=preload("res://scripts/town/lab_tree.gd")
const VL=preload("res://scripts/world/village_layout.gd")
const DAY=1440
const RIVALS=["Imperial Fruit","El Dorado","Paradise Produce"]
const ROLES={
	"Recruiter":["+1 radio reach with a staffed station","Lola Díaz","Ariel León","Mari Sol"],
	"Mercenary":["Guard mentor • capital guards gain one effective level","Esteban Bigote","Inés Bravo","Rafa Cruz"],
	"Botanist":["+12 lab research points every morning","Flora Pardo","Alba Flores","Tito Palma"],
	"Shipper":["+1 crate per capital shipper trip • every voyage a day shorter","Marina Vela","Pepe Porto","Ana Río"],
	"Agronomist":["+2 trees per capital farmer","Paco Verde","Rosa Luz","Joel Sol"],
	"Engineer":["+4 crates per export sailing","Clara Rueda","Carlos Soto","Yara Vega"],
	"Doctor":["Capital workers recover 25% faster","Elena Mora","Isaac Peña","Pilar Lima"],
	"Accountant":["$2 extra per galley sale • new contracts pay 10% more","Luis Plata","Dora Costa","René Mar"],
	"Architect":["$4 less per new village improvement","Arturo Casa","Nina Puente","Leo Torres"],
	"Scientist":["+8 lab research points every morning","Eva Luna","Otto Rojo","Vera Paz"],
	"Chef":["$3 extra per rare crate delivered","Coco Gil","Marta Dulce","Pablo Sal"]}
const TRAITS=["Villages","Fewer than 4 villages","Happy citizens","Completed orders","Active orders","Villages found","Soldiers down","Rare strains"]
# Fixed per recruit, in tenths of a point.
const RATES=[[30,40,50,60],[30,40,50,60],[10,15,20],[10,15,20],[20,30,40,50],[30,40,50],[1,2],[40,50,60,70,80]]
const ACTIONS=[["Letter",2,4],["Phone call",5,8],["Gift basket",10,14],["Statue",25,25],["Private hut",50,35]]
const WORKS=[["Pump",14,14],["Tower",22,22],["School",30,29]]
## Villages have no vote: whoever first earns this much favor wins them over. Nobody is told
## when a rival finds a village, so the race is quiet.
const WIN_FAVOR:=150
const PROTECT_FAVOR:=20
const PROTECT_COST:=2   # dollars a day for the guards you promise
## Your way in: pay the village, then beat off the troops the General sends to punish it.
## The first costs $50 and each one after half as much again ($75, $113...).
const VILLAGE_PRICE:=50
const MUSTER_MINUTES:=60.     # how long after paying the troops arrive
var _fights:Dictionary={}     # village index -> the soldiers sent against it (not saved)

func village_price() -> int:
	var taken:int=s.villages.filter(func(v): return v.owner==0 or (v.owner==-1 and v.get("paid",false))).size()
	return roundi(VILLAGE_PRICE*pow(1.5,taken))

func buy_village(v:Dictionary) -> bool:
	if not open(v) or not v.seen[0] or v.get("paid",false): return false
	var price:=village_price()
	if not spend(price,"Village • "+v.name): return false
	v.paid=price
	v.defense_at=now()+MUSTER_MINUTES
	print_news("You paid %s $%d. The General is sending troops to punish them: be there by %s."%[v.name,price,ui.when(v.defense_at)],true)
	refresh()
	return true

func defending(k:int) -> Array:
	return _fights.get(k,[]).filter(func(a): return is_instance_valid(a) and a.is_alive())

## Each tick: start the punishment raid when it's due, then win (all down) or lose (you're down,
## or you left them to it for four hours). Losing keeps your payment; they come back tomorrow.
func _village_fights() -> void:
	for k in s.villages.size():
		var v:Dictionary=s.villages[k]
		if v.owner!=-1 or not v.get("paid",false): continue
		if not _fights.has(k):
			if now()<float(v.defense_at): continue
			var at:Vector2=place(3+k)
			var n:int=3+2*s.villages.filter(func(x): return x.owner==0).size()
			_fights[k]=co.world.raid.director.start_party(n,co.scene.point(at+Vector2(0,-45)),[],co.scene.point(at))
			v.fight_started=now()
			print_news("Troops are attacking %s. Defend them!"%v.name,true)
			continue
		var left:=defending(k)
		if left.is_empty():
			_fights.erase(k)
			v.owner=0
			v.hired=co.clock.day
			v.bids[0]=0
			v.built.append_array(v.pledged)
			v.pledged=[]
			v.reserve=0
			print_news("%s is yours! The troops are beaten. Exports start at dawn."%v.name,true)
			refresh()
		elif co.main.survivor.dead or now()-float(v.get("fight_started",now()))>240.:
			for a in left: co.world.raid.director.despawn(a)
			_fights.erase(k)
			v.defense_at=now()+1440.
			print_news("The troops drove you off from %s. They'll be back tomorrow at the same time."%v.name,true)
const FRUIT=["Blue Java","Purple Majesty","Golden Emperor"]
const VILLAGES=["Santa Esperanza","Las Brisas"]
const POSTS=["South bend","The pass","North bend"]
const Z=[-238.,-305.,-413.,-277.,-371.]
var co:Node
var t:RefCounted
var ui:=preload("res://scripts/town/competition_cards.gd").new()
var s:Dictionary:
	get:return co.s.league
var markers:Array=[]
var labels:Array=[]
var displays:Array=[]
var huts:Array=[]
var last_tick:=-1
var active:bool:
	get:return co.s.invited and co.s.has("league") and s.start>=0
var won:bool:
	get:return co.s.has("league") and s.won

func setup(owner_company:Node) -> void:
	co=owner_company
	t=co.home
	ui.game=self
	co.clock.advanced.connect(tick)
	co.main.day.payday.connect(payday)
	co.main.day.morning.connect(morning)
	t.trade.news.connect(trade_event)
	co.world.raid.over.connect(raid_event)
	restore()

func restore() -> void:
	last_tick=-1
	ui.reset()
	if not co.s.has("league"):
		co.s.league={"start":-1,"won":false,"news":[],"heroes":[],"villages":[],"firms":[],"patents":[],"lab":-1,"funded":false,"strain":"","tender":{},"back":0,"orders":0,"record":0,"kos":0,"sales":0,"paid":-1,"round":0}
	if co.s.invited and not active: launch()
	for h in s.heroes:
		profile(h)
	_fights.clear()
	for v in s.villages:
		for key in ["built","pledged"]: v[key]=v[key].map(func(k):return int(k))
		if v.get("paid",false) and v.owner==-1: v.defense_at=maxf(float(v.get("defense_at",0)),now()+30.)   # a fight in progress restarts shortly
	for j in s.news.size():
		var line:String=s.news[j]
		if " signs " in line and " for $" in line: s.news[j]=line.split(" for $")[0]+"."
	refresh()

func ledger_loaded() -> void:
	# Older Chapter 2 saves retain completed orders in the trading ledger.
	if s.orders==0:
		for contract in t.trade.contracts:
			if contract.state=="done":
				s.orders+=1
				s.record=maxi(int(s.record),int(contract.paid))
				s.sales+=int(contract.paid)
	refresh()

func now() -> int:
	return floori(co.now())

func firm(i:int) -> String:
	return str(t.civic.company) if i==0 else RIVALS[i-1]

func print_news(line:String,notify:=false) -> void:
	s.news.push_front("Day %d   •   "%co.clock.day+line)
	if co.main.updates: co.main.updates.post(line)
	if s.news.size()>60: s.news.pop_back()
	if notify: co.note(line)

func launch() -> void:
	if active or not co.s.invited: return
	s.start=now()
	for i in 4:
		s.firms.append({"cash":[0,135,100,95][i],"happy":[0,64,48,80][i],"kos":0,"orders":0,"record":0,"earn":0})
	var pool:=[]
	var first:=[]
	for role in ROLES:
		for number in randi_range(1,3):
			var prefs:=[]
			while prefs.size()<3:
				var k:=randi_range(0,TRAITS.size()-1)
				if k in prefs or (k<2 and 1-k in prefs): continue
				prefs.append(k)
			var h:={"role":role,"name":ROLES[role][number+1],"rate":randi_range(4,9),"traits":prefs,"found":-1,"by":-1,"owner":-1,"bids":[0,0,0,0],"points":[0,0,0,0],"acts":[-1,-1,-1,-1],"spent":0,"hired":-1,"gift":""}
			if number==0 and role in ["Mercenary","Botanist","Shipper"]: first.append(h)
			else: pool.append(h)
	pool.shuffle()
	s.heroes=first+pool
	for h in s.heroes: profile(h)
	for i in 2:
		s.villages.append({"name":VILLAGES[i],"found":-1,"seen":[false,false,false,false],"owner":-1,"bids":[0,0,0,0],"built":[],"pledged":[],"aid":[0,0,0,0],"ai_day":[-1,-1,-1,-1],"reserve":0,"hired":-1})
	for name in FRUIT:
		s.patents.append({"name":name,"progress":[0,0,0,0],"owner":-1,"until":0,"last":-1})
	if TENDERS: new_tender()
	print_news("Three rivals arrive. Visit gold recruiting posts on the north road before their scouts.",true)
	refresh()

func count_role(role:String,i:=0) -> int:
	if not active or (i==0 and s.back>0): return 0
	var n:=0
	for h in s.heroes:
		if h.owner==i and h.role==role: n+=1
	return n

func territories(i:int) -> int:
	var n:=1
	if i==0 and co.s.signed and not co.front.occupied: n+=1
	for v in s.villages:
		if v.owner==i: n+=1
	return n

func profile(h:Dictionary) -> void:
	if h.has("used"):
		# JSON decodes numbers as floats. Array.has compares typed IDs.
		for i in 4: h.used[i]=h.used[i].map(func(k):return int(k))
		return
	h.used=[[],[],[],[]]
	# Legacy auctions saved only the player's most recent action.
	for k in ACTIONS.size():
		if h.gift==ACTIONS[k][0]: h.used[0].append(k)
	h.rates=[]
	for k in TRAITS.size():
		var options:Array=RATES[k]
		h.rates.append(options[absi(hash(h.name+TRAITS[k]))%options.size()])

func units(i:int,k:int) -> int:
	var f:Dictionary=s.firms[i]
	match k:
		0: return territories(i)
		1: return maxi(0,4-territories(i))
		2:
			if i!=0: return roundi((6+3*(territories(i)-1))*float(f.happy)/100.)
			var happy:=roundi(t.present().size()*float(t.happiness())/100.)
			if co.s.signed and not co.front.occupied: happy+=roundi(co.north.present().size()*float(co.s.happy)/100.)
			for v in s.villages:
				if v.owner==0 and s.back==0: happy+=3
			return happy
		3: return int(s.orders if i==0 else f.orders)
		4: return t.trade.open_contracts().size() if i==0 else int(f.get("delivery",0)>now())
		5: return int(co.s.discovered if i==0 else true)+s.villages.filter(func(v):return v.seen[i]).size()
		6: return int(s.kos if i==0 else f.kos)
		7: return s.patents.filter(func(p):return p.progress[i]>=100).size()
	return 0

func round_for(h:Dictionary) -> int:
	return (now()-int(h.found))/DAY

func open(h:Dictionary) -> bool:
	if h.has("seen"): return h.found>=0 and h.owner==-1   # villages: open until someone wins them
	return h.found>=0 and h.owner==-1 and round_for(h)<5

func discover(h:Dictionary,i:int) -> void:
	if h.found>=0: return
	h.found=now()
	h.by=i
	rival_bids(h)
	print_news("%s found %s. Public bids open for five days."%[firm(i),h.name],true)
	refresh()

func score(h:Dictionary,i:int) -> float:
	if h.bids[i]<=0: return 0.
	var tenths:=15*int(h.bids[i])+10*int(h.points[i])+(75 if i==h.by else 0)
	for k in h.traits: tenths+=units(i,k)*int(h.rates[k])
	return tenths/10.+(3*int(co.home.civic.get("skills",{}).get("Recruiting",0)) if i==0 else 0)

func offer(h:Dictionary,delta:int) -> void:
	if open(h): h.bids[0]=clampi(int(h.bids[0])+delta,0,99)

func spend(amount:int,label:String) -> bool:
	if amount<0 or t.money<amount: return false
	t.book(-amount,"civic",label)
	return true

func action(h:Dictionary,index:int,i:=0) -> void:
	if not open(h) or h.acts[i]==round_for(h) or index in h.used[i]: return
	var a:Array=ACTIONS[index]
	if i==0:
		if not spend(a[1],a[0]+" for "+h.name): return
		h.spent+=a[1]
		h.gift=a[0]
	else:
		if s.firms[i].cash<a[1]: return
		s.firms[i].cash-=a[1]
	h.used[i].append(index)
	h.points[i]+=a[2]
	h.acts[i]=round_for(h)

func buyout(h:Dictionary) -> int:
	return int(h.rate)*15

func sign_now(h:Dictionary) -> void:
	if h.found!= -1 or not co.near(place(s.heroes.find(h)%3),6.) or not spend(buyout(h),"Exclusive signing • "+h.name): return
	h.found=now()
	h.by=0
	h.bids[0]=ceili(1.5*h.rate)
	hire(h,0)

func hire(h:Dictionary,i:int) -> void:
	h.owner=i
	h.hired=co.clock.day
	print_news("%s signs %s."%[firm(i),h.name],true)
	refresh()

func settle_hero(h:Dictionary) -> void:
	var best:int=h.by
	for i in 4:
		if score(h,i)>score(h,best): best=i
	if score(h,best)>0: hire(h,best)
	else:
		h.owner=-2
		print_news(h.name+" retires without an offer.")

func find_village(v:Dictionary,i:int) -> void:
	if v.owner!=-1 or v.seen[i]: return
	if v.found<0: v.found=now()
	if not open(v): return
	v.seen[i]=true
	if i==0: print_news("You found %s. Win its favor with jobs, repairs and protection before a rival does."%v.name,true)

func village_bid(v:Dictionary,delta:int) -> void:
	if open(v) and v.seen[0]: v.bids[0]=clampi(int(v.bids[0])+delta,0,12)

func cost(k:int) -> int:
	return maxi(1,int(WORKS[k][1])-4*count_role("Architect"))

func project(v:Dictionary,k:int,pledge:bool) -> void:
	if not (open(v) or v.owner==0) or not v.seen[0] or k in v.built or k in v.pledged: return
	if not pledge and not co.near(place(3+s.villages.find(v)),6.): return
	var price:=cost(k)
	if not spend(price,("Deposit • " if pledge else "Built • ")+WORKS[k][0]): return
	if pledge:
		v.pledged.append(k)
		v.reserve+=price
	else:
		v.built.append(k)
		v.aid[0]+=WORKS[k][2]
		refresh()

func protects(v:Dictionary,i:int) -> bool:
	return bool(v.get("protect",[false,false,false,false])[i])

func protect(v:Dictionary,on:bool) -> void:
	if not open(v) or not v.seen[0]: return
	if not v.has("protect"): v.protect=[false,false,false,false]
	v.protect[0]=on
	refresh()

func favor(v:Dictionary,i:int) -> int:
	if not v.seen[i] or v.bids[i]<=0: return 0
	var points:int=v.bids[i]*10+v.aid[i]+(PROTECT_FAVOR if protects(v,i) else 0)
	if i==0:
		for k in v.pledged: points+=int(WORKS[k][2]) * 2 / 3
	return points

func settle_village(v:Dictionary) -> void:
	var best:=-1
	for i in 4:
		if favor(v,i)>0 and (best<0 or favor(v,i)>favor(v,best)): best=i
	v.owner=best if best>=0 else -2
	v.hired=co.clock.day
	if best==0: v.built.append_array(v.pledged)
	elif v.reserve>0: t.book(int(v.reserve),"finds","Returned village deposit")
	if best!=0 and int(v.get("paid",0))>0:
		t.book(int(v.paid),"finds","Refund from "+v.name)
		v.erase("paid")
	v.reserve=0
	v.pledged=[]
	print_news(v.name+(" stays independent." if best<0 else " sides with "+firm(best)+"."),true)
	refresh()

func upkeep(i:=0,due_only:=false) -> int:
	if not active: return 0
	var n:=0
	for h in s.heroes+s.villages:
		if h.owner==i and (not due_only or h.hired<co.clock.day):
			n+=int(h.bids[i])*(3 if h.has("seen") else 1)+(PROTECT_COST if h.has("seen") and protects(h,i) else 0)
	return n

func due() -> int:
	if not active: return 0
	return int(s.back)+(0 if s.paid==co.clock.day else upkeep(0,true))

func payday() -> void:
	if not active or s.paid==co.clock.day: return
	var bill:=due()
	var paid:=mini(bill,maxi(0,t.money))
	if paid>0: t.book(-paid,"wages","Specialists and satellite villages")
	s.back=bill-paid
	s.paid=co.clock.day
	if s.back>0: print_news("Unpaid staff suspend perks and village exports. Settle in K.",true)
	refresh()

func settle_back() -> void:
	if s.back>0 and t.money>=s.back:
		t.book(-int(s.back),"wages","Specialist arrears")
		s.back=0
		refresh()

func release(h:Dictionary) -> void:
	if h.owner!=0: return
	if s.paid!=co.clock.day and h.hired<co.clock.day:
		var paid:=mini(t.money,h.bids[0])
		if paid>0: t.book(-paid,"wages","Final specialist wage")
		s.back+=h.bids[0]-paid
	h.owner=-2
	print_news("Contract ended with "+h.name)
	refresh()

func trade_event(kind:String,info:Dictionary) -> void:
	if kind=="paid":
		s.orders+=1
		s.record=maxi(int(s.record),int(info.paid))
		s.sales+=int(info.paid)
		if active: print_news("%s pays $%d for your shipment."%[info.city,info.paid])

func raid_event(report:Dictionary) -> void:
	s.kos+=int(report.get("knocked_out",0))


## Hotel tenders (bid against the rivals for an exclusive order) are switched off for now.
## The code stays so they can come back; set this to true and give them a screen.
const TENDERS := false

func new_tender() -> void:
	var n:=int(s.round)
	var size:=6+2*(n%3)
	var b:=[0,9+n%3,8+(n+2)%3,10+(n+1)%3]
	s.tender={"bids":b,"total":size,"port":"havana" if n%2==0 else "new_orleans","end":now()+DAY}
	s.round+=1

func tender_score(i:int) -> int:
	var bid:int=s.tender.bids[i]
	if bid==0: return -1000
	var rep:int=t.trade.rep if i==0 else s.firms[i].orders
	return 5*(14-bid)+clampi(rep,-4,10)

func award() -> void:
	var b:Dictionary=s.tender
	var best:=0
	for i in range(1,4):
		if tender_score(i)>tender_score(best): best=i
	var price:int=b.bids[best]
	if best==0: special(b.port,b.total,price,"National hotel tender","")
	else:
		var f:Dictionary=s.firms[best]
		f.delivery=now()+DAY
		f.earn+=int(b.total)*price/3
		f.orders+=1
		f.record=maxi(f.record,int(b.total)*price)
	print_news("%s wins the hotel tender at $%d/crate.%s"%[firm(best),price," Sign in O within two days." if best==0 else ""],true)
	new_tender()

func special(port:String,n:int,price:int,buyer:String,strain:String) -> void:
	var o:Dictionary=t.trade._offer_from(t.trade.port(port),buyer,n,price,4.,"Exclusive • capital fruit only")
	o.exclusive=true
	o.strain=strain
	o.source="port"
	t.trade.offers.push_front(o)
	t.trade.changed.emit()

func lab_speed() -> int:
	return research_points()

## Research points each morning: botanists' levels plus Botanist and Scientist specialists.
func research_points() -> int:
	return Lab.per_day(t,count_role("Botanist"),count_role("Scientist"))

func research(k:int) -> void:
	if s.funded or s.patents[k].progress[0]>=100 or not spend(10,"Botanical trials"): return
	s.lab=k
	s.funded=true

func grow(k:int) -> void:
	if s.patents[k].progress[0]<100: return
	s.strain=s.patents[k].name
	refresh()

## Grow a variety you have bred. Gros Michel is the plain crate.
func grow_variety(name:String) -> void:
	if not Lab.known(s,name): return
	s.strain="" if name=="Gros Michel" else name
	refresh()

func advance_lab(p:Dictionary,i:int,n:int) -> void:
	if p.progress[i]>=100: return
	p.progress[i]=mini(100,int(p.progress[i])+n)
	if p.progress[i]<100: return
	if i==0:
		s.strain=p.name
		print_news("New harvests now grow "+p.name+". Change varieties in the lab.",true)
	if p.owner==-1:
		p.owner=i
		p.until=co.clock.day+5
		print_news("%s first to grow %s. Five days of exclusive hotel orders!"%[firm(i),p.name],true)

func luxury(p:Dictionary) -> void:
	if p.owner==-1 or co.clock.day-p.last<2: return
	var price:int=14+2*s.patents.find(p)
	if p.until>co.clock.day and p.owner>0: s.firms[p.owner].earn+=15
	elif p.progress[0]>=100:
		special("new_orleans",6,price,p.name+" • Royal Hotel",p.name)
		print_news("Royal Hotel requests six "+p.name+" crates. Sign in L → Shipping.",true)
	else: return
	p.last=co.clock.day

func morning(day:int) -> void:
	if not active: return
	# Rival accounts pay salaries, finance competing bids and fund a research specialty.
	for i in range(1,4):
		var f:Dictionary=s.firms[i]
		f.cash+=int(f.earn)+[0,52,45,46][i]+16*(territories(i)-1)-upkeep(i)
		f.earn=0
		f.kos+=3+i
		f.happy=clampi(int(f.happy)+(2 if f.cash>0 else -8),15,95)
		var k:int=(i-1)%3
		for step in 3:
			var p:Dictionary=s.patents[(k+step)%3]
			if p.progress[i]<100 and f.cash>=10:
				f.cash-=10
				advance_lab(p,i,[0,12,10,16][i]+count_role("Botanist",i)*12+count_role("Scientist",i)*8)
				break
	var bred:String=Lab.advance(s,research_points())
	if bred!="":
		s.strain=bred
		print_news("The lab has bred %s. New harvests now grow it. Change varieties in L → Lab."%bred,true)
		var k:int=Lab.HOTEL.find(bred)
		if k>=0: advance_lab(s.patents[k],0,100)
	for p in s.patents: luxury(p)
	for v in s.villages:
		if v.owner==0 and s.back==0:
			var income:int=18+4*v.built.size()
			t.book(income,"sales",v.name+" • cooperative exports")
			print_news(v.name+" ships $%d of fruit. Local payroll $%d."%[income,3*v.bids[0]])
	var unseen:Array=[]
	for post in 3:
		var visitor:=at_post(post)
		if not visitor.is_empty(): unseen.append(visitor)
	if not unseen.is_empty() and day>int(s.start)/DAY+1:
		discover(unseen[0],1+day%3)
	print_news("Morning edition • %d public auctions. Cash $%d, specialist and village wages $%d/day."%[s.heroes.filter(open).size(),t.money,upkeep()])
	refresh()

func rival_bids(h:Dictionary) -> void:
	var turn:=round_for(h)
	h.updated=turn
	var ahead:bool=h.bids[0]>0 and score(h,0)>=leading_rival(h)
	for i in range(1,4):
		if h.acts[i]>=turn: continue
		var f:Dictionary=s.firms[i]
		var roll:=absi(hash(str(h.name)+"/"+str(i)+"/"+str(turn)))
		if f.cash<10 or (roll%5==0 and i!=1): continue
		var focus:bool=h.role in [[],["Shipper","Accountant"],["Mercenary","Architect"],["Botanist","Scientist"]][i]
		var extra:=(2 if focus else 0)+(2 if i==1 else 0)+(3 if turn==4 and roll%3==0 else 0)
		h.bids[i]=maxi(h.bids[i],mini(int(f.cash)/4,int(h.rate)+extra+roll%4-3))
		var gift:=4 if turn==4 and focus and f.cash>60 else mini(3,roll%3+(1 if focus else 0))
		for offset in ACTIONS.size():
			var choice:=(gift+offset)%ACTIONS.size()
			if choice not in h.used[i] and f.cash>=ACTIONS[choice][1]:
				action(h,choice,i)
				break
	if ahead and score(h,0)<leading_rival(h):
		print_news("Outbid for "+h.name+"! Check Recruit before the decision.",true)

func leading_rival(h:Dictionary) -> float:
	return maxf(score(h,1),maxf(score(h,2),score(h,3)))

func tick() -> void:
	if not active or last_tick==now(): return
	last_tick=now()
	if TENDERS and not s.tender.is_empty() and now()>=s.tender.end: award()
	for k in 3:   # walking past an outpost uncovers it on the map
		if not visited(k) and co.near(place(k),14.): s.visited=s.get("visited",[])+[k]
	for h in s.heroes:
		if h.found<0 or h.owner!=-1: continue
		if not open(h): settle_hero(h)
		elif (now()-int(h.found))%DAY>=120 and h.get("updated",-1)!=round_for(h): rival_bids(h)
	_village_fights()
	for k in 2:
		var v:Dictionary=s.villages[k]
		if v.owner!=-1: continue
		if v.found>=0 and not _fights.has(k):
			var leader:=-1
			for i in range(1,4):   # rivals win by favor; you win by paying and defending
				if favor(v,i)>=WIN_FAVOR and (leader<0 or favor(v,i)>favor(v,leader)): leader=i
			if leader>=0:
				settle_village(v)
				continue
		for i in range(1,4):
			if now()-s.start>=(1+k*2+(i+1)%3)*DAY: find_village(v,i)
			if not v.seen[i] or v.ai_day[i]==round_for(v): continue
			v.ai_day[i]=round_for(v)
			var f:Dictionary=s.firms[i]
			if f.cash<10: continue
			# Rivals push a little harder every day: better wages, repairs, then guards.
			v.bids[i]=mini(8,3+(i+k)%3+round_for(v))
			if f.cash>30 and v.aid[i]<70:
				f.cash-=10
				v.aid[i]+=10 if i==2 else 7
			if round_for(v)>=3:
				if not v.has("protect"): v.protect=[false,false,false,false]
				v.protect[i]=true

func barrier() -> String:
	if won: return "The General has resigned. Free trade continues."
	if not co.s.signed or co.front.occupied: return "Secure the San Plátano charter."
	if co.world.raid.active or co.front.lost: return "Finish the current defense."
	if s.back>0 or co.s.owed>0 or t.owed>0 or co.s.strike: return "Settle outstanding wages and strikes."
	if s.sales<300: return "Earn $300 from completed export orders."
	if t.money<200+due()+t.wages_due()+co.payroll_due(): return "Raise $200 beyond wages due."
	if not co.near(VL.RL.CENTER+VL.ELDER,6.): return "Return to Remedios in the capital plaza."
	return ""

func liberate() -> void:
	if not active or barrier()!="": return
	spend(200,"National strike fund")
	s.won=true
	co.front.state.orders.clear()
	co.main.day.warned=false
	co.main.day.night_warned=false
	print_news("BOMBARDÓN RESIGNS! Dockworkers and growers stop the national tribute. The republic is free.",true)
	ui.show("Victory")

func place(k:int) -> Vector2:
	return Road.trail(Z[k])+Vector2(4.5 if k%2==0 else -4.5,0)

## Has the player been to hero outpost k? The map keeps it under cloud until then.
func visited(k:int) -> bool:
	return k in s.get("visited",[]).map(func(x):return int(x))

func at_post(k:int) -> Dictionary:
	for i in range(k,s.heroes.size(),3):
		if int(s.heroes[i].found)/DAY==co.clock.day: return {}
		if s.heroes[i].found<0: return s.heroes[i]
	return {}

func build_world() -> void:
	for k in 5:
		var at:=place(k)
		var n:Node3D=co.scene.node(co.scene.point(at))
		markers.append(n)
		var side:=1. if k%2==0 else -1.
		var host:=preload("res://scripts/town/bystander.gd").new()
		n.add_child(host)
		host.setup("",["villager_a","villager_b","villager_c"][k%3],"ffd049",Vector3.ZERO,-side*1.2,co.main.survivor)
		Art._tube(n,.07,.05,3.3,"764531",Vector3(side,1.65,0))
		Art._box(n,Vector3(1.1,.7,.05),"ffbe27",Vector3(1.55*side,2.85,0))
		labels.append(co.scene.words(n,"",3.8,46.))
		if k<3:
			Art._box(n,Vector3(1.9,.82,.6),"975828",Vector3(0,.41,.75))
			Art._box(n,Vector3(2,.1,.7),"ffc963",Vector3(0,.86,.75))
		else:
			for offset in [-6.,6.]:
				var pos:=Road.trail(at.y+offset)+Vector2(5.8*side,0)
				var hut:Node3D=co.scene.village._place("hut_a" if offset<0 else "hut_b",co.scene.point(pos),-side*PI*.5,130.,.88)
				hut.set_instance_shader_parameter("tint",Color("f7ac66" if k==3 else "62c3ab"))
				co.scene.village._solid(hut,Vector3(0,1.6,-.45),Vector3(4.9,3.2,4.2))
				huts.append(hut.get_node("Solid"))
				hut.reparent(n,true)
			var pieces:=[]
			for j in 3:
				var obj:=Node3D.new()
				n.add_child(obj)
				obj.global_position=co.scene.point(at+Vector2(side*(2.+j*1.65),-1))
				pieces.append(obj)
			Art._tube(pieces[0],.35,.25,1.7,"34849a",Vector3.UP*.85)
			Art._box(pieces[0],Vector3(1.1,.14,.13),"e4bc76",Vector3(0,1.55,0))
			Art._tube(pieces[1],.66,.58,4.4,"995535",Vector3.UP*2.2)
			Art._tube(pieces[1],1.15,.1,1.2,"ce4f25",Vector3.UP*5)
			Art._box(pieces[2],Vector3(2,2.6,3),"faf1be",Vector3.UP*1.3)
			Art._box(pieces[2],Vector3(2.4,.3,3.4),"458772",Vector3.UP*2.65)
			displays.append(pieces)

func refresh() -> void:
	var buffs:={}
	if active:
		for role in ROLES: buffs[role]=count_role(role)
		if not s.strain.is_empty(): buffs.strain=s.strain
		for p in s.patents:
			if p.owner>0: buffs[p.name]=p.until
	t.civic["specialists"]=buffs
	t._assign_dirty=true
	if active and markers.is_empty(): build_world()
	for solid in huts: solid.collision_layer=1 if active else 0
	for k in markers.size():
		markers[k].visible=active
		if not active: continue
		if k<3:
			var h:=at_post(k)
			markers[k].visible=not h.is_empty()
			labels[k].text=POSTS[k]+"  •  E to meet "+h.get("role","")
		else:
			var v:Dictionary=s.villages[k-3]
			labels[k].text=v.name+"   •   "+(firm(v.owner) if v.owner>=0 else "Village  E")
			for j in 3: displays[k-3][j].visible=j in v.built

func interact(k:int) -> void:
	if not active or not co.near(place(k),6.): return
	if k<3 and not visited(k): s.visited=s.get("visited",[])+[k]
	if k<3:
		var h:=at_post(k)
		if not h.is_empty(): ui.show("Meet",s.heroes.find(h))
	else:
		find_village(s.villages[k-3],0)
		ui.show("Council",k-3)

func interactions(add:Callable) -> void:
	if not active: return
	for k in 5:
		if not markers[k].visible: continue
		add.call("league"+str(k),"Meet a specialist" if k<3 else "Visit "+VILLAGES[k-3],place(k)-VL.RL.CENTER,4.6,0.,interact.bind(k),-2.)

