extends "res://scripts/build/workshop_art.gd"
## Facades face +Z. Bake each plan into shared painted and metal surfaces.
const Batch=preload("res://scripts/build/component_mesh.gd")
const FACADES={
	"duplex":["f3b276","c45334",2,4],
	"apartment":["f6d68d","256d71",3,5],
	"school":["ffd168","ba4333",1,5],
	"clinic":["fff1d6","328f92",1,3],
	"embassy":["b6e3c9","a73828",2,5],
	"station":["f4c283","2a6867",1,5],
	"barracks":["c9c385","515f4b",1,4],
	"ammo":["a59673","465961",1,3]
}

static func install(host,id,d):
	var key="estate_"+id
	if not Batch.cache.has(key):
		var r=Node3D.new()
		if id in FACADES:facade(r,id,d)
		match id:
			"farm","nursery":grove(r,d)
			"office":
				cupola(r,5.55,-.78,2.6)
				for side in [-1,1]:
					fence(r,5.51*side,-4.5,2.65)
					plank(r,side*4.95,.19,4.3,1.66,.35,.38,"d19a67")
			"cottage":
				for s in [-1,1]:fence(r,s*3.72,-3.62,2.8)
			"dock","shipyard":harbor(r,d)
			"mine","quarry":pit(r,id=="mine")
			"pool":baths(r)
			"trench","mine_trap","peel","light":defense(r,id)
			"warehouse","packing","cold","depot":
				if id!="cold":
					# Cargo on the open racks, just inside the sliding doors.
					for shelf in (3 if id=="depot" else 2):
						for i in 4:
							var x=(i-1.5)*1.38
							var y=.69+shelf*1.49
							cargo(r,x,y,d.y*.22,1.31)
							if (i+shelf)%3==0:cargo(r,x,y+.82,d.y*.22,1.04)
				for s in [-1,1]:
					var x=s*(d.x*.5-.72)
					for j in 3:
						cargo(r,x,.1+j*.61,d.y*.5-1.-j*.16,1.,id=="cold")
					for j in 4:cargo(r,x,.1,-j*1.08,1.,id=="cold")
		Batch.store(key,r)
	Batch.install(host,key,null)

# Workshop cases normally sit back against a wall. Close all the faces
# exposed by a freestanding stack with slats, battens and diagonal braces.
static func cargo(r,x,y,z,w,ice=false):
	packing_case(r,x,y,z,w,ice)
	var wood=ICE if ice else "ba7137"
	var frame=PAINT if ice else "f0b466"
	for k in 3:
		var h=y+w*(.1+.202*k)
		var tint=wood if k!=1 else ("85baca" if ice else "ce8c47")
		plank(r,x,h,z-.39*w,w,.183*w,.036,tint)
		for s in [-1,1]:plank(r,x+s*.48*w,h,z,.042,.183*w,.78*w,tint)
	for s in [-1,1]:
		plank(r,x+s*.41*w,y+.62*w,z,.081*w,.033,.806*w,frame)
		var brace=plank(r,x+s*.5*w,y+.3*w,z,.047,.084*w,.912*w,frame)
		brace.rotation.x=.64*s
	plank(r,x,y+.305*w,z-.414*w,.9*w,.09*w,.04,frame,.608)
	plank(r,x,y+.629*w,z,.24*w,.019,.23*w,GREEN)

static func fence(r,x,z1,z2):
	for i in 4:
		var z=lerpf(z1,z2,i/3.)
		plank(r,x,.52,z,.19,1.1,.19,OAK)
		plank(r,x,1.09,z,.22,.11,.22,CREAM)
	for y in [.4,.84]:plank(r,x,y,(z1+z2)*.5,.12,.16,z2-z1,HONEY)

static func cupola(r,y,z,width):
	var front=z+width*.5
	plank(r,0,y,z,width,3.5,width,"e5a855")
	for side in [-1,1]:
		plank(r,side*(width*.5-.07),y,front,.2,3.5,.2,CREAM)
		for j in 5:plank(r,side*width*.5,y+.07+j*.23,z,.17,.14,1.17,GREEN)
	for h in [-.29,1.68]:
		plank(r,0,y+h,z,width+.33,.19,width+.33,CREAM)
	pipe(r,0,y+.69,front,.86,.25,GREEN,1)
	pipe(r,0,y+.69,front+.15,.73,.08,CREAM,1)
	for j in 12:
		var a=j*PI/6.
		plank(r,.614*sin(a),y+.69+.614*cos(a),front+.2,.061,.14,.03,DARK,-a)
	bar(r,[0,y+.69,front+.23],[.39,y+1.04,front+.23],.075,INK)
	bar(r,[0,y+.69,front+.23],[-.3,y+.88,front+.23],.095,INK)
	A._tube(r,width*.94,.16,1.39,"226657",Vector3(0,y+2.46,z),Vector3(0,PI/4,0),4)
	pipe(r,0,y+3.29,z,.13,.65,BRASS)

static func facade(r,id,d):
	var plan=FACADES[id]
	var w=d.x-1.65
	var depth=d.y-(4.13 if id=="station" else 3.5)
	var h=plan[2]*3.
	var front=depth*.5-.86
	var military=id in ["barracks","ammo"]
	var trim=DARK if military else CREAM
	var shutter="545640" if military else GREEN
	plank(r,0,h*.5,-.86,w,h,depth,plan[0])
	plank(r,0,.38,-.86,w+.14,.63,depth+.14,plan[1])
	for floor_no in plan[2]:
		var base=floor_no*3.
		plank(r,0,base+.14,.12,w+.53,.2,depth+2.21,trim)
		for i in plan[3]:
			var x=w*((i+.5)/plan[3]-.5)
			var door=i*2==plan[3]-1 or (plan[3]==4 and i in [1,2])
			var y=base+(1.37 if door else 1.77)
			var height=2.21 if door else 1.25
			plank(r,x,y,front,1.23,height+.2,.23,trim)
			plank(r,x,y,front+.12,1.03,height,.09,shutter if door else "214354")
			if door:
				for j in 4:plank(r,x+(j-1.5)*.235,y,front+.18,.2,height-.28,.085,plan[1])
				pipe(r,x+.35,y,front+.25,.068,.1,BRASS,1)
			else:
				plank(r,x,y,front+.19,.064,height,.055,trim)
				plank(r,x,y,front+.19,1.04,.059,.052,trim)
				for side in [-1,1]:plank(r,x+.7*side,y,front+.09,.25,1.41,.1,shutter)
		for i in plan[3]+1:
			var x=w*(float(i)/plan[3]-.5)
			plank(r,x,base+1.5,front+1.76,.16,3.,.17,trim)
			for side in [-1,1]:
				if i+side<0 or i+side>plan[3]:continue
				bar(r,[x,base+2.33,front+1.76],[x+side*.56,base+2.92,front+1.76],.105,trim)
		if floor_no>0:
			for level in [.4,1.21]:plank(r,0,base+level,front+1.78,w+.12,.11,.12,shutter)
			for k in int(w*3.):plank(r,-w*.5+k/3.,base+.8,front+1.78,.067,.84,.07,trim)
		for s in [-1,1]:
			for j in 3:
				var z=-.86+(j-1)*depth*.29
				var x=s*w*.5
				plank(r,x,base+1.66,z,.22,1.49,1.21,trim)
				plank(r,x+s*.11,base+1.66,z,.07,1.29,1.03,"244654")
				plank(r,x+s*.17,base+1.66,z,.07,1.27,.07,trim)
	# Stepped cornice and standing seams run down both pitches.
	plank(r,0,h,.12,w+.59,.23,depth+2.34,trim)
	var half=d.y*.5-.18
	# Close both gables under the overhang with stepped weatherboards.
	for j in 7:
		var rise=(.56+half*.16)/7.
		plank(r,0,h+(j+.5)*rise,0,w+.15,rise+.005,(7-j)*half*.254,plan[0])
	for s in [-1,1]:
		var pitch=.31*s
		plank(r,0,h+.56,s*half*.5,d.x-.43,.2,half/cos(pitch)+.05,plan[1]).rotation.x=pitch
		for i in 15:
			plank(r,(i-7)*(d.x-.66)/14,h+.68,s*half*.5,.049,.062,half/cos(pitch),trim).rotation.x=pitch
		for x in [-1,1]:
			plank(r,x*(d.x*.5-.32),h+.49,s*half*.5,.16,.24,half/cos(pitch),trim).rotation.x=pitch
	pipe(r,0,h+.6+half*.16,0,.157,d.x-.35,plan[1],2)
	if id in ["school","station"]:cupola(r,h+1.,0.,2.3)
	if id=="clinic":
		plank(r,0,h+1.91,1.79,2.91,2.89,.13,CREAM)
		plank(r,0,h+1.91,1.93,2.48,.65,.17,"d42d2f")
		plank(r,0,h+1.91,1.94,.65,2.48,.17,"d42d2f")
	if id=="station":
		for s in [-1,1]:plank(r,0,.21,front+1.99+s*.33,d.x-.3,.16,.13,STEEL)
		for i in 14:plank(r,i-6.5,.13,front+1.99,.21,.14,1.17,OAK)

static func grove(r,d):
	var f=d.x/16.
	for s in [-1,1]:
		fence(r,s*7.74*f,-7.33*f,7.33*f)
		for j in 3:
			plank(r,0,.118,s*(2.4+j*.89)*f,15.*f,.18,.77*f,["814625","6f391c","894c2a"][j])
		for i in 5:
			var x=(i-2)*2.91*f
			A._tube(r,1.1*f,.66*f,.25,"9c6136",Vector3(x,.22,3.3*s*f),Vector3.ZERO,8)
		for z in [1.85,4.76]:plank(r,0,.21,s*z*f,15.1*f,.21,.14,HONEY)
		for i in 3:cargo(r,s*5.72*f,.06,s*(5.41+i*.88)*f,.94*f)
	plank(r,0,.079,0,d.x-.9,.05,1.53*f,"c5925a")

static func harbor(r,d):
	var yard=d.x>15
	# Keep the six metre crossing free along the centre of the quay.
	for i in 24:plank(r,0,.082,i*.55-6.32,d.x-.22,.13,.53,["bb7f4a","c68f55","b77a49"][i%3])
	for s in [-1,1]:
		var x=s*(d.x*.5-1.45)
		for j in 4:
			for k in 1+(j+int(s)+1)%3:cargo(r,x,.16+1.31*k,-5.31+j*1.86,2.11)
		if s<0 and not yard:continue
		# A timber loading derrick with a block, tackle and suspended sling.
		pipe(r,x,3.21,3.8,.27,6.39,OAK)
		for y in [.65,4.73,6.34]:pipe(r,x,y,3.8,.33,.29,STEEL)
		for dz in [-1,1]:bar(r,[x,.19,3.8+dz*1.31],[x,2.44,3.8],.18,HONEY)
		pipe(r,x,6.61,3.8,.094,.6,BRASS)
		plank(r,x-.57,6.76,3.8,1.17,.52,.027,GREEN)
		plank(r,x-.79,6.76,3.8,.2,.52,.04,"ffce47")
		bar(r,[x,4.68,3.8],[x-s*3.53,6.34,5.59],.25,HONEY)
		bar(r,[x,6.29,3.8],[x-s*3.53,6.34,5.59],.069,INK)
		pipe(r,x-s*3.53,4.77,5.59,.035,3.19,DARK)
		rim(r,x-s*3.53,3.08,5.59,.22,BRASS)

static func pier(host):
	var key="estate_pier"
	if not Batch.cache.has(key):
		var r=Node3D.new()
		for i in 56:plank(r,0,-.088,i*.5+.25,5.99,.176,.483,["b97a46","d29858","bb814e","c48952"][i%4])
		for s in [-1,1]:
			var x=s*2.76
			plank(r,x,-.3,14,.28,.41,28,OAK)
			for i in range(2,10):
				var z=i*3.+.36
				pipe(r,x,-1.36,z,.21,4.34,DARK)
				pipe(r,x,.62,z,.23,.14,SAND)
				if i>=2 and i<8 and not (s==1 and i==5):C.rope(r,Vector3(x,.59,z),Vector3(x,.59,z+3.),.24)
			C.float_ring(r,Vector3(s*2.38,.56,9.36))
		Batch.store(key,r)
	Batch.install(host,key,null)

static func pit(r,iron):
	for i in 10:
		var x=1.92+1.19*cos(i*2.4)
		var z=-3.+.5*i
		var rock=A._tube(r,1.47,.92,1.86+.89*cos(i*1.4),["75695f","a79379","726d64"][i%3],Vector3(x,.68,z),Vector3(.23,i,.28*sin(i)),6)
		if iron:rock.scale.y=1.42
	for s in [-1,1]:
		var x=1.74+s*1.35
		plank(r,x,2.65,1.3,.25,5.3,.31,OAK)
		bar(r,[x,.07,3.4],[x,4.6,1.3],.23,HONEY)
		bar(r,[x,.07,-1.7],[x,4.6,1.3],.22,HONEY)
	plank(r,1.74,5.16,1.3,3.76,.31,.36,DARK)
	pipe(r,1.74,4.62,1.3,.64,.26,STEEL,1)
	pipe(r,1.74,4.62,1.48,.45,.18,OAK,1)
	if iron:
		plank(r,1.74,1.3,1.7,2.74,2.61,.36,"261f23")
		for s in [-1,1]:
			plank(r,1.74+s*1.34,1.4,2.,.31,2.81,.34,HONEY)
			plank(r,1.74+s*.64,.21,3.42,.17,.16,3.,STEEL)
		plank(r,1.74,2.76,2.,3.34,.36,.39,OAK)
		for i in 5:plank(r,1.74,.12,2.+i*.66,1.95,.13,.22,DARK)
	else:
		pipe(r,1.74,3.,1.72,.054,3.44,SAND)
		rim(r,1.74,1.26,1.72,.27,STEEL)
		for i in 4:plank(r,1.7,.35+i*.52,2.82,2.1,.49,1.36,["b6aa92","a89e88"][i%2])

static func baths(r):
	plank(r,0,.17,0,9.4,.21,7.32,"389ac0")
	for s in [-1,1]:
		for i in 12:plank(r,(i-5.5)*.8,.24,s*3.78,.78,.35,.44,CREAM)
		for i in 10:plank(r,s*4.8,.24,(i-4.5)*.8,.44,.35,.78,CREAM)
		for j in 24:pipe(r,(j-11.5)*.38,.31,s*1.24,.084,.36,CREAM if j%2 else RED,2)
		pipe(r,-3.+s*.48,.8,3.81,.06,.96,STEEL)
		pipe(r,-3.+s*.48,.8,3.46,.06,.96,STEEL)
		pipe(r,-3.+s*.48,1.28,3.64,.06,.42,STEEL,1)
	C.float_ring(r,Vector3(3,.78,3.8))

static func defense(r,id):
	match id:
		"trench":
			plank(r,0,.04,0,2,.16,.93,"382520")
			for s in [-1,1]:
				for i in 4:plank(r,(i-1.5)*.5,.21,s*.34,.47,.4,.28,"ad8253" if i%2 else "8d6949")
				plank(r,0,.24,s*.19,2,.16,.08,OAK)
		"peel":
			for j in 4:
				var a=j*PI*.5
				var peel=plank(r,.32*cos(a),.29,-.32*sin(a),.82,.11,.25,"ffbd24",-.52)
				peel.rotation.y=a
			pipe(r,0,.62,0,.113,.34,"fdda48")
			pipe(r,0,.82,0,.083,.09,DARK)
		"mine_trap":
			for n in 3:pipe(r,0,.14+n*.12,0,.77-n*.14,.14,[INK,"e6aa38","5b6851"][n])
			pipe(r,0,.49,0,.24,.15,RED)
			for j in 8:pipe(r,.64*cos(j*PI/4),.23,.64*sin(j*PI/4),.06,.11,STEEL)
		"light":
			pipe(r,0,.21,0,.89,.42,INK)
			pipe(r,0,2.31,0,.16,4.22,STEEL)
			for s in [-1,1]:
				bar(r,[s*.74,.43,0],[0,2.2,0],.14,INK)
				plank(r,s*.77,4.67,0,.14,1.04,.19,BRASS)
			plank(r,0,4.23,0,1.64,.16,.31,INK)
			pipe(r,0,5,0,.72,1.06,INK,1)
			pipe(r,0,5,.54,.76,.16,BRASS,1)
			pipe(r,0,5,.64,.61,.08,"fff4bc",1)

static func rubble(host,d):
	var key="estate_ruins_%d_%d"%[d.x,d.y]
	if not Batch.cache.has(key):
		var r=Node3D.new()
		var f=clampf(minf(d.x,d.y)/5.,.13,1.)
		plank(r,0,.025,0,d.x*.92,.16,d.y*.91,"514338")
		for i in 18:
			var x=d.x*.266*sin(i*2.421)
			var z=d.y*.272*cos(i*1.23)
			var stone=plank(r,x,.17+f*.13*(i%3),z,.81*f,.47*f,.51*f,["885d49","a78d75","58514b","c38c68"][i%4])
			stone.rotation=Vector3(.22*sin(i),i*.63,.16*cos(i))
		for side in [-1,1]:
			var x=side*d.x*.37
			var z=side*d.y*.37
			var h=f*(1.38+side*.35)
			plank(r,x,h*.5,z,.29*f,h,.27*f,"42312a")
			plank(r,x,h,z,.3*f,.23*f,.28*f,"221d1a")
			bar(r,[x,h*.83,z],[x*.19,.13,z],.21*f,"6f4633")
			bar(r,[-x,.17,z],[x,.42,-z],.17*f,"433734")
		Batch.store(key,r)
	Batch.install(host,key,null)

static func framing(host,d,progress):
	var h=clampf(minf(d.x,d.y)*.48,1.1,4.2)
	var step=floori(progress*10.)
	var key="estate_frame_%d_%d_%d"%[d.x,d.y,step]
	if not Batch.cache.has(key):
		var r=Node3D.new()
		var x=d.x*.42
		var z=d.y*.42
		plank(r,0,.01,0,d.x*.93,.24,d.y*.93,"b29673")
		for s in [-1,1]:
			for j in [-1,0,1]:plank(r,x*j,h*.5,z*s,.15,h,.15,OAK)
			for level in [h*.5,h*.94]:
				plank(r,0,level,s*z,d.x*.94,.16,.16,HONEY)
				plank(r,x*s,level,0,.15,.14,d.y*.92,HONEY)
			bar(r,[s*x,.19,-z],[s*x,h*.96,z],.14,SAND)
			bar(r,[s*x,.19,-z],[0,h*.96,-z],.14,SAND)
			for i in step:
				plank(r,0,.2+h*.076*(i+.5),s*z*.72,x*1.68,h*.07,.17,"b66b43" if i%2 else "d08447")
		if d.y>=4:
			plank(r,0,h*.54,z-.31,d.x*.94,.14,.73,DARK)
			for s in [-1,1]:plank(r,x*.5+s*.34,h*.42,z+.17,.09,h*.84,.11,OAK)
			for i in 7:plank(r,x*.5,h*(i+1)*.1,z+.17,.79,.085,.12,SAND)
		Batch.store(key,r)
	Batch.install(host,key,null)
	return h
