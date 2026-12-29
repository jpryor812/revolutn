extends RefCounted
## The estate uses a sampled height field rather than physics bodies. Use the
## original founder's acceleration, launch, air control and fatigue on it.
const Player=preload("res://scripts/player.gd")
const Cover=preload("res://scripts/hq/estate_cover.gd")
var donkey=preload("res://scripts/hq/estate_donkey.gd").new()
var traversal=preload("res://scripts/hq/estate_traversal.gd").new()
const GRACE=Player.COYOTE_TIME
const LAUNCH=Player.JUMP_VELOCITY
const GRAVITY=Player.GRAVITY
const SPRINT=Player.SPRINT_SPEED
const RUN=Player.JOG_SPEED
var horizontal=Vector2.ZERO
var vertical=0.
var air=false
var landing=0.
var buffer=0.
var coyote=GRACE
var stamina=100.
var exhausted=false
var recovery=0.
var sprinting=false

func ride(c):
	if c.shooter.riding:
		dismount()
		return
	if not c.g.third or c.g.page or c.g.paused or c.mount or c.running or c.site or c.player_down or c.g.build.selected:return
	if not c.g.sites("stable"):
		c.g.note("Build or repair a donkey stable to call Canela.")
		return
	if traversal.active() or air or c.shooter.burdened or c.shooter.sliding or c.shooter.focus.active or c.shooter.reloading():
		c.g.note("Call Canela on foot with empty hands.")
		return
	donkey.mount(c)
	c.g.note("Canela   •   WASD to ride   •   G to dismount")

func dismount():
	donkey.dismount()

func reset():
	dismount()
	traversal.reset()
	horizontal=Vector2.ZERO
	vertical=0.
	air=false
	landing=0.
	buffer=0.
	coyote=GRACE
	sprinting=false

func jump():
	buffer=Player.JUMP_BUFFER

func fatigue(dt,pushing,tired=false):
	if stamina>=Player.STAMINA_RESUME:exhausted=false
	sprinting=pushing and not exhausted
	if sprinting and horizontal.length_squared()>1.:
		stamina=maxf(0.,stamina-dt*Player.STAMINA_DRAIN*(1.65 if tired else 1.))
		recovery=Player.STAMINA_REGEN_DELAY
		if stamina==0.:
			exhausted=true
			sprinting=false
	else:
		recovery=maxf(0.,recovery-dt)
		if recovery==0.:stamina=minf(100.,stamina+dt*Player.STAMINA_REGEN*(Player.TIRED_REGEN if tired else 1.))

func move(c,dt,duck):
	var dir=c.planar(c.move_dir)
	var forward=dir.dot(Vector2(-sin(c.g.yaw),-cos(c.g.yaw)))
	var gun=c.shooter
	if not gun.riding and traversal.move(c,self,dt,duck,forward):
		fatigue(dt,false,gun.tired)
		return
	var boost=(gun.intent.get("sprint",false) or Input.is_key_pressed(KEY_SHIFT)) and forward>.5 and not gun.burdened and not duck and not gun.aiming and gun._since_shot>.3
	if duck and not gun.cover and not gun.aiming and sprinting and not air and horizontal.length()>=Player.SLIDE_MIN_SPEED and gun._slide_cooldown<=0.:
		gun.velocity=Vector3(horizontal.x,0,horizontal.y)
		gun._start_slide()
	if gun.sliding:
		if buffer>0. or not duck or gun.aiming or forward<-.55:
			gun.sliding=false
			gun._slide_cooldown=Player.SLIDE_COOLDOWN
		else:
			gun._slide(dt,not air,c.move_dir)
			horizontal=c.planar(gun.velocity)
	var wading=not c.site and not air and c.player.position.y<-.25
	var steps=maxi(1,ceili(dt*120.))
	for i in steps:
		var h=dt/steps
		fatigue(h,boost,gun.tired)
		var speed=Player.CROUCH_SPEED*(1.3 if gun.Founder.owned(c.g.s,15) else 1.) if duck else (Player.WALK_SPEED if gun.aiming else (SPRINT if sprinting else RUN))
		if gun.riding:speed=15. if sprinting else 12.
		elif forward<-.1:speed*=Player.BACKPEDAL_SCALE
		step(c,h,dir*speed*(Player.RanchLayout.WADE_SPEED if wading else 1.))
		if c.player_down:break
	c.player.velocity=Vector3(horizontal.x,vertical,horizontal.y)

func step(c,h,target):
	landing=maxf(0.,landing-h*3.5)
	if c.shooter.sliding:target=horizontal
	if not air:coyote=GRACE
	if c.shooter.cover:
		var gun=c.shooter
		horizontal=c.planar(gun.cover.motion(c.player.position,gun.peeking,9.5 if gun._cover_slide>0 else 5.8))
	else:horizontal=c.shooter._steer(horizontal,target,target.length(),not air,h)
	if buffer>0. and coyote>0.:
		c.shooter.crouch_toggled=false
		vertical=LAUNCH
		coyote=0.
		buffer=0.
		air=true
	buffer=maxf(0.,buffer-h)
	coyote=maxf(0.,coyote-h)
	if air:vertical=maxf(-Player.TERMINAL_FALL,vertical-h*GRAVITY*(Player.FALL_GRAVITY_SCALE if vertical<0. else 1.))
	var pos=c.player.position
	var p=c.planar(pos)
	for axis in 2:
		if horizontal[axis]==0.:continue
		var next=p
		next[axis]+=horizontal[axis]*h
		if c.can_walk(next):p=next
		else:horizontal[axis]=0.
	var surface=c.ground(p)
	var y=pos.y+vertical*h
	if y<=surface.y or (not air and y-surface.y<.16):
		if air:
			var speed=-vertical
			c.shooter.last_landing_speed=speed
			landing=clampf((speed-3.)/11.,0.,1.)
			if speed>2.5:
				c.shooter.add_shake(.15+.45*landing)
				c.Sfx.play(c,"land",surface,-8.+8.*landing)
			var fall=Player.CombatData.fall()
			if speed>fall.safe_speed:
				c.damage(c.player,maxi(1,roundi((speed-fall.safe_speed)*fall.per_mps)))
		vertical=0.
		air=false
	else:
		air=true
		surface.y=y
	c.player.position=surface

func release_cover(gun):
	gun.cover=null
	gun.peeking=false
	gun.tucked=false
	gun._cover_press=false
	gun._cover_stall=0.
	gun._cover_slide=0.
	gun._cover_sprint_latch=false

func peek(gun):
	if not gun.cover:return
	gun.peeking=gun._cover_slide<=0. and gun.aiming and not gun.cover.blocked and not gun.reloading()
	gun.aiming=gun.peeking
	gun.tucked=not gun.peeking
	if not gun.peeking:gun._cover_press=false

func update_cover(c,dt):
	var gun=c.shooter
	var toggle=gun.intent.get("cover",false)
	var crouch=gun.intent.get("crouch_toggle",false)
	gun.intent.cover=false
	gun.intent.crouch_toggle=false
	if gun.intent.get("jump",false):
		jump()
		gun.intent.jump=false
	if gun.riding:
		if gun.burdened or gun.intent.aim or gun.intent.fire or gun._press_left>0. or c.g.build.selected or not c.g.sites("stable"):dismount()
		else:return
	if c.mount or gun.climbing or gun.mantling or c.g.build.selected:
		release_cover(gun)
		return
	if crouch:
		release_cover(gun)
		gun.crouch_toggled=not gun.crouch_toggled
		return
	var move=c.move_dir.rotated(Vector3.UP,-c.g.yaw)
	var shift=gun.intent.get("sprint",false) or Input.is_key_pressed(KEY_SHIFT)
	if gun.cover:
		if toggle or air or buffer>0. or move.z>.65 or (shift and move.z<-.5 and not gun._cover_sprint_latch):
			release_cover(gun)
			return
	elif toggle:
		if gun.crouch_toggled:
			gun.crouch_toggled=false
			return
		var rush=sprinting and horizontal.length()>=Player.SLIDE_MIN_SPEED
		if not air and not gun.sliding and not traversal.active() and buffer<=0.:
			gun.cover=Cover.find(c,rush)
		if not gun.cover:
			gun.crouch_toggled=true
			return
		sprinting=false
		gun._pad_sprint=false
		if rush:
			gun._cover_slide=clampf(gun.cover.distance_to(c.player.position,false)/8.5+.12,.23,.48)
			gun._cover_sprint_latch=true
		gun.tucked=true
		c.g.note("Move along the wall to a corner" if gun.cover.blocked else "Aim to peek   ·   X to leave")
	else:return
	var spot=gun.cover
	if not shift or move.z>-.5:gun._cover_sprint_latch=false
	gun._cover_slide=maxf(0.,gun._cover_slide-dt)
	var dist=spot.distance_to(c.player.position,false)
	if not Cover.intact(c,spot) or absf(spot.anchor.y-c.player.position.y)>.65 or dist>(3.5 if gun._cover_slide>0 else 3.):
		release_cover(gun)
		return
	if (not gun.intent.get("aim",false) or spot.blocked) and absf(move.x)>.12 and dist<.23:
		var next=spot.anchor+spot.tangent()*move.x*2.45*dt
		var candidate=Cover.configure(c,next,spot.normal)
		if candidate:gun.cover=candidate
	if spot.distance_to(c.player.position,gun.peeking)>.31:
		gun._cover_stall+=dt
		if gun._cover_stall>1.:release_cover(gun)
	else:gun._cover_stall=0.
