extends "res://tests/test_living_world.gd"
# Windowed Balanced pass, -- --industry. Saves images in the disposable copy.
func industry(t):
	t.civic.bay="race"
	m.company.s.invited=true
	var g=m.company.competition
	g.launch()
	var p=m.survivor
	var mine=g.mine
	print("World ",g.posts.places," / ",g.place(7))
	for i in [1,2,3]:
		var anchor=m.company.scene.point(g.posts.places[i])
		p.global_position=anchor+Vector3(0,.1,2)
		for j in 17: await process_frame
		await frame_at("company"+str(i),anchor+Vector3(0,4.8,10.5),anchor+Vector3(0,2.7,-3),true)
	p.global_position=m.company.scene.point(g.place(7))+Vector3.UP*.12
	for j in 25:await process_frame
	var door=m.company.scene.point(mine.portal())
	await frame_at("piedra",door+Vector3(-7,5.3,20),door+Vector3(0,5.15,0),true)
	g.interact(7)
	await frame_at("marisol",door+Vector3(-6,5.3,17),door+Vector3(0,3,0))
	mine.accept()
	p.global_position=door
	mine.enter()
	var w=mine.stage.position
	await frame_at("shaft",w+Vector3(2,8.7,10),w+Vector3(0,4,-3))
	if mine.depths:
		p.global_position=w+Vector3(-12,3.1,3)
		await frame_at("cistern",w+Vector3(-10,6.2,1),w+Vector3(-29,6.3,1),true)
		mine.q.sluice=5
		mine.update_props(1.)
	p.global_position=w+Vector3(0,.15,-5.1)
	await frame_at("cart",w+Vector3(-.42,2.46,-3.6),w+Vector3(0,1.45,-14),true)
	if mine.depths:
		p.global_position=w+Vector3(-36,.1,-39)
		await frame_at("bells",w+Vector3(-34,3.6,-37),w+Vector3(-48,3.6,-36),true)
		mine.q.key=true
	p.global_position=w+Vector3(1,.1,-32.8)
	await frame_at("seam",w+Vector3(1,2.25,-32.55),w+Vector3(1,1.6,-39))
	mine.lever(1)
	mine.q.open=true
	mine.remove_seal()
	mine.lever(5)
	mine.lever(6)
	mine.q.lift=6
	p.global_position=w+Vector3(2,.15,-41)
	await frame_at("lift",w+Vector3(2.7,2.67,-39.96),w+Vector3(-.1,1.43,-46.2))
	mine.q.crew=6
	mine.q.lift=11.
	mine.rescue()
	await frame_at("reopened",door+Vector3(-6,3.45,12),door+Vector3(0,2.,1.8))
