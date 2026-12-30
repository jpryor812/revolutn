extends RefCounted
## Accessories are drafted in the same metre-scale bind pose as the Frontier
## cast. Fuse the geometry by joint, so a headful of flowers and pearls costs
## one draw call and follows every glance, hat tip and turn.
const GOLD="edaf4e"
const PEARL="fff3d2"
const JADE="007875"
const VERMILION="d82f43"
const INK="183849"
const HAIR="38211c"
const FLAVORS=6
static var patterns={}
static var finish:StandardMaterial3D

static func _style(p:Dictionary):
	var role=str(p.get("role","")).to_lower()
	if p.get("name","")=="Captain Hale":return "captain"
	if role in ["guard","mercenary"]:return "guard"
	if role in ["builder","engineer","architect"]:return "builder"
	if role in ["botanist","salesperson","negotiator","recruiter"]:return "formal"
	if role=="scout":return "scout"
	return "field"

static func key(p:Dictionary):
	var rival=int(p.get("rival",-1))
	if rival>=0:return "director%d"%rival
	var seed_value=str(p.get("name",p.get("livery",""))).get_slice(" · ",0)
	return str(absi(hash(seed_value))%FLAVORS)+_style(p)

static func dress(actor:Skeleton3D, person:Dictionary, rig=null):
	var cut=actor.get_meta("name","")
	if cut not in ["villager_a","villager_b","villager_c","villager_d","elder"]:return
	var code=key(person)
	var style=_style(person)
	var rival=int(person.get("rival",-1))
	var custom=rig!=null and rival<0 and cut!="elder" and (style!="field" or int(code[0])%3==0)
	# A reassignment can happen on an existing body.
	if rig!=null:rig.bareheaded=custom
	var design=cut+code+str(custom)
	if actor.get_meta("wardrobe","")==design:return
	if rig!=null and rival<0 and cut!="elder":
		# Stable across employers, promotions and wardrobe changes.
		rig.fabric.set_instance_shader_parameter("palette",1.+float(code[0]))
	if actor.has_meta("wardrobe"):
		for item in actor.get_children():
			if item.has_meta("tailoring"):
				actor.remove_child(item)
				item.queue_free()
	actor.set_meta("wardrobe",design)
	if not patterns.has(design):
		var tailor=load("res://scripts/anim/cast_details.gd").new()
		tailor.make(cut,rival,code,style,custom)
		if patterns.size()>=64:patterns.erase(patterns.keys()[0])
		patterns[design]=tailor.pieces
	for joint in patterns[design]:
		var attachment=BoneAttachment3D.new()
		var part=MeshInstance3D.new()
		attachment.set_meta("tailoring",true)
		actor.add_child(attachment)
		attachment.bone_name=joint
		attachment.add_child(part)
		part.mesh=patterns[design][joint]
		part.transform=actor.get_bone_global_rest(attachment.bone_idx).affine_inverse()
		part.visibility_range_end=100. if custom and joint=="Head" else 13.
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

var pieces={}
var verts=PackedVector3Array()
var colors=PackedColorArray()
var normals=PackedVector3Array()
var indices=PackedInt32Array()

func stitch(joint):
	if verts.is_empty():return
	var data=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=verts
	data[Mesh.ARRAY_COLOR]=colors
	data[Mesh.ARRAY_NORMAL]=normals
	data[Mesh.ARRAY_INDEX]=indices
	var piece=ArrayMesh.new()
	piece.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	if not finish:
		finish=StandardMaterial3D.new()
		finish.vertex_color_use_as_albedo=true
		finish.vertex_color_is_srgb=true
		finish.roughness=.54
		finish.metallic=.06
	piece.surface_set_material(0,finish)
	pieces[joint]=piece
	verts.clear()
	colors.clear()
	normals.clear()
	indices.clear()

func vertex(pos:Vector3, normal:Vector3, col:Color, sides:int, j:int, link:bool):
	var a=verts.size()
	verts.append(pos)
	normals.append(normal.normalized())
	colors.append(col)
	if link:
		var b=a+1 if j+1<sides else a+1-sides
		indices.append_array([a-sides,a,b,b,b-sides,a-sides])

func jewel(pos:Vector3,r:float,dye:String,sides:=8,elongation:=1.):
	for i in 6:
		var t=(i/5.-.5)*(PI-.01)
		for j in sides:
			var a=TAU*j/sides
			var u=Vector3(sin(a)*cos(t),sin(t),cos(a)*cos(t))
			var tone=Color(dye).darkened(.12*(1.-u.y))
			vertex(pos+u*Vector3(1.,elongation,1.)*r,u,tone,sides,j,i>0)

## A tapered, curved sweep with a flattened underside. Keeping the broad
## dimension in the image plane gives hair and petals a legible silhouette.
func sweep(path:Array, radii:Array, dye:String, flat:=1., sides:=8, steps:=3):
	var count=(path.size()-1)*steps
	var last=Vector3.ZERO
	for i in count+1:
		var k=mini(i/steps,path.size()-2)
		var t=float(i-k*steps)/steps
		var a=path[maxi(0,k-1)]
		var b=path[k]
		var c=path[k+1]
		var d=path[mini(path.size()-1,k+2)]
		var v=b.cubic_interpolate(c,a,d,t)
		var tangent=(b.cubic_interpolate(c,a,d,t+.005)-b.cubic_interpolate(c,a,d,t-.005)).normalized()
		var x=tangent.cross(Vector3.BACK).normalized()
		if x==Vector3.ZERO:x=Vector3.RIGHT
		if x.dot(last)<0:x=-x
		last=x
		var y=tangent.cross(x).normalized()
		var width=lerpf(radii[k],radii[k+1],t)
		var tone=Color(dye)
		if flat<.6:tone=tone.darkened(.27*pow(1.-float(i)/count,2.))
		for j in sides:
			var angle=TAU*j/sides
			var point=v+width*(x*cos(angle)+y*sin(angle)*flat)
			var normal=x*cos(angle)+y*sin(angle)/flat
			vertex(point,normal,tone,sides,j,i>0)

func wire(points,width,dye):
	var radii=[]
	radii.resize(points.size())
	radii.fill(width)
	sweep(points,radii,dye,1.,6,3)

func blossom(origin:Vector3,radius:float,dye:String,sec:String):
	for a in [-.65,.2,1.42,3.2,3.9]:
		var leaf=Vector3(cos(a),sin(a),-.10)
		var path=[origin-Vector3.BACK*.009,origin+leaf*radius*.53,origin+leaf*radius*1.12,origin+leaf*radius*1.55]
		sweep(path,[.001,.25*radius,.29*radius,.0002],"267256" if a>.3 else "53974b",.22)
		wire([path[0],path[1]+Vector3.BACK*.004,path[2]+Vector3.BACK*.003],.0013,"bad85d")
	for i in 6:
		var a=TAU*i/6.+.24
		var u=Vector3(cos(a),sin(a),.02)
		var v=Vector3(-sin(a),cos(a),.19)
		sweep([origin,origin+(u*.43-v*.06)*radius,origin+(u*.74+v*.04)*radius,origin+(u*.98+v*.21)*radius,origin+(u*1.02+v*.30)*radius],[.003,radius*.30,radius*.43,radius*.22,.0003],dye if i%2==0 else sec,.39)
	for i in 8:
		var a=TAU*i/8.
		jewel(origin+Vector3(cos(a)*.18,sin(a)*.18,.22)*radius,radius*.095,"f79329")
	jewel(origin+Vector3.BACK*radius*.22,radius*.16,"ffdd63")

func specs(y:float,z:float,r:float,dye:String):
	for s in [-1,1]:
		var lens=[]
		for i in 29:
			var a=TAU*i/28.
			lens.append(Vector3(s*(.05+r*cos(a)),y+r*.88*sin(a),z-.007*cos(a)))
		wire(lens,.0034,dye)
		wire([Vector3(s*(.05+r),y,z-.007),Vector3(s*.119,y+.003,z-.04),Vector3(s*.128,y+.006,.014)],.003,dye)
		jewel(Vector3(s*(.05+r),y,z-.005),.005,GOLD)
	wire([Vector3(r-.05,y+.009,z+.007),Vector3(0,y+.013,z+.014),Vector3(.05-r,y+.009,z+.007)],.0032,dye)

func ringlets(scarf=false):
	for s in [-1,1]:
		var curl=[Vector3(.036,1.787,.086),Vector3(.083,1.751,.103),Vector3(.114,1.699,.069),Vector3(.106,1.65,.055),Vector3(.118,1.634,.066)]
		if scarf:
			curl=[Vector3(.061,1.767,.073),Vector3(.087,1.73,.094),Vector3(.12,1.697,.068),Vector3(.114,1.657,.05),Vector3(.104,1.65,.065)]
		for j in 3:
			var strand=[]
			for p in curl:strand.append(Vector3(s*(p.x+.008*j),p.y+.005*j,p.z-.009*j))
			sweep(strand,[.008,.015,.013,.005,.0005],[HAIR,"522d1b",HAIR][j],.8,8,4)

func drops(pigment):
	for s in [-1,1]:
		var x=.128*s
		wire([Vector3(x,1.622,.002),Vector3(x,1.580,.014)],.002,GOLD)
		jewel(Vector3(x,1.620,.010),.008,GOLD)
		jewel(Vector3(x,1.610,.015),.005,PEARL)
		jewel(Vector3(x,1.590,.015),.011,GOLD,12,1.37)
		jewel(Vector3(x,1.590,.019),.010,pigment,12,1.27)
		jewel(Vector3(x,1.571,.015),.0045,GOLD)

func collar(front,back,z,r,width,dye):
	var thread=[]
	for j in 27:
		var u=j/13.-1.
		var wave=sin(PI*.5*u)
		var p=Vector3(width*wave,lerpf(front,back,u*u),z*cos(PI*.415*u)+.002)
		thread.append(p)
		jewel(p,r*(1.-.38*absf(u)),GOLD if j%3==0 else dye)
	wire(thread,.0019,GOLD)

func tie():
	for s in [-1,1]:
		sweep([Vector3(0,1.431,.125),Vector3(s*.036,1.438,.13),Vector3(s*.066,1.449,.118),Vector3(s*.076,1.453,.105)],[.014,.021,.033,.001],INK,.59)
		sweep([Vector3(0,1.422,.133),Vector3(s*.037,1.421,.142),Vector3(s*.069,1.424,.123)],[.004,.007,.001],"305b69",.42)
	sweep([Vector3(0,1.455,.129),Vector3(0,1.432,.137),Vector3(0,1.410,.136)],[.006,.021,.008],"253e52")
	jewel(Vector3(0,1.432,.155),.010,GOLD)
	jewel(Vector3(0,1.432,.16),.007,JADE)

## Rings go from the lower edge to the crown. Only the front half of the
## rounded work cap pushes out into a bill. Dress hats get a full brim.
func hat(style:String,dye:String):
	var builder=style=="builder"
	var formal=style in ["formal","scout"]
	var officer=style in ["guard","captain"]
	var visor=style in ["guard","captain","field"]
	var crown="ea9d38" if builder else ("23594e" if officer else dye)
	if formal:crown="62422c" if style=="scout" else "334251"
	if style=="captain":crown="f6e6ca"
	var band="693923" if builder else ("172a31" if officer else "6b432b")
	var trim=GOLD if officer or builder else dye
	var brim="253641" if officer else ("be6725" if builder else crown)
	var flare=.044 if formal else (.008 if visor else .019)
	var rise=.017 if formal else .0
	var rows=[
		[1.754,.118,band],[1.748,.151,band],[1.741,.156+flare,brim],
		[1.746,.158+flare,brim],[1.761,.152,brim],[1.766,.152,band],
		[1.771,.153,trim],[1.775,.152,band],[1.798,.152,band],
		[1.801,.153,trim],[1.807,.151,trim],[1.808,.150,crown],
		[1.822,.152 if officer else .143,crown],
		[1.852+rise,.147 if officer else .127,crown],
		[1.873+rise,.129 if officer else .100,crown],
		[1.888+rise,.087,crown],[1.894+rise,.034,crown],[1.895+rise,.0001,crown]]
	var count=32
	for h in rows.size():
		var row=rows[h]
		var pos=Vector2(row[1],row[0])
		var prev=rows[maxi(h-1,0)]
		var next=rows[mini(h+1,rows.size()-1)]
		var n=Vector2(next[0]-prev[0],prev[1]-next[1]).normalized()
		for j in count:
			var a=TAU*j/count
			var p=Vector3(sin(a)*pos.x,pos.y,cos(a)*pos.x*1.1-.018)
			if h in [2,3] and visor:
				var peak=pow(maxf(0.,cos(a)),2.)
				p.z+=.064*peak
				p.y-=.015*peak
			if officer:p.z+=.045*smoothstep(1.798,1.876,p.y)
			if style=="field":p.y+=.118*pos.x*sin(a)
			var shade=.16 if h<=1 else (0.07 if h in [4,5,7,8] else .0)
			vertex(p,Vector3(sin(a)*n.x,n.y,cos(a)*n.x),Color(row[2]).darkened(shade),count,j,h>0)
	if officer:
		var pin=Vector3(0,1.832,.162)
		jewel(pin,.025,GOLD,12,1.2)
		jewel(pin+Vector3.BACK*.008,.021,INK,12,1.14)
		jewel(pin+Vector3.BACK*.019,.011,GOLD,5)
		for s in [-1,1]:
			wire([Vector3(0,1.773,.157),Vector3(s*.074,1.779,.136),Vector3(s*.133,1.792,.071)],.0035,GOLD)
			jewel(Vector3(s*.133,1.792,.071),.009,GOLD)
	elif builder:
		for s in [-1,0,1]:
			var x=.064*s
			var d=.014*absf(s)
			sweep([Vector3(x,1.804,.130-d),Vector3(x,1.859,.112-d),Vector3(x,1.897-d,-.01),Vector3(x,1.842,-.154+d)],[.005,.010,.011,.002],"ffbf4c")
	elif formal:
		sweep([Vector3(-.105,1.78,.11),Vector3(-.136,1.822,.079),Vector3(-.159,1.888,.004)],[.002,.019,.0],dye,.35)
		jewel(Vector3(-.106,1.789,.107),.011,GOLD)
	else:
		jewel(Vector3(.018,1.892,-.014),.012,band)

func cuff(rival:int,side:int):
	# Rotate the bracelet with the forearm. The palm can turn independently.
	var wrist=Vector3(.267*side,.927,.071)
	var axis=(Vector3(.249*side,1.166,-.014)-wrist).normalized()
	var x=axis.cross(Vector3.BACK).normalized()
	var y=axis.cross(x)
	var base=.047 if rival==1 else .042
	var color="583021" if rival==1 else JADE
	var count=24
	var rows=[[.002,-.012],[.005,-.003],[.009,.0],[.013,-.002],[.018,-.002],[.023,-.002],[.028,-.002],[.033,-.001],[.039,.001],[.041,-.012]]
	for h in rows.size():
		var edge=h<3 or h>6
		var at=wrist+axis*(rows[h][0]-.009)
		for j in count:
			var a=TAU*j/count
			var radial=x*cos(a)+y*sin(a)
			vertex(at+radial*(base+rows[h][1]),radial,Color(GOLD if edge else color),count,j,h>0)
	# Build the beads after all the ring indices have been connected.
	var beads=12 if rival==2 else 4
	for j in beads:
		var a=TAU*j/beads
		var radial=x*cos(a)+y*sin(a)
		var dye=(VERMILION if j%2==0 else PEARL) if rival==2 else GOLD
		jewel(wrist+.010*axis+radial*(base-.001),.007 if rival==2 else .004,dye)
	stitch("RFore" if side==-1 else "LFore")

func make(cut:String,rival:int,code:String,style:String,custom:bool):
	var elder=cut=="elder"
	var lady=cut in ["villager_a","villager_d"]
	var choice=0 if rival>=0 else int(code[0])
	var pin=style=="formal" and rival<0
	var colorset=[JADE,VERMILION,"435892","bc4c25","643e75","427857"]
	if rival==0:
		blossom(Vector3(-.126,1.828,.065),.053,VERMILION,"ff674f")
	elif rival==1:
		var center=Vector3(.10,1.801,.101)
		jewel(center,.023,INK,14)
		jewel(center+Vector3.BACK*.006,.020,GOLD,14)
		jewel(center+Vector3.BACK*.013,.015,INK,12)
		jewel(center+Vector3.BACK*.021,.009,GOLD,6)
	elif not custom and cut in ["villager_a","villager_b","villager_c"]:
		var p=Vector3(-.105,1.822,.073)
		if cut=="villager_c":p=Vector3(-.086,1.83,.071)
		jewel(p,.012,colorset[choice])
		if choice%2==1:
			sweep([p,p+Vector3(-.021,.023,0),p+Vector3(-.038,.059,-.012)],[.002,.012,.0003],"469563",.36)
	stitch("Hat")

	if rival==0:
		ringlets()
		drops(JADE)
	elif rival==1:
		specs(1.676,.140,.042,INK)
	elif rival==2:
		ringlets(true)
		blossom(Vector3(.125,1.783,.052),.053,PEARL,"ffd568")
		blossom(Vector3(.076,1.824,.070),.028,"ee6333","ff9e37")
		blossom(Vector3(.141,1.733,.046),.029,"f95549","fa8b4c")
		drops("ed6b31")
	elif elder:
		if choice%2==0:specs(1.671,.127,.040,"84502d")
		blossom(Vector3(-.094,1.777,.052),.031,colorset[choice],PEARL)
	else:
		if custom:hat(style,colorset[choice])
		if lady:
			for s in [-1,1]:jewel(Vector3(s*.127,1.615,.012),.009,colorset[choice])
			if cut=="villager_d" and not custom:blossom(Vector3(-.127,1.749,.052),.035,colorset[choice],PEARL)
		if pin or (style=="builder" and choice%2==0):
			specs(1.683,.139,.040,"674325")
		if cut in ["villager_a","villager_b"] and choice%2==1:
			for i in 4:
				var x=i*.013-.028
				sweep([Vector3(x-.02,1.8,.070),Vector3(x,1.763,.119),Vector3(x+.035,1.736,.107)],[.005,.014,.001],HAIR,.65)
	stitch("Head")

	if rival==0:
		collar(1.455,1.49,.103,.006,.118,PEARL)
		jewel(Vector3(0,1.445,.115),.013,GOLD,14,1.3)
		jewel(Vector3(0,1.445,.12),.010,JADE,12,1.25)
	elif rival==1:
		tie()
		var chain=[Vector3(-.11,1.323,.153),Vector3(-.083,1.263,.181),Vector3(-.046,1.252,.188),Vector3(-.026,1.301,.175)]
		wire(chain,.003,GOLD)
		jewel(chain[0],.009,GOLD)
		jewel(chain[-1],.007,GOLD)
	elif cut=="villager_d":
		collar(1.416,1.485,.14,.009,.139,JADE)
		if rival==2:
			collar(1.375,1.481,.165,.010,.147,"e95332")
			blossom(Vector3(-.10,1.348,.156),.037,PEARL,"ffc24b")
	elif elder:
		collar(1.395,1.484,.139,.008,.112,PEARL)

	stitch("Chest")
	if rival>=1:
		cuff(rival,1)
		if rival==2:cuff(rival,-1)
