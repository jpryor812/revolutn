extends SceneTree
## Windowed proof sheets in a disposable project.
var m
func _initialize(): run.call_deferred()

func proof(id):
	for j in 10: await process_frame
	await RenderingServer.frame_post_draw
	print("Proof ",id," ",root.get_texture().get_image().save_jpg("res://proof_"+id+".jpg",.94))

func run():
	seed(310)
	m=load("res://scenes/main.tscn").instantiate()
	m.save_path="user://press_sample.json"
	root.add_child(m)
	current_scene=m
	await proof("arrival")
	m._enter_settlement()
	for j in 32: await process_frame
	m.story.card.open(m.story._first_meeting)
	await proof("meeting")
	m.story.card.close()
	m.story._accept()
	m.story.card.close()
	var t=m.company.home
	t.civic.shipping=true
	t.civic.first_signed=true
	t.money=500000
	t.civic.bay="race"
	t.civic.crew=[0,1]
	m.company.s.invited=true
	var g=m.company.competition
	if not g.active: g.launch()
	await proof("field")
	m.inventory_screen.open()
	await proof("satchel")
	m.inventory_screen.close()
	m.management.enter()
	await create_timer(1.1).timeout
	for title in m.management.panel.TABS:
		m.management.panel.open(title)
		await proof(title.split(" ")[0])
	quit()
