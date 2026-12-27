extends SceneTree
const VL=preload("res://scripts/world/village_layout.gd")
var fails=0
func check(ok,title):
	print("PASS " if ok else "FAIL ",title)
	if not ok: fails+=1
func _initialize(): run.call_deferred()
func run():
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/rhythm_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for i in 10: await physics_frame
	m._enter_settlement()
	var c=m.day.clock
	var t=m.town_world.town
	c.minute=360
	c.running=true
	c.speed=1.
	c.hold_at=INF
	c._process(840.)
	check(c.hour()==20 and m.nights.dark(),"Sunset after 14 minutes")
	c._process(180.)
	check(c.hour()==23,"17 real minutes to 11 pm")
	m.nights._process(0)
	check(m.nights.lamps.get_child_count()>=10,"Village lights")
	m.survivor.global_position=VL.at(VL.PLAZA)
	m.town_world._last_minute=c.minute
	check(m.story.sleep_options().items.size()==10,"Sleep choices")
	m.day.events=false
	for h in range(3,11):
		var before=c.minute
		m.story.sleep_now(h)
		check(c.minute==fposmod(before+h*60.,1440.) and m.survivor.tired==(h<6),"Sleep "+str(h))
	m.day.events=true
	m.day.first_due=-2
	m.day.second_done=true
	t.civic.intel=2
	m.day.river_seed=41919
	while m.day.river_time(0)<4*1440 or m.day.river_time(0)%1440<30: m.day.river_seed+=1
	m.expedition.reset()
	check(m.expedition.camps.size()==28,"28 camps")
	var raid=m.town_world.raid
	for d in range(1,15):
		c.day=d
		c.minute=0
		var week=m.day.river_week()
		var when=m.day.river_time(week)-30
		if 1+when/1440==d:
			c.minute=when%1440
			m.day._dispatch()
			check(m.day.imminent() and not raid.active,"River warning")
			c.advance(30)
			check(raid.river and raid.sent==6+2*week,"River rush")
			raid.load_state({})
			t.set_alarm(false)
		if d<4 or (d-4)%3: continue
		c.day=d
		c.minute=1379
		m.day._dispatch()
		var saved=m.day.save_state()
		m.day.load_state(saved)
		check(not raid.active and "1m" in m.day.countdown(),"Countdown")
		c.advance(1)
		check(raid.active and raid.sent==[24,40,56,72][(d-4)/3] and raid.reserves.port.size()>0,"Garrison "+str(d))
		raid.load_state({})
		t.set_alarm(false)
	check(m.day.last_rush==1,"Two weeks, two river warnings")
	quit(fails)
