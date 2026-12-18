extends RefCounted
## Garrisons march on day 5, then every third day (8, 11, 14…): 25 troops, then 20% more each time.
static func garrison_day(day:int) -> bool:
	return day>=5 and (day-5)%3==0

static func total(rules:Dictionary,day:int,_mode:String,_occupied:=0) -> int:
	if not garrison_day(day): return 0
	return mini(int(rules.reserve_limit),roundi(25*pow(1.2,(day-5)/3)))

static func split(count: int, targets: Array, night:=false, seed_day:=0) -> Dictionary:
	var out: Dictionary={}
	if targets.is_empty(): return out
	if night:
		var pick:=absi(hash("Bombardon/"+str(seed_day)))%targets.size()
		out[targets[pick].id]=count
		return out
	# Give every owned settlement a share. Extra fruit and yesterday's losses
	# attract the spare men. Always conserve the advertised total.
	var weight:=0.
	for v in targets: weight+=float(v.weight)
	var rest:=count
	for v in targets:
		var quota:=floori(count*float(v.weight)/weight)
		out[v.id]=quota
		rest-=quota
	for i in rest:
		var index: int=(seed_day+i)%targets.size()
		out[targets[index].id]+=1
	return out

static func kinds(_rules:Dictionary,strength:int,size:int) -> Array:
	var result=[]
	var extra=["fast","heavy","sniper","rocket","second","sergeant"]
	var rank=0
	while rank<extra.size() and strength>=roundi(25*pow(1.2,rank+1)): rank+=1
	for i in size:
		if i%4==2 and rank: result.append(extra[(i/4)%rank])
		elif i==3 and rank%2==1: result.append("saboteur")
		elif i==5 and rank>=1: result.append("thief")
		else: result.append("rifle")
	return result
