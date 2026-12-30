extends "res://scripts/ui/minimap.gd"
## The founder's rotating map reads the same heights and building footprints
## as the estate camera. No expedition data or survey shaders are needed.
const Pass=preload("res://scripts/hq/north_pass.gd")
const Land=preload("res://scripts/hq/land.gd")
var relief_job=-1
var ground_seed=-1

var relief:ImageTexture
var cached_site=-1
var layout=-1
var samples:PackedFloat32Array
var painting_seed=-1
var finished:Image

func _exit_tree():
	if relief_job>=0:WorkerThreadPool.wait_for_task_completion(relief_job)

func _ready():
	super._ready()
	position.y-=40.
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	tooltip_text=""

func _paint():
	# Snapshot only. Never touch a live scene node from this thread.
	var picture=Image.create(Land.SIDE,Land.SIDE,false,Image.FORMAT_RGB8)
	for z in Land.SIDE:
		for x in Land.SIDE:
			var k=z*Land.SIDE+x
			var h=samples[k]
			var shade=clampf(1.+(h-samples[maxi(0,k-Land.SIDE-1)])*.14,.66,1.24)
			var color=LAND.lerp(HIGH,smoothstep(2.,16.,h))
			picture.set_pixel(x,z,WATER if h<.05 else color*shade)
	picture.generate_mipmaps()
	finished=picture

func sync(g):
	player=g.combat.shooter
	director=g.combat
	var site=director.site
	if relief_job>=0 and WorkerThreadPool.is_task_completed(relief_job):
		WorkerThreadPool.wait_for_task_completion(relief_job)
		relief_job=-1
		relief=ImageTexture.create_from_image(finished)
		ground_seed=painting_seed
		finished=null
		layout=-1
	if not site and relief_job<0 and ground_seed!=g.land.seed_used:
		samples=g.land.heights
		painting_seed=g.land.seed_used
		relief_job=WorkerThreadPool.add_task(_paint,false,"Estate relief")
	var id=site.get_instance_id() if site else 0
	if layout==g.land.revision and cached_site==id:return
	cached_site=id
	layout=g.land.revision
	_painted.clear()
	_blocks.clear()
	_lines.clear()
	if site:
		if site.kind=="cart":
			var trail=PackedVector2Array()
			for z in range(-52,53,2):trail.append(site.on_trail(z))
			_lines.append([trail,5.,PATH])
		for rect in site.shapes:_blocks.append([Transform2D(0.,rect.get_center()),rect.size*.5])
		return
	if relief and ground_seed==g.land.seed_used:
		_painted.append([relief,Rect2(Land.NW-Vector2.ONE*Land.STEP*.5,Vector2.ONE*Land.SIDE*Land.STEP)])
	var lane=PackedVector2Array()
	for z in range(-91,75,2):lane.append(Vector2(Pass.lane(z),z))
	_lines.append([lane,4.,PATH])
	for b in g.s.buildings:
		if b.hp<=0.:continue
		var rect=g.build.rect(b)
		var p=rect.get_center()
		if b.kind in g.Catalog.ROADS:
			_lines.append([PackedVector2Array([p-Vector2(2,0),p+Vector2(2,0)]),4.,PATH])
		elif b.kind=="dock":
			_lines.append([PackedVector2Array([p,p+Vector2(0,28)]),6.,Color("996b43")])
		elif b.kind=="farm":
			_lines.append([PackedVector2Array([rect.position+Vector2(0,rect.size.y*.5),rect.end-Vector2(0,rect.size.y*.5)]),rect.size.y,Color("276741")])
		else:_blocks.append([Transform2D(0.,p),rect.size*.5])

func destination(g):
	var site=g.combat.site
	if site and site.kind=="cart" and (not site.alerted or not g.battle):return site.point(site.WAGON)
	if g.battle:return Vector3.INF
	if g.combat.site and g.combat.site.chair:return g.combat.site.chair.global_position
	if not g.landing.opening:return Vector3.INF
	if g.landing.stage in ["workshop","office","road","barricade","investigate","meet","incoming"] and g.landing.berth!=null:return g.land.ground(g.landing.destination())
	if g.landing.guests:return g.landing.guests[0].global_position
	return Vector3.INF
