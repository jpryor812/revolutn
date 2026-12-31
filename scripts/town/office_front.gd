extends Node3D
## Upgrade the original porch in place. No physics bodies, new foundations or
## changes to the route between the plaza and the workbench.
const W=preload("res://scripts/build/workshop_art.gd")
const VL=preload("res://scripts/world/village_layout.gd")
const Names=preload("res://scripts/town/charter_office.gd").NAMES
var stamp=""

func update_front(game):
	var c=game.town.civic
	var era=int(c.get("office_era",0))
	var post=game.main.world_objects.get("Porch_Post_Timber_002")
	visible=era>0 and is_instance_valid(post) and post.is_inside_tree()
	if not visible: return
	var key=str(era,c.company)
	if stamp==key:return
	stamp=key
	for child in get_children(): child.queue_free()
	global_position=VL.at(Vector2(-11.,53.38))+Vector3.UP*3.96
	rotation.y=PI
	var width=3.+.55*era
	W.plank(self,0,0,0,width,.72,.15,W.GREEN)
	for sign_y in [-1,1]:
		W.plank(self,0,.35*sign_y,.07,width+.12,.06,.09,W.BRASS)
	var title=Label3D.new()
	title.text=Names[era].to_upper()
	title.font_size=52
	title.outline_size=4
	title.pixel_size=.0046
	title.modulate=Color(W.CREAM)
	title.position.z=.09
	title.visibility_range_end=95.
	add_child(title)
	for side in [-1,1]:
		var x=side*(width*.5+.14)
		W.pipe(self,x,.25,0,.045,1.65,W.BRASS)
		W.plank(self,x+.34*side,.82,0,.62,.4,.045,W.RED if era==3 else W.GREEN)
		W.plank(self,x+.34*side,.82,.029,.60,.073,.02,W.BRASS)
		for j in era:
			W.plank(self,side*(width*.5-.15-j*.112),0,.085,.055,.32,.02,W.BRASS)
