extends RefCounted
## Modular kit without imported models. Use the same spans as the collision boxes.
const W=preload("res://scripts/build/workshop_art.gd")
const Batch=preload("res://scripts/build/component_mesh.gd")

static func make(parent,def,boxes,ghost):
	var key="joinery_"+def.id
	if Batch.cache.has(key): return Batch.install(parent,key,ghost)
	var r=Node3D.new()
	var metal=def.material=="Metal"
	var stone=def.material=="Stone"
	var base="657d82" if metal else ("a69b8a" if stone else W.OAK)
	var trim=W.INK if metal else ("655d55" if stone else W.DARK)
	var light="9fbdba" if metal else ("c8bea8" if stone else W.HONEY)
	if def.shape=="bed": bed(r,base,trim,light)
	if def.shape=="bench": bench(r,base,trim,light)
	if def.shape in ["bed","bench"]:
		Batch.store(key,r)
		return Batch.install(parent,key,ghost)
	for i in boxes.size():
		var at:Vector3=boxes[i][0]
		var d:Vector3=boxes[i][1]
		if def.shape in ["wall","half_wall","window","doorway"]:
			var rows=maxi(1,roundi(d.y/(.36 if stone else .25)))
			var step=d.y/rows
			W.A._box(r,d*Vector3(.999,.999,.83),trim,at)
			for j in rows:
				var y=at.y-d.y/2+step*(j+.5)
				var count=1 if not stone else maxi(1,roundi(d.x/.68)+j%2)
				for k in count:
					var x=at.x-d.x/2+d.x/count*(k+.5)
					W.plank(r,x,y,at.z,d.x/count-.012,step-.014,d.z,light if (j+k)%4==0 else base)
			if not stone:
				for sign in [-1,1]:
					var x=at.x+sign*(d.x/2-.065)
					W.plank(r,x,at.y,at.z,.108,d.y,d.z+.034,trim)
					for dy in [-1,1]:
						W.plank(r,x,at.y+dy*(d.y/2-.11),at.z,.048,.048,d.z+.062,W.BRASS)
			if def.get("base_id","")=="barricade":
				for side in [-1,1]:
					var z=side*(d.z*.5+.025)
					for x in [-.48,.48]:
						W.plank(r,x,.61,z,1.26,.125,.07,trim,signf(x)*.73)
						for end in [-1,1]:
							W.plank(r,x+.408*end,.61+signf(x)*.36*end,z,.058,.058,.082,W.BRASS)
				W.plank(r,0,1.154,0,1.99,.09,.376,light)
		elif def.get("base_id","")=="metal_roof":
			# Folded standing seams above a shadowed fascia, still within slab height.
			W.plank(r,0,at.y-.042,0,2,.112,2,trim)
			for j in 6:
				var x=(j-2.5)/3.
				W.plank(r,x,at.y+.038,0,.331,.05,2,base)
				W.plank(r,x-.145,at.y+.08,0,.04,.04,2,light)
			for z in [-.93,.93]: W.plank(r,0,at.y-.041,z,1.99,.113,.095,light)
		elif def.shape in ["slab","balcony"] and i==0:
			for j in 8:
				W.plank(r,j*.25-.875,at.y,0,.246,d.y,2,light if j%3==1 else base)
		elif def.shape=="balcony":
			for j in 9: W.plank(r,(j-4)*.232,.5,-.94,.072,1,.08,base)
			for y in [.14,.94]: W.plank(r,0,y,-.94,2,.12,.14,trim)
		elif def.shape=="pump":
			if i==1:
				W.pipe(r,0,.91,0,.184,1.42,W.GREEN)
				for y in [.35,1.13,1.49]: W.pipe(r,0,y,0,.202,.08,W.BRASS)
			else: W.A._box(r,d,trim if i in [0,4] else W.BRASS,at)
		else:
			var color=trim if boxes[i][2]<.85 else base
			W.A._box(r,d,color,at)
	match def.shape:
		"stairs":
			for x in [-.86,.86]:
				for h in [-.115,.76]:
					W.bar(r,Vector3(x,.1875+h,.875),Vector3(x,3+h,-2.875),.11,trim)
			for i in 16: W.plank(r,0,(i+1)*.1875-.035,.99-i*.25,1.84,.063,.03,light)
		"tower":
			for side in [-1,1]:
				W.bar(r,Vector3(side*.88,.24,-.88),Vector3(side*.88,2.93,.88),.115,light)
				W.bar(r,Vector3(side*.88,2.93,-.88),Vector3(side*.88,.24,.88),.115,light)
				W.plank(r,side*.92,4.08,0,.14,.09,1.94,trim)
				W.plank(r,0,3.08,side*.92,1.94,.22,.14,trim)
				for y in [3.32,3.94]: W.plank(r,side*.92,y,0,.1,.09,1.86,W.GREEN)
			W.plank(r,0,4.08,-.92,1.94,.09,.14,trim)
			W.plank(r,0,3.69,-.975,.52,.52,.045,W.GREEN,PI/4)
			W.plank(r,0,3.69,-1,.31,.31,.05,W.BRASS,PI/4)
		"wall","doorway","window":
			if not stone and not metal:
				W.plank(r,0,2.925,0,2,.15,.24,trim)
				W.plank(r,0,2.83,0,2,.044,.246,light)
				if def.shape!="doorway": W.plank(r,0,.082,0,2,.164,.24,trim)
				if def.shape=="window":
					W.plank(r,0,1.065,0,1.18,.07,.305,W.SAND)
					W.plank(r,0,2.25,0,1.18,.1,.26,W.SAND)
				if def.shape=="doorway": W.plank(r,0,2.41,0,1.48,.1,.26,W.SAND)
	Batch.store(key,r)
	return Batch.install(parent,key,ghost)

# Keep the covers, mattress and posts inside the one-by-two metre bed.
static func bed(r,base,trim,light):
	for x in [-.45,.45]:
		W.plank(r,x,.28,0,.09,.19,1.87,base)
		for end in [-1,1]:
			var height=.58 if end<0 else .39
			W.plank(r,x,height/2.,end*.95,.1,height,.1,trim)
			W.plank(r,x,height+.019,end*.95,.1,.038,.1,light)
	for end in [-1,1]:
		W.plank(r,0,.29,end*.95,.8,.16,.085,base)
		W.plank(r,0,.365,end*.95,.8,.035,.1,light)
	W.plank(r,0,.465,-.95,.8,.175,.07,base)
	W.plank(r,0,.56,-.95,.8,.046,.085,light)
	W.plank(r,0,.435,0,.91,.15,1.82,"fbdda4")
	W.plank(r,0,.505,0,.92,.032,1.82,W.CREAM)
	W.plank(r,0,.562,-.687,.68,.082,.313,"fff4d6")
	for x in [-.30,.30]: W.plank(r,x,.563,-.687,.022,.086,.316,W.SAND)
	# Folded cotton with a woven border that continues down both sides.
	W.plank(r,0,.464,.243,.958,.153,1.346,W.GREEN)
	W.plank(r,0,.544,-.365,.961,.035,.139,"5cbba8")
	for z in [-.247,.58,.715]:
		W.plank(r,0,.466,z,.963,.161,.038,W.CREAM)
	W.plank(r,0,.466,.648,.965,.162,.058,"edaa44")

static func bench(r,base,trim,light):
	for x in [-.79,.79]:
		for z in [-.3,.3]:
			W.plank(r,x,.4,z,.123,.8,.124,trim)
			W.plank(r,x,.085,z,.132,.07,.13,base)
		W.plank(r,x,.217,0,.11,.1,.61,base)
	W.plank(r,0,.225,0,1.56,.067,.585,light)
	W.plank(r,0,.697,0,1.56,.193,.639,base)
	for x in [-.365,.365]:
		W.plank(r,x,.704,.337,.694,.152,.04,W.GREEN)
		W.pipe(r,x,.704,.376,.033,.054,W.BRASS,1)
	for i in 4:
		W.plank(r,0,.85,(i-1.5)*.2,1.8,.1,.198,light if i%2 else "c17b42")
	# Plan sheet and pencil, forged hammer, and a red bench vise.
	W.plank(r,-.504,.906,-.038,.565,.011,.426,"447c89")
	for i in 3: W.plank(r,-.557,.914,-.15+i*.08,.32,.005,.012,W.CREAM)
	W.plank(r,-.5,.921,.203,.386,.025,.024,W.BRASS)
	W.plank(r,.047,.924,.021,.051,.048,.437,base)
	W.plank(r,.047,.94,-.205,.244,.074,.085,W.INK)
	W.plank(r,.048,.94,-.205,.063,.08,.09,W.STEEL)
	W.plank(r,.593,.925,.153,.305,.05,.31,W.RED)
	for z in [.097,.259]:
		W.plank(r,.593,.985,z,.238,.085,.067,W.RED)
		W.plank(r,.593,1.033,z,.25,.024,.075,W.STEEL)
	W.pipe(r,.593,.971,.324,.031,.135,W.INK,1)
	W.pipe(r,.593,.971,.383,.014,.209,W.BRASS,2)
	for i in 3:
		W.plank(r,-.337,.29+i*.065,0,.625,.061,.431,[base,W.SAND,base][i])
	W.plank(r,.386,.374,0,.42,.227,.371,W.INK)
	W.plank(r,.386,.479,0,.447,.052,.397,W.RED)
	W.plank(r,.386,.433,.196,.072,.085,.036,W.BRASS)
