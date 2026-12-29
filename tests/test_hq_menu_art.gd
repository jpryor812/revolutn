extends "res://tests/test_hq_controls.gd"
## Run windowed in the isolated test project for a visual regression gallery.
func capture(tag):
	for i in 8:await process_frame
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	root.get_texture().get_image().save_png("res://shots/"+tag+".png")

func check_art():
	var print_set=preload("res://scripts/ui/engraving.gd")
	verify(print_set.SKILLS.size()==preload("res://scripts/town/founder.gd").NAMES.size(),"Every skill has an engraving")
	var art=preload("res://scripts/ui/journal_art.gd")
	var stock=preload("res://scripts/ui/stock_plate.gd")
	for item in ["farm","packing","small_warehouse","Shipping","Hiring","metal","wood","stone","crates"]:
		var key="stock/"+item
		var plate=art.plate(key,stock.illustrate.bind(item),56,44,3)
		verify(plate.get_width()==168 and plate==art.plate(key,Callable(),56,44,3),"Cached illustration for "+item)

func run():
	check_art()
	g=load("res://scenes/hq.tscn").instantiate()
	g.auto_path="user://test-only-auto.save"
	g.save_path="user://test-only.save"
	g.intro=false
	root.add_child(g)
	current_scene=g
	g.paused=true
	for i in 8:await process_frame
	for page in ["Production","Research","Fleet","Logistics","Build","Market","Hiring","Settlement","Shipping","Villages"]:
		g.show_page(page)
		await capture(page)
		verify(g.ui.scroll.get_h_scroll_bar().max_value<=g.ui.scroll.size.x+2,page+" fits the journal")
		if page=="Build" and DisplayServer.get_name()!="headless":
			var previews=g.ui.body.find_children("*","TextureRect",true,false)
			verify(previews.size()>1,"Several building previews rendered together")
			for shot in previews:
				var bounds=shot.texture.get_image().get_used_rect()
				verify(bounds.has_area() and shot.texture.get_image().has_mipmaps(),"Building has visible, filtered artwork")
		if page=="Fleet":
			g.ui.scroll.scroll_vertical=10000
			await capture("Chart")
	g.show_page("Skills")
	await capture("Skills")
	g.ui.close_skills()
	g.race.open_contest(false)
	g.show_page("Recruiting")
	await capture("Specialist")
	print("SUMMARY ",failures," errors")
	quit(failures)
