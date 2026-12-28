extends RefCounted
## The estate uses a sampled height field rather than physics bodies. Use the
## original founder's acceleration, launch, air control and fatigue on it.
const GRACE=.12
const LAUNCH=8.2
const GRAVITY=26.
const SPRINT=7.4
const RUN=5.2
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
	buffer=GRACE

func fatigue(dt,pushing):
	if stamina>=25.:exhausted=false
	sprinting=pushing and not exhausted
	if sprinting and horizontal.length_squared()>1.:
		stamina=maxf(0.,stamina-dt*12.)
		recovery=1.
		if stamina==0.:
			exhausted=true
			sprinting=false
	else:
		recovery=maxf(0.,recovery-dt)
		if recovery==0.:stamina=minf(100.,stamina+dt*22.)

func move(c,dt,duck):
	var dir=c.planar(c.move_dir)
	var forward=dir.dot(Vector2(-sin(c.g.yaw),-cos(c.g.yaw)))
	var boost=Input.is_key_pressed(KEY_SHIFT) and forward>.5 and not duck and c.player.recoil<=0.
	var steps=maxi(1,ceili(dt*120.))
	for i in steps:
		var h=dt/steps
		fatigue(h,boost)
		var speed=2.6 if duck else (SPRINT if sprinting else RUN)
		step(c,h,dir*speed*(.8 if forward<-.1 else 1.))
	c.player.velocity=Vector3(horizontal.x,vertical,horizontal.y)

func step(c,h,target):
	landing=maxf(0.,landing-h*3.5)
	if not air:
		coyote=GRACE
		var accel=62. if target.is_zero_approx() else 68.
		horizontal=horizontal.move_toward(target,h*accel*(1.45 if horizontal.dot(target)<0. else 1.))
	elif not target.is_zero_approx():
		var heading=target.normalized()
		target=heading*maxf(target.length(),horizontal.dot(heading))
		horizontal=horizontal.move_toward(target,14.*h)
	if buffer>0. and coyote>0.:
		vertical=LAUNCH
		coyote=0.
		buffer=0.
		air=true
	buffer=maxf(0.,buffer-h)
	coyote=maxf(0.,coyote-h)
	if air:vertical=maxf(-45.,vertical-h*GRAVITY*(1.15 if vertical<0. else 1.))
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
