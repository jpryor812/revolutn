extends "res://tests/test_living_world.gd"
# Windowed, isolated copy, -- --industry
func industry(t):
	t.civic.crew=[0,1]
	t.civic.bay="race"
	m.company.s.invited=true
	var g=m.company.competition
	g.launch()
	var sites=g.posts.Sites
	for i in [0,1,2,3]:
		var xform=sites.pose(i)
		m.survivor.global_position=xform*Vector3(-3,6.1,13)
		for j in 18:await process_frame
		await frame_at("town"+str(i),xform*Vector3(27,49,63),xform*Vector3(0,4,12),i!=0)
		if i==0:continue
		await frame_at("flag"+str(i),xform*Vector3(-8,8.7,22),xform*Vector3(-3,7.6,11))
		m.survivor.global_position=xform*Vector3(1,.92,110)
		await frame_at("dock"+str(i),xform*Vector3(-24,18,74),xform*Vector3(3,1,103))
