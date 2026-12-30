extends RefCounted
## Four weekly rounds. Keep the original interest distribution, grade weights
## and rewards, with prices and D/C/B/A targets tuned for the estate economy.
const Lab=preload("res://scripts/town/lab_tree.gd")
const Classic=preload("res://scripts/town/recruiting.gd")
const TOPICS=[
	["Soldiers defeated",20,150,500,1000],
	["Settlement attacks repelled with no captured citizens",1,4,8,12],
	["Partner villages",1,4,7,11],
	["Cash on hand",5000,25000,150000,400000],
	["Settlement defense",10,40,100,200],
	["Banana varieties",1,3,5,8],
	["Crates grown",1000,10000,50000,150000],
	["Crates sold",500,5000,30000,100000],
	["Contracts completed",5,30,100,250],
	["Fleet prestige",1,6,12,22],
	["Population",15,50,120,220],
	["Spare happiness",1,5,10,17]]
const PRESTIGE={"schooner":1,"coaster":2,"freighter":3,"liner":5}
const ROUND=24.
const WEEKS=4
const PROMISE_SCALE=30
const SHARE_PERCENT=1
const SHARE_RATE=SHARE_PERCENT/100.
const SHARE_OFFER={"id":"share","name":"%d%% of every contract"%SHARE_PERCENT,"cost":0,"points":90,
	"note":"No deposit. $%d per $1,000 of gross contract sales while employed."%(10*SHARE_PERCENT)}

static func promise(id):
	return SHARE_OFFER if id=="share" else Classic.promise(id)

# Revalue open offers from earlier saves once. Completed contests retain their results.
static func refresh_shares(c):
	for deal in c.promises:
		if deal.id=="share":deal.points=SHARE_OFFER.points
	for i in c.rival_promises.size():
		for deal in c.rival_promises[i]:
			if deal.id=="share":
				c.rival_points[i]+=SHARE_OFFER.points-deal.points
				deal.points=SHARE_OFFER.points

static func targets(k):
	# There are nine varieties. Half-completed research fills three early grades.
	if k==5:return [0,1.5,2,2.5,3,3.5,4,5,6,7,8,9]
	# Six ships cap prestige at 30. Five liners plus one freighter give 28.
	if k==9:return [0,1,2,4,6,8,10,12,14,18,22,28]
	var t=TOPICS[k]
	var result=[0]
	for i in range(1,4):
		var span=t[i+1]-t[i]
		result.append_array([t[i],t[i]+ceili(.2*span),t[i]+ceili(.6*span)])
	result.append_array([t[4],t[4]+ceili(.5*(t[4]-t[3]))])
	return result

static func grade(k,amount):
	var steps=targets(k)
	for i in range(steps.size()-1,0,-1):
		if amount>=steps[i]:return i
	return 0

static func likes(seed_value):
	var rng=RandomNumberGenerator.new()
	rng.seed=seed_value
	var values=Classic.LIKES.duplicate()
	for i in range(values.size()-1,0,-1):
		var j=rng.randi_range(0,i)
		var swap=values[i]
		values[i]=values[j]
		values[j]=swap
	return values

static func amounts(g):
	var s=g.s
	var prestige=0
	var delivered=s.econ.shipped
	for boat in s.econ.fleet:
		prestige+=PRESTIGE[boat.kind]
		delivered-=boat.load
	var varieties=s.varieties.size()
	for fruit in g.town.desk.points:
		if fruit in s.varieties or not Lab.VARIETIES.has(fruit):continue
		if g.town.desk.points[fruit]*2>=Lab.VARIETIES[fruit].cost:
			varieties+=.5
			break
	return [s.kills,s.get("clean_defenses",0),s.villages.filter(func(v):return v.partner).size(),
		s.cash,g.town.defense,varieties,s.econ.picked,delivered,s.orders,prestige,g.population(),s.happy-g.need()]

static func promise_cost(p):
	return int(p.cost*PROMISE_SCALE/2.)

static func make_rounds(c,seed_value):
	if c.has("likes"):return
	c.likes=likes(seed_value+int(c.id)*113)
	c.finder=c.get("finder",-1)
	c.pitches=[]
	c.promises=[]
	c.round=0
	c.rival_points=[0.,0.,0.]
	c.rival_terms=[0,0,0]
	c.rival_promises=[[],[],[]]
	c.rival_days=0
