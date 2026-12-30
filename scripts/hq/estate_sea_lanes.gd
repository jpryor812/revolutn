extends RefCounted
## Adapter for the journal's original animated sea chart. All times on
## the chart are minutes. Estate voyages are measured in hours.
var sim
var CLASSES
var destinations={}
var voyages:
	get:
		var trips=[]
		for i in sim.e.fleet.size():
			var b=sim.e.fleet[i]
			# The estate books a delivery on the first quarter-hour tick at or
			# after the sailing ends, exactly as in Shipping.
			if b.load:trips.append({"contract":b.order,"hull":i,"boat":b.kind,"sail":b.start*60.,"arrive":ceili(b.at*4.)*15})
		return trips

func _init(economy):
	sim=economy
	CLASSES=sim.HULLS.keys()
	for port in sim.PORTS:
		var id=port[0].to_lower().replace(" ","_")
		destinations[id]={"id":id,"city":port[0],"hours":port[1],"tier":port[2]}

func now():return sim.g.now()*60.
func ports():return destinations.values()
func tier(id):return destinations[id].tier
func supports(id):return sim.e.fleet.any(func(b):return sim.suitable(b,destinations[id]))
func sales_level():return 1 # Estate ports use hull eligibility, without a sales level gate.
func contract(id):
	for o in sim.e.signed:
		if o.id==id:return {"port":o.city.to_lower().replace(" ","_")}
	return {}
func open_contracts():
	return sim.e.signed.map(func(o):return contract(o.id))
func fastest_ship(port):
	var best=""
	for b in sim.e.fleet:
		if sim.suitable(b,port) and (not best or sim.HULLS[b.kind][3]<sim.HULLS[best][3]):
			best=b.kind
	return best

func voyage_minutes(port):
	var kind=fastest_ship(port)
	return ceili(sim.HULLS[kind][3]*port.hours*4.)*15 if kind else 0

# A port's minimum hull and the ship that sets its ETA may be different.
# The legacy chart rounds times down to entire hours, masking faster ships.
func lane_label(port):
	if port.tier>sim.Office.level(sim.g):return sim.Office.NAMES[port.tier]
	var kind=fastest_ship(port)
	if not kind:return "Needs "+sim.HULLS[CLASSES[port.tier]][0].split(" ")[-1]
	var minutes=voyage_minutes(port)
	var name=sim.HULLS[kind][0].split(" ")[-1]
	return "%s • %.2f wk"%[name,minutes/1440.]
