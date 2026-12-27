extends RefCounted
## Platanera. Metres in world X/Z, north is negative Z. Geography is deterministic.
## Campaigns choose among real terraces, leaving the entire mountain chain in place.
const RL=preload("res://scripts/world/ranch_layout.gd")
const North=preload("res://scripts/world/north_road.gd")
const COAST=0
const FARMS=1
const JUNGLE=2
const MOUNTAIN=3
const RIVER=4
const HILLS=5
const HIGHLAND=6
const LABELS=["Tropical coast","Agricultural lowlands","Rainforest","Cordillera","River valley","Dry foothills","Highland forest"]
const MINES=[Vector2(-936,-915),Vector2(-240,-1195),Vector2(253,-963),Vector2(844,-1125)]
const RIDGES=[Vector2(-400,-1386),Vector2(50,-1141),Vector2(450,-1169),Vector2(620,-1202)]
const FARMLAND=[Vector2(-500,-690),Vector2(-648,-570),Vector2(-660,-220),Vector2(-500,30)]
const SOURCE=-1600.
const MOUTH=290.
const HALF_WIDTH=7.

static var _relief := _make_relief()

static func _make_relief() -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = 2917
	noise.frequency = 1. / 165.
	noise.fractal_octaves = 3
	noise.fractal_gain = .36
	return noise

static func river_x(z:float)->float:
	return -618.+73.*sin(z*.008)+43.*cos(z*.016)

static func river_y(z:float)->float:
	# The main fall joins a hanging valley to the lower, slow alluvial river.
	return RL.SEA+maxf(0.,192.-z)*.008+17.*smoothstep(-1092.,-1108.,z)+8.*smoothstep(-1092.,SOURCE,z)

static func river_distance(p:Vector2)->float:
	if p.y<SOURCE or p.y>MOUTH:return INF
	return absf(p.x-river_x(p.y))

static func spine(x:float)->float:
	return -1220.+126.*sin(x*.005)+52.*cos(x*.008)

static func region(p:Vector2)->int:
	if p.y< -1820. or (p.y> -45. and p.y>RL.shore_z(p.x)-87.):return COAST
	var r:=river_distance(p)
	if r<42.+8.*sin(p.y*.034):return RIVER
	if r<118. and p.y> -900.:return FARMS
	var cross:=p.y-spine(p.x)
	if absf(cross)<186. and r>100.:return MOUNTAIN
	if cross<205. or p.y< -945.:return HIGHLAND
	if p.x< -355.+90.*sin(p.y*.012):return HILLS
	if p.x>244.+78.*sin(p.y*.008) or p.y< -536.+75.*cos(p.x*.014):return JUNGLE
	return FARMS

# The shoulder runs almost the full width of the island, with saddles between peaks
# and a western river cutting through it. Short exposed faces belong to that same
# stratum. Its lower ledges flatten where a mining hamlet could set up a headframe.
static func _range(p:Vector2,low:float)->float:
	var x:=p.x
	var cross:=p.y-spine(x)
	var folds:=sin(x*.019+sin(p.y*.017))*.54+cos(x*.029+p.y*.012)*.46
	var shoulder:=smoothstep(370.,90.,absf(cross))
	var crest:=smoothstep(192.,0.,absf(cross+folds*19.))
	var strata:=smoothstep(162.,138.,cross)*smoothstep(-246.,-90.,cross)
	var high:=low+shoulder*(32.+4.*folds)+crest*(32.+15.*folds)+strata*12.
	if high>97.:high=97.+16.*tanh((high-97.)/16.)
	# Break up the level skyline with irregular spurs running down the
	# mountain face. Keep the surveyed saddles and cross roads unchanged.
	if crest>0. and p.y< -910. and p.y> -1510.:
		var road:=North.arterial(Vector2(clampf(x,-1059.,1059.),p.y)).abs()
		var weight:=smoothstep(10.,66.,minf(road.x,road.y))
		weight*=smoothstep(-910.,-995.,p.y)*smoothstep(-1510.,-1450.,p.y)
		var rib:=_relief.get_noise_2d(x*1.32+folds*19.,cross*.65)
		high+=crest*weight*(20.*pow(1.-sqrt(rib*rib+.006),2.)-5.)
	if absf(cross)<196.:
		for site:Vector2 in RIDGES:
			var d:=p.distance_squared_to(site)
			if d<4096.:
				var shelf:=_crest_height(site)
				return lerpf(shelf,high,smoothstep(18.,64.,sqrt(d)))
	if cross> -62. and cross<350.:
		for site:Vector2 in MINES:
			var q:=p-site
			if absf(q.x)>75. or absf(q.y)>71.:continue
			# The exposed seam is on the north side of the yard. A bed of
			# country rock runs back uphill to the crest instead of a separate prop.
			var flank:=absf(q.x-10.)
			var lip:=4.8+10.*smoothstep(5.,11.,flank)
			var seam:=11.*smoothstep(lip,lip+6.4,-q.y)*(1.-smoothstep(8.,31.,flank))
			var apron:=42.+seam+maxf(0.,-q.y-13.)*.25
			return lerpf(apron,high,smoothstep(19.,69.,q.length()))
	return high

static func _crest_height(site:Vector2)->float:
	var folds:=sin(site.x*.019+sin(site.y*.017))*.54+cos(site.x*.029+site.y*.012)*.46
	return 94.+17.*folds

static func height(p:Vector2,h:float)->float:
	var x:=p.x
	var z:=p.y
	var ax:=absf(x)
	# Retain the authored pass, creek, landing beach and the fishing prologue.
	# The outer landscape can be evaluated without sampling the old hill noise.
	if z> -216. and ax<85.:return h
	if z>290.:return RL.carve_coast(x,z,8.)
	var wave:=sin(x*.011+sin(z*.008))*.54+cos(z*.016+x*.006)*.46
	var swell:=sin(z*.031+x*.017)*cos(x*.023-z*.007)
	var rough:=smoothstep(174.,620.,ax)+smoothstep(-530.,-900.,z)
	var low:=12.+(4.+rough*5.)*wave+(1.1+rough*1.45)*swell
	low+=smoothstep(-600.,-1050.,z)*12.
	low+=smoothstep(-430.,-810.,x)*smoothstep(202.,-155.,z)*(9.+6.*wave)
	# Long, low swells across the outer foothills fade into the river
	# terraces below and leave the old central settlements untouched.
	var inner:=672. if x<0. else 530.
	if ax>inner and ax<1050. and z< -250. and z> -875.:
		var road:=North.arterial(p).abs()
		var weight:=smoothstep(inner,inner+112.,ax)*smoothstep(1050.,980.,ax)
		weight*=smoothstep(-250.,-355.,z)*smoothstep(-875.,-760.,z)
		weight*=smoothstep(9.,68.,minf(road.x,road.y))
		low+=weight*7.*_relief.get_noise_2d(x*.78+wave*20.,z)
	var y:=low
	if z< -625.:
		y=lerpf(low,_range(p,low),smoothstep(-625.,-725.,z))
		# Low coastal plain behind the two north-facing competitor harbours.
		y=lerpf(y,9.+wave*4.,smoothstep(-1480.,-1740.,z))
		y=lerpf(y,7.,smoothstep(-1520.,-1660.,z)*smoothstep(780.,985.,ax))
		# Low, overlapping foothills between the northern road and the
		# forest edge. Keep the spring, both port approaches and rim level.
		if z< -1590. and z> -1900. and x> -425. and x<830.:
			var foothills:=smoothstep(-1590.,-1710.,z)*smoothstep(-1900.,-1820.,z)
			foothills*=smoothstep(-425.,-315.,x)*smoothstep(830.,710.,x)
			y+=foothills*(9.+12.*_relief.get_noise_2d(x*.62,z+wave*28.))
	if z>0.:
		y=lerpf(y,6.+wave*2.,smoothstep(0.,187.,z))
		y=RL.carve_coast(x,z,y)
	if x>935. and z> -142. and z<50.:
		# Roll the southeast freight road down into the harbour approach.
		var ramp:=smoothstep(-142.,-40.,z)*smoothstep(50.,0.,z)*(1.-smoothstep(9.,51.,absf(x-North.trunk(z,1.))))
		y=lerpf(y,2.5,ramp)
	if ax<380. and z> -820.:
		# Old hub roads and the San Plátano plateau keep their authored grades.
		var edge:=maxf(smoothstep(85.,235.,ax),smoothstep(-216.,-287.,z))
		var core:=smoothstep(-820.,-724.,z)
		if z<= -216.:
			var hub:=1.-smoothstep(96.,155.,maxf(absf(x+96.),absf(z+476.)))
			var main:=smoothstep(44.,7.,absf(x-North.lane(z)))*smoothstep(-605.,-534.,z)
			var side:=smoothstep(38.,5.,North.paths(p))*smoothstep(380.,312.,ax)*smoothstep(-730.,-708.,z)
			edge*=1.-maxf(hub,maxf(main,side*smoothstep(-216.,-255.,z)))
		# Leave the fishing village on its original shoreline, easing out into
		# the gentler coastal hills before the first inland tracks.
		if x>60. and z> -14.:
			edge*=smoothstep(0.,44.,maxf(31.-z,x-184.))
		y=lerpf(h,y,1.-(1.-edge)*core)
	# A spring pool feeds a terraced channel. Grade a bridge landing 15 m
	# either side of the centreline. The lower banks merge into the coast.
	if x< -350. and x> -930. and z>SOURCE-55.:
		var bank:=absf(x-river_x(maxf(z,SOURCE)))
		if z<SOURCE:bank=Vector2(bank,z-SOURCE).length()
		if bank<210.:
			var surface:=river_y(maxf(z,SOURCE))
			var flats:=surface+1.+.067*maxf(0.,bank-15.)
			var upland:=smoothstep(-850.,-1120.,z)
			var valley:=lerpf(flats,y,smoothstep(40.,128.+80.*upland,bank))
			var bed:=surface-1.18+2.18*smoothstep(1.,12.,bank)
			var carved:=lerpf(bed,valley,smoothstep(13.,22.,bank))
			# The high banks fan out toward the plateau. Blend off before the
			# closest radio terrace, preserving its level foundation.
			var end:=maxf(smoothstep(204.,244.,z),smoothstep(SOURCE-13.,SOURCE-55.,z))
			if z< -1200. and x> -470.:
				end=maxf(end,smoothstep(67.,20.,p.distance_to(RIDGES[0])))
			y=lerpf(carved,y,end)
			if z> -755. and bank>17.:
				for farm:Vector2 in FARMLAND:
					var d:=p.distance_squared_to(farm)
					if d<1936.:
						var shelf:=river_y(farm.y)+5.7
						var fade:=smoothstep(14.,44.,sqrt(d))
						y=lerpf(shelf,y,maxf(fade,smoothstep(29.,17.,bank)))
	if z< -520. and z> -1630.:
		y=_pass(p,y)
	return y

# Elevation controls along the five mountain routes. Survey stations at 50 m
# intervals, north to south from z=-1600. Cut back into the hill on the climb
# and ease each crest so a loaded wagon follows the contour of the saddle.
const PASSES=[
	[1,14,29,40,47,57,71,85,98,107,104,94,81,67,54,47,46,39,29],
	[29,46,61,74,80,69,55,43,42,41,36,38,34,26,22,18,15,17,19],
	[21,31,42,45,54,68,82,83,81,69,54,40,29,20,17,16,18,15,6],
	[16,16,16,25,40,55,70,85,98,100,87,73,59,44,29,15,7,7,11],
	[1,16,32,48,64,80,92,79,64,49,36,22,14,11,13,14,17,13,8]]
static func _pass(p:Vector2,raw:float)->float:
	var ax=absf(p.x)
	var routes=North.arterial(p)
	var d=absf(routes.x)
	if p.y> -692. and ax>220.:return raw
	if d>82.:return _crossing(p,raw,routes)
	var outer=ax>800.
	var station=clampf((p.y+1600.)/50.,0.,18.)
	var k=mini(17,int(station))
	var route=2 if ax<247. else ((0 if p.x<0 else 4) if outer else (1 if p.x<0 else 3))
	var profile=PASSES[route]
	var grade=cubic_interpolate(profile[k],profile[k+1],profile[maxi(0,k-1)],profile[mini(18,k+2)],station-k)
	var width=82. if route in [0,2,4] else 66.
	var w=1.-smoothstep(6.,width,d)
	var north=smoothstep(-1630.,-1600.,p.y) if outer else smoothstep(-1550.,-1500.,p.y)
	if outer and p.y< -1500.:grade=lerpf(1.+maxf(0.,p.y+1586.)*(profile[2]-1.)/86.,grade,smoothstep(-1530.,-1500.,p.y))
	if route==2 and p.y>= -700.:
		grade=6.+8.*smoothstep(-700.,-636.,p.y)*smoothstep(-531.,-585.,p.y)
	for site:Vector2 in RIDGES:
		w*=smoothstep(18.,34.,site.distance_to(p))
	var south=smoothstep(-521.,-536.,p.y) if route==2 else smoothstep(-692.,-776.,p.y)
	return _crossing(p,lerpf(raw,grade,w*north*south),routes)

# Lower the steepest side of the gorge gradually on the approach to the
# third bridge. Leave its abutments and the water surface free of fill.
static func _crossing(p:Vector2,h:float,offset:Vector2)->float:
	if p.y< -929. or p.y> -820. or p.x < -936. or p.x> -720.:return h
	var blend=smoothstep(-936.,-866.,p.x)*smoothstep(-720.,-758.,p.x)*smoothstep(48.,5.,absf(offset.y))
	blend*=smoothstep(-929.,-905.,p.y)*smoothstep(-820.,-843.,p.y)
	return lerpf(h,13.+.31*(-p.x-732.),blend)

