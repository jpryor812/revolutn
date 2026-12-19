extends SceneTree
## Winning over specialists: grades, pitches, promises, the four-day race, moving in, old saves.
const VL=preload("res://scripts/world/village_layout.gd")
const R=preload("res://scripts/town/recruiting.gd")
var fails:=0
func check(ok:bool,title:String) -> void:
	print("PASS " if ok else "FAIL ",title)
	if not ok: fails+=1

func _initialize() -> void:
	check(grade("boats",5)=="C" and grade("boats",10)=="B" and grade("boats",12)=="B" and grade("boats",13)=="B+","Six coasters cap at B")
	play.call_deferred()

func grade(id:String,n:float) -> String:
	return R.GRADES[R.grade(R.topic(id),n)]

func key(code:int) -> InputEventKey:
	var e:=InputEventKey.new()
	e.physical_keycode=code
	e.pressed=true
	return e

## A race with nothing in it yet but you.
func fresh(g:Node,h:Dictionary) -> void:
	h.found=g.now()
	h.by=1
	h.owner=-1
	h.updated=0
	h.bids=[0,0,0,0]
	h.pitches=[[],[],[],[]]
	h.deals=[[],[],[],[]]
	h.ai=[9,9,9,9]
	h.erase("uid")
	h.erase("was")

func play() -> void:
	# Justin's own examples.
	check(grade("soldiers",100)=="C+" and grade("varieties",6)=="A" and grade("guns",13)=="B+","100 soldiers C+, 6 varieties A, 13 guns B+")
	check(grade("soldiers",19)=="D-" and grade("soldiers",20)=="D" and grade("soldiers",80)=="C" and grade("soldiers",350)=="A" and grade("soldiers",900)=="A+","Plain grades land on their amounts")
	check(grade("happy",-3)=="D-" and grade("happy",0)=="D" and grade("villages",0)=="D-" and grade("villages",3)=="B","Small counts")
	var orderly:=true
	for k in R.TOPICS.size():
		for n in 2100:
			var level:int=R.grade(k,n)
			if R.grade(k,n+1)<level or n<R.needed(k,level): orderly=false
	check(orderly,"More is never a worse grade, and the hint agrees with the grade")
	check(R.pitch_points(3,R.GRADES.find("C"))==6. and R.pitch_points(5,R.GRADES.find("A"))==20.,"Average x C is 6, very high x A is 20")
	var middling:=0.
	for like in R.LIKES: middling+=(R.pitch_points(like,5)+R.pitch_points(like,6))/2.
	check(middling>=80. and middling<=90.,"A middling company earns 80 to 90 from all twelve (%.1f)"%middling)

	var m:Node=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/recruiting_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for i in 10: await physics_frame
	m._enter_settlement()
	m.survivor.use_device_input=false
	var c:Node=m.company
	var g:Node=c.competition
	var t:RefCounted=c.home
	var card:Node=m.story.card
	m.story._accept()
	t.buy_plot()
	t.civic.shipping=true
	t.money=5000
	c.clock.day=9   # races are counted back from here
	t.day=9
	m.expedition.reset()
	c.s.invited=true
	g.launch()
	var same:=true
	for h in g.s.heroes:
		var mix:Array=h.likes.duplicate()
		mix.sort()
		if mix!=[1,1,2,2,3,3,3,3,4,4,5,5] or h.levels[g.wants(h)]!=mini(6,R.stars(int(h.rate))+1): same=false
	check(same,"Everyone has 2 very high, 2 high, 4 average, 2 low and 2 very low")

	# Counting.
	var grown:int=t.crates_grown()
	var q:Dictionary=t.plots[0]
	q.merge({"planted":true,"growth":1.,"bore":-9,"care":0.},true)
	t._restage(q)
	q.stage=3
	t.harvest(0)
	check(t.crates_grown()==grown+1 and g.amount(R.topic("grown"))==grown+1,"Cutting a bunch counts as a crate grown")
	var sold:int=t.trade.crates_sold()
	t.trade.loading=0
	t.trade.spot_today=0
	t._sell(t._new_crate("loose",VL.DOCK))
	check(t.trade.crates_sold()==sold+1,"A crate in the galley counts as sold")
	t.trade._land({"contract":int(t.trade.contracts[0].id) if not t.trade.contracts.is_empty() else -1,"city":"Havana","good":3,"arrive":0.,"ids":[]})
	check(t.trade.crates_sold()>=sold+1,"Crates that land count as sold")

	# Meeting one.
	var h:Dictionary=g.s.heroes[0]
	m.survivor.global_position=c.scene.point(g.place(0))
	g.interact(0)
	check(card.is_open and not card.choose("Sign privately") and not card.choose("Letter"),"No private deal and no letters")
	check(card.choose("Start talking") and h.by==0 and g.open(h),"Meeting them starts the race")
	check(g.score(h,0)==0. and range(1,4).any(func(i):return g.score(h,i)>0.),"Rivals are in from the start; you aren't until you offer something")
	fresh(g,h)
	h.by=0

	# Pitching.
	card.choose("Tab: Pitch")
	var first:int=g.ui.topics(h)[0]
	check(range(12).all(func(k):return g.grade(0,k)<=g.grade(0,first)),"Your best subject is at the top")
	check(card.choose("Pitch "+R.TOPICS[first].name),"Pitch it")
	check(h.bids[0]==g.least(h) and is_equal_approx(g.pitch_total(h,0),h.likes[first]*R.WORTH[g.grade(0,first)]),"Interest x grade, at the least they'd take")
	check(is_equal_approx(g.score(h,0),g.pitch_total(h,0)+2*g.least(h)+10),"Salary is 2 points a dollar and finding them 10")
	check(not g.pitch(h,first),"A topic can only be pitched once")
	g.pitch(h,g.ui.topics(h)[0])
	g.pitch(h,g.ui.topics(h)[0])
	check(h.pitches[0].size()==3 and not g.pitch(h,g.ui.topics(h)[0]),"Three pitches a day")
	check(g.ui.topics(h).slice(9).all(func(k):return not g.pitched(h,k).is_empty()),"Pitched topics go to the bottom")

	# Promises.
	card.choose("Tab: Promises")
	var cash:int=t.money
	check(card.choose("Promise A statue") and t.money==cash-13 and g.promise_total(h,0)==35 and g.still_owed(h)==12,"A statue: 35 points, $13 now and $12 later")
	check(card.choose("Promise Only their") and t.money==cash-13 and g.promise_total(h,0)==45,"Their favorite job costs nothing")
	check(not card.choose("Promise A house") and not g.promise(h,"house"),"Two promises a day")
	var before:float=g.score(h,0)
	card.choose("Salary: +5")
	check(g.score(h,0)==before+10.,"$5 more a day is 10 points")
	g.offer(h,-5)
	g.offer(h,-1)
	check(h.bids[0]==0 and g.score(h,0)==0.,"Offer less than they'd take and you're out")
	g.offer(h,1)
	check(h.bids[0]==g.least(h),"Back in at the least they'd take")

	# Keys.
	g.ui.show("Offer",0)
	card.choose("Tab: Overview")
	g.ui.flip(1)
	card.refresh()
	check(g.ui.tab=="Pitch","Right turns to Pitch")
	h.found-=g.DAY
	card.refresh()
	card._input(key(KEY_DOWN))
	var second:int=g.ui.topics(h)[1]
	card._input(key(KEY_ENTER))
	check(not g.pitched(h,second).is_empty() and g.pitches_left(h)==2,"Down then Enter pitches the second topic, on a new day")
	g.ui.show("Specialists")
	check(g.ui.roster().size()==1 and g.ui._rows.size()==1,"One row on the sheet")
	card._input(key(KEY_ENTER))
	check(g.ui.page=="Offer" and g.ui.index==0,"Enter opens them")

	# The arrow compares with this morning.
	h.was=2
	h.bids[1]=0
	check(g.ui.change(h)==2,"Third this morning and first now is up two")
	h.bids[1]=99
	h.was=0
	check(g.ui.change(h)==-1,"Passed by a rival is down one")
	h.bids[1]=0
	card.close()

	# Saving in the middle of a race.
	m.save_settlement("Race")
	var kept:=JSON.stringify([h.likes,h.pitches[0],h.deals[0],h.was])
	m.load_settlement()
	h=g.s.heroes[0]
	check(JSON.stringify([h.likes,h.pitches[0],h.deals[0],int(h.was)])==kept and not g.pitch(h,first),"A race survives saving")

	# Winning: the other half, then they move in.
	var people:int=t.present().size()
	var wages:int=t.daily_wages()
	h.bonus="repeater"
	h.found=g.now()-(R.RACE_DAYS+1)*g.DAY
	cash=t.money
	g.last_tick=-1
	g.tick()
	check(h.owner==0 and t.money==cash-12 and g.still_owed(h)==0,"First place signs them and pays the other half")
	var p:Dictionary=t.person(h.uid)
	check(t.present().size()==people+1 and p.hired and p.job==g.wants(h),"They move in and take the job they want")
	check(t.level(p,p.job)==int(h.levels[p.job]),"At the level it said")
	check(t.gun_of(p)=="hunting_rifle","They bring their Banana Repeater")
	check(t.wage_exact(p)==0. and t.daily_wages()==wages and g.upkeep()==int(h.bids[0]),"Paid a salary, not a wage as well")
	check(not t.assign(p.id,"farmer" if p.job!="farmer" else "logger"),"You promised only their favorite job")
	check(t.specialist(h.role)==1,"Their perk works")
	g.offer(h,5)
	check(h.bids[0]==g.least(h),"Nobody renegotiates after signing")
	t.civic.xp[p.id+p.job]=int(t.civic.xp.get(p.id+p.job,0))+16
	check(t.level(p,p.job)==6 or (is_equal_approx(g.salary(h),int(h.bids[0])+.5) and g.upkeep()==int(h.bids[0])+1),"One level more is 50 cents more")
	t.civic.xp[p.id+p.job]=int(t.civic.xp[p.id+p.job])-16
	m.save_settlement("Signed")
	m.load_settlement()
	h=g.s.heroes[0]
	p=t.person(h.uid)
	check(not p.is_empty() and p.special and p.only==p.job and t.level(p,p.job)==int(h.levels[p.job]),"Still themselves after loading")
	check(m.town_world.bodies.has(h.uid),"And still walking about")
	p.away="held"
	check(g.upkeep()==0 and g.count_role(h.role)==0,"Taken away: no salary and no perk")
	p.erase("away")

	# You can't pay the second half.
	var b:Dictionary=g.s.heroes[1]
	fresh(g,b)
	b.bids=[5,5,5,0]
	g.promise(b,"house")
	b.deals[1]=[{"id":"statue","turn":0,"down":13,"rest":12,"points":35}]
	b.deals[2]=[{"id":"band","turn":0,"down":5,"rest":5,"points":14}]
	g.s.firms[1].cash=0
	g.s.firms[2].cash=50
	t.money=3
	b.found=g.now()-(R.RACE_DAYS+1)*g.DAY
	g.last_tick=-1
	g.tick()
	check(b.owner==2 and g.s.firms[2].cash==45,"First can't pay, nor can second, so third signs them")
	check(t.money==3 and g.promise_total(b,0)==0,"The broken promise stops counting. Nothing more is charged")

	# Losing.
	t.money=500
	var d:Dictionary=g.s.heroes[2]
	fresh(g,d)
	g.promise(d,"statue")
	cash=t.money
	d.bids[3]=60
	d.found=g.now()-(R.RACE_DAYS+1)*g.DAY
	g.last_tick=-1
	g.tick()
	check(d.owner==3 and t.money==cash and not d.has("uid"),"Lose them and the first half is gone")

	# 2% of contracts.
	h.deals[0].append({"id":"share","turn":0,"down":0,"rest":0,"points":30})
	g.refresh()
	cash=t.money
	t.trade._complete({"id":-5,"state":"open","landed":10,"late":0,"crates":10,"price":20,"paid":0,"buyer":"Test","city":"Havana","port":"havana"})
	check(t.money==cash+200-4,"2% of a $200 contract is $4")

	# Letting them go.
	people=t.present().size()
	g.release(h)
	check(h.owner==-2 and t.present().size()==people-1,"Let go, they leave town")

	# A save from before all this.
	var old:Dictionary=g.s.heroes[3]
	for k in ["likes","levels","bonus","pitches","deals","ai"]: old.erase(k)
	old.merge({"used":[[0],[],[],[]],"rates":[1,1,1,1,1,1,1,1],"traits":[1,2,3],"points":[4,0,0,0],"acts":[0,-1,-1,-1],"gift":"Letter","spent":2,"found":g.now()-600,"owner":-1,"by":0,"bids":[8,0,0,0]},true)
	var signed_before:Dictionary=g.s.heroes[4]
	for k in ["likes","levels","bonus","pitches","deals","ai"]: signed_before.erase(k)
	signed_before.merge({"used":[[],[],[],[]],"rates":[],"traits":[],"points":[0,0,0,0],"acts":[-1,-1,-1,-1],"gift":"","spent":0,"found":0,"owner":0,"by":0,"bids":[7,0,0,0],"hired":1},true)
	m.save_settlement("Old")
	m.load_settlement()
	old=g.s.heroes[3]
	cash=t.money
	g.last_tick=-1
	g.tick()
	# $42 when the one who signed in that save turns out to bring $40 in savings.
	check(g.open(old) and absf(old.found-g.now())<.01 and old.bids[0]==8 and t.money-cash in [2,42],"An old race starts over and the letter is refunded: found %s now %s bid %s money %s %s"%[old.found,g.now(),old.bids[0],t.money,cash])
	check(g.s.heroes[4].has("uid") and t.person(g.s.heroes[4].uid).special,"Someone signed in an old save moves in")
	print("RECRUITING FAILURES ",fails)
	DirAccess.remove_absolute(m.save_path)
	quit(fails)
