extends SceneTree
const Town=preload("res://scripts/town/town.gd")
const Paper=preload("res://scripts/estate/morning_news.gd")
const House=preload("res://scripts/town/auction_house.gd")
class Scoreboard:
	var scores=[0,0,0,0]
	func record(_i): pass
	func count(i): return scores[i]
class League:
	var race=Scoreboard.new()
	func firm(i): return House.FIRMS[i]
	var s={"villages":[{"owner":-1,"name":"Mesa","seen":[true]},{"owner":-1,"name":"Secret","seen":[false]}],"heroes":[{"owner":-1,"name":"Elena","role":"Botanist"}]}
class Game:
	var t
	var league=League.new()
	func forecast(): return "North road • 10 soldiers"
class Desk:
	var office
	var page=""
	func _init(game):
		office={"town":game.t,"main":{"estate":game}}
	func open(name): page=name

var failures=0
func check(ok,label):
	print(("PASS " if ok else "FAIL ")+label)
	if not ok: failures+=1

func _initialize():
	var game=Game.new()
	var t=Town.new()
	game.t=t
	var panel=Desk.new(game)
	var firms=[{},{"fleet":["schooner"]},{"fleet":["schooner"]}]
	t.firms=firms
	Paper.daily(game,1)
	check(not t.civic.has("estate"),"The unmodified campaign has no newspaper")
	t.civic.estate={}
	House.refresh(t)
	Paper.daily(game,1)
	check(t.civic.estate.paper.moves.is_empty(),"Opening day establishes a quiet baseline")
	check("North road" in str(Paper.rows(panel)) and "Emergency" not in str(Paper.headlines(panel)),"Daily defense is visible")
	t.book(103,"sales","Export")
	t.book(-33,"wages","Wages")
	t.book(-5,"fleet_cost","Vessel")
	game.league.s.villages[0].owner=1
	game.league.s.villages[1].owner=2
	game.league.s.heroes[0].owner=2
	t.firms[1].fleet.append("coaster")
	t.civic.us_links={"memphis":{"owner":1,"opens":2}}
	t.civic.exchange.days={"1":{"havana":{"0":{"sold":20},"1":{"sold":19},"2":{"sold":0}}}}
	t.civic.bid_history=[{"day":1,"results":[{"winner":2,"mine":500,"crates":40,"city":"Boston"}]}]
	t.trade.contracts=[{"city":"Havana","pay_day":1,"price_cents":515,"low_cents":500,"sellers":2,"state":"done","paid":103,"crates":20},
		{"city":"Miami","pay_day":3,"original_day":2,"departure":60,"landed":0,"state":"open","crates":20},
		{"city":"New Orleans","pay_day":4,"sail_day":1,"why":"missed sailing","state":"failed","penalty":13}]
	t.day=2
	t.trade.offers=House._player_offers(t,t.day)
	t.civic.estate.history=[["Night 1","Crates lost 2"]]
	t.civic.estate.report_day=2
	t.civic.estate.news="A new scout report"
	Paper.daily(game,2)
	var paper=t.civic.estate.paper
	check(paper.sales==103 and paper.wages==33 and paper.spending==38 and paper.net==65,"Closed cash movement uses posted ledger figures")
	var news="\n".join(paper.moves)
	check("Imperial Fruit signed a pact with Mesa" in news and "uncharted" in news and "Secret" not in news,"Rival news respects village visibility")
	check("Elena" in news and "2 ships" in news and "Memphis" in news,"Hiring, shipping and rail changes are recognized")
	check("Imperial Fruit also sold in Havana" in news and "El Dorado also sold" not in news and "outbid you" in news,"Only completed rival deliveries and actual losses are reported")
	check(paper.moves.size()==7,"One entry per event")
	var rows=str(Paper.rows(panel))
	check("Havana paid $103" in rows and "$5.15 per crate" in rows and "2 sellers" in rows,"Exact cleared price and seller count")
	check("Delayed from Day 2" in rows and "$13 penalty" in rows,"Held payments and missed shipments are flagged")
	check("new scout report" in rows and "Crates lost 2" in rows and "10 more spare" in rows,"Scout, defense and emergency inventory notices")
	var rush=t.trade.offers.front()
	rush.pay_day=rush.sail_day+1
	check("Paid Day 4 after closure" in str(Paper.rows(panel)),"Emergency bulletin gives the delayed payment date")
	var buttons=Paper.headlines(panel)[0].buttons
	buttons[0]["do"].call()
	check(panel.page=="Newspaper","Open the morning paper")
	buttons[1]["do"].call()
	check(panel.page=="Shipping" and "Emergency" in buttons[1].text,"Rush jumps to contracts")
	t.trade.offers=[]
	t.owed=21
	check("Emergency" not in str(Paper.headlines(panel)) and "$21 overdue" in str(Paper.headlines(panel)),"Resolved offers clear immediately and cash pressure surfaces")
	t.civic.estate.paper=JSON.parse_string(JSON.stringify(paper))
	Paper.daily(game,2)
	check(t.civic.estate.paper.moves==paper.moves and "Havana paid $103" in str(Paper.rows(panel)),"Reloading keeps the same edition")
	t.day=3
	Paper.daily(game,3)
	check(t.civic.estate.paper.moves.is_empty() and "new scout report" not in str(Paper.rows(panel)),"No duplicate hiring, auction, scout or partnership reports")
	game.league.race.scores[1]=1
	t.day=4
	Paper.daily(game,4)
	check(t.civic.estate.paper.moves==["Imperial Fruit pulls ahead, 1 to 0."],"One notice when a rival gains the lead")
	game.league.race.scores[0]=2
	t.day=5
	Paper.daily(game,5)
	check(t.civic.estate.paper.moves.has("You pass Imperial Fruit, 2 to 1."),"The next issue records overtaking that rival")
	quit(failures)
