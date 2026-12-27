extends SceneTree
const F=preload("res://scripts/town/founder.gd")
const Enemy=preload("res://scripts/combat/alien.gd")

func _initialize():run.call_deferred()

func run():
	assert(not Enemy.notices_motion(3,-1,0,false))
	assert(not Enemy.notices_motion(3,-1,6,true))
	assert(Enemy.notices_motion(3,-1,3,false))
	assert(Enemy.notices_motion(12,-1,7,false))
	assert(Enemy.notices_motion(12,1,0,false))
	print("PASS peeking and standing movement")
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/founder_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for i in 10:await physics_frame
	m._enter_settlement()
	var g=m.campaign
	var cm=g.community
	var c=cm.c
	c.founder_marks=20
	for xp in [1000,1350,1800]:
		c.xp_total=xp
		print("XP ",xp," level ",cm.progress().level," skills ",cm.points())
		assert(cm.points()>=27 and cm.points()<=33)
	c.xp_total=1350
	assert(cm.points()==30)
	var ui=g.skill_tree(Callable())
	root.add_child(ui)
	assert(ui.nodes.size()==38 and ui.selected==0)
	ui.inspect(30)
	assert(not F.ready(ui.draft,30))
	ui.toggle(0)
	ui.toggle(1)
	assert(cm.points()==30 and ui.pending.size()==2)
	ui.toggle(0)
	assert(ui.pending.is_empty())
	ui.toggle(0)
	ui.confirm()
	assert(cm.points()==29 and g.town.learned(0))
	ui.queue_free()
	c.xp_total=3100
	for i in 38:
		cm.improve(str(i))
		assert(g.town.learned(i))
	assert(cm.points()==0 and cm.rank("Builder")==3)
	assert(g.town.trade.partner_percent()==2)
	assert(g.player.founder_skill(9))
	assert(m.company.competition.skill_points(0)>=5)
	assert(F.NAMES.size()==F.EFFECTS.size())
	m.story.card.open(cm.level_card)
	await process_frame
	print("PASS founder board, purchase, all branches and hybrids")
	quit()
