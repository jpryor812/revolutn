extends "res://tests/test_living_world.gd"
const Geo=preload("res://scripts/world/island.gd")
func industry(t):
	t.civic.bay="race"
	m.company.s.invited=true
	var g=m.company.competition
	g.launch()
	var measure="--measure" in OS.get_cmdline_user_args()
	var falls=Vector2(Geo.river_x(-1100.),-1100.)
	var bridge=Vector2(Geo.river_x(-875.),-875.)
	var spots=[
		["falls",falls,Vector3(18,16,41),Vector3(0,2,0)],
		["bridge",bridge,Vector3(-28,4,0),Vector3(0,2,0)],
		["rain",Vector2(740,-516+g.Road.arterial(Vector2(740,-516)).y*(-1)),Vector3(0,2.3,0),Vector3(19,2,-3)],
		["mine",g.mine.portal(),Vector3(-7,6,20),Vector3(0,4,0)],
		["ridge",g.place(11),Vector3(7,42,73),Vector3(0,4,0)],
		["farm",g.place(10),Vector3(28,21,41),Vector3(0,2,0)],
		["dry",Vector2(-840,-445),Vector3(5,10,10),Vector3(-20,3,-35)],
		["pass",Vector2(28,-1050),Vector3(0,90,220),Vector3(0,30,-120)],
		["plaza",g.posts.places[2],Vector3(26,52,57),Vector3.ZERO],
		["evening",Vector2(0,12),Vector3(32,37,53),Vector3.ZERO],
		["night",Vector2(0,12),Vector3(7,2,10),Vector3(0,2,0)]]
	for s in spots:
		if "--mine-only" in OS.get_cmdline_user_args() and s[0]!="mine":continue
		if s[0]=="night":m.day.clock.minute=1300
		elif s[0]=="evening":m.day.clock.minute=1070
		var pt=m.company.scene.point(s[1])
		m.survivor.global_position=pt+Vector3.UP*.25
		cam.global_position=pt+s[2]
		cam.make_current()
		for j in 24:await process_frame
		print("SHOT ",s[0]," ",pt)
		await frame_at(s[0],pt+s[2],pt+s[3],measure and s[0] in ["rain","ridge","mine","evening","bridge"])
