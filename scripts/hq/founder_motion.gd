extends RefCounted
## The estate uses a sampled height field rather than physics bodies. Use the
## original founder's acceleration, launch, air control and fatigue on it.
const Player=preload("res://scripts/player.gd")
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

func reset():
	horizontal=Vector2.ZERO
	vertical=0.
	air=false
	landing=0.
	buffer=0.
	coyote=GRACE
	sprinting=false

func jump():
	buffer=Player.JUMP_BUFFER

func fatigue(dt,pushing):
	if stamina>=Player.STAMINA_RESUME:exhausted=false
	sprinting=pushing and not exhausted
	if sprinting and horizontal.length_squared()>1.:
		stamina=maxf(0.,stamina-dt*Player.STAMINA_DRAIN)
		recovery=Player.STAMINA_REGEN_DELAY
		if stamina==0.:
			exhausted=true
			sprinting=false
	else:
		recovery=maxf(0.,recovery-dt)
		if recovery==0.:stamina=minf(100.,stamina+dt*Player.STAMINA_REGEN)

func move(c,dt,duck):
	var dir=c.planar(c.move_dir)
	var forward=dir.dot(Vector2(-sin(c.g.yaw),-cos(c.g.yaw)))
	var gun=c.shooter
	var boost=Input.is_key_pressed(KEY_SHIFT) and forward>.5 and not duck and not gun.aiming and gun._since_shot>.3
	if duck and sprinting and not air and horizontal.length()>=Player.SLIDE_MIN_SPEED and gun._slide_cooldown<=0.:
		gun.velocity=Vector3(horizontal.x,0,horizontal.y)
		gun._start_slide()
	if gun.sliding:
		if buffer>0. or not duck or gun.aiming or forward<-.55:
			gun.sliding=false
			gun._slide_cooldown=Player.SLIDE_COOLDOWN
		else:
			gun._slide(dt,not air,c.move_dir)
			horizontal=c.planar(gun.velocity)
	var steps=maxi(1,ceili(dt*120.))
	for i in steps:
		var h=dt/steps
		fatigue(h,boost)
		var speed=Player.CROUCH_SPEED*(1.3 if gun.Founder.owned(c.g.s,15) else 1.) if duck else (Player.WALK_SPEED if gun.aiming else (SPRINT if sprinting else RUN))
		step(c,h,dir*speed*(Player.BACKPEDAL_SCALE if forward<-.1 else 1.))
	c.player.velocity=Vector3(horizontal.x,vertical,horizontal.y)

func step(c,h,target):
	landing=maxf(0.,landing-h*3.5)
	if c.shooter.sliding:target=horizontal
	if not air:
		coyote=GRACE
		var accel=Player.GROUND_DECEL if target.is_zero_approx() or (c.shooter.aiming and horizontal.length()>target.length()) else Player.GROUND_ACCEL
		horizontal=horizontal.move_toward(target,h*accel*(1.45 if horizontal.dot(target)<0. else 1.))
	elif not target.is_zero_approx():
		var heading=target.normalized()
		target=heading*maxf(target.length(),horizontal.dot(heading))
		horizontal=horizontal.move_toward(target,Player.AIR_ACCEL*h)
	if buffer>0. and coyote>0.:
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
		if air:landing=clampf(-vertical*.08,0.,1.)
		vertical=0.
		air=false
	else:
		air=true
		surface.y=y
	c.player.position=surface
