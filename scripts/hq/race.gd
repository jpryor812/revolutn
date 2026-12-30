extends Node
const Perks=preload("res://scripts/hq/specialist_perks.gd")
const Payroll=preload("res://scripts/hq/payroll.gd")
const Firms=preload("res://scripts/hq/rival_firms.gd")
const EstateTime=preload("res://scripts/hq/estate_time.gd")
const Rules=preload("res://scripts/hq/estate_recruiting.gd")
const Classic=Rules.Classic
const Founder=preload("res://scripts/town/founder.gd")
## Weekly company accounts and recruiting. The same named competitors bid for
## specialists, finance their own growth, and challenge for the palace.
var specialists=preload("res://scripts/hq/specialist_book.gd").new()
const JOBS=["builder","salesperson","farmer","guard","botanist","scout","recruiter"]
const GROUPS=["Settlement","Defense","Commerce","Partnerships","Agriculture"]
const GOALS=[
	["Residents",18],["Residents",30],["Happiness",60],["Specialists",3],["Completed buildings",30],
	["Knockouts",100],["Successful defenses",5],["Knockouts",300],["Successful defenses",9],["Successful defenses",14],
	["Orders paid",30],["Gross exports",250000],["Ships",4],["Gross exports",750000],["Ships",6],
	["Partners",1],["Partners",2],["Partners",3],["Partners",4],["Partners",5],
	["Trees",80],["Trees",160],["Crates grown",20000],["New varieties",3],["New varieties",6]]
const STAKE=500000
var g
var r
var selected=-1
var last=0.

func setup(root):
	g=root
	specialists.setup(self)
	restore()

func restore():
	var s=g.s
	if not s.has("race"):
		s.race={"cards":[],"marks":[],"win":"","retry":0.,"next":24.,"interviews":0,"threat":-1,"until":0.,"count":0,"review":0.}
		for i in 3:s.rivals[i].merge({"fleet":1,"plots":4,"staff":12,"specials":0,"reserve":0,"revenue":0,"dividends":0})
	Firms.restore(s)
	r=s.race
	r.perks={}
	selected=-1
	if not r.has("next_rival"):
		r.next_rival=g.now()+14*24
		for p in staff():
			p.radio_progress=clampf(r.review/72.,0.,1.)
			break
	for c in r.cards:
		if c.winner=="Your company" and c.get("role","") in Perks.EFFECTS:r.perks[c.role]=true
		if not c.winner:
			if not c.has("likes"):c.close=ceilf(c.start/24.)*24.+Rules.ROUND*Rules.WEEKS
			Rules.make_rounds(c,int(s.seed))
			Rules.refresh_shares(c)
	last=g.now()

func open_contest(announce=true,finder=0):
	var n=int(r.count)
	var job=JOBS[n%JOBS.size()]
	var name=specialists.candidate(job,n)
	var start=ceilf(g.now()/24.)*24.
	var end=start+Rules.ROUND*Rules.WEEKS
	r.cards.push_front({"name":name,"role":job,"level":5+n%3,"start":start,"close":end,"daily":0,"used":[],"last":-1,"winner":"","scores":[],"id":n,"bid":0})
	r.cards.front().finder=finder
	Rules.make_rounds(r.cards.front(),int(g.s.seed))
	r.count+=1
	if announce and finder==0:
		choose(n)
		g.pause_event("Specialist found","Our scout found %s, a level %d %s. Start with a 10-point lead and compete over four weeks."%[name,r.cards.front().level,job],[["Review offer",g.show_page.bind("Recruiting")],["Later",Callable()]])
	elif announce:g.note(name+"   •   "+job.capitalize()+" looking for work. Offers open in Recruiting.")

func arrive():
	var name=["Ángel","Julia","Fermín","Marta","Álvaro","Felipe","Ester","Yara"][int(r.interviews)%8]+" "+str(int(r.interviews)+1)
	var job=JOBS[(int(r.interviews)*5+2)%JOBS.size()]
	r.interviews+=1
	g.landing.enqueue(g.make_worker(name,job,3))

func daily(defer_recruiting=false):
	preload("res://scripts/hq/company_trade.gd").collect(g)
	preload("res://scripts/hq/contract_market.gd").close(g.economy)
	var s=g.s
	for i in 3:
		var f=s.rivals[i]
		Firms.operate(g.economy,f,i,s.week,g.economy.Market.era(s.week-1))
		if f.score>=20 and f.cash>=STAKE and r.threat<0 and r.win=="":
			f.cash-=STAKE
			r.threat=i
			r.until=g.now()+168.
			g.pause_event("Palace challenge",f.name+" has committed $500,000. Their assault begins in seven weeks. Prepare your own attack before then.",[])
	if r.threat>=0 and g.now()>=r.until and r.win=="":
		var rival=s.rivals[int(r.threat)]
		r.threat=-1
		if rival.score>=22:
			r.win=rival.name
			g.pause_event("The palace has fallen",r.win+" overthrew the General. You may keep managing the estate.",[])
		else:g.note(rival.name+" lost at the palace and must fund another campaign.")
	if not defer_recruiting:close_round()

func close_round():
	for c in r.cards:
		if c.winner:continue
		c.was=specialists.order_for(c).find(0)
		advance_rivals(c)
		if g.now()>=c.close:decide(c)
	if g.now()>=r.next_rival:
		open_contest(true,1+(int(r.next_rival/336.)-1)%3)
		r.next_rival+=336.

func powered_towers():
	return g.sites("radio").size() if g.sites("generator") else 0

func staff():
	return g.workers("recruiter").slice(0,powered_towers())

func recruit_hours(level):
	var hours=(168.-8.*(clampi(level,1,10)-1))/(1.25 if Founder.owned(g.s,21) else 1.)
	return hours*.85 if Perks.has(g.s,"recruiter") else hours

func next_arrival(p):
	return (1.-p.get("radio_progress",0.))*recruit_hours(p.level)

func recruit_bonus():
	var power=0
	for p in staff():power+=p.level
	var base=mini(15,power)+3*mini(1,g.sites("embassy").size())
	if Founder.owned(g.s,20):base+=5
	if Founder.owned(g.s,22):base+=mini(3,g.sites("park").size())
	return base

func share_rate():
	return Rules.SHARE_RATE*g.s.people.filter(func(p):return p.get("contract_share",false) and p.status!="captured").size()

func week(c):
	return clampi(floori((g.now()-c.start)/Rules.ROUND),0,Rules.WEEKS-1)

func refresh_pitches(c):
	# Interest is fixed. Every revealed topic uses the latest grade at signing.
	if c.winner:return
	c.round=week(c)
	if not c.pitches:return
	var amounts=Rules.amounts(g)
	for p in c.pitches:
		p.points=Classic.pitch_points(c.likes[p.id],Rules.grade(p.id,amounts[p.id]))

func pitches_left(c):
	return Classic.PITCHES-c.pitches.filter(func(p):return p.turn==week(c)).size()

func promises_left(c):
	var weekly=Classic.PROMISES_A_DAY-c.promises.filter(func(p):return p.turn==week(c)).size()
	var possible=Classic.PROMISES.size()-int(c.role=="scout")-c.promises.size()
	return maxi(0,mini(weekly,possible))

func has_entry(items,id):
	return items.any(func(p):return p.id==id)

func pitch(c,k):
	if c.winner or g.now()>=c.close or k<0 or k>=Rules.TOPICS.size() or pitches_left(c)<=0 or has_entry(c.pitches,k):return
	c.pitches.append({"id":k,"turn":week(c),"points":0.})
	refresh_pitches(c)

func promise(c,id):
	if c.winner or g.now()>=c.close or promises_left(c)<=0 or has_entry(c.promises,id):return
	var p=Rules.promise(id)
	if not p or (id=="job" and c.role=="scout"):return
	var down=Rules.promise_cost(p)
	if not g.pay(down):return
	c.promises.append({"id":id,"turn":week(c),"points":p.points,"rest":down})
	refresh_pitches(c) # A deposit can change a previously pitched cash grade.

func interested(c):
	return c.get("finder",-1)==0 or c.get("daily",0)>0 or c.get("bid",0)>0 or c.get("pitches",[]).size()>0 or c.get("promises",[]).size()>0

func adjust(c,n):
	if c.winner or g.now()>=c.close:return
	c.daily=clampi(c.daily+n,0,40)

func pitch_total(c):
	return c.pitches.reduce(func(total,p):return total+p.points,float(c.bid))

func promise_total(c):
	return c.promises.reduce(func(total,p):return total+p.points,0)

func owed(c):
	return c.promises.reduce(func(total,p):return total+p.rest,0)

func advance_rivals(c):
	# One pitch on days 1, 3 and 5 of each week. The discovery bonus is immediate.
	var days=mini(28,7*floori((g.now()-c.start)/Rules.ROUND))
	while c.rival_days<days:
		c.rival_days+=1
		var day=int(c.rival_days-1)%7
		for i in 3:
			var f=g.s.rivals[i]
			if day==0 and c.rival_days==1:
				c.rival_terms[i]=mini(20,5+i+int(f.score/2.)+int(c.level/2.))
			if day in [0,2,4]:
				var k=(int(c.rival_days/7)*3+int(day/2.)+i*3)%12
				var grade=Classic.rival_grade(i+1,k,ceili(g.s.week/3.))
				if k==2:grade=Rules.grade(k,f.partners)
				if k==3:grade=Rules.grade(k,f.cash)
				if k==8:grade=Rules.grade(k,f.orders)
				if k==10:grade=Rules.grade(k,f.staff)
				c.rival_points[i]+=Classic.pitch_points(c.likes[k],grade)
			if day==2 and c.rival_days<=17:
				var deal=Rules.promise(Classic.PROMISES[i+int(c.rival_days/7)+1].id)
				var deposit=Rules.promise_cost(deal)
				if f.cash>=deposit*2+3000:
					f.cash-=deposit
					c.rival_promises[i].append({"id":deal.id,"points":deal.points,"rest":deposit})
					c.rival_points[i]+=deal.points

func score(c):
	if c.winner:return c.scores
	refresh_pitches(c)
	var scores=[c.daily*Classic.PER_DOLLAR+pitch_total(c)+promise_total(c)+recruit_bonus()]
	for i in 3:scores.append(c.rival_points[i]+c.rival_terms[i]*Classic.PER_DOLLAR)
	if c.finder>=0:scores[c.finder]+=Classic.FINDER
	return scores

func decide(c):
	if c.winner:return
	advance_rivals(c)
	var result=score(c)
	var reason=""
	var earned=result[0]
	if c.daily==0:
		# Keep earned points in the archive, but exclude a missing salary
		# from the signing comparison even when every company scores zero.
		result[0]=-1
		reason="No salary offered. You earned %s points but did not qualify."%specialists.points_text(earned)
	# Re-rank if a winning company cannot cover its outstanding promises.
	var rank=-1
	while true:
		rank=result.find(result.max())
		if c.finder>=0 and result[c.finder]==result.max():rank=c.finder
		var company=g.s if rank==0 else g.s.rivals[rank-1]
		var deals=c.promises if rank==0 else c.rival_promises[rank-1]
		var bill=0
		var broken=false
		for p in deals.duplicate():
			if company.cash>=bill+p.rest:
				bill+=p.rest
				continue
			deals.erase(p)
			result[rank]-=p.points
			if rank==0:reason="Unaffordable promises lost their points."
			broken=true
		if broken:continue
		if rank==0:g.pay(bill)
		else:company.cash-=bill
		break
	if c.daily==0:result[0]=earned
	c.scores=result
	c.winner_index=rank
	if rank==0:
		var p=g.add_worker(c.name,c.role,c.level,true)
		specialists.move_in(c,p)
		p.salary=c.daily
		if has_entry(c.promises,"job"):p.pledged_role=c.role
		if has_entry(c.promises,"share"):p.contract_share=true
		if p.role=="scout":g.council.normalize_scouts()
		c.winner="Your company"
		if not Perks.has(g.s,c.role):
			r.perks[c.role]=true
			reason="Permanent company perk   •   "+Perks.EFFECTS[c.role]+("\n"+reason if reason else "")
		g.earn(12)
		g.town.stats()
		g.economy.recompute()
	else:
		var f=g.s.rivals[rank-1]
		f.specials+=1
		if has_entry(c.rival_promises[rank-1],"share"):f.shares=f.get("shares",0)+1
		f.special_pay=f.get("special_pay",0)+c.rival_terms[rank-1]
		c.winner=f.name
		if not reason:reason="The finder won the tie." if result[rank]==result[0] else "You finished %.2f points behind."%(result[rank]-result[0])
	var tally=""
	for i in 4:
		tally+="\n%s    %.2f"%["You" if i==0 else g.s.rivals[i-1].name,result[i]]
	if reason:c.reason=reason
	var line=c.name+" signed with "+c.winner
	g.note(line)
	g.pause_event("Recruiting result",line+"."+tally+"\n"+reason,[["View recruiting",g.show_page.bind("Recruiting")],["Continue",Callable()]])

func choose(id):
	selected=id
	g.ui.scroll.scroll_vertical=0

func recruitment(ui):
	var crew=staff()
	ui.heading("Radio office   •   %d staffed / %d towers"%[crew.size(),g.sites("radio").size()])
	if not powered_towers():ui.text("Build a generator and radio tower under Build → Company. One generator powers all recruiting towers.")
	if not crew:ui.text("Each recruiter needs a radio tower. Level 1 takes %s per arrival with current bonuses."%EstateTime.days(recruit_hours(1)))
	for p in crew:ui.row("%s   •   L%d"%[p.name,p.level],"Next arrival in "+EstateTime.days(next_arrival(p)))
	if g.sites("radio").size()<g.workers("recruiter").size():ui.text("Build another radio tower to put the waiting recruiters to work.")
	if r.perks:
		ui.heading("Permanent company perks")
		for role in r.perks:ui.row(role.capitalize(),Perks.EFFECTS[role])
	ui.heading("Specialist offers")
	if r.cards:ui.action("All specialists",specialists.all_files)
	var active=r.cards.filter(func(c):return not c.winner)
	if active.is_empty():ui.text("Assign a scout to specialists in Hiring. The company that finds a specialist starts with 10 points.")
	else:
		var target=active.front()
		for c in active:
			if c.id==selected:target=c
		selected=target.id
		for c in active:
			ui.action("%s   •   %s L%d   •   %d wk left"%[c.name,c.role.capitalize(),c.level,ceili((c.close-g.now())/24.)],specialists.present.bind(c))
	ui.heading("Signed specialists   •   your score / winning score")
	for c in r.cards:
		if c.winner:ui.action("%s   •   %s   %s"%[c.name,c.winner,specialists.result_text(c)],specialists.present.bind(c))

func progress():
	var s=g.s
	var ps=s.villages.filter(func(v):return v.partner).size()
	var tree=g.sites("farm").size()*10
	var people=g.population()
	var fruit=s.varieties.size()-1
	var ships=s.econ.fleet.size()
	return [people,people,s.happy,s.people.filter(func(p):return p.special and p.status=="active").size(),s.built,s.kills,s.wins,s.kills,s.wins,s.wins,s.orders,s.sales,ships,s.sales,ships,ps,ps,ps,ps,ps,tree,tree,s.econ.picked,fruit,fruit]

func ready_count(group):
	var total=0
	for i in range(group*5,group*5+5):
		if i in r.marks:total+=1
	return total

func eligible():
	if r.win or r.marks.size()<20 or g.s.cash<STAKE or r.retry>g.now() or g.battle or g.mission:return false
	for i in 5:
		if ready_count(i)<3:return false
	return true

func tick(h):
	for p in staff():
		p.radio_progress=p.get("radio_progress",0.)+h/recruit_hours(p.level)
		if p.radio_progress>=1.-.000001 and not g.battle and not g.mission:
			p.radio_progress=maxf(0.,p.radio_progress-1.)
			arrive()
	if g.now()<last+.5:return
	last=g.now()
	for c in r.cards:
		if not c.winner:
			if week(c)>c.get("announced_round",0):
				c.announced_round=week(c)
				g.note("Recruiting   •   %s   •   Week %d opens this week"%[c.name,week(c)+1])
			if c.pitches:refresh_pitches(c)
	var data=progress()
	for i in data.size():
		if data[i]>=GOALS[i][1] and not r.marks.has(i):
			r.marks.append(i)
			g.earn(15)
			g.note("%s   •   %s %d   •   %d of 20"%( [GROUPS[int(i/5)],GOALS[i][0],GOALS[i][1],r.marks.size()] ))

func standings():
	var top=g.s.rivals[0]
	for other in g.s.rivals:
		if other.score>top.score:top=other
	return "You %d    /    %s %d"%[r.marks.size(),top.name,top.score]

func race_alert():
	if r.win:return ["Winner   •   "+r.win,"Competition"]
	if r.threat>=0:
		return ["%s attacks palace in %d wk"%[g.s.rivals[r.threat].name,maxi(0,ceili((r.until-g.now())/24.))],"Republic"]
	if eligible():return ["Palace assault available","Republic"]
	var target={}
	for c in r.cards:
		if not c.winner and c.close>g.now() and (not target or c.close<target.close):target=c
	if target:
		return ["%s   •   %s in %d wk"%[target.name,"Offer closes" if target.daily else "Recruiting closes",ceili((target.close-g.now())/24.)],"Recruiting"]
	return ["Path to the palace   •   %d / 20"%r.marks.size(),"Republic"]

func ledger_panel(ui):
	ui.heading("Competition   •   milestones")
	ui.action(standings()+"    •    All companies",g.show_page.bind("Competition"))
	var alert=race_alert()
	ui.action(alert[0],g.show_page.bind(alert[1]))

const GOAL_HELP={
	"Residents":"Everyone living in your village counts. Captured residents count again when they return.",
	"Happiness":"This is the village’s total happiness score. Check Needs for shortages and requests that can improve it.",
	"Specialists":"Win specialist offers in Recruiting. Only active specialists on your staff count.",
	"Completed buildings":"Finish new construction. Repairs and rebuilding the same design on the same spot do not count again.",
	"Knockouts":"Enemies knocked out in combat count, including those defeated by your defenders.",
	"Successful defenses":"Repel attacks at your own settlement. Battles at other villages do not advance this goal.",
	"Orders paid":"Deliver every crate in an order. A convoy counts as one order when it returns with payment.",
	"Gross exports":"This adds up delivery payments before partner and specialist shares. Local shop sales do not count.",
	"Ships":"Each vessel you own counts once, from the first schooner to the largest liner. Compare ships under Commerce.",
	"Partners":"Complete a village’s agreement and win its defense. Only current partnerships count toward the target.",
	"Trees":"Each completed, functioning grove counts as ten trees. Finish construction or repair ruined groves to raise the count.",
	"Crates grown":"These are crates picked on your farm. Fruit left unpicked, purchased crates and partner deliveries do not count.",
	"New varieties":"Finish projects in the Research lab. Your starting banana variety is excluded."
}

func info_icon(parent,title,detail):
	var b=Button.new()
	b.text="i"
	b.tooltip_text=detail
	b.accessibility_name="Explain "+title
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.custom_minimum_size=Vector2(20,20)
	b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size",13)
	var paper=preload("res://scripts/ui/paper.gd")
	for state in ["normal","hover","pressed","focus"]:
		var ink=Color("175345")
		b.add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color",ink)
		b.add_theme_stylebox_override(state,paper.sheet(Color("fff6d8") if state=="normal" else Color("f8cd58"),ink,1,0,12))
	b.pressed.connect(g.pause_event.bind(title,detail,[["Back to Revolution",Callable()]]))
	parent.add_child(b)

func explain(ui,key,title,detail):
	if key!="Republic":return
	var body=ui.body
	var content=body.get_child(-1)
	var strip=HBoxContainer.new()
	body.remove_child(content)
	body.add_child(strip)
	strip.add_child(content)
	content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	info_icon(strip,title,detail)

func explain_companies(ui,rows):
	var grid=ui.body.get_child(-1)
	var columns=grid.columns
	grid.columns=columns+1
	for i in rows.size()+1:
		if i==0:
			info_icon(grid,"Company standings","Ranked by milestones earned. Orders are completed contracts, partners are current allies and cash is the money available to spend.")
		else:
			var row_data=rows[i-1]
			var detail="Rival scores reflect partners, a specialist hire, ships, completed exports, farmland and campaign time. A rival with 20 milestones and $500,000 can launch a palace challenge."
			if row_data[0]=="Your company":detail="You have %d of the 20 required milestones. You also need three in each group and $500,000 in cash to mobilize."%r.marks.size()
			info_icon(grid,row_data[0],detail)
		grid.move_child(grid.get_child(-1),i*grid.columns+columns)

func panel(ui,key):
	if key=="Recruiting":
		recruitment(ui)
		return
	ui.heading("Road to the palace   •   %d / 20 milestones"%r.marks.size())
	explain(ui,key,"Road to the palace","Each of the 25 goals below is worth one milestone and 15 XP. A check mark stays earned even if the current number later falls.")
	ui.text("Earn at least three milestones in each group and twenty overall. Commit $500,000 to lead every available citizen against the General.")
	explain(ui,key,"Qualifying for the assault","Three in each of the five groups gives you 15 milestones. Earn five more in any combination to reach 20.")
	if r.win:ui.text("Revolution won by "+r.win)
	elif r.retry>g.now():ui.text("Regroup for %d weeks."%ceili((r.retry-g.now())/24.))
	else:ui.action("Mobilize   •   $500,000   •   %d citizens"%g.workers_available(),prepare,not eligible())
	if r.win:explain(ui,key,"Campaign result","The palace has fallen. You can keep managing your company after the campaign ends.")
	else:explain(ui,key,"Mobilizing your citizens","Only active citizens join the assault. Confirming spends $500,000 even if you lose. After a defeat you must wait seven weeks and fund the next attempt.")
	if r.threat>=0:
		ui.text("Rival attack in %d weeks"%ceili((r.until-g.now())/24.))
		explain(ui,key,"Palace challenge","A rival has paid for an assault. If they have at least 22 milestones when the countdown ends, they win the campaign.")
	var rows=[["Your company",r.marks.size(),g.s.orders,g.s.villages.filter(func(v):return v.partner).size(),"$%d"%g.s.cash]]
	for f in g.s.rivals:rows.append([f.name,f.score,f.orders,f.partners,"$%d"%f.cash if "cash" in f.intel else "Private"])
	rows.sort_custom(func(a,b):return a[1]>b[1])
	ui.table(["Company","Milestones","Orders","Partners","Cash"],rows)
	if key=="Republic":explain_companies(ui,rows)
	var alert=race_alert()
	if alert[1]=="Recruiting":
		ui.action(alert[0],g.show_page.bind("Recruiting"))
		explain(ui,key,"Specialist offer","Open Recruiting before the deadline to adjust your offer. Active specialists count toward Settlement.")
	if key=="Competition":
		ui.heading("Diplomacy    /    rival companies")
		ui.text("Select a leader to visit their harbor, negotiate or fund espionage. Learn Preferred Customer, Charming Smile and Jungle Intelligence to recruit informants.")
		for i in g.s.rivals.size():
			var firm=g.s.rivals[i]
			var incoming=g.turns.Letters.Trade.proposal(g.s,i)
			ui.action(firm.name+"   •   "+Firms.LEADERS[i]+"   /   "+Firms.CITIES[i]+("   •   View offer" if incoming else ""),ui.open_trade.bind(i))
			ui.text(Firms.STRATEGIES[i])
		ui.heading("Your milestones    •    3 required in each group")
		var progress_rows=[]
		for i in GROUPS.size():
			var count=ready_count(i)
			progress_rows.append([GROUPS[i],"%d / 5"%count,"✓" if count>=3 else "%d more"%(3-count)])
		ui.table(["Group","Earned","Minimum"],progress_rows)
		return
	var data=progress()
	for i in 5:
		ui.heading(GROUPS[i]+"    •    %d / 5"%ready_count(i))
		var gap=3-ready_count(i)
		explain(ui,key,GROUPS[i],"Earn %d more in this group to meet its minimum. Each target counts separately."%gap if gap>0 else "Minimum met. Every additional milestone in this group still counts toward the overall goal of 20.")
		for j in range(i*5,i*5+5):
			ui.row(GOALS[j][0]+("   ✓" if j in r.marks else ""),"%d / %d"%[data[j],GOALS[j][1]])
			explain(ui,key,GOALS[j][0]+"   •   "+str(GOALS[j][1]),GOAL_HELP[GOALS[j][0]])

func prepare():
	if eligible():g.pause_event("Storm the palace?","Every available citizen will fight. Take enough bananas for the entire militia. Your $500,000 stake is spent even if you lose.",[["Lead the revolution",launch],["Prepare longer",Callable()]])

func launch():
	if not eligible() or not g.pay(STAKE):return
	g.visit("palace")
	g.fight("palace",clampi(38+g.population(),55,100))

func conclude(won):
	if won:
		r.win="Your company"
		g.note("The General has fallen. The republic is yours.")
		g.pause_event("La revolución","Your people took the palace. From forty trees to a free republic in %d weeks. You may continue running the company."%g.s.week,[])
	else:
		r.retry=g.now()+168.
		g.pause_event("Regroup","The palace held. Repair, recover your people and rebuild the campaign fund. You can try again in seven weeks.",[])
