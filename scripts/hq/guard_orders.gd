extends RefCounted
## The encounter owns the roll. Reloading, opening a menu or changing the
## order of unrelated events cannot draw a new one.
const SMALL_ESCORT=8
const LOSS_PER_ATTACKER=75

static func odds(g,opposition,away):
	var crew=g.workers("guard").duplicate()
	crew.sort_custom(func(a,b):return a.level>b.level)
	if crew.size()<2 or (away and opposition>SMALL_ESCORT):return 0
	if away:crew.pop_back() # always leave a sentry
	var power=0
	for p in crew:power+=2+int(p.level)+int(p.get("gun","")=="hunting_rifle")
	if not away:power+=mini(12,maxi(0,g.town.defense-g.power("guard")))
	return clampi(roundi(100.*power/(power+opposition)),10,95)

static func roll(g,id,away):
	var rng=RandomNumberGenerator.new()
	rng.seed=int(g.s.seed)*4099+int(id)*97+int(away)*17
	return rng.randi_range(1,100)

static func home_odds(g):
	var r=g.s.defense
	if r.get("major",true) or r.get("orders",false) or r.get("tutorial",false):return 0
	return odds(g,r["size"],false)

static func hold(g,id):
	var r=g.s.defense
	if not g.turns.preparing(g) or r.raids!=id:return
	var chance=home_odds(g)
	if not chance:return
	var won=roll(g,id,false)<=chance
	var result="Guards repelled the raid." if won else "Overrun. The raiders reached the treasury."
	var count=int(r["size"])
	if won:g.s.clean_defenses=g.s.get("clean_defenses",0)+1
	else:
		var cash=mini(g.s.cash,LOSS_PER_ATTACKER*count)
		g.pay(cash)
		result+="   Lost $%d."%cash
	g.s.kills+=count if won else int(count/4.)
	r.last=result
	g.note(result)
	g.combat.schedule()
	g.finish_battle(won)

static func cart_option(g,id,count):
	if count>SMALL_ESCORT:return []
	var chance=odds(g,count,true)
	if not chance:return ["Send guards   •   Need two guards",Callable(),true]
	return ["Send guards   •   %d%% chance   •   One stays home"%chance,ambush.bind(g,id)]

static func ambush(g,id):
	var c=g.council.c
	if g.battle or g.mission or c.convoy<=g.now() or c.get("cart_id",c.report)!=id or c.cart_size<=0:return
	var chance=odds(g,c.cart_size,true)
	if not chance:return
	c.convoy=-1.
	var won=roll(g,id,true)<=chance
	if won:g.s.kills+=int(c.cart_size)
	var feedback="Your patrol secured the wagon." if won else "The wagon escaped. Your patrol returned empty-handed."
	g.note(feedback)
	g.council.cart_result(won)
	g.ui.flash(feedback)
	g.ui.refresh()
