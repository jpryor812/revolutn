extends RefCounted
## One defense project per turn. The ordinary botanical research queue keeps
## running. The upgrade belongs to the estate, including future emplacements.
const P=preload("res://scripts/overhead/production.gd")
const PROJECTS={
	"reinforced":["Reinforced structures",250,4,"All buildings take 25% less blast damage."],
	"coastal":["Coastal cannon",450,6,"Fits every manned Gatling with a 220 m cannon. A heavy shot uses three bananas."],
	"piercing":["Armor-piercing fruit",300,4,"Mortars and coastal guns deal 50% more damage to enemy guns, turrets and hulls."]
}
var game

func blocked(id):
	var t=game.t
	if not game.planning(): return "Resume planning first"
	if not PROJECTS.has(id) or game.state.get(id,false): return "Installed"
	if not t.facility("research_bench") or not t.with_job("botanist"): return "Staff a research bench"
	if game.state.get("defense_day",0)==game.clock.day: return "Next project tomorrow"
	if not t.can_pay(PROJECTS[id][1]) or t.stock.count("scrap_metal")<PROJECTS[id][2]: return "Insufficient cash or metal"
	return ""

func research(id):
	if blocked(id): return false
	var spec=PROJECTS[id]
	if not game.t.stock.spend({"scrap_metal":spec[2]}): return false
	game.state.defense_day=game.clock.day
	game.state[id]=true
	game.t.book(-spec[1],"civic",spec[0])
	game.m.campaign.refresh_journal()
	return true

func projects():
	var items=[{"band":"DEFENSE RESEARCH    /    ONE PROJECT PER DAY"}]
	for id in PROJECTS:
		var spec=PROJECTS[id]
		var why=blocked(id)
		var cost="$%d + %d metal"%[spec[1],spec[2]]
		var button=P.action("Installed" if game.state.get(id,false) else cost,research.bind(id),game.state.get(id,false),why!="",why)
		items.append({"row":spec[0],"buttons":[button]})
		items.append({"say":spec[3]})
	if not game.t.facility("research_bench") or not game.t.with_job("botanist"):
		items.append({"say":"Build a research bench and assign a botanist to install upgrades."})
	elif game.state.get("defense_day",0)==game.clock.day: items.append({"say":"Next project available tomorrow."})
	return items

const Print=preload("res://scripts/estate/company_print.gd")
const Tactics=preload("res://scripts/town/raid_tactics.gd")

# Show the actual orders used by the spawner, including odd-sized waves.
func orders(_act,rows):
	var strip=Print.box(null,false,6)
	for row in rows:
		var active=row[2]>0
		var bg=Color("f6ddae") if active else Color("eae4cf")
		var card=Print.box(Print.pad(strip,bg,7),false,6)
		if row[1]=="Shipping":
			var ship=preload("res://scripts/ui/boat_icon.gd").new()
			ship.custom_minimum_size=Vector2(42,34)
			card.add_child(ship)
		else: card.add_child(Print.Stock.new(row[1]))
		var column=Print.box(card,true,1)
		Print.text(column,row[0],14,Print.FOREST,Print.Paper.typed_bold())
		Print.text(column,"%d troops"%row[2] if active else "Clear",14,Print.RED if active else Print.MUTED)
	return strip

func briefing(day):
	if game.league.won: return [{"say":"Independence secured. The government has withdrawn."}]
	var items=[]
	var major=game.major(day)
	var next=day+5-day%5
	var troops=game.attackers(day)
	while troops.size()<game.strength(day): troops.append("rifle")
	var deployment=Tactics.muster(troops,game.fronts(day))
	var orders_by_route=[]
	for key in ["road","dock","forest"]:
		var amount=deployment.filter(func(unit):return unit.approach==key).size()
		orders_by_route.append([{"road":"North road","dock":"Dock","forest":"Forest"}[key],{"road":"soldiers","dock":"Shipping","forest":"farm"}[key],amount])
	items.append({"custom":orders.bind(orders_by_route),"forces":orders_by_route})
	var mix=[]
	for job in ["support","assault","raider"]:
		mix.append(deployment.filter(func(unit):return unit.assignment==job).size())
	items.append({"say":"%d covering fire     /     %d assault     /     %d raiders"%mix,"color":Print.FOREST})
	if major:
		items.append({"say":"Major offensive tonight. Stay within 15 m of the flag or keep a guard there. After 25 seconds of enemy control, you lose up to four trees.","color":Color("b62e22")})
	else:
		items.append({"say":"Next major offensive   •   Night %d   •   %s"%[next,game.route(next)]})
	items.append({"say":game.intel(day)})
	var kit=game.siege_kind(day)
	if kit=="naval":
		items.append({"say":"Battleship off the dock. Sink the hull or disable both turrets. Move clear of incoming fire.","color":Color("b62e22")})
	elif kit=="artillery":
		items.append({"say":"Field battery on the north pass. Knock out the gun or both crew. Leave marked ground before impact.","color":Color("b62e22")})
	elif day<12:
		items.append({"say":"Prepare for field guns on Night 12 and a battleship on Night 15."})
	if day>=8:
		items.append({"say":"Stop saboteurs before their fuses burn down. Mortars can reach enemy batteries at 220 m. Cover the coast with a Gatling near the pier."})
	return items

func ledger(items):
	var day=game.clock.day
	var major=not game.league.won and game.major(day)
	var approaching=not game.league.won and game.major(day+1)
	var kit="" if game.league.won else game.siege_kind(day)
	var g=game.m.campaign
	var repairs=game.damage.summary()
	if game.state.get("debrief",""):
		items.append({"say":game.state.debrief})
	if repairs: items.append({"say":repairs,"color":Color("b62e22")})
	if not (major or approaching or kit or repairs): return
	var message="Repair damage"
	if major: message="MAJOR OFFENSIVE TONIGHT"
	elif kit: message="FIELD ARTILLERY TONIGHT"
	elif approaching: message="Major offensive tomorrow"
	items.append({"row":message,"buttons":[P.go(g,"Defense")]})
	if major or kit: items.append({"say":game.route(day)+"   •   %d troops"%game.strength(day)+{"naval":"   •   Battleship","artillery":"   •   Field guns","":""}[kit],"color":Color("b62e22")})
