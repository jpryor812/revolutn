extends Node3D
const Posts=preload("res://scripts/hq/guard_posts.gd")
## Home is a continuous height field, sampled at the same triangles for cursor,
## actor and road placement. Vegetation can be removed without rebuilding a forest.
const Art=preload("res://scripts/town/town_art.gd")
const Rig=preload("res://scripts/anim/frontier_rig.gd")
const PLANTS="res://assets/models/nature/plants/"
const GroundShader=preload("res://scripts/hq/land_ground.gdshader")
const Detail=preload("res://scripts/hq/land_detail.gd")
const WaterShader=preload("res://scripts/hq/land_water.gdshader")
const Houses=preload("res://scripts/hq/land_houses.gd")
const Pass=preload("res://scripts/hq/north_pass.gd")
const NW=Vector2(-440,-720)
const STEP=2.
const SIDE=441
var g
var terrain=Node3D.new()
var town=Node3D.new()
var residents=Node3D.new()
var materials=Houses.new()
var bodies={}
var structures={}
var revision=0
var detail:Detail
var heights=PackedFloat32Array()
var flora={}
var gardens=[]
# Freestanding trees on meadow land are their own clearing orders, keyed
# by trunk rather than by lot. Nearby trees never share their removal.
var single_trees={}
var trees_by_tile={}
var patch_counts={}
var forest_cover=[]
var garden_revision=-1
var noise=FastNoiseLite.new()
var seed_used=-1
var last_sync=0.
var clock=0.
var crossings=[]
var disabled=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.0001),Vector3(0,-10,0))

func setup(game):
	g=game
	add_child(terrain)
	add_child(town)
	add_child(residents)
	restore()

func restore():
	crossings.clear()
	if seed_used!=int(g.s.seed) or heights.is_empty():
		seed_used=int(g.s.seed)
		for c in terrain.get_children(): c.free()
		flora.clear()
		gardens.clear()
		single_trees.clear()
		trees_by_tile.clear()
		patch_counts.clear()
		forest_cover.clear()
		garden_revision=-1
		noise.seed=seed_used
		noise.frequency=.012
		noise.fractal_octaves=3
		surface()
		jungle()
	# On older saves the coastal meadow reached farther inland. Respect every
	# building and pending worksite that already occupies a newly wooded tile.
	if not g.s.get("compact_estate",false):
		for b in g.s.buildings:
			var half=Site.size_of(b)*.5-Vector2.ONE*.04
			var center=Vector2(b.x,b.z)
			var a=((center-half)*.1).round()
			var z=((center+half)*.1).round()
			for i in range(int(a.x),int(z.x)+1):
				for j in range(int(a.y),int(z.y)+1):
					var key="%d,%d"%[i,j]
					if flora.has(key):g.s.cleared[key]=true
		g.s.compact_estate=true
	for key in flora: _apply_clear(key)
	for store in [town,residents]:
		for c in store.get_children(): c.free()
	structures.clear()
	bodies.clear()
	refresh()

func river(z:float)->float:
	return 171.+cos(z*.016)*33.+sin(z*.046)*11.+sin(seed_used*.01)*18.

func elevation(x:float,z:float,bank:float)->float:
	var n=noise.get_noise_2d(x,z)
	var shore=80.+smoothstep(56.,210.,absf(x))*(4.+sin(x*.047)*9.+n*14.)
	var radius=Vector2(x,z).length()
	var inland=smoothstep(105.,230.,radius)
	var foothills=smoothstep(135.,360.,-z)*smoothstep(25.,115.,absf(x))
	var mountains=foothills*(15.+36.*n+13.*sin(x*.033-z*.02))
	var ridge=smoothstep(475.,690.,-z)*(29.+48.*n+10.*cos(.042*x))
	var h=1.85+inland*maxf(-.4,2.+3.*n+mountains+ridge)+Pass.rise(x,z)
	# A gradual approach to the river valley and raised pasture.
	var dx=absf(x-bank)
	h=lerpf(.93,h,smoothstep(14.,90.,dx))
	h=lerpf(-1.5,h,smoothstep(5.,11.,dx))
	return minf(h,lerpf(-2.,1.88,smoothstep(-13.,16.,shore-z))+maxf(0.,h-1.88)*smoothstep(16.,42.,shore-z))

func height_at(p:Vector2)->float:
	if heights.is_empty():return elevation(p.x,p.y,river(p.y))
	var v=(p-NW)/STEP
	var i=clampi(floori(v.x),0,SIDE-2)
	var j=clampi(floori(v.y),0,SIDE-2)
	var k=i+j*SIDE
	var a=heights[k]
	var b=heights[k+1]
	var c=heights[k+SIDE]
	var d=heights[k+SIDE+1]
	var x=clampf(v.x-i,0.,1.)
	var y=clampf(v.y-j,0.,1.)
	if x+y<=1.:return a+(b-a)*x+(c-a)*y
	return d+(c-d)*(1.-x)+(b-d)*(1.-y)

func ground(p:Vector2)->Vector3:
	var h=height_at(p)
	for deck in crossings:
		if not deck[0].has_point(p):continue
		if deck.size()==2:
			h=maxf(h,deck[1])
		else:
			# Walk up the flat quay and descend its two-metre ramp to the pier.
			var z=(p-deck[2]).dot(deck[3])
			h=maxf(h,lerpf(deck[4],deck[1],clampf((z-6.6)/2.,0.,1.)))
	return Vector3(p.x,h,p.y)

func _tile(p:Vector2)->String:
	return "%d,%d"%[roundi(p.x*.1),roundi(p.y*.1)]

func zone(p:Vector2)->String:
	if absf(p.x)>400. or p.y< -680. or p.y>120. or height_at(p)<.08:return "water"
	if g.s.cleared.has(_tile(p)):return "plain"
	var tile=Vector2(roundi(p.x*.1),roundi(p.y*.1))*10.
	if height_at(tile)<.35: return "plain"
	return _wild(tile)

func _wild(p:Vector2)->String:
	if p.y>68.:return "plain"
	if p.length()<108.:
		# Keep the north pass and south pier clear. The west field, the
		# cottages and small service lots are the only developed ground.
		if absf(Pass.distance_from_road(p))<10.:return "plain"
		if p.y<=-20. and Pass.BOUNDS.has_point(p) and absf(p.x)<21.:return "plain"
		if p.x>=-70 and p.x<=-40 and p.y>=-20 and p.y<=40:return "plain"
		if p.x>=-30 and p.x<=30 and p.y>=-10 and p.y<=40:return "plain"
		if p.x in [-30.,-20.] and p.y==-20.:return "plain"
		if p.x==40. and p.y>=0. and p.y<=30.:return "plain"
		if p.x>=-10 and p.x<=20 and p.y==50.:return "plain"
		if absf(p.x)<=10. and p.y==60.:return "plain"
		# A rocky shelf above the cottages and timber beyond the orchard.
		if (p.x>=50 and p.y<24 and p.x<=70) or (p.x<-30 and p.y<0 and p.x>=-60):return "rock"
		if p.x==-80 and p.y>=0 and p.y<=40:return "forest"
		return "rock" if noise.get_noise_2d(p.x+73.,p.y+28.)>.22 else "forest"
	if absf(p.x)<10.:return "plain"
	var patch=noise.get_noise_2d(p.x*1.64+47,p.y*1.64)
	if p.distance_to(Vector2(-126,-52))<26. or p.distance_to(Vector2(100,-117))<32.: return "rock"
	if p.distance_to(Vector2(113,5))<32. or p.distance_to(Vector2(-61,-123))<30.: return "forest"
	if height_at(p)>14. and patch>-.12 or patch>.54:return "rock"
	if patch<-.03 and absf(p.x-river(p.y))>12.:return "forest"
	return "plain"

func resource_key(point:Vector2)->String:
	return single_trees[point][5] if single_trees.has(point) else _tile(point)

func resource_kind(point:Vector2)->String:
	if single_trees.has(point):
		return "plain" if single_trees[point][4] else "forest"
	return zone(point)

func resource_size(point:Vector2)->Vector2:
	return Vector2(3,3) if single_trees.has(point) else Vector2(10,10)

func resource_name(point:Vector2)->String:
	var count=patch_counts.get(resource_key(point),1)
	if resource_kind(point)=="rock":return "boulder" if count==1 else "%d boulders"%count
	return "tree" if count==1 else "%d trees"%count

# On foot, use the actual trunk or rock instead of the entire clearing lot.
func nearby_resource(p:Vector2,reach:float)->Vector2:
	if reach<=0.:return Vector2.INF
	var tile=p.snapped(Vector2(10,10))
	var best=Vector2.INF
	var distance=reach*reach
	for i in range(-1,2):
		for j in range(-1,2):
			var point=tile+Vector2(i,j)*10.
			var key=_tile(point)
			for ref in trees_by_tile.get(key,[]):
				if ref[4]:continue
				var d=p.distance_squared_to(ref[3])
				if d<distance:
					best=ref[3]
					distance=d
			if g.s.cleared.has(key):continue
			for ref in flora.get(key,[]):
				if not ref[3]:continue # Decorative ferns disappear with the lot.
				var at=ref[2].origin
				var d=p.distance_squared_to(Vector2(at.x,at.z))
				if d<distance:
					best=point
					distance=d
	return best

# A raised crown or outcrop can project beyond the edge of its ground
# patch. Test neighbouring resource meshes only on a click in open space.
func resource_patch(p:Vector2,eye:Vector3)->Vector2:
	var tile=p.snapped(Vector2(10,10))
	if zone(p) in ["forest","rock"]:return tile
	var target=ground(p)
	var closest=INF
	var result=Vector2.INF
	for i in range(-1,2):
		for j in range(-1,2):
			var point=tile+Vector2(i,j)*10.
			var key=_tile(point)
			var nearby=trees_by_tile.get(key,[])
			if not g.s.cleared.has(key):nearby=nearby+flora.get(key,[])
			for ref in nearby:
				if ref.size()>4:
					if ref[4]:continue
					if p.distance_squared_to(ref[3])<.6:return ref[3]
				var inverse=ref[2].affine_inverse()
				var hit=ref[0].mesh.get_aabb().intersects_segment(inverse*eye,inverse*target)
				if hit==null:continue
				var distance=eye.distance_squared_to(ref[2]*hit)
				if distance<closest:
					result=ref[3] if ref.size()>4 else point
					closest=distance
	return result

func set_cleared(p:Vector2):
	var key=resource_key(p)
	g.s.cleared[key]=true
	_apply_clear(key)
	revision+=1

func _apply_clear(key):
	for ref in flora.get(key,[]):
		ref[0].set_instance_transform(ref[1],disabled if g.s.cleared.has(key) else ref[2])

func surface():
	var vs=PackedVector3Array()
	var ns=PackedVector3Array()
	var uv=PackedVector2Array()
	var road=PackedVector2Array()
	road.resize(SIDE*SIDE)
	detail=Detail.new(NW,int((SIDE-1)*STEP))
	var ind=PackedInt32Array()
	vs.resize(SIDE*SIDE)
	ns.resize(vs.size())
	uv.resize(vs.size())
	heights.resize(vs.size())
	ind.resize((SIDE-1)*(SIDE-1)*6)
	for j in SIDE:
		var z=NW.y+j*STEP
		var bank=river(z)
		var center=Pass.lane(z)
		var gradient=Pass.slope(z)
		var width=sqrt(1.+gradient*gradient)
		for i in SIDE:
			var x=NW.x+i*STEP
			var k=j*SIDE+i
			uv[k]=(Vector2(i,j)*STEP+Vector2.ONE*.5)/detail.width
			road[k]=Vector2(center,width)
			heights[k]=elevation(x,z,bank)
			vs[k]=Vector3(x,heights[k],z)
	for j in SIDE:
		for i in SIDE:
			var k=i+j*SIDE
			ns[k]=Vector3(heights[maxi(0,k-1)]-heights[mini(k+1,vs.size()-1)],STEP*2.,heights[maxi(k-SIDE,0)]-heights[mini(k+SIDE,vs.size()-1)]).normalized()
			if i==SIDE-1 or j==SIDE-1:continue
			var o=(j*(SIDE-1)+i)*6
			ind[o]=k
			ind[o+1]=k+1
			ind[o+2]=k+SIDE
			ind[o+3]=k+1
			ind[o+4]=k+SIDE+1
			ind[o+5]=k+SIDE
	# Keep the playable height grid exact. Extend only the render mesh so an
	# oblique camera sees foothills instead of ocean behind the jungle.
	_extend_horizon(vs,ns,uv,ind)
	var arr=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=vs
	arr[Mesh.ARRAY_NORMAL]=ns
	arr[Mesh.ARRAY_INDEX]=ind
	arr[Mesh.ARRAY_TEX_UV]=uv
	road.resize(vs.size())
	arr[Mesh.ARRAY_TEX_UV2]=road
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	var mat=ShaderMaterial.new()
	mat.shader=GroundShader
	mat.set_shader_parameter("wear",detail.wear)
	var noise_tex=load("res://assets/textures/terrain/village_height_b.jpg")
	mat.set_shader_parameter("noise_tex",noise_tex)
	for id in ["grass","rock","sand","earth"]:
		mat.set_shader_parameter(id,load("res://assets/textures/terrain/village_"+id+".jpg"))
	var base=MeshInstance3D.new()
	base.mesh=mesh
	base.material_override=mat
	terrain.add_child(base)
	var water=MeshInstance3D.new()
	var sea=PlaneMesh.new()
	sea.size=Vector2(2200,2200)
	water.mesh=sea
	var foam=ShaderMaterial.new()
	foam.shader=WaterShader
	# Sample the same shoals as the ground mesh, even on winding river banks.
	var bed=Image.create_from_data(SIDE,SIDE,false,Image.FORMAT_RF,heights.to_byte_array())
	bed.convert(Image.FORMAT_RH)
	foam.set_shader_parameter("bed",ImageTexture.create_from_image(bed))
	foam.set_shader_parameter("bed_rect",Vector4(NW.x-STEP*.5,NW.y-STEP*.5,SIDE*STEP,SIDE*STEP))
	foam.set_shader_parameter("noise_tex",noise_tex)
	water.material_override=foam
	water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain.add_child(water)
	terrain.add_child(detail.highlands(noise))

func _extend_horizon(vs,ns,uv,ind):
	var rim=PackedInt32Array()
	var span=SIDE-1
	for i in span:rim.append((span-i)*SIDE)
	for i in span:rim.append(i)
	for i in SIDE:rim.append(span+i*SIDE)
	var boundary=rim.duplicate()
	var field_center=NW+Vector2.ONE*span*STEP*.5
	for gap in [10.,26.,48.,78.,120.,175.,245.,335.,445.,590.]:
		var row=vs.size()
		for i in rim.size():
			var v=vs[boundary[i]]
			var p=Vector2(v.x,v.z)
			var dir=(p-field_center)/(span*STEP*.5)
			p+=dir*gap
			# Preserve the shoreline, then blend to broader, lower foothills.
			var bank=river(p.y)
			var h=elevation(p.x,p.y,bank)
			var foothills=18.+16.*noise.get_noise_2d(p.x*.32,p.y*.32)
			var blend=smoothstep(0.,95.,gap)*(1.-smoothstep(15.,78.,p.y))
			h=lerpf(h,foothills*smoothstep(5.,32.,absf(p.x-bank)),blend)
			var k=vs.size()
			vs.append(Vector3(p.x,h,p.y))
			ns.append(Vector3.UP.lerp(ns[boundary[i]],1.-smoothstep(0.,48.,gap)).normalized())
			uv.append(uv[rim[i]])
			if i>0:
				ind.append_array(PackedInt32Array([rim[i-1],k-1,rim[i],rim[i],k-1,k]))
		for i in rim.size():rim[i]=row+i

func _garden(batches:Dictionary,r:RandomNumberGenerator,id:String,p:Vector2,size:float):
	if p.y< -7. and p.y>Pass.ENTRY and absf(Pass.distance_from_road(p))<3.8:return
	if Pass.BOUNDS.has_point(p):
		# Keep foliage rooted on ledges and off exposed cliff faces.
		var dx=height_at(p+Vector2.RIGHT)-height_at(p-Vector2.RIGHT)
		var dz=height_at(p+Vector2.DOWN)-height_at(p-Vector2.DOWN)
		if dx*dx+dz*dz>3.:return
	if id in ["bush","elephant"]:size*=.73
	if height_at(p)<.48:return
	var label=id+":garden"
	if not batches.has(label):batches[label]=[]
	var basis=Basis(Vector3.UP,TAU*r.randf()).scaled(Vector3.ONE*size)
	var depth=.015 if id in ["flowers","grass"] else .07
	batches[label].append(["garden",Transform3D(basis,ground(p)-Vector3.UP*depth)])

func jungle():
	var r=RandomNumberGenerator.new()
	r.seed=seed_used
	var batches={}
	for j in range(-68,9):
		for i in range(-40,41):
			var p=Vector2(i*10,j*10)
			var h=height_at(p)
			if h<.35:continue
			var region=_wild(p)
			var points=[]
			if region=="forest":
				for n in 3:points.append(["mango","ceiba","flametree","raintree","mango","jacaranda"][r.randi()%6])
				points.append("fern")
			elif region=="rock":
				for n in 1+(r.randi()%3):points.append("ore")
			elif h<1.52 and absf(p.x)>16. and r.randf()<.6:
				points.append("palm_1")
			elif absf(p.x)>8.:
				points.append("grass")
				if p.length()>100 and r.randf()<.36:points.append("hibiscus" if r.randf()<.4 else "fern")
			for n in points.size():
				var q=p+Vector2.from_angle(n*TAU/3.+.34+r.randf()*.65)*r.randf_range(1.9,4.35)
				var pos=ground(q)
				if pos.y<.1:continue
				var id=points[n]
				var size=r.randf_range(.62,1.2)
				var basis=Basis(Vector3.UP,TAU*r.randf()).scaled(Vector3.ONE*size)
				if id=="ore":
					basis=basis.rotated(Vector3.RIGHT,r.randf_range(-.52,.52)).scaled(Vector3(r.randf_range(1.85,3.2),r.randf_range(1.15,3.),r.randf_range(1.4,2.95)))
				if q.y< -7. and q.y>Pass.ENTRY and absf(Pass.distance_from_road(q))<5.:continue
				# Thin some resource sites to a solitary mature specimen.
				# Consume the original random sequence to preserve older saves.
				if region in ["forest","rock"] and posmod(i*7+j*11+seed_used,3)==0:
					if n>0 and id!="fern":continue
					if n==0:basis=basis.scaled(Vector3.ONE*1.2)
				pos.y-=.17 if id!="grass" else .01
				var xf=Transform3D(basis,pos)
				var label="%s:%d:%d"%[id,floori(q.x/120.),floori(q.y/120.)]
				if not batches.has(label):batches[label]=[]
				batches[label].append(["garden" if region=="plain" else _tile(p),xf])
	# Decorative borders only appear on plain ground. A cleared resource
	# patch must not reveal a second layer of non-harvestable trees.
	var anchors=[[-79,16],[-75,-12],[-62,-19],[-42,33],[-31,44],[-39,-15],[-16,-12],[-15,17],
		[-9,5],[8,9],[20,-8],[36,6],[38,17],[23,28],[10,34],[28,46],[8,51],[-11,47]]
	# Clusters of uneven heights frame the dock and leave gaps for the sand.
	for x in [-104,-82,-56,-38,-24,21,45,57,83,99]:
		var y=r.randf_range(59.,69.)
		for i in r.randi_range(1,3):
			anchors.append([x+i*4.5,y+r.randf_range(-3.,3.)])
	for i in 48:
		var angle=r.randf_range(PI,TAU+.55)
		var p=Vector2.from_angle(angle)*r.randf_range(62,104)
		if absf(p.x)>10 and (p.x>8 or p.y< -26 or p.x< -80):anchors.append([p.x,p.y])
	for a in anchors:
		var anchor=Vector2(a[0],a[1])
		if _wild(anchor.snapped(Vector2(10,10)))!="plain":continue
		var coast=anchor.y>55.
		var tree="palm_1"
		if coast:tree="palm_%d"%r.randi_range(0,2)
		elif anchor.y<36 and anchor.length()>44:
			tree=["mango","jacaranda","flametree","palm_0"][r.randi()%4]
		_garden(batches,r,tree,anchor,.71 if anchor.length()<44 else r.randf_range(.74,1.26))
		var bloom=["hibiscus","bougain","heliconia"][r.randi()%3]
		for i in 7:
			var p=anchor+Vector2.from_angle(r.randf()*TAU)*r.randf_range(.25,3.6)
			var id=[bloom,"croton","fern","elephant",bloom,"flowers","bush"][i]
			if coast and i<3:id="grass"
			_garden(batches,r,id,p,r.randf_range(.74,1.17))
	# Drifts of flowers along the approach and small tufts in the meadow.
	for i in 130:
		var p=Vector2(r.randf_range(-82.,82.),r.randf_range(-68.,59.))
		if i<24:
			p=Vector2(r.randf_range(3.5,5.5)*(-1 if i%2 else 1),r.randf_range(8.,59.))
		if absf(p.x)<3.4 or p.length()<10.:continue
		for j in 5:
			var q=p+Vector2.from_angle(r.randf()*TAU)*r.randf_range(.2,1.85)
			if absf(q.x)>3.15:
				_garden(batches,r,"flowers" if j<2 else "grass",q,r.randf_range(.64,1.23))
	# Crown the spur and break up the cut with palms, ferns and flowering
	# trees. Use a separate stream so the rest of the forest stays seeded.
	var grove=RandomNumberGenerator.new()
	grove.seed=seed_used+907
	for anchor in [Vector2(-12,-32),Vector2(-6,-27),Vector2(1,-34),Vector2(-22,-48),Vector2(31,-39),Vector2(38,-33),Vector2(26,-29),Vector2(-10,-21),Vector2(23,-19)]:
		for j in 4:
			var q=anchor+Vector2.from_angle(grove.randf()*TAU)*grove.randf_range(.7,5.)
			_garden(batches,grove,["palm_1","mango","palm_2","flametree"][j],q,grove.randf_range(.68,1.05))
	# Reserve a pair of broad trunks on the inside shoulders of the bend.
	# The file can break left into cover without crossing the wheel tracks.
	for trunk in [Vector2(3,-23),Vector2(-1,-19)]:
		_garden(batches,grove,"ceiba",trunk,1.16)
	for j in 112:
		var z=grove.randf_range(Pass.ENTRY,-19.)
		var x=Pass.lane(z)+(-1. if j%2 else 1.)*grove.randf_range(4.,12.)
		_garden(batches,grove,["fern","elephant","grass","hibiscus","bush"][j%5],Vector2(x,z),grove.randf_range(.65,1.15))
	var stone=stone_mesh()
	for key in batches:
		var id=key.get_slice(":",0)
		var trees=id.begins_with("palm_") or id in ["mango","jacaranda","flametree","ceiba","raintree"]
		var data=batches[key]
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		var lod="_2" if trees and data[0][1].origin.length()>255 else "_1"
		if id=="flowers":lod="_0"
		mm.mesh=stone if id=="ore" else load(PLANTS+id+lod+".res")
		mm.instance_count=data.size()
		for i in data.size():
			var tile=data[i][0]
			mm.set_instance_transform(i,data[i][1])
			var garden=null
			if tile=="garden":
				var center=data[i][1].origin
				garden=[mm,i,data[i][1],Vector2(center.x,center.z),false]
				gardens.append(garden)
			if trees or id=="ore":
				var xf=data[i][1]
				var pt=Vector2(xf.origin.x,xf.origin.z)
				if garden:
					tile="tree:%d,%d"%[roundi(pt.x*1000.),roundi(pt.y*1000.)]
					garden.append(tile)
					single_trees[pt]=garden
					var area=_tile(pt)
					if not trees_by_tile.has(area):trees_by_tile[area]=[]
					trees_by_tile[area].append(garden)
				else:patch_counts[tile]=patch_counts.get(tile,0)+1
				if pt.length()<110. and pt.y<72. and absf(Pass.distance_from_road(pt))>3.8:
					var size=xf.basis.get_scale()
					var radius=.68*minf(size.x,size.z) if id=="ore" else (.29 if id.begins_with("palm") else .48)*size.x
					var height=.8*size.y-.17 if id=="ore" else 7.
					forest_cover.append([Rect2(pt-Vector2.ONE*radius,Vector2.ONE*2.*radius),height,tile,garden])
			if garden:
				continue
			if not flora.has(tile):flora[tile]=[]
			flora[tile].append([mm,i,data[i][1],trees or id=="ore"])
		var stand=MultiMeshInstance3D.new()
		stand.multimesh=mm
		if id!="ore":stand.material_override=preload("res://assets/models/village/foliage.tres")
		if not trees and id!="ore":
			stand.visibility_range_end=180.
			stand.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		terrain.add_child(stand)

static func stone_mesh():
	var shape=SphereMesh.new()
	shape.radial_segments=6
	shape.rings=3
	shape.radius=1.
	shape.height=2.
	var data_rock=shape.surface_get_arrays(0)
	var pts=data_rock[Mesh.ARRAY_VERTEX]
	for i in pts.size():
		var v=pts[i]
		v.y=minf(v.y,.74+v.x*.08)
		v.x+=v.y*.28
		pts[i]=v*(1.+.21*sin(9.*v.z+v.y))
	data_rock[Mesh.ARRAY_VERTEX]=pts
	var stone=ArrayMesh.new()
	stone.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data_rock)
	var mineral=preload("res://assets/textures/terrain/village_ground.tres").duplicate()
	mineral.set_shader_parameter("stone",true)
	stone.surface_set_material(0,mineral)
	return stone

func refresh():
	var live={}
	crossings.clear()
	for b in g.s.buildings:
		if b.hp>0 and b.progress>=1:
			if b.kind=="bridge":
				crossings.append([Rect2(b.x-2,b.z-2,4,4),.98])
			elif b.kind in ["dock","shipyard"]:
				var half=Vector2(3,14) if int(b.get("turn",0))%2==0 else Vector2(14,3)
				var start=Vector2(b.x,b.z)
				var direction=Vector2.DOWN.rotated(-b.get("turn",0)*PI*.5)
				var center=start+direction*14.
				var deck=maxf(.95,height_at(start))+.15
				crossings.append([Rect2(center-half,half*2),.95,start,direction,deck])
				var apron=Site.size_of(b)-Vector2(.2,.2)-direction.abs()*.6
				crossings.append([Rect2(start-apron*.5,apron),deck])
		var id=int(b.id)
		var code=hash([b.kind,b.x,b.z,b.get("turn",0),b.get("strain",""),floori(b.progress*10),b.hp<=0,g.s.get("era",0) if b.kind=="office" else 0])
		live[id]=true
		if structures.has(id):
			if structures[id].code==code:continue
			structures[id].node.free()
		revision+=1
		var model=materials.make(b,self,g.s.get("era",0))
		model.name=b.kind+"_"+str(id)
		town.add_child(model)
		structures[id]={"node":model,"code":code}
	for id in structures.keys():
		if live.has(id):continue
		structures[id].node.free()
		structures.erase(id)
		revision+=1
	if garden_revision!=revision:
		garden_revision=revision
		detail.update_yards(g.s.buildings,gardens,disabled,g.s.cleared)
	_populate()

const JOBS={"farmer":"farm","recruiter":"radio","scout":"office","salesperson":"dock","botanist":"lab","guard":"tower","builder":"mill","idle":"well"}
const Site=preload("res://scripts/hq/catalog.gd")
const BACKUP={"scout":"well","builder":"lumber","botanist":"farm","salesperson":"market"}
const TASKS={
	"farm":["wipe_brow","pick"],"mine":["wipe_brow","hoe"],"construction":["point","hoe"],
	"lab":["hip","plant"],"dock":["count_coins","wave"],"tower":["salute","fold_arms"],
	"packing":["wipe_brow","load_cart"],"warehouse":["hip","load_cart"],"lumber":["wipe_brow","hip"]
}

func _populate():
	var guards=g.s.people.filter(func(p):return p.role=="guard" and p.status=="active")
	var duty=Posts.assignments(guards,g.s.buildings)
	var stations={}
	for b in g.s.buildings:
		if b.hp<=0: continue
		var kind="construction" if b.progress<1 else b.kind
		if kind in ["small_warehouse","cold","depot"]:kind="warehouse"
		if not stations.has(kind):stations[kind]=[]
		stations[kind].append(b)
	var assigned={}
	var live={}
	var drivers=[]
	if g.get("economy") and g.economy.has_method("driver_ids") and g.economy.get("g"):drivers=g.economy.driver_ids()
	for person in g.s.people:
		if person.status!="active" or person.id in drivers:continue
		var id=int(person.id)
		var job=person.role
		var kind=JOBS.get(job,"well")
		if job=="salesperson" and person.get("focus","shipping")!="shipping":kind=person.focus
		if job=="builder" and stations.has("construction"):kind="construction"
		if job=="guard":
			kind="dock" if person.get("watch","")=="dock" else duty.get(id,{}).get("kind","office")
		# Population runs before landing.restore() on load. The saved
		# charter and stage are already correct on both new and resumed games.
		if kind=="dock" and (not g.s.get("charter",true) or g.s.get("landing","")):kind="office"
		if not stations.has(kind):kind=BACKUP.get(job,"office")
		if not stations.has(kind):kind="office"
		if not stations.has(kind):continue
		if live.size()>=48:break
		live[id]=true
		var slot=assigned.get(kind,0)
		var b=duty.get(id,stations[kind][slot%stations[kind].size()])
		assigned[kind]=slot+1
		if not bodies.has(id):
			var host=Node3D.new()
			residents.add_child(host)
			var actor=Art.person(preload("res://scripts/town/recruit_portrait.gd").costume(person),"")
			actor.scale=Vector3.ONE*(.98+.018*(id%5))
			host.add_child(actor)
			var rig=Rig.new()
			host.add_child(rig)
			rig.setup(actor)
			rig.fabric.set_instance_shader_parameter("livery",preload("res://scripts/town/recruit_portrait.gd").livery(person))
			rig.clock=fmod(id*1.79,6.)
			rig.cycle=fmod(id*.37,1.)
			bodies[id]={"body":host,"rig":rig,"wait":0.,"first":true,"gesture":""}
		var data=bodies[id]
		preload("res://scripts/anim/cast_details.gd").dress(data.rig.sk,person,data.rig)
		data.rig.fabric.set_instance_shader_parameter("outfit",1. if job=="guard" else 0.)
		data.rig.fabric.set_instance_shader_parameter("ribbon",1. if job in ["guard","builder"] else 0.)
		var held=person.get("gun","")
		if data.get("gun","")!=held:
			data.gun=held
			data.rig.set_gun(held)
		data.guard=job=="guard"
		_route(data,b,kind,job,floori(float(slot)/stations[kind].size()))
		data.delivery=false
		if job=="farmer" and kind=="farm" and stations.has("warehouse"):_delivery(data,b,stations.warehouse,slot)
		if data.guard and person.get("watch","")=="road":
			var at=preload("res://scripts/hq/collection_route.gd").ROAD
			data.start=at+Vector2(-3.+3.2*(slot%3),2.+floori(slot/3.)*1.8)
			data.path=Vector2(2.4,0)
			data.heading=PI*.5
			data.facing=PI
			data.tasks=["salute","fold_arms"]
			data.travel=1.6
			data.floor_y=null
	for id in bodies.keys():
		if live.has(id): continue
		bodies[id].body.free()
		bodies.erase(id)

# Leave the grove along the nearest aisle, then approach the receiving side.
# These trips animate the picking rate. Only the economy credits inventory.
func _delivery(data,farm,stores,slot):
	var origin=Vector2(farm.x,farm.z)
	var store=stores[0]
	for b in stores:
		if origin.distance_squared_to(Vector2(b.x,b.z))<origin.distance_squared_to(Vector2(store.x,store.z)):store=b
	var dest=Vector2(store.x,store.z)
	var half=Site.size_of(store)*.5+Vector2.ONE*.7
	var direction=(dest-origin).sign()
	var lane=(slot%3-1)*.65
	if absf(dest.x-origin.x)>half.x+8.:
		data.start=origin+Vector2(8.45*direction.x,lane)
		dest+=Vector2(-direction.x*half.x,lane)
		data.bend=Vector2(data.start.x,dest.y)
	else:
		data.start=origin+Vector2(lane,8.45*direction.y)
		dest+=Vector2(lane,-direction.y*half.y)
		data.bend=Vector2(dest.x,data.start.y)
	data.delivery=true
	data.line=dest-data.bend
	data.path=data.bend-data.start
	data.length=data.path.length()+data.line.length()
	data.travel=maxf(1.,data.length/1.53)
	data.floor_y=null
	data.tasks=["pick","load_cart"]
	data.facing=atan2(data.line.x,data.line.y)

# Work in the building's local axes so paths turn with the structure.
func _route(data,b,kind,job,lane:int):
	var size:Vector2=Site.ITEMS[b.kind].size
	var center=Vector2(b.x,b.z)
	var yaw=b.get("turn",0)*PI*.5
	var side=1. if lane%2==0 else -1.
	var width=minf(4.5,size.x*.38)
	var depth=size.y*.5+.82
	var a=Vector2(-width,depth*side)
	var z=Vector2(width,depth*side)
	var facing=PI if side>0 else 0.
	var floor_y=null
	var tasks=TASKS.get(kind,["hip","wipe_brow"])
	match kind:
		"dock":
			# Beyond the ramp, inside the bollards.
			var x=[.55,-.84,1.66][lane%3]
			a=Vector2(x,10.2)
			z=Vector2(x,21.6)
			floor_y=.95
			facing=-PI*.5
			if job=="guard":
				# Watch the ramp, leaving the far pier free for Hale and arrivals.
				a=Vector2(x,2.)
				z=Vector2(x,6.)
				floor_y=null
				tasks=["salute","fold_arms"]
		"farm":
			a=Vector2(-5.82,1.32*side)
			z=Vector2(5.82,1.32*side)
			floor_y=structures[int(b.id)].node.position.y+.06
			facing=0. if side>0 else PI
		"office":
			# Keep the centre of the road and the steps open.
			if lane<2:
				a=Vector2(3.65 if side>0 else -1.9,depth+.38)
				z=Vector2(side*5.55,depth)
				facing=-side*.46
			else:
				a=Vector2(side*(size.x*.5+.85),-3.7)
				z=Vector2(a.x,4.1)
				facing=side*1.04
			if job=="guard":tasks=["salute","fold_arms"]
			elif job=="scout":tasks=["point","wave"]
			else:tasks=["talk","hip"]
		"tower":
			a=Vector2(-.5,0.)
			z=Vector2(.5,0.)
			floor_y=structures[int(b.id)].node.position.y+Posts.deck_height()
			tasks=["salute","fold_arms"]
		"scout":
			facing+=PI
			tasks=["point","wave"]
	data.start=center+a.rotated(-yaw)
	data.path=(z-a).rotated(-yaw)
	data.heading=atan2(data.path.x,data.path.y)
	data.facing=facing+yaw
	data.floor_y=floor_y
	data.tasks=tasks
	data.travel=data.path.length()/1.53

func frame(dt):
	residents.visible=not g.battle
	if not residents.visible or not visible:return
	clock+=dt
	for id in bodies:
		var info=bodies[id]
		if info.guard and g.get("landing") and g.landing.stage in g.landing.drill.STAGES:continue
		info.wait+=dt
		var obj=info.body
		var far=g.camera and g.camera.global_position.distance_squared_to(obj.position)>1500.
		# Move the body every frame. Only the distant bone poses run at a
		# lower cadence, otherwise walkers jump a quarter metre at a time.
		var duration=info.wait
		var leg=info.travel+3.7+.19*(id%4)
		var phase=fmod(id*3.21+clock,leg*2.)
		var returning=phase>=leg
		var t=phase-leg if returning else phase
		var u=clampf(t/info.travel,0.,1.)
		var progress=smoothstep(0.,1.,u)
		var pos=info.start+info.path*(1.-progress if returning else progress)
		var heading=info.heading+(PI if returning else 0.)
		if info.delivery:
			var dist=info.length*(1.-progress if returning else progress)
			var first=dist<info.path.length()
			var delta=info.path if first else info.line
			pos=(info.start if first else info.bend)+delta.normalized()*(dist if first else dist-info.path.length())
			heading=atan2(delta.x,delta.y)+(PI if returning else 0.)
			info.facing=heading
		# Turn towards the work on arrival, then lead the departure with the shoulders.
		var rest=t-info.travel
		var yaw=lerp_angle(heading,info.facing,smoothstep(-.08,.38,rest))
		yaw=lerp_angle(yaw,heading+PI,smoothstep(leg-.52,leg,t))
		var gesture=info.tasks[0 if returning else 1] if rest>.22 and t<leg-.52 else ""
		if info.delivery and not returning and rest<=.22:gesture="carry_crate"
		if info.gesture!=gesture:
			if gesture=="":info.rig.stop_gesture()
			else:info.rig.play_gesture(gesture,true)
			info.gesture=gesture
		obj.position=ground(pos) if info.floor_y==null else Vector3(pos.x,info.floor_y,pos.y)
		var turn=angle_difference(obj.rotation.y,yaw)/maxf(dt,.001)
		obj.rotation.y=yaw
		if not info.first and duration<(.15 if far else .019):continue
		info.wait=.03*(id%5) if info.first and far else 0.
		info.first=false
		var v=obj.basis.z*(6.*u*(1.-u)*1.53)
		info.rig.update({"velocity":v,"yaw_rate":turn},minf(.15,duration))

func tick(hours):
	last_sync+=hours
	if last_sync>=1.:
		last_sync=0.
		refresh()
