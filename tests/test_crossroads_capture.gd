extends "res://tests/test_living_world.gd"

func industry(t):
	t.civic.crew=[0,1]
	t.civic.bay="race"
	m.company.s.invited=true
	var g=m.company.competition
	g.launch()
	var trail=m.expedition.trail
	for i in [0,7,10]:
		var pt=trail.point(trail.signs[i])
		m.survivor.global_position=pt+Vector3(2,.14,-1)
		for j in 20:await process_frame
		await frame_at("sign"+str(i),pt+Vector3(-2,2,6),pt+Vector3(0,2.1,0))
	for i in [1,2,3]:
		var xf=g.posts.Sites.pose(i)
		var yard=preload("res://scripts/world/village_layout.gd").at(Vector2(17.5,47.3))
		m.survivor.global_position=xf*(yard+Vector3(-4,.14,2))
		for j in 28:await process_frame
		await frame_at("yard"+str(i),xf*(yard+Vector3(-3.1,3.2,-7.2)),xf*(yard+Vector3(0,1.64,0)))
		await frame_at("harbor"+str(i),xf*Vector3(28,49,58),xf*Vector3(0,4,12))
