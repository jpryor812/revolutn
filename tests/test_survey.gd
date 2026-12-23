extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var m = load("res://scenes/main.tscn").instantiate()
	m.save_path = "/tmp/survey_%d.json" % OS.get_process_id()
	root.add_child(m)
	current_scene = m
	for i in 10: await physics_frame
	m._enter_settlement()
	var p = m.survivor
	var t = m.story.town
	var chart = m.management.chart
	var mini = m.hud.minimap
	assert(m.world.terrain.REGION.size == Vector2(1200,1200))
	var post = Vector3(-410,16,-650)
	for i in 25: chart.visit(post+Vector3.RIGHT*i*4)
	var saved = chart.save_state()
	chart.restore([])
	assert(not chart.known(post))
	chart.restore(saved)
	assert(chart.known(post) and not chart.known(post+Vector3.BACK*70))
	p.global_position = post
	mini._update_survey()
	assert(mini._survey.get_shader_parameter("trail").get_image().get_pixel(32,32).r > .9)
	assert(mini._survey.get_shader_parameter("explored").get_image().get_pixel(32,50).r == 0.)
	print("PASS survey and reload")
	m.story._accept()
	m.story.card.close()
	m.story.craft("38_revolver")
	t.money = 30
	p.global_position = m.story.VL.at(m.story.VL.PLAZA)
	p._on_died({})
	m.story._process(9.)
	m.story.wake_player()
	assert(p.dead and p.has_weapon("38_revolver") and t.money == 30)
	m.story._process(1.)
	assert(not p.dead)
	print("PASS safe knockout and ten seconds")
	p.give_weapon("hunting_rifle",false)
	p.switch_to_id("38_revolver")
	var ammo = p.mag + p.ammo.bananas
	p.global_position = post
	p._on_died({})
	assert(t.money == 25 and p.has_weapon("hunting_rifle") and not p.has_weapon("38_revolver"))
	assert(p.ammo.bananas == ammo)
	m.story._process(10.)
	assert(not p.dead)
	var stock = root.get_node("Inventory")
	stock.add("wood",2)
	stock.add("scrap_metal",5)
	var metal = stock.count("scrap_metal")
	var wood = stock.count("wood")
	var action = m.story.bench.primary()
	assert(action.text == "Rebuild yours" and action.off == "")
	action["do"].call()
	assert(p.has_weapon("38_revolver") and p.mag+p.ammo.bananas == ammo)
	assert(stock.count("wood")==wood-2 and stock.count("scrap_metal")==metal-5)
	p.global_position = post
	t.money = 2
	t._add_spare("38_revolver",1)
	p._on_died({})
	assert(t.money == 0 and not p.has_weapon("38_revolver"))
	m.story._process(10.)
	assert(m.story.replace_weapon("38_revolver") and t.spares("38_revolver")==0)
	print("PASS field loss, rebuild and spare")
	quit()
