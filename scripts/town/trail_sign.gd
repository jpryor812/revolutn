extends RefCounted
## Each arm points along the actual bearing of its village in this campaign.
const Art=preload("res://scripts/town/town_art.gd")
const Detail=preload("res://scripts/town/trail_art.gd")

static func paint(index:int,at:Vector2)->String:
	if index<3:return "28624e"
	return "216176" if at.x<0 else "9c452d"

static func build(host,index:int):
	var at:Vector2=host.signs[index]
	var ink=paint(index,at)
	var sign=Node3D.new()
	sign.name="TrailPost%02d"%(index+1)
	host.add_child(sign)
	sign.position=host.point(at)
	Art._tube(sign,.135,.09,3.55,"694028",Vector3.UP*1.73)
	Art._tube(sign,.24,.18,.56,"675545",Vector3.UP*.24)
	Art._tube(sign,.145,.14,.35,ink,Vector3.UP*1.55)
	for y in [1.37,1.73,3.36]:
		Art._tube(sign,.15,.15,.07,"ffd563",Vector3.UP*y)
	Art._tube(sign,.24,.035,.23,ink,Vector3.UP*3.61)
	var league=host.m.company.competition
	var names=host.sign_routes(index)
	for j in mini(2,names.size()):
		var delta:Vector2=league.place(league.VILLAGES.find(names[j])+3)-at
		var arm=Node3D.new()
		sign.add_child(arm)
		arm.position.y=2.96-.68*j
		arm.rotation.y=-delta.angle()
		Detail.planks(Art._box(arm,Vector3(2.4,.52,.16),"75412c",Vector3(1.15,0,0)))
		Art._box(arm,Vector3(.36,.36,.15),"ffd563",Vector3(2.35,0,0),Vector3(0,0,PI*.25))
		Art._box(arm,Vector3(2.22,.43,.18),ink,Vector3(1.18,0,0))
		var caption=names[j].to_upper()
		var width=ThemeDB.fallback_font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,48).x
		for side in [-1,1]:
			var letters=Label3D.new()
			arm.add_child(letters)
			letters.text=caption
			letters.position=Vector3(1.18,0,side*.095)
			letters.rotation.y=PI if side<0 else 0.
			letters.font_size=48
			letters.pixel_size=minf(.0056,2.02/(width+6.))
			letters.modulate=Color("fff3be")
			letters.outline_size=3
			letters.visibility_range_end=28.
	for part in sign.find_children("*","MeshInstance3D",true,false):
		part.visibility_range_end=90.
	host.m.company.scene.words(sign,"%02d   •   %s"%[index+1,host.crossings[index]],4.,40.)
