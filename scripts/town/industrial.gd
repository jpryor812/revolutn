extends RefCounted
## Persistent economics shared by the simulation and management screens.
const SCHEMA := 1
const YIELDS := [1,2,3,5,10]
const YIELD_COSTS := [0,250,1500,7500,30000]
const EXPANSIONS := {4:25,8:50}
const GENERAL_LIMIT := 12
const DEDICATED := 2
const CYCLE := 360.
const MIN_CYCLE := 120.
const SHED := 16
const EXPORT_HOURS := 48.

static func migrate(t, version:int) -> void:
	var c:Dictionary=t.civic
	c.industrial_version=SCHEMA
	if not c.has("transactions"): c.transactions={}
	if not c.has("drivers"): c.drivers={}
	if not c.has("estates"): c.estates={}
	c.yield_level=clampi(int(c.get("yield_level",0)),0,YIELDS.size()-1)
	if version<4:
		c.slots=GENERAL_LIMIT if c.get("expanded",false) else clampi(int(c.get("slots",8)),4,GENERAL_LIMIT)
		c.expanded=false
	for i in t.ledger.size():
		var line:Dictionary=t.ledger[i]
		if line.id=="": line.id="legacy:%d"%i
		if line.id.begins_with("event:"): c.transactions[line.id.trim_prefix("event:")]=true
	for x in t.crates:
		t._next_crate=maxi(t._next_crate,int(x.id)+1)
	estates(t)

static func estates(t) -> Dictionary:
	var c:Dictionary=t.civic
	if not c.has("estates"): c.estates={}
	if not c.estates.has("bay") and (c.get("bay","") in ["home","race"] or (not c.has("bay") and c.get("crew",[]).size()==2)):
		c.estates.bay={"name":"Bahía Bonita","trees":4,"capacity":SHED,"stock":[],"next":t.trade.now()+CYCLE,"distance":160,"defense":0}
	return c.estates
