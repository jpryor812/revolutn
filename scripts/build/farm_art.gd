extends RefCounted
## Smallholder services. Front is +Z. All fittings bake into the same static mesh.
const W=preload("res://scripts/build/workshop_art.gd")
const A=preload("res://scripts/town/town_art.gd")
const C=preload("res://scripts/town/coastal_art.gd")
const MILK="fff3d2"
const COCOA="442e2c"
const BLACK="252534"
const SAGE="798546"
const HAY="f2bd47"
const CORAL="f59778"

static func make(root,id):
	match id:
		"dairy": dairy(root)
		"coop": coop(root)
		"peeler": peeler(root)

# Faceted volumes leave a readable silhouette when seen from overhead.
static func oval(r,x,y,z,w,h,d,color,tilt=0.):
	var shape=SphereMesh.new()
	shape.radius=.5
	shape.height=1.
	shape.radial_segments=10
	shape.rings=5
	return A._part(r,shape,color,Vector3(x,y,z),Vector3(0,0,tilt),Vector3(w,h,d))

static func dairy(r):
	W.plank(r,0,.024,0,1.97,.048,1.97,SAGE)
	for s in [-1,1]:
		for x in [-.92,.92]:
			W.plank(r,x,.43,s*.92,.116,.8,.116,W.OAK)
			W.plank(r,x,.835,s*.92,.135,.056,.135,W.SAND)
			W.pipe(r,x,.665,s*.985,.025,.023,W.INK,1)
		for y in [.28,.65]:
			W.plank(r,0,y,s*.92,1.78,.087,.054,W.CREAM)
			W.plank(r,s*.92,y,0,.054,.087,1.78,W.HONEY)
	W.bar(r,[-.88,.28,.92],[.88,.65,.92],.064,W.CREAM)
	# A piebald cow. Hindquarters, shoulder, dark saddle, then a pale blaze.
	for x in [-.56,.15]:
		for s in [-1,1]:
			var z=s*.203
			A._tube(r,.056,.109,.558,MILK,Vector3(x,.414,z))
			W.pipe(r,x,.111,z,.084,.12,BLACK)
			oval(r,x,.622,z,.238,.37,.24,COCOA)
	oval(r,-.21,.826,0,1.23,.8,.738,MILK)
	oval(r,-.523,.845,0,.685,.79,.738,COCOA)
	oval(r,.131,.902,0,.537,.697,.712,COCOA)
	for s in [-1,1]: oval(r,-.275,.784,s*.352,.244,.252,.061,COCOA,.48)
	oval(r,-.37,.483,0,.359,.183,.321,CORAL)
	W.bar(r,[-.785,1.,0],[-.85,.532,.139],.046,MILK)
	oval(r,-.835,.491,.148,.091,.203,.1,COCOA,.22)
	oval(r,.258,1.044,0,.448,.622,.542,MILK,-.54)
	W.pipe(r,.309,1.06,0,.305,.097,W.RED).rotation.z=-.55
	A._tube(r,.078,.045,.139,W.BRASS,Vector3(.45,.905,.197))
	oval(r,.471,1.306,.05,.595,.617,.638,COCOA)
	oval(r,.662,1.35,.05,.243,.437,.229,MILK,-.26)
	for s in [-1,1]:
		var ear=oval(r,.37,1.453,.05+s*.321,.29,.135,.318,COCOA)
		ear.rotation.x=-s*.36
		oval(r,.446,1.478,.05+s*.368,.153,.069,.204,CORAL).rotation.x=-s*.35
		A._tube(r,.073,.015,.242,W.SAND,Vector3(.391,1.606,.05+s*.175),Vector3(s*.53,0,.2))
		oval(r,.686,1.323,.05+s*.204,.093,.126,.088,BLACK)
		oval(r,.721,1.354,.05+s*.218,.036,.036,.033,MILK)
	oval(r,.737,1.138,.05,.363,.295,.527,CORAL)
	for s in [-1,1]: oval(r,.9,1.17,.05+s*.095,.04,.065,.056,COCOA)
	# Seamed milk churn and feed beside the gate.
	W.pipe(r,-.646,.312,.606,.142,.49,"9fbdba")
	A._tube(r,.144,.094,.077,W.STEEL,Vector3(-.646,.594,.606))
	for y in [.105,.51,.634]: W.pipe(r,-.646,y,.606,.15 if y<.6 else .119,.036,W.INK)
	W.pipe(r,-.646,.667,.606,.044,.052,W.BRASS)
	for i in 7: oval(r,.29+.077*i,.085,-.635,.092,.195,.292,HAY,(i-3)*.18)

static func hen(r,x,z,color):
	for s in [-1,1]:
		W.pipe(r,x+s*.044,.124,z,.016,.128,HAY)
		oval(r,x+s*.044,.071,z+.024,.056,.03,.096,HAY)
	oval(r,x,.239,z,.295,.263,.37,color)
	oval(r,x-.034,.328,z+.118,.18,.23,.175,color)
	for s in [-1,1]:
		oval(r,x+s*.113,.245,z,.092,.144,.212,"e6ae58" if color==MILK else W.OAK)
		oval(r,x-.034+s*.069,.36,z+.166,.03,.036,.031,BLACK)
	for i in 3: oval(r,x-.034,.443,.067+z+i*.045,.067,.094,.058,W.RED)
	A._tube(r,.049,.003,.105,HAY,Vector3(x-.034,.313,z+.225),Vector3(PI*.5,0,0),6)
	oval(r,x,.343,z-.136,.123,.237,.104,W.GREEN).rotation.x=-.54

static func coop(r):
	W.plank(r,0,.028,0,1.986,.056,1.965,SAGE)
	W.plank(r,0,.757,-.244,1.553,1.049,1.147,W.DARK)
	for s in [-1,1]:
		for i in 6:
			var y=.337+i*.172
			var tone=[W.RED,"b23f2b","db5735"][i%3]
			W.plank(r,0,y,-.244+.588*s,1.53,.164,.05,tone)
			W.plank(r,.785*s,y,-.244,.047,.164,1.17,tone)
		for z in [-.817,.337]:
			W.plank(r,.749*s,.669,z,.1,1.26,.115,W.CREAM)
		for i in 5:
			W.plank(r,s*.443,1.454,-.807+.28*i,1.029,.119,.293,[W.GREEN,"338674"][i%2],-.436*s)
		for z in [-.947,.478]:
			W.plank(r,s*.448,1.435,z,1.061,.103,.061,MILK,-.436*s)
		W.plank(r,s*.855,1.19,-.24,.108,.12,1.44,W.DARK)
		# Side shutters and gable vent.
		W.plank(r,s*.825,.86,-.239,.046,.498,.55,W.CREAM)
		for j in 4: W.plank(r,s*.852,.726+.095*j,-.239,.054,.071,.477,W.GREEN)
		W.plank(r,s*.297,.667,.411,.062,.84,.061,W.CREAM)
	for j in 4: W.plank(r,0,1.263+j*.099,-.234,1.56-j*.414,.103,1.201,W.HONEY)
	W.pipe(r,0,1.673,-.238,.068,1.481,W.OAK,1)
	W.pipe(r,0,1.32,.406,.113,.09,W.INK,1)
	W.rim(r,0,1.32,.459,.132,W.CREAM)
	W.plank(r,0,.618,.385,.53,.73,.064,COCOA)
	W.plank(r,0,1.059,.411,.719,.097,.09,W.CREAM)
	W.plank(r,0,.171,.633,.483,.052,.642,W.OAK).rotation.x=.361
	for i in 5: W.plank(r,0,.297-.044*i,.426+i*.119,.502,.051,.054,W.SAND)
	hen(r,-.588,.631,MILK)
	hen(r,.553,.575,HAY)
	oval(r,.752,.122,.795,.325,.148,.279,W.OAK)
	for i in 3: oval(r,.67+i*.078,.191,.79+.034*(i%2),.084,.118,.084,MILK)

static func peeler(r):
	# Trestle bench with a stepped copper hopper and brass-banded roller.
	for s in [-1,1]:
		for x in [-.789,.314]:
			W.plank(r,x,.409,s*.44,.116,.78,.113,W.OAK)
			W.plank(r,x,.085,s*.44,.132,.168,.132,W.INK)
		W.plank(r,-.236,.54,s*.44,1.2,.128,.071,W.DARK)
		W.bar(r,[-.755,.17,s*.432],[.287,.599,s*.432],.067,W.HONEY)
	for i in 5: W.plank(r,-.234,.785,-.46+i*.23,1.372,.117,.221,W.HONEY)
	W.plank(r,-.247,.884,0,1.17,.091,.91,W.INK)
	W.plank(r,-.306,1.155,0,.977,.49,.756,W.GREEN)
	for z in [-.39,.39]:
		W.pipe(r,-.345,1.21,z,.348,.089,W.INK,1)
		W.pipe(r,-.345,1.21,z*1.103,.298,.061,W.BRASS,1)
	W.pipe(r,-.345,1.21,.481,.252,.067,W.GREEN,1)
	for j in 3: W.plank(r,-.345,1.21,.554,.66,.046,.048,W.RED,j*PI/3)
	W.rim(r,-.345,1.21,.556,.369,W.RED)
	W.pipe(r,-.345,1.21,.567,.091,.163,W.BRASS,1)
	W.pipe(r,-.087,1.21,.691,.048,.243,COCOA,1)
	for j in 3:
		W.plank(r,.126,1.117+j*.079,.399,.185,.033,.037,W.INK)
	A._tube(r,.25,.398,.336,"af663c",Vector3(-.345,1.605,0))
	W.pipe(r,-.345,1.78,0,.411,.056,W.BRASS)
	W.pipe(r,-.345,1.815,0,.355,.022,COCOA)
	for i in 6:
		var a=i*TAU/6.
		C.fruit(r,Vector3(-.345+.148*cos(a),1.866,.148*sin(a)),.438,Vector3(.34,-a,.518))
	for s in [-1,1]:
		W.pipe(r,.224,1.237,s*.241,.091,.448,W.STEEL,1)
		W.pipe(r,.224,1.237,s*.464,.103,.055,W.INK,1)
		W.pipe(r,.224,1.237,s*.494,.049,.031,W.BRASS,1)
		W.plank(r,.521,1.008,s*.225,.816,.113,.052,W.STEEL,-.468)
	W.plank(r,.521,.956,0,.846,.059,.473,"9fbdba",-.468)
	C.fruit(r,Vector3(.601,1.019,0),.338,Vector3(.468,PI/2.,0))
	for s in [-1,1]:
		for k in 3:
			W.plank(r,.695,.088+.136*k,s*.342,.553,.121,.047,W.OAK)
			W.plank(r,.695+s*.257,.088+.136*k,0,.047,.121,.663,W.HONEY)
		for z in [-.337,.337]: W.plank(r,.695+s*.246,.243,z,.075,.452,.076,W.SAND)
	for i in 4: C.fruit(r,Vector3(.692,.416,-.231+.151*i),.409,Vector3(.091*i,PI/2.,0))
