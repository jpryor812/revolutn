extends RefCounted
## A surprise belongs to the week when the player can respond. Surveys,
## research and other predictable milestones don't consume this allowance.
static func available(g,kind):
	var s=g.s
	if g.get("turns") and g.turns.resolving and g.now()<g.turns.arrival:return false
	if s.get("surprise_week",-1)==floori(g.now()/24.):return false
	if s.get("citizens",{}).get("petition",{}):return false
	var council=s.get("council",{})
	if council.get("convoy",-1.)>g.now() or council.get("recovery",-1)>=0:return false
	var launch=s.get("launch_week",{})
	var cart=launch.get("cart","")
	if cart in ["offered","fight","loot"]:return false
	if s.get("attack_pending",false) or s.get("prep",0.)>0:return false
	# The raid and first interception run after the settlement update.
	# Reserve their slot now, regardless of the order the systems tick.
	if kind!="raid" and s.get("defense",{}).get("due",INF)<=g.now():return false
	if kind not in ["raid","first_cart"] and cart=="waiting" and launch.morning<=g.now():return false
	return true

static func claim(g,kind):
	if not available(g,kind):return false
	g.s.surprise_week=floori(g.now()/24.)
	return true
