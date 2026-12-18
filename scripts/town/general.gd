extends RefCounted
## Pure campaign clock. The first seven strengths are the designer's explicit sequence.
static func total(rules: Dictionary, day: int, mode: String, occupied:=0) -> int:
	var steps: Array=rules.opening
	var n:=int(steps[clampi(day-1,0,steps.size()-1)])
	if day<=1: return n
	for i in range(steps.size(),day):
		n=ceili(n*float(rules.growth))
		if n>=rules.reserve_limit: break
	return mini(int(rules.reserve_limit),ceili(n*float(rules.modes[mode]))+occupied*int(rules.outpost_bonus))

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

static func kinds(rules: Dictionary, strength: int, size: int) -> Array:
	var result: Array=[]
	result.resize(size)
	result.fill("rifle")
	var slot:=size-1
	for key in rules.specialists:
		var spec: Array=rules.specialists[key]
		if strength<int(spec[0]): continue
		for i in maxi(1,size/int(spec[1])):
			if slot<1: break
			result[slot]=key
			slot-=1
	return result

