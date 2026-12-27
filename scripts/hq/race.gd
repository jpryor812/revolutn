extends Node
## Daily company accounts and recruiting. The same named competitors bid for
## specialists, finance their own growth, and challenge for the palace.
const NAMES=["Amalia Cruz","Nico Vélez","Mateo Rojas","Inés Duarte","Lola Santos","Jorge Oliva","Salma Vega","Hugo Melo","Rita Casas","Pilar López","Dario Quintero","Andrés Paz","Alma Flores","Rosa Méndez","Alba Silva","Lalo Ríos","Tomás Lago","Julio Fuentes"]
const JOBS=["builder","salesperson","farmer","guard","botanist","scout","miner","lumberjack","recruiter"]
const GROUPS=["Settlement","Defense","Commerce","Partnerships","Agriculture"]
const GOALS=[
	["Residents",18],["Residents",30],["Happiness",60],["Specialists",3],["Completed buildings",30],
	["Knockouts",100],["Successful defenses",5],["Knockouts",300],["Successful defenses",20],["Successful defenses",40],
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
	restore()

func restore():
	var s=g.s
	if not s.has("race"):
		s.race={"cards":[],"marks":[],"win":"","retry":0.,"next":24.,"interviews":0,"threat":-1,"until":0.,"count":0,"review":0.}
		for i in 3:s.rivals[i].merge({"fleet":1,"plots":4,"staff":12,"specials":0,"reserve":0,"revenue":0,"dividends":0})
	r=s.race
	selected=-1
	if r.cards.is_empty():open_contest(false)
	last=g.now()

func open_contest(announce=true):
	var n=int(r.count)
	var name=NAMES[n%NAMES.size()]
	if n>=NAMES.size():name+=" "+str(1+int(n/NAMES.size()))
	var job=JOBS[n%JOBS.size()]
	var end=(floori(g.now()/24.)+5)*24
	r.cards.push_front({"name":name,"role":job,"level":5+n%3,"start":g.now(),"close":end,"daily":0,"used":[],"last":-1,"winner":"","scores":[],"id":n,"bid":0})
	r.count+=1
	if announce:g.note(name+"   •   "+job.capitalize()+" looking for work. Offers open in Recruiting.")

func arrive():
	var name=["Ángel","Julia","Fermín","Marta","Álvaro","Felipe","Ester","Yara"][int(r.interviews)%8]+" "+str(int(r.interviews)+1)
	var job=JOBS[(int(r.interviews)*5+2)%JOBS.size()]
	r.interviews+=1
	g.pause_event("Arrival at the radio office",name+"  •  "+job.capitalize()+" level 3. Other skills start at level 1 or 2.\n\nA new employee needs a bed, food and water. Available beds   "+str(g.s.beds-g.population()),[["Hire   •   $5 per day",admit.bind(name,job)],["Decline",Callable()]])

func admit(name,role):
	g.add_worker(name,role,3)
	g.note(name+" joined as a "+role+".")
	g.town.stats()
	g.land.refresh()

func daily():
	var s=g.s
	for i in 3:
		var f=s.rivals[i]
		var pick=mini(f.plots*40,14*f.staff)
		var shipped=mini(pick,70*f.fleet)
		var income=roundi(shipped*(5+i%2+.1*f.specials)*(1.-.03*mini(15,f.partners)))
		f.revenue+=income
		f.orders+=int(shipped/100.)+1
		f.cash+=income-f.staff*4-f.fleet*18-65
		if f.cash>17000 and f.fleet<7 and f.fleet*70<pick:
			f.cash-=9000
			f.fleet+=1
		elif f.cash>10000 and f.plots<14 and pick<=70*f.fleet:
			f.cash-=1800
			f.plots+=1
			f.staff+=3
		f.score=mini(25,mini(5,f.partners)+mini(5,f.fleet)+mini(5,int(f.orders/120.))+mini(5,int(f.plots/3.))+mini(5,int(s.week/9.)))
		if f.score>=20 and f.cash>=STAKE and r.threat<0 and r.win=="":
			f.cash-=STAKE
			r.threat=i
			r.until=g.now()+168.
			g.pause_event("Palace challenge",f.name+" has committed $500,000. Their assault begins in seven days. Prepare your own attack before then.",[])
	if r.threat>=0 and g.now()>=r.until and r.win=="":
		var rival=s.rivals[int(r.threat)]
		r.threat=-1
		if rival.score>=22:
			r.win=rival.name
			g.pause_event("The palace has fallen",r.win+" overthrew the General. You may keep managing the estate.",[])
		else:g.note(rival.name+" lost at the palace and must fund another campaign.")
	for c in r.cards:
		if not c.winner and g.now()>=c.close:decide(c)
	if int(g.now()/24.)%8==3:open_contest()
	if not g.battle and not g.mission and s.level>=2 and g.population()<12 and not g.sites("radio") and int(g.now()/24.)%5==2:arrive()

func score(c):
	var s=g.s
	var t=clampf((g.now()-c.start)/(c.close-c.start),0.,1.)
	var scores=[c.daily*1.5+c.bid+floori(s.happy/10.)+g.power("recruiter")+3*mini(1,g.sites("embassy").size())]
	for i in 3:
		var f=s.rivals[i]
		scores.append(floori(t*(20+(i*7+c.id*11+int(s.seed))%15+mini(8,int(f.score/2.)))))
	return scores

func decide(c):
	var result=score(c)
	if c.daily==0:result[0]=0
	var rank=result.find(result.max())
	c.scores=result
	if rank==0:
		var p=g.add_worker(c.name,c.role,c.level,true)
		p.salary=c.daily
		c.winner="Your company"
		g.earn(12)
		g.town.stats()
	else:
		var f=g.s.rivals[rank-1]
		f.specials+=1
		c.winner=f.name
	var tally=""
	for i in 4:
		tally+="\n%s    %.1f"%["You" if i==0 else g.s.rivals[i-1].name,result[i]]
	var line=c.name+" signed with "+c.winner
	g.note(line)
	g.pause_event("Recruiting result",line+"."+tally+("\n\nA salary offer was required." if c.daily==0 else ""),[["View recruiting",g.show_page.bind("Recruiting")],["Continue",Callable()]])

func adjust(c,n):
	if c.winner or g.now()>=c.close:return
	c.daily=clampi(c.daily+n,0,40)

func pitch(c,title,cost,points):
	if c.winner or g.now()>=c.close or c.used.has(title) or c.last==floori(g.now()/24.):return
	if not g.pay(cost):return
	c.last=floori(g.now()/24.)
	c.used.append(title)
	c.bid+=points

func recruitment(ui):
	var s=g.s
	ui.heading("Radio office   •   %d recruiters"%g.workers("recruiter").size())
	if not g.sites("radio"):ui.text("Build a radio tower and staff a recruiter to bring new citizens to the dock.")
	elif not g.power("recruiter"):ui.action("Assign a recruiter",g.show_page.bind("Hiring"))
	else:ui.row("Next applicant","%.1f hours"%((72.-r.review)/(1.+g.power("recruiter")*.2)))
	ui.heading("Specialist offers")
	for c in r.cards:
		if c.winner:continue
		ui.row(c.name+"   •   "+c.role.capitalize()+" L%d"%c.level,"%d h left"%ceili(c.close-g.now()))
		var points=score(c)
		var rows=[["Your company","%.1f"%points[0] if c.daily else "No salary"]]
		for i in 3:rows.append([s.rivals[i].name,str(points[i+1])])
		ui.table(["Company","Points"],rows)
		ui.row("Salary   •   1.5 points per dollar","$%d / day   •   %.1f points"%[c.daily,c.daily*1.5])
		ui.buttons([["− $1",adjust.bind(c,-1),c.daily<=0],["+ $1",adjust.bind(c,1)],["+ $5",adjust.bind(c,5)]])
		ui.row("Pitches / morale / recruiting","%d   /   %d   /   %d"%[c.bid,int(s.happy/10.),g.power("recruiter")+3*mini(1,g.sites("embassy").size())])
		ui.text("Highest score wins. Salary locks on signing. One pitch per day, each once.")
		var buttons=[]
		for option in [["Letter",15,2],["Call",40,4],["Dinner",90,6],["Boat",400,12]]:
			var name=option[0]
			buttons.append(["%s $%d +%d"%option,pitch.bind(c,name,option[1],option[2]),s.cash<option[1] or c.used.has(name) or c.last==floori(g.now()/24.)])
		ui.buttons(buttons)
	ui.heading("Signed specialists")
	for c in r.cards:
		if c.winner:ui.row(c.name+"   •   "+c.role.capitalize(),c.winner+"  %.1f / %.1f"%[c.scores[0],c.scores.max()],"Your score / winning score")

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
	if g.sites("radio") and g.power("recruiter")>0:
		r.review+=h*(1.+.2*g.power("recruiter"))
		if r.review>=72 and not g.battle and not g.mission:
			r.review=0.
			arrive()
	if g.now()<last+.5:return
	last=g.now()
	var data=progress()
	for i in data.size():
		if data[i]>=GOALS[i][1] and not r.marks.has(i):
			r.marks.append(i)
			g.earn(15)
			g.note("%s   •   %s %d   •   %d of 20"%( [GROUPS[int(i/5)],GOALS[i][0],GOALS[i][1],r.marks.size()] ))

func panel(ui,key):
	if key=="Recruiting":
		recruitment(ui)
		return
	ui.heading("Road to the palace   •   %d / 20 milestones"%r.marks.size())
	ui.text("Earn at least three milestones in each group and twenty overall. Commit $500,000 to lead every available citizen against the General.")
	if r.win:ui.text("Revolution won by "+r.win)
	elif r.retry>g.now():ui.text("Regroup for %d hours."%ceili(r.retry-g.now()))
	else:ui.action("Mobilize   •   $500,000   •   %d citizens"%g.workers_available(),prepare,not eligible())
	if r.threat>=0:ui.text("Rival attack in %d hours"%ceili(r.until-g.now()))
	var rows=[["Your company",r.marks.size(),g.s.orders,g.s.villages.filter(func(v):return v.partner).size(),g.s.cash]]
	for f in g.s.rivals:rows.append([f.name,f.score,f.orders,f.partners,f.cash])
	ui.table(["Company","Milestones","Orders","Partners","Cash"],rows)
	var data=progress()
	for i in 5:
		ui.heading(GROUPS[i]+"    •    %d / 5"%ready_count(i))
		for j in range(i*5,i*5+5):
			ui.row(GOALS[j][0]+("   ✓" if j in r.marks else ""),"%d / %d"%[data[j],GOALS[j][1]])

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
		g.pause_event("Regroup","The palace held. Repair, recover your people and rebuild the campaign fund. You can try again in seven days.",[])
