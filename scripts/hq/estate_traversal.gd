extends RefCounted
## Bridge the original mantle and ladder poses to the estate's horizontal
## collision grid. Only the supporting obstacle can be crossed while active.
const Player=preload("res://scripts/player.gd")
const Cover=preload("res://scripts/hq/estate_cover.gd")
const Pieces=preload("res://scripts/build/piece_catalog.gd")
var tower={}
var out=Vector3.ZERO
var base=Vector3.ZERO
var scale_factor=1.
var vault=false
var actor

func active():
	return vault or not tower.is_empty()

func reset():
	if not active():return
	if is_instance_valid(actor):
		actor.shooter.climbing=false
		actor.shooter.mantling=false
		actor.player.tower=false
		if not actor.can_walk(actor.planar(actor.player.position)):
			actor.player.position=actor.free_spot(actor.planar(actor.player.position))
	actor=null
	tower={}
	vault=false

func move(c,m,dt,duck,forward):
	var gun=c.shooter
	if vault:
		gun._update_mantle(dt)
		c.player.position=gun.position
		if not gun.mantling:
			vault=false
			actor=null
			m.air=true
			m.vertical=0.
			m.coyote=0.
		return true
	if tower:
		if tower.hp<=0 or tower not in c.g.s.buildings or c.g.pos(tower)!=c.planar(base):
			reset()
			return false
		return climb(c,m,dt)
	if gun.cover or gun.sliding or c.g.build.selected:return false
	if c.move_dir.length_squared()<.01:return false
	var dir=c.move_dir.normalized()
	var o=c.solid(c.planar(c.player.position+dir*Player.MANTLE_REACH),true)
	if not o:return false
	if o.building.get("kind","")=="tower" and not m.air and not duck and not gun.aiming and m.buffer<=0.:
		var face=Vector3.BACK.rotated(Vector3.UP,o.building.get("turn",0)*PI*.5)
		var center=c.ground(o.shape.get_center())
		var delta=c.player.position-center
		if absf(delta.dot(face.cross(Vector3.UP)))>.64 or delta.dot(face)<2. or dir.dot(face)>-.5:return false
		# land_houses.standard fits the original piece into the new footprint.
		var size=Pieces.shape_bounds("tower").size
		scale_factor=.93*minf(o.shape.size.x/size.x,o.shape.size.y/size.z)
		tower=o.building
		out=face
		base=center
		actor=c
		gun.climbing=true
		m.horizontal=Vector2.ZERO
		return climb(c,m,dt)
	if not m.air or not gun.intent.get("jump_held",false) or duck or forward<=.3 or not Cover.low(o):return false
	return mantle(c,m,dir,o)

func climb(c,m,dt):
	var gun=c.shooter
	var pos=c.player.position
	var side=Vector3.UP.cross(out)
	var push=-c.move_dir.dot(out)
	var deck=base.y+3.13*scale_factor
	var ladder=base+out*(scale_factor+Player.LADDER_GAP)
	var exit_pt=c.planar(base+out*2.4)
	if c.player.tower:
		var local=pos-base+c.move_dir*dt*Player.WALK_SPEED
		var dz=local.dot(out)
		var dx=local.dot(side)
		if dz<1.35 or absf(dx)>.72 or not c.can_walk(exit_pt):
			var target=base+out*clampf(dz,-1.22,1.34)+side*clampf(dx,-1.22,1.22)
			target.y=deck
			c.player.velocity=(target-pos)/maxf(.001,dt)
			c.player.position=target
			return true
		c.player.tower=false
		gun.climbing=true
	if m.buffer>0. and c.can_walk(exit_pt):
		m.buffer=0.
		m.air=true
		m.coyote=0.
		m.horizontal=c.planar(out)*3.
		m.vertical=3.
		c.player.position=Vector3(exit_pt.x,pos.y,exit_pt.y)
		reset()
		return false
	var speed=Player.CLIMB_SPEED*(1. if push>.3 else (-1. if push<-.3 else 0.))
	var floor_y=c.ground(exit_pt).y
	var target=pos.move_toward(Vector3(ladder.x,pos.y,ladder.z),dt*2.)
	target.y=clampf(pos.y+dt*speed,floor_y,deck)
	if speed>0. and target.y>=deck-.001:
		gun.climbing=false
		c.player.tower=true
		target=base+out*1.25
		target.y=deck
	elif speed<0. and target.y<=floor_y+.001 and c.can_walk(exit_pt):
		c.player.position=c.ground(exit_pt)
		reset()
		return true
	gun._rungs={"feet":target.y-base.y,"gap":Player.LADDER_GAP,"first":.35*scale_factor,"step":.4*scale_factor,"count":8}
	c.player.rotation.y=lerp_angle(c.player.rotation.y,atan2(out.x,out.z),.3)
	c.player.velocity=(target-pos)/maxf(.001,dt)
	c.player.position=target
	return true

func mantle(c,m,dir,o):
	var start=c.player.position
	var top=c.ground(o.shape.get_center()).y+1.05
	if top-start.y<Player.MANTLE_MIN or top-start.y>Player.MANTLE_MAX:return false
	var ledge=Vector3.INF
	for i in range(1,31):
		var point=start+dir*(i*.1)
		var pt=c.planar(point)
		if o.area.has_point(pt):
			if not ledge.is_finite():ledge=point+dir*.3
			continue
		if not ledge.is_finite():continue
		if not c.can_walk(pt) or c.ground(pt).y>top:return false
		var gun=c.shooter
		gun._mantle_from=start
		gun._mantle_to=Vector3(point.x,top+.03,point.z)
		gun._ledge=Vector3(ledge.x,top,ledge.z)
		gun._mantle_t=0.
		gun.mantling=true
		m.horizontal=Vector2.ZERO
		m.vertical=0.
		actor=c
		vault=true
		return true
	return false
