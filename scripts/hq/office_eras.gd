extends RefCounted
const NAMES=["Plantation","Regional Company","Industrial Company","Banana Empire"]
# Capital, completed projects, paid contracts, researched varieties.
const TERMS=[[0,0,0,0],[7500,4,6,0],[35000,10,24,1],[95000,18,60,2]]
const ROUTES=["Havana & New Orleans","Miami & Houston","New York & Boston","Liverpool"]
const PREMIUM=[0,6,15,21]
const LIMITS=[320,640,1600,4000]

static func level(g):
	return int(g.s.get("era",0))

static func ready(g):
	var e=level(g)+1
	if e>=NAMES.size():return false
	var t=TERMS[e]
	return g.s.cash>=t[0] and g.s.projects>=t[1] and g.s.orders>=t[2] and g.s.varieties.size()>t[3] and not g.sites("office").is_empty()

static func improve(g):
	if not ready(g):return
	var e=level(g)+1
	if not g.pay(TERMS[e][0]):return
	g.s.era=e
	g.land.refresh()
	g.economy.recompute()
	g.note(NAMES[e]+"   •   "+ROUTES[e]+" open next week")
	g.ui.refresh()

static func display(g,ui):
	var e=level(g)
	ui.heading("Headquarters   /   "+NAMES[e])
	ui.row("Listed contract limit","%d crates"%LIMITS[e])
	if e:ui.row("Office premium","+$%.2f per listed crate"%(PREMIUM[e]*g.economy.CONTRACT_RATE))
	if e==3:return
	var t=TERMS[e+1]
	ui.row(NAMES[e+1]+"   •   $%d"%t[0],ROUTES[e+1]+"   •   "+g.economy.HULLS.values()[e+1][0])
	ui.row("Next offer terms","Up to %d crates   •   +$%.2f per crate"%[LIMITS[e+1],PREMIUM[e+1]*g.economy.CONTRACT_RATE])
	ui.row("Finished buildings","%d / %d"%[g.s.projects,t[1]])
	ui.row("Paid contracts","%d / %d"%[g.s.orders,t[2]])
	if t[3]:ui.row("New varieties","%d / %d"%[g.s.varieties.size()-1,t[3]])
	ui.buttons([["Upgrade office",confirm.bind(g),not ready(g)],["Fleet",g.show_page.bind("Fleet")],["Research",g.show_page.bind("Research")]])
	ui.text("Roads and walls do not count. Larger offers start next week. Existing offers and signed contracts keep their terms. Shipyard and level requirements still apply.")

static func unveil(g):
	var old=level(g)
	improve(g)
	if level(g)>old:preload("res://scripts/hq/company_print.gd").era(g,level(g))

static func confirm(g):
	if not ready(g):return
	var e=level(g)+1
	g.pause_event("Upgrade to "+NAMES[e]+"?","Spend $%d and keep $%d. Unlock %s and listed orders up to %d crates."%[TERMS[e][0],g.s.cash-TERMS[e][0],ROUTES[e],LIMITS[e]],[["Upgrade office",unveil.bind(g)],["Cancel",Callable()]])
