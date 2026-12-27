extends RefCounted
## One cached vertex-painted surface per class. Bow faces -Z, waterline at zero.
const DIMENSIONS={
	"schooner":Vector3(4.9,2.6,17.),"coaster":Vector3(5.4,2.6,20.),
	"freighter":Vector3(7.2,4.2,34.),"liner":Vector3(8.6,4.6,42.)}

const INK="172c38"
const GOLD="df982f"
const IVORY="fff1d4"
const RED="bc4027"
static var _cache:Dictionary={}
var st=SurfaceTool.new()

static func model(kind:String) -> Mesh:
	if not _cache.has(kind):
		_cache[kind]=new().build(kind)
	return _cache[kind]

func part(mesh:PrimitiveMesh,at:Vector3,basis:Basis,tint:String):
	var a=mesh.get_mesh_arrays()
	var color=Color(tint).srgb_to_linear()
	for i in a[Mesh.ARRAY_INDEX]:
		st.set_color(color)
		st.set_normal(basis*a[Mesh.ARRAY_NORMAL][i])
		st.add_vertex(at+basis*a[Mesh.ARRAY_VERTEX][i])

func box(pos:Vector3,size:Vector3,color:String):
	var block=BoxMesh.new()
	block.size=size
	part(block,pos,Basis.IDENTITY,color)

func spar(a:Vector3,b:Vector3,r:float,color:String):
	var rod=CylinderMesh.new()
	rod.radial_segments=10 if r>.28 else 6
	rod.rings=0
	rod.top_radius=r
	rod.bottom_radius=r
	rod.height=a.distance_to(b)
	part(rod,(a+b)*.5,Basis(Quaternion(Vector3.UP,(b-a).normalized())),color)

func face(a:Vector3,b:Vector3,c:Vector3,d:Vector3,tint:String):
	var normal=(b-a).cross(c-a).normalized()
	for v in [a,c,b,a,d,c]:
		st.set_color(Color(tint).srgb_to_linear())
		st.set_normal(normal)
		st.add_vertex(v)

func build(kind:String) -> Mesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var liner=kind=="liner"
	var size:Vector3=DIMENSIONS[kind]
	var l=size.z*.5
	var w=size.x*.5
	var h=size.y-.95
	var paint="fff7df" if liner else "334856"
	var stations=[[-1.,.001],[-.92,.37],[-.8,.74],[-.63,.96],[-.48,1.],[.62,1.],[.8,.96],[.92,.78],[.98,.48],[1.,.18]]
	var bands=[[-.95,.75,"6e2521"],[.16,.94,RED],[.42,.96,paint],[h-.49,1.,GOLD],[h-.31,1.,INK],[h-.14,1.,paint],[h,1.,paint]]
	for side in [-1,1]:
		var prev=[]
		for station in stations:
			var row=[]
			for band in bands:
				var rise=maxf(0,absf(station[0])-.72)*2.2*maxf(0,band[0]/h)
				row.append(Vector3(side*w*station[1]*band[1],band[0]+rise,station[0]*l))
			if prev:
				for j in range(1,row.size()):
					if side==1: face(prev[j-1],prev[j],row[j],row[j-1],bands[j-1][2])
					else: face(row[j-1],row[j],prev[j],prev[j-1],bands[j-1][2])
				if side==1:
					var flip=Vector3(-1,1,1)
					face(prev[-1],prev[-1]*flip,row[-1]*flip,row[-1],"b47a47")
					face(prev[0],row[0],row[0]*flip,prev[0]*flip,INK)
				spar(prev[-1]+Vector3.UP*.62,row[-1]+Vector3.UP*.62,.055,IVORY)
				for t in [0.,.25,.5,.75]:
					var foot=prev[-1].lerp(row[-1],t)
					spar(foot,foot+Vector3.UP*.63,.043,IVORY)
			elif side==1: spar(row[0],row[-1],.09,paint)
			prev=row
		for i in range(-8,9):
			var pos=Vector3(side*(w-.07),h-1.05,i*l*.066)
			spar(pos-Vector3.RIGHT*.09,pos+Vector3.RIGHT*.09,.16,INK if liner else GOLD)
		var z=side*l*.76
		var mast=Vector3(0,h,z)
		spar(mast,mast+Vector3.UP*10,.13,GOLD)
		spar(mast+Vector3(-1.7,8,0),mast+Vector3(1.7,8,0),.08,INK)
		spar(mast+Vector3.UP*9.6,Vector3(0,h+.7,side*l*.985),.032,INK)
		if side==1:
			# Company pennant, flown aft.
			box(mast+Vector3(0,9.32,1.21),Vector3(.045,1.02,2.4),RED)
			box(mast+Vector3(0,9.32,.55),Vector3(.05,1.025,.38),GOLD)
		if not liner:
			for dx in [-1,1]:
				var boom=mast+Vector3(dx*2,6,-side*6)
				spar(mast+Vector3(0,1,0),boom,.15,GOLD)
				spar(mast+Vector3.UP*9,boom,.042,INK)
				spar(boom,boom-Vector3.UP*3.5,.036,INK)
				box(boom-Vector3.UP*3.55,Vector3(.22,.36,.22),RED)
			var hatch=Vector3(0,h+.33,z*.68)
			box(hatch,Vector3(5.7,.7,6.3),RED)
			box(hatch+Vector3.UP*.36,Vector3(5.2,.09,5.8),INK)
			for j in 4: box(hatch+Vector3(0,.46,1+j*.52),Vector3(5.4,.15,.46),"ba7541")
	# Rounded stern transom.
	for i in range(1,bands.size()):
		var a=Vector3(w*.18*bands[i-1][1],bands[i-1][0]+maxf(0,bands[i-1][0]/h)*.616,l)
		var b=Vector3(w*.18*bands[i][1],bands[i][0]+maxf(0,bands[i][0]/h)*.616,l)
		var mirror=Vector3(-1,1,1)
		face(a,b,b*mirror,a*mirror,bands[i-1][2])
	for i in (3 if liner else 2):
		var span=(l*1.32 if liner else 8.)-i*1.85
		var width=w*(1.61-.15*i)
		var mid=Vector3(0,h+.89+i*1.78,-i*.62)
		box(mid,Vector3(width,1.78,span),IVORY)
		box(mid+Vector3.UP*.85,Vector3(width+.75,.18,span+.67),INK)
		box(mid+Vector3.UP*.97,Vector3(width+.61,.08,span+.55),"d9a367")
		for side in [-1,1]:
			for j in int(span/1.14):
				box(mid+Vector3(side*width*.5,.21,j*1.14-span*.5+.65),Vector3(.08,.68,.74),"25485a")
			for j in 5:
				box(mid+Vector3((j-2)*width*.17,.23,side*span*.5),Vector3(width*.135,.66,.09),INK)
			if liner and i==1:
				for j in [-1,1]:
					var tender=mid+Vector3(side*(width*.5+.34),-.15,j*6.)
					spar(tender-Vector3.BACK*2,tender+Vector3.BACK*2,.42,RED)
					box(tender+Vector3.UP*.29,Vector3(.69,.18,4.1),IVORY)
	var foot=Vector3(0,h+(5.3 if liner else 3.6),1.35)
	for band in [[0,2.25,GOLD if liner else RED],[2.25,3.,RED],[3.,3.85,INK]]:
		spar(foot+Vector3.UP*band[0],foot+Vector3.UP*band[1],1.15 if liner else .94,band[2])
	if liner:
		# Raised wheelhouse and ventilators break up the expanse of promenade roof.
		var bridge=Vector3(0,h+6.18,-l*.48)
		box(bridge,Vector3(5.5,1.6,3.6),IVORY)
		box(bridge+Vector3.UP*.87,Vector3(6.,.17,4.),INK)
		for j in 6:
			box(bridge+Vector3((j-2.5)*.83,.16,-1.81),Vector3(.64,.73,.08),INK)
		for side in [-1,1]:
			for j in 3:
				box(bridge+Vector3(side*2.76,.16,j-1),Vector3(.08,.73,.76),INK)
			for z in [5.,8.]:
				var vent=Vector3(side*1.57,h+5.32,z)
				spar(vent,vent+Vector3.UP*.91,.4,IVORY)
				spar(vent+Vector3.UP*.91,vent+Vector3.UP*.91+Vector3.BACK*.53,.42,RED)
	var mat=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.roughness=.74
	st.set_material(mat)
	st.index()
	return st.commit()
