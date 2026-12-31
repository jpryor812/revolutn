extends RefCounted
const Batch=preload("res://scripts/build/component_mesh.gd")
const Workshop=preload("res://scripts/build/workshop_art.gd")
const Coast=preload("res://scripts/town/coastal_art.gd")
const A=preload("res://scripts/town/town_art.gd")
const Timber="854729"
const Cream="ffedc1"
const Green="367751"

static func make(host:Node3D,id:String,ghost:Material) -> Array:
	if Batch.cache.has(id): return Batch.install(host,id,ghost)
	var root:=Node3D.new()
	var box:=func(w,h,d,x,y,z,color):return A._box(root,Vector3(w,h,d),color,Vector3(x,y,z))
	var tube:=func(r,h,x,y,z,color):return A._tube(root,r,r,h,color,Vector3(x,y,z))
	match id:
		"rack","industrial","warehouse","extension","depot","icehouse","ice_hold","vents","compost","research_bench":
			Workshop.store(root,id)
			var sizes=preload("res://scripts/build/piece_catalog.gd").STORE_SIZES
			if sizes.has(id):
				var scale_by:Vector3=sizes[id]/Vector3(1.94,2.24,1.9)
				for part in root.get_children(): part.transform=part.transform.scaled(scale_by)
		"stand","rum","canoe","arms","bakery","chips":
			Workshop.market(root,id)
		"road":
			# Stagger the joints and finish both edges with inset courses.
			box.call(1.99,.039,1.99,0,.0195,0,"82644b")
			for j in 6:
				var half=j%2
				for i in (4+half):
					var start=maxf(-.84,-.84+(i-half*.5)*.42)
					var end=minf(.84,-.84+(i+1-half*.5)*.42)
					box.call(end-start-.012,.02,.32,(start+end)*.5,.05,(j-2.5)*.333,["bd9873","caa681","af916c","d6b48e"][(3*i+j+j/2)%4])
			for side in [-1,1]:
				for j in 4: box.call(.14,.021,.487,side*.92,.05,(j-1.5)*.5,"95836c")
		"pitch","park":
			box.call(1.98,.06,1.98,0,.03,0,"65a747")
			if id=="pitch":
				for side in [-1,1]:
					box.call(.04,.02,1.84,side*.85,.07,0,Cream)
					box.call(1.75,.02,.04,0,.07,side*.9,Cream)
					for x in [-.32,.32]: box.call(.05,.4,.05,x,.24,side*.9,Cream)
					box.call(.7,.05,.05,0,.44,side*.9,Cream)
				box.call(1.72,.02,.04,0,.07,0,Cream)
				Workshop.ball(root)
			else:
				for x in [-.4,.4]: box.call(.1,.4,.33,x,.24,.63,Timber)
				box.call(1.3,.09,.4,0,.48,.63,"e6a84c")
				box.call(1.3,.32,.08,0,.7,.45,Timber)
		"radio_post":
			var corners=[Vector3(-.46,0,.14),Vector3(.46,0,.14),Vector3(0,0,-.68)]
			for y in 5:
				var foot=1.-.16*y
				for j in 3:
					var a:Vector3=corners[j]*foot+Vector3.UP*y
					var b:Vector3=corners[(j+1)%3]*foot+Vector3.UP*y
					var top:Vector3=corners[j]*(foot-.16)+Vector3.UP*(y+1)
					Coast.beam(root,a,top,.074,Cream if y%2 else "ba4225")
					Coast.beam(root,a,b,.06,"526065")
					Coast.beam(root,b,top,.05,"526065")
					if y==0: box.call(.23,.16,.23,a.x,.08,a.z,"969185")
			tube.call(.23,.14,0,5.,0,"293947")
			box.call(.83,.069,.59,0,.71,.5,"da9e32")
			box.call(.63,.45,.04,0,.34,.755,"203d41")
			for x in [-.16,.16]: tube.call(.055,.05,x,.61,.768,"f5b442").rotation.x=PI/2
			for y in [4.3,4.8,5.3]: box.call(1.35,.05,.07,0,y,0,"293947")
			tube.call(.045,1.,0,5.36,0,Cream)
			tube.call(.105,.17,0,5.9,0,"ff462d")
			box.call(.75,.68,.5,0,.34,.5,Green)
			for j in 4: box.call(.5,.05,.1,0,.16+j*.11,.76,Cream)
		"auto_peel","hand_peel","mortar":
			tube.call(.8,.34,0,.18,0,Timber)
			tube.call(.27,1.14,0,.84,0,Green)
			tube.call(.61,.55,0,1.43,0,"eeac29")
			if id=="mortar":
				tube.call(.27,1.36,0,2.,-.36,"3c5047").rotation.x=-.68
				tube.call(.32,.16,0,2.5,-.76,"ba9a59").rotation.x=-.68
			elif id=="auto_peel":
				for x in [-.2,.2]:
					var spout:Node3D=tube.call(.16,.86,x,1.54,-.54,Green)
					spout.rotation.x=PI/2
				tube.call(.22,.085,0,1.748,0,"293947")
				tube.call(.17,.28,0,1.90,0,"de4428")
				tube.call(.18,.045,0,2.04,0,"293947")
				Workshop.pipe(root,0,1.91,-.155,.114,.106,Workshop.INK,1)
				Workshop.pipe(root,0,1.91,-.217,.086,.021,"74ded6",1)
				Workshop.pipe(root,.032,1.945,-.23,.025,.012,Cream,1)
			else:
				# Brass collars, bored steel barrels and a geared crank.
				for i in 6:
					var angle:=i*TAU/6
					var x:=.204*cos(angle)
					var y:=1.54+.204*sin(angle)
					for part in [tube.call(.085,1.72,x,y,-1.08,"243845"),tube.call(.091,.12,x,y,-1.89,"66787c"),tube.call(.061,.025,x,y,-1.952,"0d1923")]:
						part.rotation.x=PI/2
						part.set_meta("rotor",true)
				for z in [-.6,-1.53]:
					tube.call(.314,.12,0,1.54,z,"d99e37").rotation.x=PI/2
					tube.call(.32,.045,0,1.54,z,"f9d887").rotation.x=PI/2
				tube.call(.45,.63,0,1.54,0,"246354").rotation.x=PI/2
				tube.call(.38,.11,0,1.54,.35,"b88137").rotation.x=PI/2
				for side in [-1,1]:
					box.call(.12,.62,.19,side*.46,1.32,.22,"34424a")
					tube.call(.08,.37,side*.46,1.52,.58,"774328")
					box.call(.56,.12,.14,side*.52,1.53,.42,"25393c")
				Coast.ring(root,Vector3(.72,1.53,0),.32,"d7a341").rotation.z=PI/2
				tube.call(.064,.36,.89,1.27,0,"79482c").rotation.z=PI/2
				Coast.ring(root,Vector3(0,2.,-.1),.125,"83552d")
				box.call(.85,.12,.26,-.89,1.39,0,"293743")
				var prev:=Vector3(-.4,1.53,0)
				for i in 14:
					var t:=i/13.
					var center:=Vector3(-.54-minf(i,4)*.146+.26*pow(t,4),1.53-maxf(0,i-4)*.14,.08*sin(t*PI))
					for side in [-1,1]:
						var offset:=Vector3(0,0,side*.135)
						Coast.beam(root,prev+offset,center+offset,.062,"353f46")
						tube.call(.044,.045,center.x,center.y,center.z+side*.17,"c8944a").rotation.x=PI/2
					Coast.fruit(root,center,.49,Vector3(0,0,.12))
					Coast.ring(root,center,.098,"4a5050")
					prev=center
		"dairy","coop","peeler":
			preload("res://scripts/build/farm_art.gd").make(root,id)
		"well_house","purifier":
			tube.call(.85,.78,0,.39,0,"a18e76")
			tube.call(.69,.05,0,.8,0,"328aaa")
			for x in [-.72,.72]: box.call(.12,1.45,.13,x,1.22,0,Timber)
			if id=="purifier":
				for x in [-.34,.34]: tube.call(.26,1.,x,1.31,0,"99c6c9")
		"generator":   # a squat iron dynamo on a plinth, flywheel to one side, a lamp on a pole for the wires
			box.call(1.5,.25,1.1,0,.12,0,"8d8a82")
			tube.call(.42,1.0,-.15,.82,0,"3e4a4c").rotation.z=PI/2
			box.call(.5,.7,.7,.55,.6,0,"4f5b57")
			var wheel:Node3D=tube.call(.5,.1,-.78,.82,0,"a33b2a")
			wheel.rotation.z=PI/2
			box.call(.09,1.4,.09,.55,1.3,.32,Timber)
			box.call(.4,.08,.08,.55,1.95,.32,Timber)
			tube.call(.06,.12,.4,2.03,.32,"e9d8a6")
			tube.call(.06,.12,.7,2.03,.32,"e9d8a6")
			box.call(.2,.14,.05,.55,.75,.36,"e9c22c")
		"butcher": Workshop.butcher(root)
	Workshop.finish(root,id)
	Batch.store(id,root)
	return Batch.install(host,id,ghost)
