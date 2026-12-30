extends RefCounted
## Acting: named gestures layered over whatever frontier_rig.gd has posed. Use rig.play_gesture("wave").
##
## A gesture is a few keys. Every hand key is written for the RIGHT hand, in metres on the standing
## body (its right is -X, forward +Z, head centre about 1.70 up), and hangs from an anchor:
##   [time, anchor, where the fingertips meet, way the fingers point, way the palm faces, curl 0..1]
## Anchors: root, hip, chest, head, hat, prop. "L" keys are mirrored, so they are written the same way.
## A seventh number is the radius of a bar the hand closes round (hoe, rein, cane).
## Tracks "head", "chest": [time, euler]. "hip": [time, shift, pitch]. "hat", "prop", "bugle":
## [time, anchor, position, euler]. `loop` repeats between two times until stop_gesture().
const PROPS := {
	"hoe": "res://assets/models/props/hoe.glb", "crate": "res://assets/models/props/banana_crate.glb",
	"bunch": "res://assets/models/props/banana_bunch.glb", "sapling": "res://assets/models/props/sapling.glb",
	"cane": "res://assets/models/props/cane.glb"}

const DATA := {
	# ---- manners and moods
	"terms": {"len": 4.6, "girth": true,
		"R": [[.45,"chest",Vector3(-.029,1.52,.155),Vector3(.62,.72,.03),Vector3(.61,-.17,-.88),.28]],
		"L": [[.45,"chest",Vector3(.177,1.16,.212),Vector3(.96,.07,-.16),Vector3(.12,.72,-.76),.39]],
		"head": [[.2,Vector3.ZERO],[.72,Vector3(-.047,.05,.06)],[1.64,Vector3(.056,-.03,.05)],[2.5,Vector3.ZERO]]},
	"offer": {"len": 2.9,
		"R": [[.25,"chest",Vector3(-.365,1.426,.43),Vector3(-.31,.27,.85),Vector3(.48,.85,.18),.23],
			[.65,"chest",Vector3(-.48,1.515,.41),Vector3(-.57,.25,.68),Vector3(.45,.87,.24),.18],
			[1.15,"chest",Vector3(-.44,1.465,.40),Vector3(-.55,.27,.72),Vector3(.33,.95,.25),.14],
			[1.58,"chest",Vector3(-.21,1.33,.31),Vector3(.21,.34,.91),Vector3(.56,.67,-.30),.32],
			[2.11,"chest",Vector3(-.27,1.42,.41),Vector3(-.09,.33,.94),Vector3(.31,.93,-.30),.17],
			[2.6,"chest",Vector3(-.28,1.25,.32),Vector3(.15,.16,.98),Vector3(.45,.87,-.23),.42]],
		"head": [[0.,Vector3.ZERO],[.58,Vector3(-.045,.04,.045)],[1.43,Vector3(.045,-.05,-.03)],[2.12,Vector3(-.05,.03,.03)],[2.7,Vector3.ZERO]]},
	"welcome": {"len": 1.8, "wiggle": Vector3(.048,.01,.02), "rate": 1.55,
		"R": [[.35,"chest",Vector3(-.34,1.77,.16),Vector3(-.12,.98,.14),Vector3(.10,-.18,1),.11]],
		"head": [[0,Vector3.ZERO],[.5,Vector3(.05,.0,.06)],[1.5,Vector3.ZERO]]},
	"pledge": {"len": 2.35,
		"R": [[.4,"chest",Vector3(.04,1.43,.21),Vector3(.88,.43,-.03),Vector3(.13,-.17,-.93),.14]],
		"chest": [[0,Vector3.ZERO],[.57,Vector3(.075,-.04,0)],[1.6,Vector3.ZERO]]},
	"hat_tip": {"len": 2.1, "mood": "pleased",
		"hat": [[.40,"head",Vector3.ZERO,Vector3.ZERO],[.80,"head",Vector3(-.035,.145,.05),Vector3(.30,0,.16)],[1.30,"head",Vector3(-.035,.150,.05),Vector3(.34,0,.16)],[1.70,"head",Vector3.ZERO,Vector3.ZERO]],
		"R": [[.40,"hat",Vector3(-.172,1.812,.080),Vector3(.45,.35,.80),Vector3(.95,-.1,-.45),.50]],
		"head": [[.40,Vector3.ZERO],[.90,Vector3(.24,-.10,.04)],[1.30,Vector3(.24,-.10,.04)],[1.75,Vector3.ZERO]], "chest": [[.4,Vector3.ZERO],[.9,Vector3(.10,0,0)],[1.3,Vector3(.10,0,0)],[1.75,Vector3.ZERO]]},
	"twirl": {"len": 2.7, "mood": "pleased", "wiggle": Vector3(.013,.013,.006), "rate": 2.1,
		"R": [[.40,"head",Vector3(-.172,1.635,.112),Vector3(.50,.55,.55),Vector3(.75,-.15,-.50),.60]],
		"head": [[.1,Vector3.ZERO],[.55,Vector3(-.05,-.14,.11)],[2.2,Vector3(-.05,-.10,.11)],[2.6,Vector3.ZERO]]},
	"bow": {"len": 3.3, "mood": "pleased",
		"hat": [[.35,"head",Vector3.ZERO,Vector3.ZERO],[.80,"chest",Vector3(-.40,-.16,.26),Vector3(.2,0,.8)],[1.40,"chest",Vector3(-.56,-.62,.18),Vector3(.2,.3,1.7)],[2.05,"chest",Vector3(-.50,-.60,.26),Vector3(.2,.3,1.6)],[2.75,"head",Vector3.ZERO,Vector3.ZERO]],
		"R": [[.35,"hat",Vector3(-.172,1.812,.080),Vector3(.45,.35,.80),Vector3(.95,-.1,-.45),.50]],
		"L": [[.8,"hip",Vector3(-.02,1.06,-.175),Vector3(.95,.15,.1),Vector3(0,0,-1),.35],[2.4,"hip",Vector3(-.02,1.06,-.175),Vector3(.95,.15,.1),Vector3(0,0,-1),.35]],
		"chest": [[.6,Vector3.ZERO],[1.35,Vector3(.62,.10,0)],[2.0,Vector3(.62,.10,0)],[2.7,Vector3.ZERO]], "head": [[.6,Vector3.ZERO],[1.35,Vector3(.30,0,0)],[2.0,Vector3(.30,0,0)],[2.7,Vector3.ZERO]],
		"hip": [[.6,Vector3.ZERO,0.],[1.35,Vector3(0,-.055,-.10),.22],[2.0,Vector3(0,-.055,-.10),.22],[2.7,Vector3.ZERO,0.]]},
	"pocket": {"len": 3.0, "mood": "calm",
		"R": [[.35,"hip",Vector3(-.150,.965,.115),Vector3(.25,-.95,.10),Vector3(.55,0,-.8),.35],[.95,"hip",Vector3(-.145,.930,.112),Vector3(.25,-.95,.10),Vector3(.55,0,-.8),.45],[1.45,"chest",Vector3(-.10,1.27,.335),Vector3(.35,.25,.90),Vector3(.1,1,-.1),.42],[2.5,"chest",Vector3(-.10,1.27,.335),Vector3(.35,.25,.90),Vector3(.1,1,-.1),.42]],
		"head": [[.3,Vector3.ZERO],[.8,Vector3(.22,-.10,0)],[1.6,Vector3(.28,-.05,.05)],[2.4,Vector3(.28,-.05,.05)],[2.8,Vector3.ZERO]]},
	"hip": {"len": 4.5, "loop": [.5,4.0],
		"R": [[.4,"hip",Vector3(-.165,1.035,.095),Vector3(.50,-.40,.75),Vector3(.80,.0,-.55),.30]], "chest": [[.0,Vector3.ZERO],[.6,Vector3(-.05,.10,.03)],[3.9,Vector3(-.05,.10,.03)],[4.4,Vector3.ZERO]]},
	"bugle": {"len": 4.0, "mood": "effort",
		"bugle": [[.45,"hip",Vector3.ZERO,Vector3.ZERO],[.95,"head",Vector3(0,1.478,.300),Vector3(-.28,0,0)],[3.0,"head",Vector3(0,1.478,.300),Vector3(-.34,0,0)],[3.6,"hip",Vector3.ZERO,Vector3.ZERO]],
		"R": [[.45,"bugle",Vector3(0,-.030,.010),Vector3(.2,.1,.98),Vector3(.98,0,-.2),.9,.010]],
		"head": [[.5,Vector3.ZERO],[1.0,Vector3(-.16,0,0)],[3.0,Vector3(-.20,0,0)],[3.5,Vector3.ZERO]], "chest": [[.5,Vector3.ZERO],[1.0,Vector3(-.12,0,0)],[3.0,Vector3(-.15,0,0)],[3.5,Vector3.ZERO]]},
	"salute": {"len": 1.9, "mood": "stern", "loop": [.45,1.4],
		"R": [[.35,"head",Vector3(-.118,1.768,.105),Vector3(.70,.62,.30),Vector3(.30,-.62,-.65),.06]], "chest": [[0,Vector3.ZERO],[.4,Vector3(-.07,0,0)],[1.4,Vector3(-.07,0,0)],[1.8,Vector3.ZERO]]},
	"point": {"len": 1.9, "point": true, "loop": [.5,1.4],
		"R": [[.10,"chest",Vector3(-.25,1.40,.42),Vector3(.1,.3,.95),Vector3(.75,-.65,0),1.],[.38,"chest",Vector3(-.17,1.47,.66),Vector3(0,.02,1),Vector3(.75,-.65,0),1.],[1.5,"chest",Vector3(-.17,1.47,.66),Vector3(0,.02,1),Vector3(.75,-.65,0),1.]], "chest": [[0,Vector3.ZERO],[.4,Vector3(.05,.14,0)],[1.4,Vector3(.05,.14,0)],[1.8,Vector3.ZERO]]},
	"wave": {"len": 2.4, "mood": "pleased", "wiggle": Vector3(.095,-.01,0), "rate": 2.0,
		"R": [[.35,"chest",Vector3(-.345,1.865,.17),Vector3(-.05,1,.10),Vector3(.12,0,1),.10]], "head": [[0,Vector3.ZERO],[.4,Vector3(0,0,.10)],[2.0,Vector3(0,0,.10)],[2.3,Vector3.ZERO]]},
	"talk": {"len": 5.2, "mood": "talking", "loop": [.4,4.8],
		"R": [[.4,"chest",Vector3(-.16,1.22,.36),Vector3(.25,.25,.95),Vector3(.45,.9,0),.25],[1.2,"chest",Vector3(-.25,1.35,.40),Vector3(-.20,.35,.90),Vector3(.2,.95,-.2),.10],[2.0,"chest",Vector3(-.10,1.28,.36),Vector3(.45,.25,.85),Vector3(.5,.2,-.8),.55],[2.9,"chest",Vector3(-.12,1.18,.34),Vector3(.35,.0,.95),Vector3(.6,.8,0),.35],[3.8,"chest",Vector3(-.30,1.30,.36),Vector3(-.35,.25,.90),Vector3(.1,1,0),.08],[4.8,"chest",Vector3(-.16,1.22,.36),Vector3(.25,.25,.95),Vector3(.45,.9,0),.25]],
		"L": [[.4,"chest",Vector3(-.14,1.14,.32),Vector3(.35,.10,.95),Vector3(.5,.85,0),.40],[1.7,"chest",Vector3(-.16,1.20,.34),Vector3(.30,.25,.95),Vector3(.4,.9,0),.30],[2.6,"chest",Vector3(-.28,1.30,.38),Vector3(-.25,.35,.9),Vector3(.2,.95,-.2),.10],[3.8,"chest",Vector3(-.28,1.28,.36),Vector3(-.35,.25,.90),Vector3(.1,1,0),.08],[4.8,"chest",Vector3(-.14,1.14,.32),Vector3(.35,.10,.95),Vector3(.5,.85,0),.40]],
		"head": [[.4,Vector3.ZERO],[1.3,Vector3(-.05,.08,.06)],[2.2,Vector3(.10,-.06,-.03)],[3.2,Vector3(.02,.02,.0)],[3.9,Vector3(-.06,0,.10)],[4.8,Vector3.ZERO]]},
	"fold_arms": {"len": 6.0, "loop": [.6,5.4], "girth": true,
		"R": [[.45,"chest",Vector3(.105,1.275,.185),Vector3(.95,.22,.05),Vector3(.10,-.1,-1),.25]],
		"L": [[.45,"chest",Vector3(.085,1.225,.225),Vector3(.96,.10,-.10),Vector3(.10,.1,-1),.45]], "chest": [[0,Vector3.ZERO],[.6,Vector3(-.06,0,0)],[5.4,Vector3(-.06,0,0)],[5.9,Vector3.ZERO]]},
	"shrug": {"len": 1.8, "mood": "talking",
		"R": [[.38,"chest",Vector3(-.40,1.25,.30),Vector3(-.55,.15,.80),Vector3(-.1,1,.1),.10],[1.2,"chest",Vector3(-.41,1.28,.30),Vector3(-.55,.20,.80),Vector3(-.1,1,.1),.06]], "L": [[.38,"chest",Vector3(-.40,1.25,.30),Vector3(-.55,.15,.80),Vector3(-.1,1,.1),.10],[1.2,"chest",Vector3(-.41,1.28,.30),Vector3(-.55,.20,.80),Vector3(-.1,1,.1),.06]],
		"head": [[0,Vector3.ZERO],[.4,Vector3(-.04,0,.17)],[1.2,Vector3(-.04,0,.17)],[1.7,Vector3.ZERO]], "chest": [[0,Vector3.ZERO],[.4,Vector3(-.06,0,0)],[1.2,Vector3(-.06,0,0)],[1.7,Vector3.ZERO]]},
	"count_coins": {"len": 4.2, "coins": true, "loop": [.5,3.7], "tap": true,
		"L": [[.4,"chest",Vector3(-.015,1.19,.345),Vector3(.55,.10,.80),Vector3(0,1,0),.28]], "R": [[.4,"chest",Vector3(-.005,1.262,.345),Vector3(.45,-.62,.60),Vector3(.45,-.45,-.75),.62]],
		"head": [[0,Vector3.ZERO],[.5,Vector3(.32,0,0)],[3.6,Vector3(.32,0,0)],[4.1,Vector3.ZERO]]},
	"wipe_brow": {"len": 2.4, "mood": "effort",
		"R": [[.40,"head",Vector3(-.085,1.755,.150),Vector3(.85,.25,.15),Vector3(.0,.15,1),.35],[1.35,"head",Vector3(.085,1.760,.145),Vector3(.90,.10,-.10),Vector3(.0,.15,1),.35],[1.75,"chest",Vector3(-.42,1.20,.25),Vector3(-.3,-.75,.5),Vector3(.8,0,-.4),.05]],
		"head": [[0,Vector3.ZERO],[.5,Vector3(-.12,-.10,0)],[1.4,Vector3(-.10,.14,0)],[2.0,Vector3.ZERO]]},
	"cheer": {"len": 2.4, "mood": "laugh", "wiggle": Vector3(.02,.075,0), "rate": 2.6, "loop": [.4,2.0], "hop": .030,
		"R": [[.3,"chest",Vector3(-.28,1.99,.10),Vector3(.05,1,.05),Vector3(.5,0,.85),1.]], "L": [[.3,"chest",Vector3(-.28,1.99,.10),Vector3(.05,1,.05),Vector3(.5,0,.85),1.]],
		"head": [[0,Vector3.ZERO],[.3,Vector3(-.18,0,0)],[2.0,Vector3(-.18,0,0)],[2.3,Vector3.ZERO]]},
	"laugh": {"len": 3.0, "mood": "laugh", "loop": [.5,2.5], "shake": .035, "girth": true,
		"R": [[.4,"chest",Vector3(-.045,1.165,.170),Vector3(.85,-.10,.20),Vector3(.15,0,-1),.20]], "L": [[.4,"chest",Vector3(-.045,1.105,.175),Vector3(.85,-.10,.20),Vector3(.15,0,-1),.20]],
		"head": [[0,Vector3.ZERO],[.5,Vector3(-.24,0,.04)],[2.5,Vector3(-.20,0,.04)],[2.9,Vector3.ZERO]], "chest": [[0,Vector3.ZERO],[.5,Vector3(-.14,0,0)],[2.5,Vector3(-.12,0,0)],[2.9,Vector3.ZERO]]},
	"bell": {"len": 2.0, "wiggle": Vector3(0,.04,0), "rate": 1.6, "R": [[.35,"chest",Vector3(-.16,1.62,.42),Vector3(.1,.55,.8),Vector3(.9,0,-.4),.8]]},
	# ---- work
	"hoe": {"len": 1.5, "loop": [0.,1.5], "tool": "hoe", "mood": "effort",
		"prop": [[0.,"root",Vector3(-.02,1.18,.30),Vector3(-1.55,0,0)],[.45,"root",Vector3(-.02,1.36,.26),Vector3(-1.95,0,0)],[.75,"root",Vector3(-.02,.93,.40),Vector3(-.62,0,0)],[1.0,"root",Vector3(-.02,.98,.30),Vector3(-.58,0,0)],[1.5,"root",Vector3(-.02,1.18,.30),Vector3(-1.55,0,0)]],
		"R": [[0.,"prop",Vector3(0,.06,0),Vector3(.25,0,.97),Vector3(.97,0,-.25),1.,.015]], "L": [[0.,"prop",Vector3(0,-.40,0),Vector3(.25,0,.97),Vector3(.97,0,-.25),1.,.015]],
		"chest": [[0.,Vector3(.20,0,0)],[.45,Vector3(.02,0,0)],[.75,Vector3(.55,0,0)],[1.0,Vector3(.50,0,0)],[1.5,Vector3(.20,0,0)]], "hip": [[0.,Vector3(0,-.04,-.03),.10],[.45,Vector3(0,-.02,0.),.0],[.75,Vector3(0,-.11,-.10),.22],[1.0,Vector3(0,-.10,-.10),.20],[1.5,Vector3(0,-.04,-.03),.10]], "head": [[0.,Vector3(.25,0,0)]]},
	"plant": {"len": 2.6, "loop": [0.,2.6], "tool": "sapling",
		"prop": [[0.,"root",Vector3(0,.42,.46),Vector3.ZERO],[.6,"root",Vector3(0,.05,.50),Vector3.ZERO],[2.2,"root",Vector3(0,.05,.50),Vector3.ZERO],[2.25,"root",Vector3(0,-.40,.50),Vector3.ZERO],[2.3,"root",Vector3(0,.30,.40),Vector3.ZERO],[2.6,"root",Vector3(0,.42,.46),Vector3.ZERO]],
		"R": [[0.,"root",Vector3(-.055,.44,.47),Vector3(.35,-.55,.75),Vector3(.95,0,-.3),.40],[.6,"root",Vector3(-.060,.11,.50),Vector3(.35,-.75,.55),Vector3(.95,0,-.3),.35],[1.0,"root",Vector3(-.13,.17,.50),Vector3(.15,-.45,.85),Vector3(.2,-.95,-.2),.05],[1.3,"root",Vector3(-.12,.065,.50),Vector3(.15,-.45,.85),Vector3(.2,-.95,-.2),.05],[1.6,"root",Vector3(-.13,.17,.50),Vector3(.15,-.45,.85),Vector3(.2,-.95,-.2),.05],[1.9,"root",Vector3(-.12,.065,.50),Vector3(.15,-.45,.85),Vector3(.2,-.95,-.2),.05],[2.6,"root",Vector3(-.055,.44,.47),Vector3(.35,-.55,.75),Vector3(.95,0,-.3),.40]],
		"L": [[0.,"root",Vector3(-.055,.40,.47),Vector3(.35,-.55,.75),Vector3(.95,0,-.3),.40],[.6,"root",Vector3(-.060,.11,.50),Vector3(.35,-.75,.55),Vector3(.95,0,-.3),.35],[1.0,"root",Vector3(-.13,.10,.50),Vector3(.15,-.45,.85),Vector3(.2,-.95,-.2),.05],[1.3,"root",Vector3(-.12,.17,.50),Vector3(.15,-.45,.85),Vector3(.2,-.95,-.2),.05],[1.6,"root",Vector3(-.13,.065,.50),Vector3(.15,-.45,.85),Vector3(.2,-.95,-.2),.05],[1.9,"root",Vector3(-.12,.17,.50),Vector3(.15,-.45,.85),Vector3(.2,-.95,-.2),.05],[2.6,"root",Vector3(-.055,.40,.47),Vector3(.35,-.55,.75),Vector3(.95,0,-.3),.40]],
		"hip": [[0.,Vector3(0,-.50,-.16),.30]], "chest": [[0.,Vector3(.55,0,0)],[.6,Vector3(.78,0,0)],[2.0,Vector3(.78,0,0)],[2.6,Vector3(.55,0,0)]], "head": [[0.,Vector3(.35,0,0)]], "kneel": true},
	"pick": {"len": 2.6, "loop": [0.,2.6], "tool": "bunch",
		"prop": [[0.,"root",Vector3(0,2.16,.40),Vector3.ZERO],[1.15,"root",Vector3(0,2.16,.40),Vector3.ZERO],[1.65,"root",Vector3(.02,1.66,.36),Vector3(.1,0,.05)],[2.2,"root",Vector3(.02,1.62,.34),Vector3(.1,0,.05)],[2.6,"root",Vector3(0,2.16,.40),Vector3.ZERO]],
		"R": [[0.,"root",Vector3(-.06,1.98,.40),Vector3(.35,.60,.70),Vector3(.95,0,-.3),.45],[.35,"root",Vector3(-.02,2.10,.42),Vector3(.45,.65,.60),Vector3(.9,0,-.4),.85],[.7,"root",Vector3(-.10,2.05,.40),Vector3(.45,.65,.60),Vector3(.9,0,-.4),.85],[1.1,"root",Vector3(-.02,2.10,.42),Vector3(.45,.65,.60),Vector3(.9,0,-.4),.85],[1.65,"prop",Vector3(-.02,-.02,0),Vector3(.45,.1,.85),Vector3(.9,0,-.4),.95],[2.2,"prop",Vector3(-.02,-.02,0),Vector3(.45,.1,.85),Vector3(.9,0,-.4),.95],[2.6,"root",Vector3(-.06,1.98,.40),Vector3(.35,.60,.70),Vector3(.95,0,-.3),.45]],
		"L": [[0.,"prop",Vector3(-.08,-.52,.02),Vector3(.45,.25,.85),Vector3(.45,.85,-.2),.35]],
		"head": [[0.,Vector3(-.42,0,0)],[1.1,Vector3(-.42,0,0)],[1.8,Vector3(.15,0,0)],[2.2,Vector3(.15,0,0)],[2.6,Vector3(-.42,0,0)]], "chest": [[0.,Vector3(-.12,0,0)],[1.1,Vector3(-.12,0,0)],[1.7,Vector3(.10,0,0)],[2.2,Vector3(.10,0,0)],[2.6,Vector3(-.12,0,0)]], "hip": [[0.,Vector3(0,.0,.02),0.]]},
	"carry_resident": {"len": 2., "loop": [.55,2.], "walk": true, "mood":"effort",
		"R": [[0.,"chest",Vector3(-.33,1.02,.47),Vector3(.24,.14,.89),Vector3(.84,.55,-.05),.58]],
		"L": [[0.,"chest",Vector3(-.33,1.02,.47),Vector3(.24,.14,.89),Vector3(.84,.55,-.05),.58]],
		"chest": [[0.,Vector3(.47,0.,0.)],[.55,Vector3(-.105,0.,0.)]],
		"hip": [[0.,Vector3(0,-.42,-.12),.22],[.55,Vector3(0,-.03,.015),.0]]},
	"carry_crate": {"len": 2.0, "loop": [0.,2.0], "tool": "crate", "girth": true, "walk": true,
		"prop": [[0.,"chest",Vector3(0,1.165,.375),Vector3(-.05,0,0)]],
		"R": [[0.,"prop",Vector3(-.262,-.130,.050),Vector3(.25,.0,.95),Vector3(.75,.65,0),.55]], "L": [[0.,"prop",Vector3(-.262,-.130,.050),Vector3(.25,.0,.95),Vector3(.75,.65,0),.55]],
		"chest": [[0.,Vector3(-.13,0,0)]], "hip": [[0.,Vector3(0,-.02,.02),0.]]},
	"load_cart": {"len": 2.8, "loop": [0.,2.8], "tool": "crate", "girth": true,
		"prop": [[0.,"root",Vector3(0,.42,.50),Vector3.ZERO],[.6,"root",Vector3(0,1.10,.42),Vector3(-.08,0,0)],[1.1,"root",Vector3(0,1.42,.56),Vector3(.05,0,0)],[1.5,"root",Vector3(0,1.36,.60),Vector3.ZERO],[1.9,"root",Vector3(0,1.36,.60),Vector3.ZERO],[1.92,"root",Vector3(0,-1.2,.50),Vector3.ZERO],[2.3,"root",Vector3(0,-1.2,.50),Vector3.ZERO],[2.32,"root",Vector3(0,.42,.50),Vector3.ZERO]],
		"R": [[0.,"root",Vector3(-.262,.30,.55),Vector3(.25,.0,.95),Vector3(.75,.65,0),.55],[.6,"root",Vector3(-.262,.98,.47),Vector3(.25,.0,.95),Vector3(.75,.65,0),.55],[1.1,"root",Vector3(-.262,1.30,.58),Vector3(.25,.1,.95),Vector3(.75,.65,0),.55],[1.5,"root",Vector3(-.262,1.25,.62),Vector3(.25,.1,.95),Vector3(.75,.65,0),.55],[2.0,"root",Vector3(-.30,1.15,.42),Vector3(.1,-.2,.95),Vector3(.9,.3,0),.25],[2.8,"root",Vector3(-.262,.30,.55),Vector3(.25,.0,.95),Vector3(.75,.65,0),.55]],
		"L": [[0.,"root",Vector3(-.262,.30,.55),Vector3(.25,.0,.95),Vector3(.75,.65,0),.55],[.6,"root",Vector3(-.262,.98,.47),Vector3(.25,.0,.95),Vector3(.75,.65,0),.55],[1.1,"root",Vector3(-.262,1.30,.58),Vector3(.25,.1,.95),Vector3(.75,.65,0),.55],[1.5,"root",Vector3(-.262,1.25,.62),Vector3(.25,.1,.95),Vector3(.75,.65,0),.55],[2.0,"root",Vector3(-.30,1.15,.42),Vector3(.1,-.2,.95),Vector3(.9,.3,0),.25],[2.8,"root",Vector3(-.262,.30,.55),Vector3(.25,.0,.95),Vector3(.75,.65,0),.55]],
		"hip": [[0.,Vector3(0,-.36,-.14),.25],[.6,Vector3(0,-.02,0),.0],[1.1,Vector3(0,0,.02),.0],[2.0,Vector3.ZERO,0.],[2.8,Vector3(0,-.36,-.14),.25]], "chest": [[0.,Vector3(.55,0,0)],[.6,Vector3(-.08,0,0)],[1.1,Vector3(-.02,0,0)],[1.5,Vector3(.14,0,0)],[2.0,Vector3.ZERO],[2.8,Vector3(.55,0,0)]]},
	"ride": {"len": 2.2, "loop": [0.,2.2], "sit": true, "rider":true, "wiggle": Vector3(0,.012,.02), "rate": .9,
		"R": [[0.,"chest",Vector3(-.13,1.14,.40),Vector3(.3,.10,.95),Vector3(.92,-.2,-.3),1.,.008]], "L": [[0.,"chest",Vector3(-.13,1.14,.40),Vector3(.3,.10,.95),Vector3(.92,-.2,-.3),1.,.008]],
		"hip": [[0.,Vector3(0,-.43,-.10),-.10]], "chest": [[0.,Vector3(.06,0,0)]]},
	"drive": {"len": 2.2, "loop": [0.,2.2], "sit": true, "wiggle": Vector3(0,.012,.02), "rate": .9,
		"R": [[0.,"chest",Vector3(-.13,1.14,.40),Vector3(.3,.10,.95),Vector3(.92,-.2,-.3),1.,.008]], "L": [[0.,"chest",Vector3(-.13,1.14,.40),Vector3(.3,.10,.95),Vector3(.92,-.2,-.3),1.,.008]],
		"hip": [[0.,Vector3(0,-.43,-.10),-.10]], "chest": [[0.,Vector3(.06,0,0)]]},
	"sit": {"len": 2.2, "loop": [0.,2.2], "sit": true,
		"R": [[0.,"hip",Vector3(-.12,.90,.36),Vector3(.3,-.3,.9),Vector3(.1,-1,0),.25]], "L": [[0.,"hip",Vector3(-.12,.90,.36),Vector3(.3,-.3,.9),Vector3(.1,-1,0),.25]], "hip": [[0.,Vector3(0,-.43,-.10),-.10]]},
}

## What each body does with itself when nothing is going on. Weight: hip it rests on (-1 right). Out: how far
## the free foot turns out. Hang: where the empty hands rest. Lift: chest up. Often: seconds between idles.
const PEOPLE := {
	"player": {"weight": 1., "out": .62, "step": .10, "lift": -.075, "often": 7., "idles": ["twirl","pocket","hip","twirl"]},
	"officer": {"weight": -1., "out": .45, "step": .07, "lift": -.10, "often": 6., "idles": ["hip","twirl","laugh","point"]},
	"soldier_a": {"weight": .7, "out": .40, "step": .04, "lift": -.04, "often": 8., "idles": ["wipe_brow","twirl","laugh"]},
	"soldier_b": {"weight": -.8, "out": .30, "step": .10, "lift": .07, "often": 7., "idles": ["wipe_brow","shrug","salute"]},
	"soldier_c": {"weight": .4, "out": .50, "step": .02, "lift": -.08, "often": 9., "idles": ["twirl","hip","wipe_brow"]},
	"villager_a": {"hang": [Vector3(-.02,.03,.06),Vector3(-.06,.12,.12)], "weight": 1., "out": .45, "step": .08, "lift": -.04, "often": 5., "idles": ["hip","talk","wave"]},
	"villager_b": {"hang": [Vector3(.05,.13,.10),Vector3(-.05,.13,.10)], "weight": -.6, "out": .40, "step": .05, "lift": -.03, "often": 6., "idles": ["fold_arms","wipe_brow","hip"]},
	"villager_c": {"hang": [Vector3(-.07,.03,-.07),Vector3(.04,.02,.05)], "weight": -1., "out": .50, "step": .12, "lift": .05, "often": 5., "idles": ["shrug","talk","wave"]},
	"villager_d": {"hang": [Vector3(.17,.17,.16),Vector3(-.15,.18,.17)], "weight": .8, "out": .40, "step": .06, "lift": -.05, "often": 5., "idles": ["hip","count_coins","laugh"]},
	"elder": {"hang": [Vector3(.21,.10,.17),Vector3(-.20,.11,.18)], "weight": .3, "out": .25, "step": .02, "lift": -.06, "often": 7., "idles": ["fold_arms","talk","hip"]}}

var name := ""
var g: Dictionary
var t := 0.
var w := 0.                 # how much of the gesture shows, 0..1
var hold := false
var leaving := false
var tool: Node3D
var beat := 0.

static func has(which: String) -> bool: return DATA.has(which)

func _init(rig: Node3D, which: String, keep: bool) -> void:
	name = which; g = DATA[which]; hold = keep
	if g.has("tool") and ResourceLoader.exists(PROPS[g.tool]):
		tool = load(PROPS[g.tool]).instantiate(); rig.sk.add_child(tool); tool.visible = false

func stop() -> void: leaving = true

func drop() -> void:
	if is_instance_valid(tool): tool.queue_free()

## Poses the body. Returns false when it is over.
func apply(rig: Node3D, dt: float) -> bool:
	t += dt; beat += dt
	var end: float = g.len
	if hold and g.has("loop"):
		if t > g.loop[1]: t = g.loop[0]+fmod(t-g.loop[0], g.loop[1]-g.loop[0])
	elif t > end-.28: leaving = true
	w = move_toward(w, 0. if leaving else 1., dt*(3.6 if leaving else 4.0))
	if leaving and w <= 0.: return false
	var k := smoothstep(0., 1., w)
	var pose: Array[Transform3D] = rig.pose
	var bind: PackedVector3Array = rig.bind
	var chest0 := pose[1]
	var feet := [pose[5], pose[12]]
	var knees := [pose[4].origin-pose[3].origin, pose[11].origin-pose[10].origin]
	var swap: bool = rig.gun != null and rig.gun.visible and not g.has("L") and not name in ["salute","bugle"]      # the gun hand is busy: use the other
	var away: bool = rig.gun != null and (g.has("L") or name in ["salute","bugle"])
	var m := -1. if swap else 1.
	if g.has("hip"):
		var h := _keys3(g.hip, t)
		pose[0].origin += h[0]*k; pose[0].basis = Basis(Vector3.RIGHT, h[1]*k)*pose[0].basis
	if g.has("hop"): pose[0].origin.y += absf(sin(beat*8.2))*float(g.hop)*k
	var bow := _euler("chest"); var nod := _euler("head")
	bow.y *= m; bow.z *= m; nod.y *= m; nod.z *= m
	if g.has("shake"): bow.x += sin(beat*23.)*float(g.shake)*.5; nod.x += sin(beat*23.+.6)*float(g.shake)
	pose[1] = Transform3D(Basis.from_euler(bow*k)*pose[1].basis, rig._joint(1))
	pose[2] = Transform3D(Basis.from_euler((nod+bow*.45)*k)*pose[2].basis, rig._joint(2))
	pose[17].origin = rig._joint(17)
	for j in 2:
		var i := 3+7*j
		var side := float(j*2-1)
		if g.has("hip"):
			var foot: Transform3D = feet[j]
			var pole: Vector3 = knees[j]+Vector3(side*.10, 0, .3)*k
			if g.has("rider"):
				foot = foot.interpolate_with(Transform3D(Basis.IDENTITY,Vector3(side*.40,-.08,.12)), k)
				pole = pole.lerp(Vector3(side*.49,.5,.64), k)
			elif g.has("sit"):
				foot = foot.interpolate_with(Transform3D(Basis(Vector3.RIGHT, -.10), Vector3(side*.135, .20, .42)), k); pole = pole.lerp(Vector3(side*.25, .6, 1.), k)
			if g.has("kneel"):
				# One knee down; in a skirt, both.
				var up: bool = j == 1 and not rig.sk.has_meta("skirt")
				foot = foot.interpolate_with(Transform3D(Basis.IDENTITY if up else Basis(Vector3.RIGHT, 1.0), Vector3(side*.16, .10 if up else .13, .22 if up else -.42)), k); pole = pole.lerp(Vector3(side*(.35 if up else .12), .1 if up else -.5, 1.), k)
			rig._solve(i, foot.origin, pole, foot.basis)
		pose[i+6].origin = rig._joint(i+6)
	# Everything the arms were holding comes along with the chest.
	var carry: Transform3D = pose[1]*chest0.affine_inverse()
	if rig.gun:
		rig.gun.transform = carry*rig.gun.transform
		if away: rig.gun.visible = rig.gun.visible and k < .25
	var size: float = rig.fist
	if g.has("prop") and is_instance_valid(tool):
		tool.transform = _where(g.prop, rig, size); tool.visible = k > .35
	if g.has("hat"):
		var rest: Transform3D = pose[2]*Transform3D(Basis.IDENTITY, bind[rig._extra["Hat"]]-bind[2]) if rig._extra.has("Hat") else pose[2]
		rig.hat_at = rest.interpolate_with(_hat(g.hat, rig, m), k)
		if k <= .02: rig.hat_at = null
	if g.has("bugle") and rig._extra.has("Bugle"):
		var slung: Transform3D = pose[0]*Transform3D(Basis.IDENTITY, bind[rig._extra.Bugle]-bind[0])
		rig.bugle_at = slung.interpolate_with(_horn(g.bugle, rig, slung), k)
	for j in 2:
		var i := 6+7*j
		var side := float(j*2-1)
		var was: Transform3D = carry*pose[i+2]
		var pole: Vector3 = carry.basis*(pose[i+1].origin-pose[i].origin)
		var key := ("R" if (j == 0) != swap else "L")
		if g.has(key):
			var out := _hand(g[key], rig, side, size, m)
			var target: Transform3D = out[0]
			var reach: float = k
			was = Transform3D(was.basis.orthonormalized().slerp(target.basis, reach), was.origin.lerp(target.origin, reach))
			was.origin += Vector3(side*.05, .0, .07)*sin(reach*PI)*(1. if not leaving else .6)           # swing out round the body, not through it
			pole = pole.lerp(Vector3(side*.75, -.65, -.30), reach)
			if name in ["salute","wave","twirl","hat_tip","wipe_brow","cheer"]: pole = pole.lerp(Vector3(side, -.35, .10), reach)
			elif name=="offer": pole = pole.lerp(Vector3(side*.08,-1.,-.56), reach)
			elif name=="welcome": pole = pole.lerp(Vector3(side*.22,-1.,.09), reach)
			rig._solve(i, was.origin, pole, was.basis)
			var curl: float = out[1]
			if out[2] > 0.: rig.close_hand(j, was.basis, lerpf(.3, 1., reach), lerpf(.3, 1., reach))
			elif g.has("point"): rig.fingers_pose(j, was.basis, lerpf(.3, 1.15, reach), 0.); rig.straight(j, was.basis, reach)
			else: rig.fingers_pose(j, was.basis, lerpf(.3, curl, reach), 0.)
		elif k > 0.:
			rig._solve(i, was.origin, pole, was.basis)
			rig.refinger(j)
	return true

func _seg(keys: Array, at: float) -> Array:
	var i := 0
	while i < keys.size()-1 and at >= keys[i+1][0]: i += 1
	var n := mini(i+1, keys.size()-1)
	var f := 0. if n == i or at < keys[i][0] else smoothstep(0., 1., (at-keys[i][0])/maxf(.001, keys[n][0]-keys[i][0]))
	return [keys[i], keys[n], f]

func _euler(track: String) -> Vector3:
	if not g.has(track): return Vector3.ZERO
	var s := _seg(g[track], t)
	return s[0][1].lerp(s[1][1], s[2])

func _keys3(keys: Array, at: float) -> Array:
	var s := _seg(keys, at)
	return [s[0][1].lerp(s[1][1], s[2]), lerpf(s[0][2], s[1][2], s[2])]

func _anchor(which: String, rig: Node3D) -> Transform3D:
	match which:
		"hip": return rig.pose[0]*Transform3D(Basis.IDENTITY, -rig.bind[0])
		"chest": return rig.pose[1]*Transform3D(Basis.IDENTITY, -rig.bind[1])
		"head": return rig.pose[2]*Transform3D(Basis.IDENTITY, -rig.bind[2])
		"hat": return (rig.hat_at if rig.hat_at != null else rig.pose[2])*Transform3D(Basis.IDENTITY, -rig.bind[rig._extra.get("Hat", 2)])
		"prop": return tool.transform if is_instance_valid(tool) else rig.pose[1]
		"bugle": return rig.bugle_at if rig.bugle_at != null else rig.pose[0]
	return Transform3D.IDENTITY

func _where(keys: Array, rig: Node3D, _size: float) -> Transform3D:
	var s := _seg(keys, t)
	var a: Transform3D = _anchor(s[0][1], rig)*Transform3D(Basis.from_euler(s[0][3]), s[0][2]+_belly(rig))
	var b: Transform3D = _anchor(s[1][1], rig)*Transform3D(Basis.from_euler(s[1][3]), s[1][2]+_belly(rig))
	return a.interpolate_with(b, s[2])

func _belly(rig: Node3D) -> Vector3:
	return Vector3(0, 0, maxf(0., rig.pocket-.10)*2.2) if g.has("girth") else Vector3.ZERO

func _hat(keys: Array, rig: Node3D, m: float) -> Transform3D:
	var s := _seg(keys, t); var out := []
	var home: Vector3 = rig.bind[rig._extra.get("Hat", 2)]
	for key in [s[0], s[1]]:
		var shift: Vector3 = key[2]*Vector3(m, 1, 1); var e: Vector3 = key[3]*Vector3(1, m, m)
		out.append(_anchor(key[1], rig)*Transform3D(Basis.from_euler(e), home+shift))
	return out[0].interpolate_with(out[1], s[2])

func _horn(keys: Array, rig: Node3D, slung: Transform3D) -> Transform3D:
	var s := _seg(keys, t); var out := []
	for key in [s[0], s[1]]:
		out.append(slung if key[1] == "hip" else _anchor(key[1], rig)*Transform3D(Basis.from_euler(key[3]), key[2]))
	return out[0].interpolate_with(out[1], s[2])

## Wrist transform for a hand key.
func _hand(keys: Array, rig: Node3D, side: float, size: float, m: float) -> Array:
	var s := _seg(keys, t); var out := []; var curl := 0.; var bar := 0.
	for n in 2:
		var key: Array = s[n]
		var flip := Vector3(-side, 1, 1)          # written for the right hand (side -1)
		var a := _anchor(key[1], rig)
		var fingers: Vector3 = (a.basis*(key[3]*flip)).normalized()
		var palm: Vector3 = (a.basis*(key[4]*flip)).normalized()
		var b: Basis = rig.hand_basis(side, palm, fingers)
		var spot: Vector3 = key[2]*flip
		if g.has("wiggle") and (hold or t < float(g.len)-.3): spot += Vector3(g.wiggle.x*-side*sin(beat*TAU*g.rate), g.wiggle.y*cos(beat*TAU*g.rate), g.wiggle.z*sin(beat*TAU*g.rate))*w
		if g.has("tap") and side < 0.: spot.y += .035*absf(sin(beat*5.))
		spot += _belly(rig) if key[1] == "chest" or key[1] == "hip" else Vector3.ZERO
		var at: Vector3 = a*spot
		var thick: float = key[6] if key.size() > 6 else 0.
		# Either the palm closes on a bar, or the fingertips come to the spot.
		var back: Vector3 = b*(Vector3(-side*(.0205*size-.003+thick), -.080, .019)) if thick > 0. else b*(Vector3(-side*.034*size, -.086-.052*size*(1.-.45*key[5]), .020))
		out.append(Transform3D(b, at-back)); curl = key[5] if n == 0 else lerpf(curl, key[5], s[2]); bar = maxf(bar, thick)
	return [Transform3D(out[0].basis.slerp(out[1].basis, s[2]), out[0].origin.lerp(out[1].origin, s[2])), curl, bar]
