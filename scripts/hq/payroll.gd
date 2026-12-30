extends RefCounted
## One work week. Negotiated pay stays fixed even when a specialist changes jobs.
static func regular(level):
	return 8+4*int(level)

static func wage(person,level=null):
	if person.get("status","active")=="captured":return 0
	if person.has("salary"):return int(person.salary)
	return regular(person.level if level==null else level)

static func total(roster):
	var sum=0
	for person in roster:sum+=wage(person)
	return sum
