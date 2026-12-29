extends RefCounted
## Field controls use the estate clock. Never accelerate a live engagement,
## player physics, a marked volley or the workbench.
var waiting=false
var night_preview=false
var fast=false

func stop():
	waiting=false
	fast=false

func toggle(g):
	if g.battle or g.mission or g.landing.opening or g.paused or g.build.selected or g.combat.shooter.focus.active:return
	waiting=not waiting
	if waiting:g.note("16× until the next event   •   T to stop")

func rate(g):
	if g.battle or g.mission or g.build.selected or g.landing.opening or g.combat.shooter.focus.active:
		stop()
	fast=g.third and not g.battle and not g.mission and not g.build.selected and not g.combat.shooter.focus.active and Input.is_physical_key_pressed(KEY_F)
	if g.battle:return .1
	if waiting:return 16.
	if fast:return 1. # four times the usual on-foot clock
	return .25 if g.third else g.speed

func tick(g,hours):
	var gun=g.combat.shooter
	if g.third:g.s.awake=g.s.get("awake",0.)+hours
	var tired=g.s.get("rest",0)>0 or g.s.get("awake",0.)>=19.
	if tired and not gun.tired:g.note("Tired   •   Z at the plaza or by a home to rest")
	gun.tired=tired

func near_attack(g):
	var raid=g.s.defense
	return raid.warned and (not raid.get("orders",false) or raid.due-g.now()<=1.)

func offer_sleep(g):
	if not g.third or g.page or g.paused or g.build.selected:return
	if g.battle or g.mission or near_attack(g) or g.landing.opening:
		g.note("Finish the current assignment before resting.")
		return
	var p=g.combat.planar(g.combat.player.position)
	var near=p.distance_to(g.combat.office_pos()+g.landing.PLAZA)<12.
	for b in g.s.buildings:
		if b.kind in ["cottage","duplex","apartment"] and b.progress>=1. and b.hp>0:
			var box=g.build.rect(b)
			if box.grow(3.).has_point(p):near=true
	if not near:
		g.note("Rest in the plaza or beside a home.")
		return
	var options=[]
	for h in [1,3,6,7,10]:
		options.append(["Sleep %d h   •   Wake %02d:%02d"%[h,int(g.s.hour+h)%24,int(g.s.hour*60.)%60],sleep.bind(g,h)])
	options.append(["Stay up",Callable()])
	g.pause_event("Rest   /   "+g.clock_text(),"Seven hours restores full health. Six restores full sprint and three steadies your aim. The crew keeps working. Alerts wake you.",options)

func sleep(g,hours):
	var start=g.now()
	for i in hours*4:
		if g.frozen() or g.battle or near_attack(g):break
		g.step(.25)
	var rested=g.now()-start
	if rested<=0.:return
	g.s.awake=0.
	g.s.rest=2 if rested<3. else (1 if rested<6. else 0)
	g.combat.hp=mini(100,g.combat.hp+roundi(100.*rested/7.))
	g.s.defense.hp=g.combat.hp
	g.combat.shooter.tired=g.s.rest>0
	g.combat.motion.stamina=100.
	g.note("Rested %.2f hours   •   %d HP"%[rested,g.combat.hp])
