extends RefCounted
## Office milestones use completed, operational structures and paid receipts.
## A promotion never rewrites contracts or offers already on the board.
const NAMES=["Plantation","Regional Company","Industrial Company","Banana Empire"]
const TERMS=preload("res://scripts/town/company_rules.gd").OFFICE
const ROUTES=["Havana & New Orleans","Miami & Houston","New York & Boston","Liverpool"]
const HULLS=["Wooden schooner","Coastal steamer","Tramp freighter","Great White liner"]
const LIMITS=[320,640,1600,4000]
const PREMIUM=[0.,7.5,18.75,26.25]
const P=preload("res://scripts/overhead/production.gd")

static func projects(g):
	var cm=g.community
	var n=g.town.civic.get("freight_works",{}).size()
	for id in cm.structures:
		if id in ["road","bed","workbench","barricade"] or "wall" in id: continue
		n+=cm.count(id)
	return n

static func metrics(g):
	var t=g.town
	var paid=t.trade.contracts.filter(func(o): return o.state=="done").size()
	var known=t.civic.get("varieties",[]).filter(func(v):return v not in ["","Gros Michel"]).size()
	return [t.money,projects(g),maxi(paid,g.main.company.competition.s.orders),known]

static func eligible(values,era):
	if era<1 or era>=TERMS.size(): return false
	for j in 4:
		if values[j]<TERMS[era][j]: return false
	return true

static func ready(g,era):
	return g.town.civic.get("shipping",false) and era==int(g.town.civic.office_era)+1 and eligible(metrics(g),era)

static func promote(g,era):
	if not ready(g,era): return
	var t=g.town
	if not t.book(-TERMS[era][0],"civic",NAMES[era]+" office","office:%d"%era): return
	t.civic.office_era=era
	t.trade.changed.emit()
	g.main.story.wire.notice(NAMES[era].to_upper(),ROUTES[era]+" open on the next board. Inspect "+HULLS[era]+" requirements in Fleet.")

static func rows(panel):
	var g=panel.office.main.campaign
	var t=g.town
	var c=t.civic
	var era=int(c.get("office_era",0))
	var items=[{"band":c.company+"   /   "+NAMES[era]},
		{"line":"Office premium   •   +$%.2f per crate"%PREMIUM[era],"value":"Orders up to %d crates"%LIMITS[era]},
		{"say":"Open ports   •   "+"   /   ".join(ROUTES.slice(0,era+1))}]
	if era>=3: return items
	var next=era+1
	var values=metrics(g)
	var needs=TERMS[next]
	var rows2=[]
	for j in 4:
		var prefix="$" if j==0 else ""
		rows2.append([["Cash","Finished projects","Paid orders","New varieties"][j],prefix+str(values[j]),prefix+str(needs[j]),"Ready" if values[j]>=needs[j] else "Short "+prefix+str(needs[j]-values[j])])
	items.append({"band":"Expand to "+NAMES[next]})
	items.append(P.table(["Requirement","Today","Target","Status"],rows2))
	items.append({"say":"%s   •   %s   •   up to %d crates   •   +$%.2f per crate"%( [ROUTES[next],HULLS[next],LIMITS[next],PREMIUM[next]] )})
	items.append({"say":"Complete buildings and transport projects count. Roads and wall segments are excluded. New offers start tomorrow. Signed prices stay fixed.","size":12})
	if not c.get("shipping",false): items.append({"say":"Welcome the fishing crew to open the export office."})
	var confirm=panel.office_confirm==next
	var actions=[]
	if confirm and ready(g,next):
		actions=[P.action("Pay $%d   •   $%d left"%[needs[0],t.money-needs[0]],promote.bind(g,next)),P.action("Cancel",panel.confirm_era.bind(-1))]
	else:
		actions=[P.action("Upgrade office   $%d"%needs[0],panel.confirm_era.bind(next),false,not ready(g,next)),P.go(g,"Fleet"),P.go(g,"Lab"),P.go(g,"Shipping")]
	items.append({"buttons":actions})
	return items
