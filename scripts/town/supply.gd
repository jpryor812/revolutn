extends RefCounted
## Partner goods occupy the same warehouse and vehicle slots as fruit.
static func queue(t,key,id,n)->bool:
	var estate=t.civic.get("estates",{}).get(key,{})
	if not estate or estate.get("inactive",false) or n<=0 or id not in ["wood","scrap_metal","stone","cloth","leather","fruit","38_revolver","necklace","watch"]: return false
	var space=int(estate.capacity)
	for lot in estate.stock: space-=int(lot.n)
	if space<n: return false
	var lot={"origin":key,"born":t.trade.now(),"n":int(n)}
	if id=="fruit":
		lot.strain="Gros Michel"
		lot.batch="%s:gift:%s"%[key,lot.born]
	else: lot.goods=id
	estate.stock.append(lot)
	return true

static func unload(t,r,b)->bool:
	if b.n<=0 or not b.has("goods"): return false
	if not t.stock and b.goods not in ["38_revolver","watch","necklace"]: return false
	var units=int(b.n)
	b.n=0
	if r.kind=="train": t.civic.rail_moved=true
	match b.goods:
		"38_revolver": t._add_spare(b.goods,units)
		"watch","necklace": t.civic[b.goods]=t.civic.get(b.goods,0)+units
		_: t.stock.add(b.goods,units)
	return true
