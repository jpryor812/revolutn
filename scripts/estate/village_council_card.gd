extends RefCounted
## The overhead campaign council broadside, bound to live village requests.
const Print=preload("res://scripts/estate/company_print.gd")
const Poster=preload("res://scripts/estate/village_poster.gd")
const Paper=Print.Paper

const MATRIARCHS=["Doña Luz","Doña Consuelo","Doña Carmen","Doña Mercedes","Doña Rosa","Doña Isabel"]
const DISTRICTS={
	"fish":["Fishing","A trawler caught the General’s customs men cutting our nets. We want the pier back."],
	"farm":["Agricultural","The army is taking the whole harvest. Help us keep the next one."],
	"mine":["Mining","Our ore carts never make it past the checkpoint. Help us open the road."],
	"timber":["Logging","They took our saws and are cutting the valley bare. We can rebuild together."],
	"military":["Mountain","Our sentries are outnumbered. Stand with us and we will share our ammunition."],
	"stone":["Quarry","The army wants the stone for its prison. We want it for homes. Help us hold the quarry."],
	"industrial":["Industrial","The garrison shut down our machine shop. Hold the bridge while we restart the presses."],
	"commercial":["Commercial","The General blocked our market road. Help the merchants get back to the square."],
}

static func present(_act,visit,i):
	var g=visit.game.league
	var v=g.s.villages[i]
	var win=v.owner==0
	# Preview the same district the freight ledger will create on signature.
	var site=g.t.civic.estates.get(v.get("site",""),{})
	if not site:
		site={"name":v.name,"capacity":16,"trees":4+int(v.get("planted",0))}
		g.t.Freight.District.initialize(g.t,site,"v%d"%i,v)
	var kind=site.district
	var d=DISTRICTS[kind]
	var page=Print.box(null,true,10)
	page.custom_minimum_size.x=1040
	var header=Print.box(page,false,0)
	var poster=Poster.new(kind,i,win)
	header.add_child(poster)
	var title=Print.box(poster,true,6)
	title.position=Vector2(28,28)
	title.size.x=331
	Print.text(title,"◆    PARTNER VILLAGE" if win else ("◆    EXISTING PARTNERSHIP" if v.owner>0 else "◆    VILLAGE UNDER ATTACK"),15,Print.GOLD,Paper.typed_bold())
	Print.text(title,v.name,34,Print.LIGHT,Paper.stencil())
	Print.text(title,MATRIARCHS[(i+4)%MATRIARCHS.size()]+"   /   Matriarch",18,Print.GOLD)
	var speech="Thank you for standing with us. Let’s keep the road to Platanera open." if win else ("We already have a trading partner. Show us what your company can offer." if v.owner>0 else d[1])
	title.add_child(Paper.label("“"+speech+"”",17,Print.LIGHT,ThemeDB.fallback_font,true))
	var perks=Print.box(Print.pad(header,Print.FOREST,18),true,7)
	perks.alignment=BoxContainer.ALIGNMENT_CENTER
	var district=Print.box(perks,false,10)
	district.add_child(Print.Stock.new({"farm":"farm","fish":"crates","stone":"stone","military":"soldiers","industrial":"packing","mine":"metal","timber":"wood","commercial":"Shipping"}[kind]))
	Print.text(district,d[0],20,Print.GOLD,Paper.stencil()).size_flags_vertical=Control.SIZE_SHRINK_CENTER
	Print.text(perks,"%d residents   •   %d m away"%[site.population,roundi(g.place(i+3).distance_to(g.VL.RL.CENTER))],15,Print.LIGHT)
	perks.add_child(HSeparator.new())
	Print.text(perks,"PARTNER BENEFITS",14,Print.GOLD,Paper.typed_bold())
	perks.add_child(Paper.label(g.benefit_text(v),16,Print.LIGHT,ThemeDB.fallback_font,true))
	perks.add_child(Paper.label("30 rounds per 12 crates received" if kind=="military" else g.t.Freight.District.DISTRICTS[kind][2],15,Print.LIGHT,ThemeDB.fallback_font,true))
	Print.text(perks,"%d crates/day for pickup"%g.t.Freight.District.daily(g.t,site),15,Print.GOLD)
	var row=Print.box(page,false,9)
	var threat="%d soldiers"%g.defense_size(v) if v.owner<0 else g.firm(v.owner)
	var request=visit.request_title(v) if v.owner<0 else ("Partnership" if win else "Rival agreement")
	if v.owner<0 and not g.requests_done(v):
		request={"plant":"Plant three trees","beds":"Three-bed house"}.get(v.tasks[0].key,request)
	var share=v.rate if v.rate else g.t.trade.partner_percent()
	for stat in [["soldiers","Ambush" if v.owner<0 else "Partner",threat],["farm","Council",request],["Shipping","Export share","%d%% of revenue"%share]]:
		var item=Print.box(Print.pad(row,Color("ebdfbd"),12),false,12)
		item.add_child(Print.Stock.new(stat[0]))
		var words=Print.box(item,true,2)
		Print.text(words,stat[1],14,Print.MUTED)
		Print.text(words,stat[2],18,Print.RED if stat[0]=="soldiers" else Print.FOREST,Paper.typed_bold())
	return page
