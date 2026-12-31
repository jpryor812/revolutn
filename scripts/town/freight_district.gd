extends RefCounted
## An estate belongs to a place. Political control changes access, not the
## district or the production clock. Population and rewards survive saves.
const DISTRICTS={
	"fish":["Fishing",36,"4 food • 3 bonus crates per 12 received"],
	"farm":["Agricultural",96,"High-volume fruit production"],
	"mine":["Mining",32,"4 metal per 12 received"],
	"timber":["Logging",40,"12 wood per 12 received"],
	"military":["Mountain",28,"4 h raid warning • 30 rounds per 12 received"],
	"stone":["Quarry",40,"8 stone per 12 received"],
	"industrial":["Industrial",32,"5% off freight vehicles"],
	"commercial":["Commercial",36,"Twice the local customers"]}
const BONUS={"fish":["crates",3],"mine":["scrap_metal",4],"timber":["wood",12],"military":["ammo",30],"stone":["stone",8]}
const GIFTS={"fish":"fish","metal":"mine","fruit":"farm","wood":"timber","stone":"stone","grow":"farm",
	"armory":"military","intel":"military","resist":"military","shipyard":"industrial","engineer":"industrial",
	"trade":"commercial","jeweler":"commercial"}

static func initialize(t,site,key,v={}):
	if not t.civic.get("charter",false) or site.has("district"): return
	var kind="fish" if key=="bay" else GIFTS.get(v.get("gift",""),DISTRICTS.keys()[posmod(hash(key),DISTRICTS.size())])
	if v.has("mine"): kind="mine"
	site.district=kind
	site.population=15+posmod(hash(site.name),36)
	site.founding_population=site.population
	site.growth_at=t.trade.now()+5760.
	site.capacity=maxi(40,site.capacity)
	site.collected=0

static func benefit(site):
	if not site.has("district"): return ""
	var spec=DISTRICTS[site.district]
	return "%s  •  %d residents  •  %s"%[spec[0],site.population,spec[2]]

static func daily(t,v):
	if not v.has("district"): return v.trees*4*t.yield_size()
	var base=DISTRICTS[v.district][1]
	# A district starts with four plots. Expansions add a tree's four daily
	# crates per mature plot, irrespective of the founding district's size.
	return roundi(base*v.population/float(maxi(v.population,v.founding_population)))+4*maxi(0,v.trees-4)

# Split daily output among rows without rounding away a small grove
# or losing its variety. Skip unripe rows, even when there is room.
static func production(t,site,row,at):
	if not site.has("district"): return row.n*t.yield_size()
	while site.growth_at<=at:
		site.population=mini(50,int(site.population)+1)
		site.growth_at+=5760.
	var key=String(row.strain)
	if not site.has("fractions"): site.fractions={}
	var qty=site.fractions.get(key,0.)+daily(t,site)*row.n/(4.*maxi(site.trees,1))
	site.fractions[key]=qty-floorf(qty)
	return floori(qty)

# Only a successful fruit unload earns a benefit. Goods, gifts, losses in
# transit and the extra fishing crates cannot recursively earn a new one.
static func collect(t,site,lot,n,at,preview):
	if not site.has("district") or n<=0 or String(lot.get("batch","")).contains(":gift:"): return
	var before=int(site.get("collected",0))
	site.collected=before+n
	var groups=int(site.collected/12)-int(before/12)
	if groups<=0 or not BONUS.has(site.district): return
	var spec=BONUS[site.district]
	var qty=groups*spec[1]
	match spec[0]:
		"crates":
			if not site.has("bonus_stock"): site.bonus_stock=[]
			site.bonus_stock.append({"n":qty,"born":at,"origin":lot.origin,"strain":"Gros Michel","batch":"%s:fish:%d"%[lot.origin,site.collected]})
		"ammo":
			if not preview: t.civic.freight_ammo=int(t.civic.get("freight_ammo",0))+qty
		_:
			if not preview and t.stock: t.stock.add(spec[0],qty)

static func claim_ammo(g,t):
	var n=int(t.civic.get("freight_ammo",0))
	if n<=0 or not g.player: return
	t.civic.freight_ammo=0
	g.player.add_ammo("bananas",n)
