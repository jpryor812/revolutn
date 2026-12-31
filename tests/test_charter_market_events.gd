extends SceneTree
## Run with zsh tools/check_charter.zsh charter_market_events
const Wire=preload("res://scripts/estate/market_events.gd")

class Town:
	var civic={"estate":{}}
	var day=1
	var firms=[{},{}]
	var money=2000
	var staff=true
	func can_pay(amount): return money>=amount
	func book(amount,_category,_label,_id):
		money+=amount
		return true
	func facility(_id): return true
	func with_job(_job): return [1] if staff else []
	func learned(i): return civic.get("founder",{}).has(str(i))

class Desk:
	var office
	func _init(t):
		office={"town":t,"main":{"estate":self,"campaign":self}}
	func planning(): return true
	func open(_page): pass
	func refresh(): pass
	func refresh_journal(): pass

var failures=0
func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1

func test_forecasts():
	var t=Town.new()
	t.civic.market_seed=77
	var panel=Desk.new(t)
	Wire.daily(t,1)
	var w=t.civic.market_wire
	w.events=[]
	Wire._plan(w,RandomNumberGenerator.new(),9,"weather",true)
	var storm=w.events[0]
	storm.chance=62
	for day in range(1,6):
		t.day=day
		Wire.daily(t,day)
		w.events=[storm]
		Wire._research(panel,day-1)
		check(w.tier==day and Wire.HORIZON[w.tier]==3+day,"Rank %d extends the forecast by another day"%day)
	check(storm.printed==3 and Wire.public_risk(t,"new_orleans",9)==0.0,"Research reveals and dates the warning before public premiums change")
	check(is_equal_approx(Wire.risk(t,"new_orleans",9),.62),"Final station shows the actual closure chance")
	check(t.money==2000-Wire.COSTS.reduce(func(total,cost):return total+cost,0),"Each rank charged once")
	var fee=t.money
	Wire._research(panel,5)
	check(fee==t.money and Wire.research_rows(panel).size()==3,"Completed station has no further charge")
	panel.office={}

func test_concurrent_closures():
	var t=Town.new()
	t.civic.market_seed=22
	t.civic.founder={"21":true}
	var panel=Desk.new(t)
	Wire.daily(t,1)
	var w=t.civic.market_wire
	var strike=w.events[2]
	var storm=w.events[1]
	w.events=[storm,strike]
	storm.ports=["havana"]
	storm.end=4
	storm.chance=100
	strike.printed=1
	strike.start=4
	strike.end=5
	strike.chance=100
	var informed=str(Wire.rows(panel))
	check("Hire by Day 3" in informed and "nonrefundable" in informed,"Crew deadline and fee are visible before hiring")
	t.day=4
	Wire.daily(t,4)
	Wire._negotiate(panel,strike)
	check(t.money==2000 and not strike.passes,"An ongoing strike cannot be bought off after the result")
	t.day=5
	Wire.daily(t,5)
	var reports=Wire.news(t,"havana")
	check(Wire.closed(t,"havana",5) and "Storm passed" in reports and "Port reopened" not in reports,"An expired storm does not announce reopening during a strike")
	check("next open day" in str(Wire.rows(panel)),"Delayed orders explain the new payment date")
	panel.office={}

func _initialize():
	test_forecasts()
	test_concurrent_closures()
	var t=Town.new()
	t.civic={}
	Wire.daily(t,1)
	check(t.civic.is_empty() and Wire.demand(t,"havana",1)==1.0,"Other campaigns do not opt in")
	t.civic.estate={}
	t.civic.market_seed=92
	var panel=Desk.new(t)
	Wire.daily(t,1)
	var w=t.civic.market_wire
	var copy=w.duplicate(true)
	Wire.daily(t,1)
	check(w==copy,"No fresh rolls on repeat reads")
	check(Wire.dispatches(t,1).size()==2 and Wire.news(t,"new_orleans").contains("Day 1"),"Opening edition and dated port notes")
	check(not Wire.news(t,"havana").contains("strike"),"No hidden port strike leak")
	check(Wire.rows(panel).size()>=7 and Wire.research_rows(panel).size()>=3,"Gazette and lab produce journal rows")
	var story=w.events[0]
	var storm=w.events[1]
	var strike=w.events[2]
	storm.chance=62
	story.chance=100
	strike.chance=100
	check(Wire.public_risk(t,"new_orleans",4)==0.5 and not Wire.closed(t,"new_orleans",4),"Unconfirmed forecast never closes the destination")
	t.staff=false
	Wire._research(panel,0)
	check(t.money==2000 and w.tier==0,"Research requires staff")
	t.staff=true
	Wire._research(panel,0)
	Wire._research(panel,1)
	check(t.money==1910 and w.tier==1 and Wire.risk(t,"new_orleans",4)>0.5 and Wire.public_risk(t,"new_orleans",4)==0.5,"Private research improves forecasts once per turn without inflating public premiums")
	storm.chance=100
	t.day=3
	Wire.daily(t,3)
	check(Wire.demand(t,story.ports[0],3)==story.impact and Wire.demand(t,story.ports[0],int(story.end)+1)==1.0,"Economic event has a bounded demand effect")
	check(Wire.news(t,"havana").contains("Day 3") and Wire.news(t,"havana").contains("strike"),"Strike forecast arrives four days out")
	Wire._negotiate(panel,strike)
	check(strike.passes.is_empty(),"Political skill gates private dock crews")
	t.civic.founder={"21":true}
	Wire._negotiate(panel,strike)
	Wire._negotiate(panel,strike)
	check("Storms can still delay payment" in str(Wire.rows(panel)),"Crew coverage is distinct from weather protection")
	check(t.money==1910-Wire.CREW_COST and Wire.risk(t,"havana",7)==0 and Wire.public_risk(t,"havana",7)==1,"One crew payment exempts only your own contracts")
	Wire.daily(t,4)
	check(Wire.closed(t,"new_orleans",4) and Wire.closed(t,"memphis",4,1),"Confirmed weather stops both direct and rail cargo for any company")
	check(not Wire.closed(t,"new_orleans",5),"No actual closures beyond the current morning")
	var restored=Town.new()
	restored.civic=JSON.parse_string(JSON.stringify(t.civic))
	Wire.daily(t,7)
	Wire.daily(restored,7)
	var loaded=Desk.new(restored)
	check(Wire.rows(loaded).size()>3 and Wire.research_rows(loaded).size()>2,"Restored journal, skill level and current news")
	loaded.office={}
	check(not Wire.closed(restored,"havana",7) and Wire.closed(restored,"havana",7,1),"JSON roundtrip preserves negotiated strike access")
	for day in range(8,100):
		Wire.daily(t,day)
		Wire.daily(restored,day)
		Wire.rows(panel)
	check(JSON.parse_string(JSON.stringify(t.civic))==JSON.parse_string(JSON.stringify(restored.civic)) and w.events.size()<16,"Reload keeps the same future rolls with a bounded newspaper archive")
	panel.office={}
	quit(failures)
