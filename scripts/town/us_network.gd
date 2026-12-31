extends RefCounted
## Shared American rail. Only the final consignee changes; vessels stop at the gateway.
const STANDARD={"memphis":50000,"st_louis":100000,"chicago":250000,"philadelphia":75000,"pittsburgh":100000}
const PARENT={"memphis":"new_orleans","st_louis":"memphis","chicago":"st_louis","philadelphia":"new_york","pittsburgh":"philadelphia"}
const RATE=.50
const TOLL=16
const BONUS=1.5
const FIRMS=["Your company","Imperial Fruit","El Dorado","Paradise Produce"]
const COLORS=["#339576","#c65b41","#498cc1","#c89028"]

static func city_name(city):
	return "St. Louis" if city=="st_louis" else city.capitalize()
static func gateway(city):
	while PARENT.has(city): city=PARENT[city]
	return city
static func cost(city):
	return roundi(STANDARD[city]*RATE)
static func refresh(t):
	var c=t.civic
	if not c.has("us_links"): c.us_links={}
	c.access={}
	for city in PARENT:
		var row=c.us_links.get(city,{})
		if row and row.opens<=t.day and ready(t,city): c.access[city]=true
	return c.access
static func ready(t,city):
	return not PARENT.has(PARENT[city]) or t.civic.access.has(PARENT[city])
static func buy(t,city,firm=0,f={})->bool:
	refresh(t)
	if not PARENT.has(city) or t.civic.us_links.has(city) or not ready(t,city): return false
	var amount=cost(city)
	if firm==0:
		if not t.can_pay(amount): return false
		if not t.book(-amount,"civic","US rail • "+city_name(city),"us/"+city): return false
	else:
		if f.get("cash",0)<amount: return false
		f.cash-=amount
		f.assets=f.get("assets",0)+amount
		f.links=f.get("links",0)+1
	t.civic.us_links[city]={"owner":firm,"cost":amount,"opens":t.day+1,"earned":0}
	return true

static func toll(t,city,firm=0,n=1,settle=false)->int:
	var total=0
	while PARENT.has(city):
		var row=t.civic.get("us_links",{}).get(city,{})
		if not row or row.opens>t.day: return 0
		var owner=int(row.owner)
		if owner!=firm:
			var fee=TOLL*n
			total+=fee
			if settle:
				row.earned=int(row.get("earned",0))+fee
				if owner==0: t.book(fee,"sales","Rail receipts • "+city_name(city))
				else:
					if not t.civic.has("toll_credits"): t.civic.toll_credits={}
					var credits=t.civic.toll_credits
					credits[str(owner)]=credits.get(str(owner),0)+fee
		city=PARENT[city]
	if settle and firm==0 and total: t.book(-total,"fleet_cost","US freight tolls")
	return total

static func rows(t,items):
	refresh(t)
	items.append({"say":"Shared US lines open the morning after financing. Ship to the gateway, then allow one extra day for rail. Inland bids pay 50% more. Each foreign segment costs $16 per crate on receipt."})
	items.append({"custom":chart.bind(t)})
	for city in PARENT:
		var row=t.civic.us_links.get(city,{})
		var label=city_name(PARENT[city])+" → "+city_name(city)
		if row:
			var status="Opens Day %d"%row.opens if not t.civic.access.has(city) else "Open • $%d/crate on your route"%toll(t,city)
			items.append({"row":label+"   •   "+FIRMS[int(row.owner)],"note":status+"   •   $%d invested   •   $%d tolls earned"%[row.cost,row.get("earned",0)]})
		elif not ready(t,city):
			items.append({"row":label,"note":"Awaiting "+city_name(PARENT[city])+"   •   $%d"%cost(city)})
		else:
			items.append({"row":label,"note":"Opens tomorrow • shared access","buttons":[{"text":"Finance $%d"%cost(city),"width":175,"off":not t.can_pay(cost(city)),"do":buy.bind(t,city),"preview":["market",city]}]})

static func chart(_run:Callable,t)->Control:
	var panel=Control.new()
	panel.custom_minimum_size.y=208
	panel.draw.connect(draw.bind(panel,t))
	return panel
static func draw(panel,t):
	var w=panel.size.x
	var pts={"new_orleans":Vector2(.19,185),"memphis":Vector2(.26,131),"st_louis":Vector2(.22,77),"chicago":Vector2(.32,23),"new_york":Vector2(.82,65),"philadelphia":Vector2(.74,123),"pittsburgh":Vector2(.56,87)}
	panel.draw_rect(Rect2(0,0,w,208),Color("#203f48"))
	for k in pts: pts[k].x*=w
	for city in PARENT:
		var row=t.civic.us_links.get(city,{})
		if row and t.civic.access.has(city): panel.draw_line(pts[PARENT[city]],pts[city],Color(COLORS[int(row.owner)]),5,true)
		else: panel.draw_dashed_line(pts[PARENT[city]],pts[city],Color("#9dada6"),2)
	for k in pts:
		var p=pts[k]
		panel.draw_circle(p,6,Color("#ffdc91") if not PARENT.has(k) else Color.WHITE)
		panel.draw_string(ThemeDB.fallback_font,p+Vector2(10,5),city_name(k),HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color.WHITE)
