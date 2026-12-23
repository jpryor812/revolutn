extends RefCounted
const A=preload("res://scripts/town/town_art.gd")
const Timber="854729"
const Cream="ffedc1"
const Green="367751"

static func make(host:Node3D,id:String,ghost:Material) -> Array:
	var root:=Node3D.new()
	host.add_child(root)
	var box:=func(w,h,d,x,y,z,color):return A._box(root,Vector3(w,h,d),color,Vector3(x,y,z))
	var tube:=func(r,h,x,y,z,color):return A._tube(root,r,r,h,color,Vector3(x,y,z))
	match id:
		"warehouse","extension","depot","icehouse","ice_hold","vents","compost":
			var cold:=id in ["icehouse","ice_hold"]
			var roof:="4b97ad" if cold else "a94b36"
			box.call(1.95,.18,1.9,0,.09,0,Timber)
			for side in [-1,1]:
				box.call(.12,1.0 if id=="compost" else 2.,1.8,.87*side,1. if id!="compost" else .5,0,Timber)
			if id=="compost":
				for j in 5: box.call(1.7,.14,.11,0,.22+j*.18,.86,"bd8850")
				for j in 8: tube.call(.26,.3,j%4*.36-.54,1.+.09*sin(j),.45-j/4*.8,Green if j%2 else "724729")
			else:
				box.call(1.8,2.,.14,0,1.,-.85,Cream)
				for side in [-1,1]: box.call(1.21,.17,2.2,side*.54,2.21,0,roof).rotation.z=-side*.36
				box.call(1.9,.3,.15,0,1.85,.89,Cream)
				if id=="vents":
					for j in 7: box.call(1.6,.09,.16,0,.4+j*.18,.77,"82969b").rotation.x=.42
				else:
					for j in 6:
						box.call(.7,.44,.72,(j%2-.5)*.78,.42+j/2*.47,0,"abe1eb" if cold else "d99f4b")
						box.call(.72,.06,.74,(j%2-.5)*.78,.46+j/2*.47,0,Cream)
		"stand","rum","canoe","arms","bakery","chips":
			var tint={"bakery":"df8150","chips":"729036","stand":"e2a620","rum":"b84332","canoe":"348b80","arms":"474565"}[id]
			box.call(1.8,.9,1.3,0,.45,0,Timber)
			box.call(2.,.12,1.5,0,.94,0,Cream)
			for side in [-1,1]: box.call(.09,2.2,.09,side*.84,1.1,-.51,Timber)
			for i in 8: box.call(.25,.19,1.9,i*.25-.875,2.24,0,tint if i%2 else Cream).rotation.x=.14
			if id in ["bakery","chips"]:
				for i in 5:
					box.call(.28,.17 if id=="bakery" else .44,.35,i*.33-.65,1.13 if id=="bakery" else 1.27,0,"d7994a" if id=="bakery" else "f8c331")
				box.call(.23,1.,.24,.57,2.35,-.5,"803c2b")
			elif id=="canoe":
				box.call(1.65,.24,.42,0,1.13,0,Green)
				for d in [-1,1]: box.call(.4,.19,.42,.77*d,1.25,0,Green).rotation.z=d*.54
			elif id=="arms":
				for z in [-.29,.29]:
					box.call(1.46,.13,.15,0,1.14,z,"454437")
					box.call(.48,.2,.18,-.45,1.1,z,"ffc42c")
			else:
				for i in 5:
					tube.call(.11,.32,i*.3-.6,1.18,0,"f6c62c" if id=="stand" else "6a3118").rotation.z=1.33 if id=="stand" else 0.
					if id=="rum": tube.call(.05,.14,i*.3-.6,1.4,0,"80421a")
		"road":
			for i in 4:
				for j in 3: box.call(.49,.055,.65,-.75+i*.5,.028,-.66+j*.66,["bd9873","caa681","af916c"][(i+j)%3])
		"pitch","park":
			box.call(1.98,.06,1.98,0,.03,0,"65a747")
			if id=="pitch":
				for side in [-1,1]:
					box.call(.04,.02,1.84,side*.85,.07,0,Cream)
					box.call(1.75,.02,.04,0,.07,side*.9,Cream)
					for x in [-.32,.32]: box.call(.05,.4,.05,x,.24,side*.9,Cream)
					box.call(.7,.05,.05,0,.44,side*.9,Cream)
				box.call(1.72,.02,.04,0,.07,0,Cream)
				tube.call(.105,.15,.25,.14,.26,Cream)
			else:
				tube.call(.12,1.45,-.42,.75,-.25,Timber)
				for j in 3: tube.call(.63-.14*j,.55,-.42,1.47+.37*j,-.25,[Green,"589846","85b947"][j])
				for x in [-.4,.4]: box.call(.1,.4,.33,x,.24,.63,Timber)
				box.call(1.3,.09,.4,0,.48,.63,"e6a84c")
				box.call(1.3,.32,.08,0,.7,.45,Timber)
		"radio_post":
			for y in 5:
				var width:=.82-.13*y
				for side in [-1,1]:
					box.call(.08,1.15,.08,width*side*.5,.5+y,0,Cream if y%2 else "ba4225")
					var bar:Node3D=box.call(.055,1.1,.055,0,.5+y,0,"526065")
					bar.rotation.z=side*atan(width)
				box.call(width,.08,.1,0,y+.96,0,Timber)
			for y in [4.3,4.8,5.3]: box.call(1.35,.05,.07,0,y,0,"293947")
			tube.call(.045,1.,0,5.36,0,Cream)
			tube.call(.105,.17,0,5.9,0,"ff462d")
			box.call(.75,.68,.5,0,.34,.5,Green)
			for j in 4: box.call(.5,.05,.1,0,.16+j*.11,.76,Cream)
		"auto_peel","hand_peel":
			tube.call(.8,.34,0,.18,0,Timber)
			tube.call(.27,1.14,0,.84,0,Green)
			tube.call(.61,.55,0,1.43,0,"eeac29")
			for x in [-.2,.2]:
				var spout:Node3D=tube.call(.16,.86,x,1.54,-.54,Green)
				spout.rotation.x=PI/2
			if id=="auto_peel": tube.call(.17,.28,0,1.85,0,"de4428")
		"dairy":
			# A split-rail fence round the cow, with the gate at the front.
			for x in [-.94,0.,.94]:
				for z in [-.94,0.,.94]:
					if x!=0. or z==-.94: box.call(.1,.95,.1,x,.47,z,Timber)
			for y in [.4,.76]:
				box.call(1.9,.08,.05,0,y,-.94,"9a6b3f")
				for side in [-1,1]: box.call(.05,.08,1.9,side*.94,y,0,"9a6b3f")
				box.call(1.72,.07,.05,0,y,.94,Cream)
			box.call(1.75,.07,.05,0,.58,.95,Cream).rotation.z=.2
			box.call(.5,.2,.26,-.62,.11,-.7,Timber)
			box.call(.42,.1,.18,-.62,.2,-.7,"d8b13c")
			box.call(1.33,.72,.76,0,.91,0,Cream)
			for x in [-.44,.44]:
				for z in [-.27,.27]: box.call(.17,.67,.18,x,.34,z,"564339")
				box.call(.29,.39,.79,x,.96,0,"483932")
			box.call(.52,.62,.61,.67,1.23,0,Cream)
			box.call(.2,.28,.55,.95,1.1,0,"e79c81")
			for side in [-1,1]:
				box.call(.08,.08,.08,.92,1.35,side*.2,"382623")
				box.call(.2,.1,.28,.61,1.45,side*.35,Timber)
				tube.call(.055,.23,.65,1.58,side*.18,"f4d692")
		"well_house","purifier":
			tube.call(.85,.78,0,.39,0,"a18e76")
			tube.call(.69,.05,0,.8,0,"328aaa")
			for x in [-.72,.72]: box.call(.12,1.45,.13,x,1.22,0,Timber)
			box.call(1.88,.12,1.35,0,1.94,0,Green)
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
		"peeler":   # a hand-cranked peeling machine on a timber bench, with a crate hopper and a peel chute
			box.call(1.6,.12,1.1,0,.75,0,Timber)
			for x in [-.68,.68]:
				for z in [-.42,.42]: box.call(.1,.75,.1,x,.37,z,Timber)
			box.call(.9,.5,.7,-.15,1.06,0,"e9c22c")
			var hopper:Node3D=box.call(.7,.36,.6,-.15,1.5,0,"a36a32")
			hopper.rotation.z=.12
			tube.call(.3,.08,.55,1.12,.0,"526065").rotation.x=PI/2
			box.call(.08,.4,.08,.55,1.12,.32,"526065")
			var chute:Node3D=box.call(.5,.06,.36,.62,.86,0,Cream)
			chute.rotation.z=-.5
			box.call(.5,.3,.5,.85,.15,0,"c99a3c")
		_:
			var h:=1.1 if id=="coop" else 1.85
			box.call(1.55,h,1.31,0,h*.5,0,"e5af62" if id=="coop" else "c85a3c")
			for x in [-.68,.68]: box.call(.11,h,.12,x,h*.5,.67,Cream)
			box.call(.56,h*.82,.09,0,h*.41,.68,Timber)
			for side in [-1,1]:
				var roof:Node3D=box.call(1.02,.12,1.65,.45*side,h+.2,0,Green)
				roof.rotation.z=-side*.48
			if id=="coop":
				for x in [-.55,.55]:
					tube.call(.16,.24,x,.21,.87,Cream)
					tube.call(.08,.1,x,.36,.87,"cd3731")
	var parts:=root.get_children()
	if ghost:
		for part in parts: part.material_override=ghost
	return parts
