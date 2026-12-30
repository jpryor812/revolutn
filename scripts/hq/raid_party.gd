extends RefCounted
## Assign the rear file, fetch the wounded and physically carry loot out.
## A carry remains reversible until the collector reaches the edge of the road.
const Pass=preload("res://scripts/hq/north_pass.gd")
const STORES=["small_warehouse","warehouse","depot","cold"]
const PICKUP_GRACE=5.
const PICKUP_REACH=1.32

static func support_count(count,rng):
	if count<3:return 0
	return rng.randi_range(ceili(count*.2),floori(count*.4))

static func assign(c,a,i,count,rear,entry):
	a.support=i>=count-rear
	a.looter=c.mode=="thieves" or c.raid.get("tutorial",false) or i%3==0
	a.exit_point=entry
	if c.mode=="naval":a.exit_point=Vector2(-9.,71.)
	if c.mode=="village":a.exit_point=c.site.FLAG+c.site.approach*81.

static func available_crates(c):
	if not c.g.s.has("econ"):return 0
	var e=c.g.s.econ
	var count=c.g.economy.stored(e)
	# Cargo doesn't leave inventory until it actually escapes. The campaign
	# clock is frozen during a fight, but a founder can still open a crate.
	for a in c.foes:
		if a.carrying_crate:count-=1
	return maxi(count,0)

static func warehouse(c,a):
	if c.site or not a.looter or (c.mode!="thieves" and available_crates(c)==0):return {}
	var nearest={}
	var best=INF
	for o in c.obstacles:
		if not o.building or o.building.kind not in STORES or o.building.hp<=0:continue
		var d=c.planar(a.position).distance_squared_to(o.shape.get_center())
		if d<best:
			best=d
			nearest=o
	return nearest

static func withdraw(c,a):
	a.hp=0
	a.fleeing=true
	a.armed=false
	a.label.hide()
	a.rig.set_gun("")
	a.route.clear()
	a.remove_from_group("aliens")
	a.tactics.release(c)

static func grab(c,a,citizen=null):
	a.captive=citizen
	a.carrying_crate=citizen==null
	a.fetch=null
	a.route.clear()
	a.blocked=false
	a.column_lane=0.
	a.tactics.release(c)
	a.velocity=Vector3.ZERO
	a.armed=false
	a.cycling_rifle=false
	a.rig.set_gun("")
	a.lift_until=c.elapsed+.65
	a.label.modulate=Color("ffdf71")
	a.label.visibility_range_end=150.
	if citizen:
		citizen.carrier=a
		citizen.label.hide()
		citizen.rig.stand_up()
		citizen.rig.set_mood("dizzy",60.)
		if citizen.rig.gun:citizen.rig.gun.hide()
		a.label.text="Rescue "+citizen.person.name
		a.rig.play_gesture("carry_resident",true)
		c.g.note("Stop the soldier carrying "+citizen.person.name+" before they escape!")
	else:
		a.label.text="Recover crate"
		a.rig.play_gesture("carry_crate",true)
		c.g.note("A soldier took a crate! Stop them before they leave the estate.")

static func attach(c,a):
	# Keep the actual villager's outfit, equipment and skeleton. Match the
	# collector's stride and the arms of the carry_resident gesture.
	var citizen=a.captive
	var lift=smoothstep(0.,.65,.65-a.lift_until+c.elapsed)
	var bob=.032*sin(2.*a.rig.cycle)
	var angle=-PI*.5+.035*cos(a.rig.cycle)
	var basis=a.basis*Basis(Vector3.BACK,angle)*Basis(Vector3.UP,PI*.5)
	var center=a.to_global(Vector3(0.,lerpf(.21,1.18+bob,lift),-.49))
	citizen.transform=Transform3D(basis,center-basis.y*.97)
	citizen.velocity=Vector3.ZERO

static func release(c,a,escaped):
	if a.captive:
		var citizen=a.captive
		citizen.carrier=null
		a.captive=null
		if escaped:
			citizen.person.status="captured"
			c.return_spare(citizen.person)
			citizen.hide()
			c.g.note(citizen.person.name+" was taken   •   Arrange an exchange in Defense.")
		else:
			citizen.transform=Transform3D(Basis.IDENTITY,c.free_spot(c.planar(a.position)+Vector2(.68,0.)))
			citizen.revive()
			citizen.rig.set_mood("pleased",2.)
			if citizen.rig.gun:citizen.rig.gun.show()
			c.g.note(citizen.person.name+" rescued!")
	elif a.carrying_crate:
		a.carrying_crate=false
		if escaped:c.raid.stolen+=c.g.economy.consume_crates(1)
		else:c.g.note("Your crew recovered the crate.")
	else:return
	a.rig.stop_gesture()
	if escaped:
		a.hp=0
		a.remove_from_group("aliens")
		a.hide()

static func escape(c,a):
	if c.elapsed<a.lift_until:return
	var p=c.planar(a.position)
	var dest=a.exit_point
	if p.distance_to(dest)<2.:
		release(c,a,true)
		return
	# Return up the pass, not over the hills.
	if not c.site and dest.y<=Pass.START:
		if p.y>Pass.MOUTH+2.:dest=Vector2(Pass.lane(Pass.MOUTH),Pass.MOUTH)
		else:
			var z=maxf(dest.y,p.y-3.)
			dest=Vector2(Pass.lane(z),z)
	c.seek(a,c.ground(dest),3.15 if a.captive else 3.8)

static func seek_downed(c,a):
	if c.mode in ["thieves","saboteurs","cart"] or c.raid.get("tutorial",false):return
	if a.fetch:
		if a.fetch.hp<=0 and not a.fetch.carrier and a.fetch.person.status=="down" and c.elapsed<a.fetch_until:return
		a.fetch=null
		a.route.clear()
	var best=INF
	for citizen in c.friends:
		if citizen.hp>0 or citizen.carrier or citizen.person.status!="down" or citizen.down<PICKUP_GRACE:continue
		var gap=a.position.distance_squared_to(citizen.position)
		if gap>=best or c.foes.any(func(other):return other.hp>0 and other.fetch==citizen):continue
		a.fetch=citizen
		a.fetch_until=c.elapsed+18.
		best=gap
	if a.fetch:a.route.clear()

# Return true when the soldier has put down the gun to lift something.
static func advance(c,a,victim):
	seek_downed(c,a)
	if a.fetch:
		if a.position.distance_to(a.fetch.position)<PICKUP_REACH and not c.obstructed(a.position,a.fetch.position):
			grab(c,a,a.fetch)
			return true
		c.seek(a,a.fetch.position,3.9)
		return false
	var store=warehouse(c,a)
	if c.mode=="thieves" and not store:
		withdraw(c,a)
		return true
	if store:
		var p=c.planar(a.position)
		var rect=store.shape.grow(.75)
		var door=p.clamp(rect.position,rect.end)
		if p.distance_to(door)<.5:
			if available_crates(c):grab(c,a)
			else:withdraw(c,a)
			return true
		c.seek(a,c.ground(door),3.85)
		return false
	if victim:
		var goal=victim.position
		# Push past the sentries to the unarmed villagers. Keep a short
		# shooting distance instead of bumping into the target.
		if not c.site and c.mode!="thieves" and a.slot%2:
			var resident=c.closest(a.position,c.friends.filter(func(person):return not person.armed))
			if resident:goal=resident.position
		if c.planar(a.position).distance_to(c.planar(goal))>4. or c.obstructed(a.position,goal):
			c.seek(a,goal,3.5)
		else:a.velocity=Vector3.ZERO
	else:
		var rally=c.site.FLAG if c.site else c.office_pos()+Vector2(0,9)
		if c.planar(a.position).distance_to(rally)>2.:c.seek(a,c.ground(rally),3.25)
		else:a.velocity=Vector3.ZERO
	return false
