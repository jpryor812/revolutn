extends RefCounted
## Platanera's millwork. All dimensions in metres. The street faces +Z.
const A=preload("res://scripts/town/town_art.gd")
const C=preload("res://scripts/town/coastal_art.gd")
const DARK="54302a"
const OAK="99552f"
const HONEY="d48c47"
const SAND="efbf7a"
const CREAM="ffefc7"
const INK="293b45"
const STEEL="657d82"
const BRASS="ebba5f"
const GREEN="277464"
const RED="c74932"
const ICE="94d9de"
const PAINT="487b82"
const SHADE="325053"

static func plank(r,x,y,z,w,h,d,c,tilt=0.):
	return A._box(r,Vector3(w,h,d),c,Vector3(x,y,z),Vector3(0,0,tilt))
static func pipe(r,x,y,z,radius,height,c,axis=0):
	var p=A._tube(r,radius,radius,height,c,Vector3(x,y,z),Vector3.ZERO,12)
	if axis==1: p.rotation.x=PI/2.
	if axis==2: p.rotation.z=PI/2.
	return p
static func bar(r,a,b,width,color):
	C.beam(r,Vector3(a[0],a[1],a[2]),Vector3(b[0],b[1],b[2]),width,color)
static func rim(r,x,y,z,size,color):
	return C.ring(r,Vector3(x,y,z),size,color)

static func skid(r,w,d):
	plank(r,0,.08,0,w,.16,d,"736355")
	for s in [-1,1]:
		plank(r,0,.17,s*(d*.5-.06),w,.1,.13,DARK)
		for side in [-1,1]: plank(r,side*(w*.5-.17),.1,s*(d*.5-.12),.26,.2,.24,"ab9674")

static func roof(r,y,tint,trim):
	for s in [-1,1]:
		plank(r,.51*s,y,0,1.14,.115,2.05,tint,-s*.38)
		for j in 8:
			plank(r,.51*s,y+.066,j*.282-.99,1.14,.036,.042,trim,-s*.38)
		for z in [-1.01,1.01]:
			plank(r,s*.51,y-.03,z,1.15,.14,.076,CREAM,-s*.38)
			bar(r,[.12*s,y-.21,z],[.12*s,y+.1,z],.05,DARK)
		plank(r,s*.974,y-.29,0,.1,.11,2.,DARK)
	pipe(r,0,y+.225,0,.082,2.13,trim,1)

static func packing_case(r,x,y,z,width,ice=false):
	var h=width*.61
	var d=width*.78
	plank(r,x,y+h/2.,z,width*.96,h,d,SHADE if ice else DARK)
	for k in 3:
		plank(r,x,y+h*(k+.5)/3.,z+d*.5,width,.29*h,.025,[ICE,"c0e4db","93cdd9"][k] if ice else [HONEY,"c48343","dfa65b"][k])
	for s in [-1,1]:
		plank(r,x+s*.41*width,y+h*.5,z,width*.075,h*1.07,d+.06,PAINT if ice else SAND)
	plank(r,x,y+h,z,width,.025,d,CREAM if ice else HONEY)
	plank(r,x,y+h*.58,z+d*.5+.025,width*.35,h*.5,.02,CREAM)
	plank(r,x,y+h*.6,z+d*.5+.038,width*.22,.03,.012,GREEN,.23)

static func fan(r,x,y,z,radius):
	pipe(r,x,y,z,radius,.096,INK,1)
	rim(r,x,y,z+.06,radius,"9fbdba")


static func store(r,id):
	skid(r,1.92,1.82)
	var cold=id in ["icehouse","industrial","ice_hold"]
	if id=="research_bench":
		lab(r)
		return
	if id=="compost":
		compost(r)
		return
	if id=="industrial":
		compressor(r)
		return
	if id=="rack":
		for side in [-1,1]:
			for z in [-.75,.75]:
				plank(r,.87*side,1.14,z,.092,2.16,.12,INK)
				plank(r,.87*side,.33,z,.124,.27,.137,BRASS)
			for k in [-1,1]: bar(r,[.87*side,.29,k*.72],[.87*side,2.11,-k*.72],.056,STEEL)
		for j in 4:
			var level=.25+j*.6
			plank(r,0,level,0,1.84,.08,1.54,STEEL)
			plank(r,0,level,.81,1.9,.093,.07,"c65828")
		return
	var height=2.17 if id=="depot" else (1.64 if id=="extension" else 1.91)
	var frame=PAINT if cold else DARK
	var tint="407a91" if cold else ("36846e" if id=="extension" else "b7462d")
	plank(r,0,height*.5,-.82,1.85,height,.1,CREAM)
	for s in [-1,1]:
		for z in [-.79,.78]: plank(r,.86*s,height*.5,z,.135,height,.136,frame)
		for j in 8: plank(r,.874*s,.19+(j+.5)*(height-.19)/8.,0,.08,(height-.19)/8.-.01,1.48,["85c3c9","9bcfcb"][j%2] if cold else ["c98a43","d69953"][j%2])
		bar(r,[.93*s,.22,-.74],[.93*s,height-.05,.73],.074,CREAM)
		bar(r,[.855*s,height-.47,.845],[.47*s,height-.11,.845],.094,frame)
	plank(r,0,height-.045,0,1.92,.165,1.8,frame)
	roof(r,height+.29,tint,"69acba" if cold else ("5da685" if id=="extension" else "db7244"))
	if id=="vents":
		plank(r,0,.94,.56,1.51,1.42,.34,INK)
		for j in 8: plank(r,0,.36+j*.165,.78,1.48,.08,.24,"9fbdba").rotation.x=.39
		fan(r,0,1.06,.89,.49)
	elif id=="ice_hold":
		plank(r,0,.96,.32,1.46,1.38,.76,"7fb1b4")
		fan(r,0,1.,.78,.52)
		for s in [-1,1]: pipe(r,s*.64,.99,.84,.074,1.45,"af663c")
	elif id=="icehouse":
		fan(r,0,1.01,.84,.25)
		for i in [-1,1]:
			plank(r,i*.386,.95,.67,.735,1.42,.195,ICE)
			for y in [.4,1.43]: plank(r,i*.624,y,.797,.32,.075,.07,STEEL)
			plank(r,i*.115,.88,.804,.061,.32,.082,INK)
			for n in 3: plank(r,i*.38,1.39+n*.08,.772,.39,.029,.03,PAINT)
	else:
		for j in (3 if id=="depot" else 2):
			plank(r,0,.19+j*.47,0,1.69,.054,1.48,OAK)
		if id=="depot":
			plank(r,0,2.58,0,.71,.43,1.53,DARK)
			for s in [-1,1]:
				for j in 5: plank(r,.36*s,2.64,(j-2)*.29,.045,.195,.23,"96bdb4")
				plank(r,.21*s,2.83,0,.49,.083,1.72,tint,-s*.31)
		elif id=="warehouse":
			for s in [-1,1]: plank(r,s*.72,.94,.9,.21,1.44,.053,GREEN)
	if cold:
		plank(r,0,height+.03,.95,.54,.42,.08,PAINT)
		for j in 3: plank(r,0,height+.03,1.,.36,.036,.035,CREAM,j*PI/3)
	else:
		pipe(r,0,height+.04,.938,.172,.084,GREEN,1)
		C.fruit(r,Vector3(0,height+.05,1.),.27,Vector3(.1,PI/2.,.3))

static func compressor(r):
	plank(r,0,.52,0,1.77,.66,1.58,PAINT)
	plank(r,0,.85,0,1.83,.11,1.64,INK)
	for s in [-1,1]:
		fan(r,s*.413,.55,.8,.292)
		pipe(r,s*.438,1.54,-.19,.392,1.24,ICE)
		for y in [.97,1.81,2.12]:
			pipe(r,s*.438,y,-.19,.413,.068,STEEL)
		pipe(r,s*.438,2.21,-.19,.167,.13,PAINT)
		pipe(r,s*.438,2.36,-.19,.074,.22,"af663c")
		pipe(r,s*.438,1.5,.37,.072,1.39,"af663c")
		pipe(r,s*.438,2.17,.12,.071,.63,"af663c",1)
		pipe(r,s*.438,1.54,.51,.16,.2,INK,1)
		pipe(r,s*.438,1.54,.62,.128,.021,CREAM,1)
		plank(r,s*.438+.027,1.58,.64,.021,.125,.02,RED,-.67)
		rim(r,s*.438,1.1,.452,.14,RED)
	pipe(r,0,2.43,-.19,.074,.986,"af663c",2)
	for k in 8: plank(r,(k-3.5)*.18,.55,-.804,.08,.43,.065,STEEL)

static func sprout(r,x,y,z):
	A._tube(r,.1,.15,.219,RED,Vector3(x,y+.11,z))
	pipe(r,x,y+.224,z,.152,.045,HONEY)
	pipe(r,x,y+.25,z,.124,.016,DARK)
	for k in 4:
		var angle=k*2.4
		var leaf=plank(r,x+.067*cos(angle),y+.32+.04*k,z+.067*sin(angle),.21,.033,.09,["488632","95bd42","488545","81b832"][k],.51+k*.185)
		leaf.rotation.y=-angle

static func lab(r):
	# Botanical workbench with a copper distillation coil and a green shade.
	for x in [-.81,.81]:
		for z in [-.69,.69]: plank(r,x,.54,z,.103,.8,.103,DARK)
		plank(r,x,1.19,-.68,.084,2.,.084,GREEN)
		bar(r,[x,1.52,-.63],[x,2.,.03],.06,GREEN)
	plank(r,0,.35,0,1.68,.062,1.39,OAK)
	plank(r,0,.924,0,1.84,.12,1.59,HONEY)
	for k in 4: plank(r,-.65+k*.43,.65,.69,.405,.24,.1,OAK)
	for k in 4: pipe(r,-.65+k*.43,.65,.77,.043,.08,BRASS,1)
	plank(r,0,1.52,-.63,1.67,.06,.32,HONEY)
	for x in [-.56,-.19,.18,.55]: sprout(r,x,1.555,-.59)
	for x in [-.62,-.22]: sprout(r,x,.995,.47)
	for j in 8:
		plank(r,(j-3.5)*.25,2.24,-.28,.252,.086,1.22,GREEN if j%2 else "368e70").rotation.x=.19
		plank(r,(j-3.5)*.25,2.065,.306,.252,.176,.057,GREEN if j%2 else CREAM)
	pipe(r,.55,1.04,.21,.218,.11,INK)
	A._tube(r,.21,.076,.346,ICE,Vector3(.55,1.267,.21))
	pipe(r,.55,1.55,.21,.063,.31,CREAM)
	for j in 4: rim(r,.55,1.35+j*.078,.21,.119,"af663c").rotation.x=0
	pipe(r,.337,1.67,.21,.03,.486,"af663c",2)
	pipe(r,.112,1.456,.21,.027,.458,"af663c")
	pipe(r,.112,1.135,.21,.102,.29,"429baf")

static func compost(r):
	for s in [-1,1]:
		for z in [-.8,.8]: plank(r,s*.85,.68,z,.13,1.15,.135,DARK)
		for j in 5:
			plank(r,0,.297+j*.184,s*.81,1.68,.149,.074,HONEY if j%2 else OAK)
			plank(r,s*.85,.297+j*.184,0,.074,.149,1.56,HONEY if j%2 else OAK)
	for j in 12: pipe(r,j%4*.393-.59,1.02+.058*sin(j),.45-j/4*.443,.261,.29,GREEN if j%3==0 else "624231")
	bar(r,[.42,1.,-.16],[.74,1.95,-.1],.068,SAND)
	plank(r,.74,1.98,-.1,.299,.061,.084,GREEN)
	for j in 3: C.fruit(r,Vector3(-.49+j*.18,1.194,.26),.51,Vector3(.19*j,.27*j,0))

static func market(r,id):
	var tint={"bakery":"d56633","chips":"688b30","stand":"e9a21b","rum":"af3931","canoe":"188375","arms":"38486c"}[id]
	plank(r,0,.44,0,1.78,.88,1.28,OAK)
	for j in 11: plank(r,(j-5)*.154,.46,.652,.148,.82,.047,tint if j%3 else DARK)
	for s in [-1,1]:
		plank(r,.84*s,1.06,-.55,.106,2.12,.106,DARK)
		plank(r,.845*s,.48,.676,.092,.89,.084,CREAM)
		bar(r,[.84*s,1.57,-.54],[.84*s,2.12,.17],.074,HONEY)
		bar(r,[.84*s,2.12,-.87],[.84*s,2.12,.91],.089,DARK)
	for y in [.134,.79]: plank(r,0,y,.674,1.83,.082,.079,HONEY)
	plank(r,0,.94,0,1.95,.133,1.46,CREAM)
	for j in 8:
		var x=j*.25-.875
		var color=tint if j%2 else CREAM
		plank(r,x,2.32,0,.251,.093,1.975,color).rotation.x=.194
		plank(r,x,2.059,.966,.251,.162,.06,color)
		pipe(r,x,1.987,.966,.125,.06,color,1)
	plank(r,0,2.516,-.966,2.,.1,.12,DARK)
	plank(r,0,.461,.717,1.08,.509,.054,CREAM)
	plank(r,0,.461,.751,.966,.414,.035,tint)
	for s in [-1,1]: pipe(r,s*.428,.46,.78,.039,.044,BRASS,1)
	match id:
		"stand":
			for k in 2:
				var x=(k-.5)*.88
				plank(r,x,1.092,.08,.81,.182,1.,HONEY)
				for j in 9: C.fruit(r,Vector3(x+.145*(j%5-2)+.059*(j/5),1.241+.083*(j/5),.042),.79,Vector3(-.12,.045*j-.18,.092*j))
			for j in 3: C.fruit(r,Vector3(-.17+j*.17,.473,.8),.37,Vector3(.14,PI/2.,-.35))
		"rum":
			pipe(r,-.42,1.37,.15,.355,.682,OAK,1)
			for z in [-.13,.419,.482]: rim(r,-.42,1.37,z,.364,INK)
			pipe(r,-.42,1.29,.57,.06,.21,BRASS,1)
			for k in 5:
				var x=.127+.29*(k%3)
				var z=.389-.335*(k/3)
				pipe(r,x,1.198,z,.112,.38,"34653c")
				pipe(r,x,1.414,z,.062,.17,"36643f")
				pipe(r,x,1.178,z,.115,.134,CREAM)
				pipe(r,x,1.507,z,.066,.049,RED)
			for k in [-1,0,1]: plank(r,.15*k,.47,.8,.103,.286-.067*abs(k),.045,CREAM)
		"bakery","chips":
			pipe(r,.59,2.196,-.554,.126,1.393,INK)
			pipe(r,.59,2.89,-.554,.184,.081,STEEL)
			for j in 3:
				var x=(j-1)*.541
				plank(r,x,1.046,0,.515,.092,.934,DARK)
				if id=="bakery":
					for k in 2:
						pipe(r,x,1.205,.221-k*.412,.156,.427,"d8954c",2)
						for n in 3: plank(r,x+(n-1)*.104,1.354,.221-k*.412,.035,.034,.12,CREAM).rotation.y=.42
				else:
					A._tube(r,.158,.23,.425,tint,Vector3(x,1.312,0))
					for k in 7: pipe(r,x+.098*cos(k),1.468+k*.021,.089*sin(k),.066,.219,"ffcd45").rotation.z=sin(k)*.47
			for j in [-1,0,1]: plank(r,j*.17,.48,.8,.075,.25,.04,CREAM,.36)
		"arms","canoe":
			for z in [-.251,.246]:
				if id=="canoe":
					plank(r,0,1.116,z,1.365,.156,.4,GREEN)
					for sign in [-1,1]:
						plank(r,.765*sign,1.215,z,.396,.162,.39,GREEN,sign*.507)
						plank(r,0,1.207,z+.17*sign,1.31,.085,.057,HONEY)
						plank(r,.336*sign,1.247,z,.108,.065,.366,CREAM)
				else:
					pipe(r,.24,1.22,z,.051,1.27,INK,2)
					plank(r,-.397,1.137,z,.834,.173,.137,OAK,.106)
					for x in [-.104,.613]: pipe(r,x,1.22,z,.075,.092,BRASS,2)
			for s in [-1,1]: plank(r,0,.467,.799,.598,.066,.053,CREAM,s*.416)

static func finish(r,id):
	if id=="mortar" or id=="auto_peel" or id=="hand_peel":
		pipe(r,0,.344,0,.807,.072,INK).set_meta("foot",true)
		for j in 8:
			var a=j*TAU/8.
			pipe(r,.675*cos(a),.404,.675*sin(a),.055,.082,BRASS).set_meta("foot",true)
		for y in [.48,1.1]: pipe(r,0,y,0,.318,.117,STEEL)
		if id=="mortar":
			pipe(r,0,2.57,-.817,.228,.03,"101f26").rotation.x=-.68
			for s in [-1,1]:
				plank(r,.39*s,1.74,-.09,.12,.74,.311,GREEN,-.21*s)
				pipe(r,.46*s,1.86,-.14,.115,.204,BRASS,2)
				bar(r,[.56*s,1.24,.42],[.435*s,1.88,-.22],.068,STEEL)
			rim(r,.63,1.57,.17,.251,BRASS).rotation.z=PI/2.
		elif id=="auto_peel":
			for s in [-1,1]:
				for z in [-.685,-.939]: pipe(r,.2*s,1.54,z,.173,.085,BRASS,1)
				pipe(r,.2*s,1.54,-.992,.113,.05,INK,1)
				plank(r,.565*s,1.54,.021,.208,.426,.684,PAINT)
				for j in 4: plank(r,.676*s,1.54,-.187+j*.135,.04,.266,.049,INK)
	if id=="generator":
		# Flywheel, ribbed casing, fuel reservoir and compression gauge.
		for i in 7: pipe(r,-.57+i*.121,.82,0,.438,.043,STEEL,2)
		pipe(r,-.845,.82,0,.395,.032,INK,2)
		for j in 4:
			var spoke=plank(r,-.873,.82,0,.064,.87,.054,RED)
			spoke.rotation.x=j*PI/4.
		pipe(r,-.907,.82,0,.108,.108,BRASS,2)
		for x in [-.416,.147]:
			plank(r,x,.37,0,.125,.29,.884,INK)
			bar(r,[x,.37,.349],[x,.56,.441],.088,STEEL)
		pipe(r,-.16,1.396,0,.15,.734,RED,2)
		for x in [-.401,.085]: pipe(r,x,1.395,0,.162,.063,INK,2)
		pipe(r,.021,1.583,0,.058,.063,BRASS)
		pipe(r,.414,1.231,-.202,.092,1.097,INK)
		pipe(r,.414,1.785,-.202,.125,.098,STEEL)
		for i in 6: plank(r,.807,.403+.081*i,0,.074,.042,.492,INK)
		pipe(r,.56,1.111,.247,.133,.19,STEEL,1)
		pipe(r,.56,1.111,.35,.111,.021,CREAM,1)
		plank(r,.533,1.146,.367,.025,.094,.02,RED,.718)
		pipe(r,-.153,.747,.433,.066,.935,"af663c",2)
		for x in [-.607,.308]: pipe(r,x,.728,.434,.097,.243,"af663c")
	elif id in ["well_house","purifier"]:
		for row in 4:
			for j in 12:
				var a=j*PI/6.+row*PI/12.
				var p=plank(r,sin(a)*.793,.1+row*.191,cos(a)*.793,.408,.178,.134,["aa855e","c4a177","b38d68"][(j+row)%3])
				p.rotation.y=a
		rim(r,0,.788,0,.897,"e4c79b").rotation.x=0
		pipe(r,0,.803,0,.647,.043,"51b8c8")
		if id=="well_house":
			roof(r,2.22,"a8442f","d46339")
			pipe(r,0,1.492,0,.094,1.756,OAK,2)
			for j in 9: pipe(r,-.265+j*.061,1.492,0,.126,.052,SAND,2)
			pipe(r,0,1.305,.106,.021,.402,SAND)
			A._tube(r,.138,.184,.228,OAK,Vector3(0,.991,.106))
			for y in [.917,1.07]: pipe(r,0,y,.106,.179,.037,STEEL)
			plank(r,.91,1.339,0,.057,.38,.061,INK)
			pipe(r,.978,1.157,0,.047,.176,BRASS,2)
		else:
			for x in [-.34,.34]:
				for y in [.893,1.22,1.586,1.8]: pipe(r,x,y,0,.275,.059,PAINT)
				pipe(r,x,1.969,0,.074,.343,"af663c")
				pipe(r,x,1.33,.33,.049,.756,BRASS)
				rim(r,x,1.028,.408,.114,RED)
			pipe(r,0,2.1,0,.083,.863,"af663c",2)
			pipe(r,0,1.66,.251,.108,.619,STEEL,1)
			pipe(r,0,1.57,.561,.113,.273,STEEL)
			pipe(r,0,1.263,.563,.044,.366,"66cfe5")
	elif id=="pitch":
		rim(r,0,.071,0,.262,CREAM).rotation.x=0
		for s in [-1,1]:
			plank(r,0,.074,s*.57,.858,.009,.038,CREAM)
			for dx in [-1,1]: plank(r,dx*.412,.074,s*.732,.03,.009,.335,CREAM)
			for j in 5: plank(r,(j-2)*.12,.25,s*.93,.012,.354,.013,CREAM)
			for j in 3: plank(r,0,.16+.094*j,s*.93,.623,.013,.012,CREAM)
	elif id=="park":
		pipe(r,-.42,.846,-.25,.122,1.65,DARK)
		for j in 7:
			var a=j*2.4
			var x=-.42+.348*sin(a)
			var z=-.25+.339*cos(a)
			var y=1.445+.124*j
			bar(r,[-.42,.943,-.25],[x,y,z],.088,OAK)
			crown(r,x,y,z,.439,["388348","4f9444","77ad3d","a3c34a"][j%4])
		for i in 7:
			var x=.366+.147*(i%4)
			var z=-.662+.317*(i/4)
			crown(r,x,.183,z,.174,GREEN)
			crown(r,x,.362,z,.093,["feba39","ed613e","f9957f"][i%3])

static func crown(r,x,y,z,radius,color):
	var mesh=SphereMesh.new()
	mesh.radius=radius
	mesh.height=radius*1.78
	mesh.radial_segments=7
	mesh.rings=3
	A._part(r,mesh,color,Vector3(x,y,z))

static func ball(r):
	crown(r,.25,.17,.26,.112,CREAM)
	for j in 5:
		var a=j*TAU/5.
		crown(r,.25+.089*sin(a),.192,.26+.089*cos(a),.035,INK)
	crown(r,.25,.253,.26,.043,INK)

static func butcher(r):
	skid(r,1.88,1.82)
	roof(r,2.173,GREEN,"4b9a77")
	plank(r,0,1.046,-.12,1.74,1.792,1.38,"b54830")
	for s in [-1,1]:
		for z in [-.786,.592]: plank(r,.84*s,1.038,z,.123,1.83,.12,CREAM)
		for j in 8: plank(r,.87*s,.341+j*.201,-.11,.062,.174,1.224,"b8432b" if j%2 else "cb5a36")
		plank(r,.526*s,1.25,.614,.36,.536,.048,INK)
		for y in [1.012,1.225,1.474]: plank(r,.526*s,y,.66,.427,.045,.052,CREAM)
		plank(r,.526*s,1.25,.655,.042,.462,.064,CREAM)
	plank(r,0,.951,.65,.598,1.476,.087,DARK)
	for j in 5: plank(r,(j-2)*.113,.932,.712,.104,1.383,.056,OAK)
	for y in [.43,1.369]: plank(r,0,y,.741,.551,.065,.056,INK)
	pipe(r,.186,.88,.788,.039,.094,BRASS,1)
	for j in 8:
		plank(r,(j-3.5)*.236,1.836,.797,.237,.063,.422,CREAM if j%2 else RED).rotation.x=.221
		plank(r,(j-3.5)*.236,1.743,.987,.237,.12,.052,CREAM if j%2 else RED)
	plank(r,0,1.952,.79,1.88,.146,.127,DARK)
	pipe(r,0,2.061,1.024,.237,.068,CREAM,1)
	plank(r,.036,2.083,1.071,.229,.122,.027,STEEL,.51)
	plank(r,-.104,2.024,1.078,.161,.045,.032,DARK,.51)
	plank(r,.518,2.479,-.324,.292,1.111,.29,RED)
	for y in [2.917,3.064]: plank(r,.518,y,-.324,.37,.078,.37,CREAM)
