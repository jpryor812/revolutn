extends RefCounted
## Temporary artwork and work assignments for purchased rival sites. All
## timing comes from the purchase record so a pause or reload can't replay it.
const Art=preload("res://scripts/town/town_art.gd")
const Batch=preload("res://scripts/build/component_mesh.gd")
const Shop=preload("res://scripts/build/workshop_art.gd")

static func duration(b):
	match b.key:
		"road": return 10.
		"dirt": return 9.
		"cottage": return 46.
		"well": return 32.
		"coop": return 33.
		_: return 26.

static func active(b,now):
	if b.key=="cottage" and b.get("parts",31)!=31: return b.hp>0
	if b.has("started_visual"): return b.hp>0 and not b.get("finished_visual",false)
	return b.hp>0 and b.has("born") and now-b.born<duration(b)

# Keep the original model, collision body, health and grid intact.
static func start(site):
	var b=site.site
	var height=site.get_meta("height")
	var frame=Node3D.new()
	frame.name="Scaffold"
	site.add_child(frame)
	var w=b.w*1.45
	var d=b.h*1.45
	var h=clampf(height*.81,1.3,6.)
	if b.key=="cottage": h=3.45
	var key="staging_"+b.key
	if not Batch.cache.has(key):
		var pieces=Node3D.new()
		for s in [-1.,1.]:
			for t in [-1.,1.]:
				Art._box(pieces,Vector3(.17,h+.3,.17),"805238",Vector3(w*s,h*.5+.15,d*t))
			for y in [1.,h]:
				Art._box(pieces,Vector3(w*2+.2,.15,.22),"daa05b",Vector3(0,y,d*s))
				Art._box(pieces,Vector3(.22,.15,d*2+.2),"c98444",Vector3(w*s,y,0))
			Shop.bar(pieces,[-w,.1,d*s],[w,h,d*s],.13,"ba7c43")
			Shop.bar(pieces,[w*s,.1,-d],[w*s,h,d],.13,"ba7c43")
		Art._tube(pieces,.08,.07,2.2,"704027",Vector3(w,h+1.,d))
		Batch.store(key,pieces)
	Batch.install(frame,key,null)
	Art._box(frame,Vector3(1.7,.88,.06),site.firm.color.to_html(false),Vector3(w-.85,h+1.6,d))
	Art._box(frame,Vector3(1.7,.12,.08),"ffdc74",Vector3(w-.85,h+1.33,d))
	# A house already has individual walls appearing as they are paid for.
	if b.key=="cottage": return {"site":site,"frame":frame,"finishes":{}}
	var timber=ShaderMaterial.new()
	timber.shader=preload("res://scripts/island/construction.gdshader")
	timber.set_shader_parameter("ground",site.global_position.y)
	var finishes={}
	for part in site.get_child(0).find_children("*","MeshInstance3D",true,false):
		finishes[part]=part.material_override
		part.material_override=timber
	return {"site":site,"finishes":finishes,"timber":timber,"height":height,"frame":frame,"rise":0.}

static func progress(work,game):
	var site=work.site
	if not is_instance_valid(site): return false
	var b=site.site
	var t=clampf((game.now-b.born)/duration(b),0.,1.)
	if game.get("turns") and b.has("started_visual"):
		t=clampf((game.turns.preview-b.started_visual)/duration(b),0.,1.) if game.turns.phase=="Planning" else 1.
	if b.key=="cottage" and b.get("parts",31)!=31: t=0.
	# Show the full obstruction before the player can run into it or fight.
	if b.hp<b.max_hp or game.combat.angry(site.firm) or game.combat.waves.has(site.firm.id):
		t=1.
	if t<1.:
		if b.key=="cottage": return true
		# Stay wrapped in scaffolding while a visitor is on site. Never
		# retract a wall that has already come into view as they walk away.
		var distance=game.survivor.position.distance_to(site.position)
		var visible_height=1.-smoothstep(12.,24.,distance)
		work.rise=maxf(work.rise,maxf(visible_height,smoothstep(0.,.92,t)))
		work.timber.set_shader_parameter("built",work.height*work.rise)
		return true
	if b.has("started_visual"): b.finished_visual=true
	for part in work.finishes: part.material_override=work.finishes[part]
	work.frame.free()
	return false

# The rig calls this after locomotion, before dressing the character.
class Hammer:
	var mesh:Node3D
	var elapsed=0.
	func _init(body):
		mesh=Node3D.new()
		body.add_child(mesh)
		Art._box(mesh,Vector3(.045,.49,.045),"b27539",Vector3.UP*.14)
		Art._box(mesh,Vector3(.13,.12,.26),"566372",Vector3.UP*.37)
		mesh.hide()

	func apply(rig,dt):
		elapsed+=dt
		mesh.show()
		if rig.gun: rig.gun.hide()
		var swing=pow(.5+.5*cos(elapsed*7.5),2.)
		var handle=Basis(Vector3.RIGHT,lerpf(-.26,1.51,swing))
		var palm=rig.hand_basis(-1.,Vector3.RIGHT,handle*Vector3.BACK)
		var grip=Vector3(-.22,1.53-.51*swing,.22+.32*swing)
		rig._solve(6,grip-palm*Vector3(.039,-.08,.019),Vector3(-.7,-.6,-.3),palm)
		rig.close_hand(0,palm,1.,1.)
		mesh.transform=Transform3D(handle,rig.pose[8].origin+palm*Vector3(.039,-.08,.019))
