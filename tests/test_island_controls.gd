extends SceneTree
## Inject normal input events through the active viewport, including UI focus.
var errors=0
var g
func _initialize():
	run.call_deferred()

func expect(ok,msg):
	print("PASS " if ok else "FAIL ",msg)
	if not ok: errors+=1

func tap(key):
	for pressed in [true,false]:
		var e=InputEventKey.new()
		e.physical_keycode=key
		e.keycode=key
		e.pressed=pressed
		root.push_input(e,true)

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	g=load("res://scenes/island.tscn").instantiate()
	root.add_child(g)
	current_scene=g
	await process_frame
	g.title.picks[1].select(0)
	g.title.update_picks()
	tap(KEY_ENTER)
	expect(not g.started and g.title.start_button.disabled,"Duplicate founder specialty blocked")
	g.title.picks[1].select(1)
	g.title.picks[2].select(3)
	g.title.update_picks()
	tap(KEY_ENTER)
	if not g.started:
		expect(false,"Enter activates title choice")
		quit(1)
		return
	for i in 12:await physics_frame
	var f=g.firms[0]
	expect(f.levels.guard==2 and f.workers[0].levels.scout==2 and g.survivor.player_camera.current,"Specialties and third person")
	var frozen=g.now
	tap(KEY_T)
	await process_frame
	expect(g.builder.active and g.builder.chosen=="cottage" and g.builder.ghost.visible,"Aim preview at starter dock")
	tap(KEY_ENTER)
	expect(not g.count(f,"cottage") and f.cash==2470 and g.builder.chosen=="doorway","Foundation gives no beds and selects the doorway")
	for i in 5: tap(KEY_ENTER)
	expect(g.count(f,"cottage")==1 and f.cash==2380,"Starter placement and debit")
	tap(KEY_UP)
	tap(KEY_UP)
	tap(KEY_RIGHT)
	tap(KEY_DOWN)
	tap(KEY_DOWN)
	expect(g.builder.chosen=="dirt","Keyboard navigation to production")
	tap(KEY_F1)
	tap(KEY_F2)
	tap(KEY_F3)
	expect(g.hud.boards==[true,true,true],"Builder side panels independently toggle")
	tap(KEY_ESCAPE)
	expect(not g.builder.active and g.now==frozen,"Leave builder without advancing time")
	tap(KEY_TAB)
	expect(g.overlook and g.panorama.current,"Survey camera")
	tap(KEY_TAB)
	tap(KEY_J)
	await process_frame
	expect(paused and g.desk.visible and g.desk.page=="Staff","Switch to Staff")
	tap(KEY_O)
	expect(g.desk.page=="Contracts","Open contracts directly from Staff")
	tap(KEY_T)
	await process_frame
	expect(g.builder.active and g.builder.chosen=="well" and not paused and g.now==frozen,"Next task leaves journal and respects user pause")
	tap(KEY_ESCAPE)
	tap(KEY_ESCAPE)
	expect(g.desk.visible and g.desk.page=="Help","Escape opens help")
	tap(KEY_ESCAPE)
	tap(KEY_EQUAL)
	await process_frame
	await process_frame
	expect(g.survivor.player_camera.current and not paused and g.now==frozen and g.turns.phase=="Planning","Returns to untimed third-person planning")
	g.survivor.position=g.land.center(1)
	g.wake()
	expect(g.survivor.position.distance_to(g.land.dock(0))<1. and f.cash==2330,"Return home and pay recovery")
	for i in 4: await process_frame
	print("ISLAND CONTROL FAILURES ",errors)
	quit(errors)
