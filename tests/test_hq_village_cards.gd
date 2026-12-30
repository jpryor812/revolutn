extends SceneTree
var g
var failures=0
func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok:failures+=1

func _initialize():run.call_deferred()

func shot(file):
	for j in 9:await process_frame
	var rect=g.ui.dialog.get_parent().get_global_rect()
	check(root.get_visible_rect().encloses(rect),"Entire council sheet fits the viewport")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://"+file+".png")

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	seed(83)
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	await process_frame
	var c=g.council
	var v=g.s.villages[0]
	v.seen=true
	v.kind="farm"
	c.visit(0)
	g.combat.player.position=g.combat.site.point(g.combat.site.FLAG)+Vector3(0,0,1.65)
	c.interact()
	await shot("village-defense")
	g.ui.dialog.get_child(1).pressed.emit()
	check(g.battle and v.pledged,"A paid defense starts from the illustrated meeting")
	g.combat.resolve(true)
	c.interact()
	check(v.get("defended",false) and g.ui.pop.visible and not v.partner,"Returning to the matriarch opens the offer without charging a share")
	if not v.has("picks"):
		quit(1)
		return
	var people=g.population()
	var sign=g.ui.dialog.get_child(1)
	g.ui.dialog.find_child("Volunteer0",true,false).pressed.emit()
	g.ui.dialog.find_child("Volunteer2",true,false).pressed.emit()
	check(v.picks[0].on and g.ui.dialog.find_child("Volunteer1",true,false).disabled,"Village cards enforce one expert and update rival buttons immediately")
	check("2" in sign.text and g.population()==people,"Selections remain pending until the revenue pledge")
	await shot("village-victory")
	sign.pressed.emit()
	check(g.population()==people+2 and v.partner and v.migrants==3 and v.took_expert and g.page=="Hiring","The selected workers arrive with one signature")
	g.close_page()
	var next=g.s.villages[1]
	next.seen=true
	next.kind="military"
	next.defended=true
	next.pledged=true
	c.visit(1)
	g.combat.player.position=g.combat.site.point(g.combat.site.FLAG)
	c.interact()
	await shot("village-mountain")
	var places=c.invitation_limit(1)
	g.ui.dialog.find_child("Volunteer0",true,false).pressed.emit()
	g.ui.dialog.get_child(2).pressed.emit()
	check(not next.partner and not g.mission and not g.ui.pop.visible,"Deferring a pledge preserves the victory")
	for j in [2,3,4,5]:g.s.villages[j].partner=true
	c.visit(1)
	g.combat.player.position=g.combat.site.point(g.combat.site.FLAG)
	c.interact()
	check(c.invitation_limit(1)==places and next.picks[0].on,"The deferred offer keeps its worker count and selections after new alliances")
	g.ui.dialog.get_child(1).pressed.emit()
	check(next.partner and next.migrants==places-1 and g.population()==people+3,"Signing the deferred offer brings exactly the selected worker")
	print("SUMMARY ",failures," errors")
	quit(failures)
