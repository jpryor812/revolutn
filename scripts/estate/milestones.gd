extends RefCounted
## Queue ids, never scenes or callbacks. A save during a fight can still
## deliver the choice after combat. Multiple gains share one visit to Skills.
const Catalog=preload("res://scripts/estate/field_catalog.gd")
const Paper=preload("res://scripts/ui/paper.gd")
const Review=preload("res://scripts/estate/review.gd")
const Train=preload("res://scripts/town/job_training.gd")
const Portrait=preload("res://scripts/town/recruit_portrait.gd")

static func available(cm):
	var ids=[]
	for d in Catalog.Pieces.pieces():
		if d.get("rank",0)>cm.rank("Builder"): continue
		if cm.t.Shops.lock_reason(d.id,cm.progress().level,cm.rank("Builder")): continue
		ids.append(d.id)
	return ids

static func enqueue(cm,before):
	var state=cm.c.estate
	for id in available(cm):
		if id in before: continue
		if not state.has("unlocks"): state.unlocks=[]
		if id not in state.unlocks: state.unlocks.append(id)

static func offer(g):
	var s=g.state
	if s.get("intro",false) or not g.planning() or g.m.story.card.is_open or g.m.management.active or g.m.build_mode.enabled: return
	var cm=g.m.campaign.community
	if s.get("level_pending",false):
		s.erase("level_pending")
		if cm.points()>0:
			g.m.story.card.open(cm.level_card)
			return
	var ids=s.get("unlocks",[])
	if ids:
		s.erase("unlocks")
		g.m.story.card.open(unlock_card.bind(g,ids,0))

static func unlock_card(g,ids,i):
	var d=Catalog.Pieces.get_def(ids[i])
	var rows=[{"custom":blueprint.bind(g,d)},{"text":"Place "+d.name,"do":place.bind(g,d.id)}]
	if ids.size()>1:
		rows.append({"text":"Next building   •   %d / %d"%[i+1,ids.size()],"do":cycle.bind(g,ids,(i+1)%ids.size())})
	return {"title":d.name,"who":"NEW PLANS   /   "+Catalog.group(d).to_upper(),"items":rows,"width":760.,"close":"Build later"}

static func cycle(g,ids,i):
	g.m.story.card.open(unlock_card.bind(g,ids,i))

static func place(g,id):
	g.m.story.card.close()
	g.m.management.field.open(Catalog.group(Catalog.Pieces.get_def(id)),id)
	if g.m.management.field.visible: g.m.management.field.place(id)

static func spread(art):
	var paper=Review.box(null,false,16)
	paper.custom_minimum_size.x=695
	var mount=Review.pad(paper,Color("d8ebdc"),12)
	mount.clip_contents=true
	mount.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	art.custom_minimum_size=Vector2(260,260)
	mount.add_child(art)
	var facts=Review.box(Review.pad(paper,Review.LIGHT,18),true,10)
	return [paper,facts]

static func blueprint(_act,g,d):
	var item=Catalog.piece(g,d)
	var layout=spread(Catalog.icon(item,g.m))
	var facts=layout[1]
	Review.text(facts,"BUILDER  %d"%g.m.campaign.community.rank("Builder"),16,Review.FOREST,Paper.plate())
	facts.add_child(Paper.label(Catalog.benefit(d),20,Paper.INK,Paper.typed_bold(),true))
	Review.line(facts,"Health","%d HP"%d.health)
	if d.get("price",0): Review.line(facts,"Price",item.price)
	var def=g.m.build_mode.priced(d)
	for key in def.cost:
		var have=g.t.stock.count(key)
		Review.line(facts,"Metal" if key=="scrap_metal" else key.capitalize(),"%d / %d"%[have,def.cost[key]],Review.RED if have<def.cost[key] else Review.FOREST)
	return layout[0]

static func profile(office,id):
	var p=office.town.person(id)
	if not p: return
	office.main.story.card.open(func():return {"title":p.name,"who":"PERSONNEL   /   PUERTO PLATANERA","items":[{"custom":employee.bind(office.town,p)}],"width":780.,"close":"Return to hiring"})

static func employee(_act,t,p):
	var art=Portrait.new()
	art.clip_contents=true
	art.person={"name":p.name,"role":{"guard":"Mercenary","farmer":"Agronomist","botanist":"Botanist","shipper":"Negotiator","miner":"Engineer"}.get(p.job,"Resident")}
	var layout=spread(art)
	var facts=layout[1]
	var job=p.job
	Review.text(facts,t.JOB_NAMES.get(job,"Available").to_upper(),18,Review.FOREST,Paper.plate())
	Review.line(facts,"Talent",t.JOB_NAMES.get(p.talent,p.talent.capitalize()))
	if p.hired and job!="idle":
		Review.line(facts,"Job level",str(t.level(p,job)))
		Review.line(facts,"Daily wage",Paper.dollars(t.wage_at(t.own_level(p,job))))
		Review.line(facts,"Contribution",t.job_output(p,job))
		var left=Train.remaining(t,p,job)
		var training="Top level" if not left else "%d workdays"%ceili(left/1440.)
		if left and not p in Train.active(t): training="On hold"
		Review.line(facts,"Next promotion",training)
	var record=t.civic.estate.get("careers",{}).get(p.id,{})
	Review.line(facts,"Days on staff",str(record.get("days",0)))
	Review.line(facts,"Promotions",str(record.get("promotions",0)))
	return layout[0]

static func career(g,id):
	if not g.state.has("careers"): g.state.careers={}
	var table=g.state.careers
	if not table.has(id): table[id]={"days":0,"promotions":0}
	return table[id]

static func promoted(kind,details,g):
	if kind!="trained" or not g.t.civic.has("estate") or g.t.trade.projecting: return
	var rec=career(g,details.id)
	rec.promotions+=1
	if not g.state.has("promotions"): g.state.promotions=[]
	g.state.promotions.append("%s   ·   %s L%d"%[details.name,g.t.JOB_NAMES.get(details.job,details.job),details.level])

static func close_shift(g):
	for p in g.t.present():
		if p.hired:
			var rec=career(g,p.id)
			rec.days+=1
