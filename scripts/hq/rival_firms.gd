extends RefCounted
## The register lives in the campaign save. Employee IDs are local to each
## company, so a change of employer never consumes an estate building ID.
const Payroll=preload("res://scripts/hq/payroll.gd")
const LEADERS=["Catalina Reyes","Rafael Solís","Marisol Vega"]
const CITIES=["Puerto Coral","San Aurelio","Bahía Palma"]
const TRAITS=["Fleet builder","Financier","Grower"]
const STRATEGIES=[
	"Catalina bids low to fill her ships. She pays extra for shipbuilding supplies.",
	"Rafael protects his margins. He offers credit, buys stone and bargains hard over price.",
	"Marisol expands her farms first. She arranges transfers and trades surplus materials."]
const FLAGS=["bd543e","e4a438","268d89"]
const NAMES=["Alba","Julián","Clara","Esteban","Belén","Rosa","Daniel","José","Teresa","Irene","Alejo","Vicente","Carmen","Sergio","Inés","Simón"]
const LAST=["Lara","Cruz","Luna","Mora","Vega","Cano","Ríos","Paz","Prado","Vidal","Gil","Flores","Peña","Ruiz","Soto","Rey"]
const JOBS=["farmer","builder","guard","salesperson","scout","botanist","farmer","builder"]

static func employ(f,p):
	f.serial+=1
	p.id=f.serial
	f.roster.append(p)
	f.staff=f.roster.size()

static func grow(f,n,i):
	for j in n:
		var k=int(f.serial)
		var role=JOBS[(k+2*i)%JOBS.size()]
		var skill=2+int((k+i)%5==3)
		var name=NAMES[(k+i*5)%16]+" "+LAST[(k/16+5*i)%16]
		var abilities={}
		for job in JOBS:abilities[job]=1
		abilities[role]=skill
		employ(f,{"name":name,"role":role,"status":"active","skills":abilities,"level":skill,"special":false})

static func restore(s):
	if not s.has("agreements"):s.agreements=[]
	for i in s.rivals.size():
		var f=s.rivals[i]
		f.merge({"roster":[],"serial":0,"book":[],"voyages":[],"intel":[],"fruit":0,
			"wood":60+30*i,"stone":45-10*i,"metal":12+8*i,"last_run":0,"missed":0})
		grow(f,int(f.staff)-f.roster.size(),i)

static func accept(f,o,price,week):
	var until=week+ceili((o.window-o.hours)/24.)
	f.book.append({"id":o.id,"city":o.city,"n":o.n,"tier":o.tier,"sent":0,"price":price,"deadline":until,"hours":o.hours})

static func active(f):
	return f.book.size()+f.voyages.size()

static func fleet(sim,f,level):
	var hulls=[]
	for i in int(f.fleet):
		var tier=level if i==0 else maxi(0,level-1)
		hulls.append({"kind":sim.HULLS.keys()[tier],"load":0,"at":0})
	for trip in f.voyages:
		for berth in trip.berths:
			hulls[berth].load=1
			hulls[berth].at=trip.back
	return hulls

static func sell(f,amount):
	var net=roundi(amount*maxf(0.,1.-.03*mini(15,f.partners)-.01*f.get("shares",0)))
	f.cash+=net
	f.revenue+=net

static func settle(f,week):
	for trip in f.voyages.duplicate():
		if trip.back>week:continue
		sell(f,trip.payment)
		f.orders+=1
		f.voyages.erase(trip)
	for order in f.book.duplicate():
		if order.deadline>=week:continue
		f.cash-=ceili(order.n*order.price*.10)
		f.book.erase(order)
		f.missed+=1

static func dispatch(sim,f,week,level):
	var hulls=fleet(sim,f,level)
	f.book.sort_custom(func(a,b):return a.deadline<b.deadline if a.deadline!=b.deadline else a.price>b.price)
	for order in f.book.duplicate():
		if order.n>f.fruit:continue
		var group=sim.convoy(hulls,order,week)
		if not group:continue
		var weeks=ceili(sim.duration(hulls,group,order)/24.)
		var berths=[]
		for part in group:
			hulls[part[0]].load=part[1]
			berths.append(part[0])
		f.fruit-=order.n
		f.book.erase(order)
		# International buyers pay a premium, but freight, brokerage and
		# insurance consume part of the additional price.
		var per_crate=order.price-maxf(0.,order.price-10.)*.9
		f.voyages.append({"id":order.id,"berths":berths,"city":order.city,"cargo":order.n,
			"back":week+maxi(1,weeks),"payment":roundi(order.n*per_crate)})

static func operate(sim,f,i,week,level):
	if f.last_run>=week:return
	f.last_run=week
	settle(f,week)
	var pick=mini(f.plots*40,14*f.staff)
	var packed=mini(pick,70*f.fleet)
	f.wood=mini(400,f.wood+[6,4,9][i])
	f.stone=mini(300,f.stone+[4,7,3][i])
	f.metal=mini(200,f.metal+[4,2,3][i])
	f.fruit+=packed
	dispatch(sim,f,week,level)
	# Retain fruit for the next sailing. Excess goes to local wholesalers.
	var reserve=0
	for o in f.book:reserve+=o.n
	var surplus=maxi(0,f.fruit-mini(reserve,packed*2))
	if surplus:
		sell(f,surplus*(9+i%2+.15*f.specials))
		f.fruit-=surplus
	f.cash-=Payroll.total(f.roster)+f.fleet*30+65+f.get("special_pay",0)
	# Catalina orders her next ship before the current one fills. Marisol
	# plants one plot ahead of capacity. Rafael keeps a larger cash reserve.
	var demand=pick+[25,0,-40][i]
	if f.cash>[9600,11500,10500][i] and f.fleet<9 and f.fleet*70<demand and f.wood>=10 and f.metal>=3:
		f.cash-=5000
		f.wood-=10
		f.metal-=3
		f.fleet+=1
	elif f.cash>[8000,9000,6500][i] and f.plots<20 and demand<=70*f.fleet and f.wood>=8 and f.stone>=5:
		f.cash-=1800
		f.wood-=8
		f.stone-=5
		f.plots+=1
		grow(f,3,i)
	f.score=milestones(f,week)

static func milestones(f,week):
	# The council reserves villages for the player. Each rival can have four
	# partners and completes this group by also recruiting a specialist.
	var alliances=mini(4,f.partners)+int(f.specials>0)
	return alliances+mini(5,f.fleet)+mini(5,int(f.orders/25.))+mini(5,int(f.plots/3.))+mini(5,int(week/24.))
