extends RefCounted
## Nonblocking dryland plants. Keep their random sequence separate from
## the obstacle scatter so a patch never moves the player's cover.
const PLANTS := [
	preload("res://assets/models/nature/pear_0.res"),
	preload("res://assets/models/nature/pear_1.res"),
	preload("res://assets/models/nature/pear_2.res"),
	preload("res://assets/models/nature/barrel.res")
]
const RL := preload("res://scripts/world/ranch_layout.gd")
const CLUMPS := [
	Vector2(-5.15,-91.62),Vector2(4.15,-122.2),Vector2(-4.9,-117.4),
	Vector2(4.68,-126.4),Vector2(-6.32,-111.5),Vector2(6.55,-107.8),
	Vector2(-7.46,-71.2),Vector2(11.7,-60.3),Vector2(-14.8,-41.8),
	Vector2(-8.5,-8.2),Vector2(6.6,8.1),Vector2(-19.9,25.1),
	Vector2(-9.4,24.8),Vector2(18.2,25.4),Vector2(4.8,-144.),
	Vector2(-4.25,-119.3),Vector2(4.34,-115.2),Vector2(-4.55,-107.4),
	Vector2(4.34,-129.4),Vector2(5.36,-96.52),Vector2(1.32,-139.26),
	Vector2(-11.28,-143.51),Vector2(-4.39,-126.07),Vector2(9.17,-15.8)
]

static func plant(t) -> void:
	var r := RandomNumberGenerator.new()
	r.seed=191013
	var material:=ShaderMaterial.new()
	material.shader=preload("res://assets/shaders/cactus.gdshader")
	var groups:={}
	var anchors:=CLUMPS.duplicate()
	for i in 134:
		var p:=Vector2(r.randf_range(-128.,128.),r.randf_range(-197.,108.))
		var edge:=RL.edge_distance(p.x,p.y)
		if edge<1. or edge>94.: continue
		anchors.append(p)
	var total:=0
	for j in anchors.size():
		var centre:Vector2=anchors[j]
		var count:=r.randi_range(2,5)
		for n in count:
			var p:=centre if n==0 else centre+Vector2.from_angle(n*2.4+j)*r.randf_range(.67,1.53)
			if t._track_distance(p)<3.6 or t.near_water(p.x,p.y,4.) or t._in_building_footprint(p,3.): continue
			if t.obstacles.any(func(o):return p.distance_squared_to(o[0])<pow(o[1]*.88+.2,2)): continue
			var y:float=t.ground_height(p.x,p.y)
			var slope:=Vector2(t.ground_height(p.x-.5,p.y)-t.ground_height(p.x+.5,p.y),t.ground_height(p.x,p.y-.5)-t.ground_height(p.x,p.y+.5))
			if slope.length()>.55: continue
			var variety:int=[2,0,1,3][j%4] if n==0 else (3 if n==1 else r.randi_range(0,2))
			var scale:=r.randf_range(1.02,1.37) if n==0 else r.randf_range(.51,.91)
			var up:=Vector3(slope.x*.48,1.,slope.y*.48).normalized()
			var basis:=Basis(Quaternion(Vector3.UP,up))*Basis(Vector3.UP,r.randf()*TAU)
			var xf:=Transform3D(basis.scaled(Vector3.ONE*scale),Vector3(p.x,y-.025,p.y))
			var key:=Vector3i(floori(p.x/64.),variety,floori(p.y/64.))
			if not groups.has(key): groups[key]=[]
			groups[key].append(xf)
			total+=1
	for key in groups:
		t._make_multimesh("Cactus_%s"%key,PLANTS[key.y],material,groups[key],0,92)
	print("RANCH_CACTI ",total," plants")
