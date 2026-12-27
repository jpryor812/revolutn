extends Node
## Local effects follow the lifetime of the shaft. Keep these off the global RNG
## so time spent listening underground cannot reroll council bids or encounters.
const Sound=preload("res://scripts/fx/sfx.gd")
var rng=RandomNumberGenerator.new()
var drip=1.4
var rock=6.7
var hoist=.0
var strain=-1.
var last_lift=.0
var drained=false
var broken=false
var chamber

func _ready():
	chamber=get_parent().get_parent()
	rng.seed=71398
	last_lift=chamber.q.lift
	broken=chamber.q.open
	drained=chamber.q.off

func cue(id,where,level,rate):
	if Sound.muted or Sound._voices>=Sound.MAX_VOICES:return
	var voice=AudioStreamPlayer3D.new()
	voice.stream=Sound.stream(id)
	voice.unit_size=6.
	voice.max_distance=34.
	voice.volume_db=level
	voice.max_db=level
	voice.pitch_scale=rate
	get_parent().add_child(voice)
	voice.position=where
	Sound._start(voice)

func _process(dt):
	if not chamber.inside or not chamber.p.active:return
	var q=chamber.q
	var here=chamber.local()
	drip-=dt
	rock-=dt
	if strain>0:
		strain-=dt
		if strain<=0:cue("impact_stone",Vector3(0,1,-41),-11.,.61)
	if drip<=0:
		drip=rng.randf_range(1.6,5.8)
		var spot=here+Vector3(rng.randf_range(-4.,4.),.1,-3.)
		cue("cavern_drop",spot,-20.,rng.randf_range(.69,1.1))
	if rock<=0:
		rock=rng.randf_range(9.,19.)
		cue("timber_strain",here+Vector3(-4.,4.,1.),-18.,rng.randf_range(.76,1.14))
	if not drained and q.off:
		drained=true
		cue("timber_strain",Vector3(0,2,-30),-7.,.58)
	if not broken and q.open:
		broken=true
		strain=1.1
		cue("thud",Vector3(0,2,-39),-5.,.54)
	if q.lift!=last_lift:
		last_lift=q.lift
		hoist-=dt
		if hoist<=0:
			hoist=.39 if q.lift<3 else .92
			cue("impact_metal",Vector3(-3,2,-47),-13.,rng.randf_range(.57,.72))
