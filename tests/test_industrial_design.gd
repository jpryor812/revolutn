extends SceneTree
const Designs=preload("res://scripts/build/designs.gd")
const Save=preload("res://scripts/core/save_game.gd")
const Grid=preload("res://scripts/build/build_grid.gd")
func _initialize(): call_deferred("run")
func run():
	var grid=Grid.new()
	var b=load("res://scripts/build/build_mode.gd").new()
	root.add_child(grid)
	root.add_child(b)
	b.grid=grid
	var piece=b.spawn_by_id("wood_wall","edge",Vector4i(0,0,0,0))
	piece.health=15
	piece.set_meta("receipt",{"cash":25,"cost":{"wood":1},"parts":{"gear":1}})
	var saved=JSON.parse_string(JSON.stringify(Save.capture(grid,{},Vector3.ZERO)))
	Save.clear(grid)
	Save.restore(saved,grid,b.spawn_by_id)
	var out=grid.edges.values()[0]
	var ok=out.health==15 and out.get_meta("receipt").cost.wood==1 and out.get_meta("receipt").cash==25
	print("PASS design cost and damage reload" if ok else "FAIL design reload")
	quit(0 if ok else 1)
