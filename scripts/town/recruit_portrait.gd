extends Control
## Printed character medallion. Coordinates use a 144-unit square.
var person:Dictionary

func oval(x:float,y:float,w:float,h:float,color:String,angle:=0.) -> void:
	var contour:=PackedVector2Array()
	for step in 48:
		var angle_at:=TAU*step/48.
		contour.append(Vector2(x,y)+Vector2(w*cos(angle_at),h*sin(angle_at)).rotated(angle))
	draw_colored_polygon(contour,Color(color))

func shape(points:Array,color:String) -> void:
	var vertices:=PackedVector2Array()
	for i in range(0,points.size(),2): vertices.append(Vector2(points[i],points[i+1]))
	draw_colored_polygon(vertices,Color(color))

func _draw() -> void:
	if size.x>0.: draw_set_transform(Vector2.ZERO,0.,Vector2.ONE*size.x/144.)
	var seed_id:=absi(hash(person.name))
	var female:bool=person.name.split(" ")[0] in ["Inés","Flora","Alba","Marina","Ana","Rosa","Clara","Yara","Elena","Pilar","Dora","Nina","Eva","Vera","Marta"]
	var skin:String=["df9155","bc6b42","efb477","a1593e","d57b49"][seed_id%5]
	var dark:=Color(skin).darkened(.19).to_html(false)
	var hair:String=["392432","462a24","703b25","2b272b"][seed_id%4]
	var shirt:String=["185958","9d4031","2b5573","705074"][(seed_id/5)%4]
	var hat:bool=person.role in ["Mercenary","Negotiator","Agronomist","Engineer"]
	draw_rect(Rect2(0,0,144,144),Color("eed08b"))
	oval(75,66,53,53,"fff0bc")
	for side in [-1,1]:
		for j in 5: oval(72+side*(62-j*2),126-j*11,6,28,"85a478",side*(.9-j*.16))
	oval(72,147,63,37,shirt)
	if female: oval(72,78,43,51,hair)
	shape([54,94,90,94,91,118,72,140,53,118],dark)
	shape([47,108,72,133,51,128,39,114],"fff1cc")
	shape([97,108,72,133,93,128,105,114],"fff1cc")
	oval(72,62,39,43,hair)
	for x in [36,108]: oval(x,76,9,12,dark)
	oval(72,74,34,41,skin)
	oval(72,90,30,24,skin)
	if not hat:
		for j in 6: oval(46+10*j,41-12*sin(j*.52),14,15,hair)
		oval(55,40,25,12,hair,-.42)
	for side in [-1,1]:
		var x:int=72+side*16
		oval(x,74,9,6,"fff3dd")
		oval(x+1,74,4,5,hair)
		oval(x+2,72,1.4,1.4,"ffffff")
		oval(x,64,11,3,hair,-side*.16)
		if female: oval(35 if side<0 else 109,87,3,5,"ffcf55")
	shape([72,74,66,87,77,87],dark)
	oval(72,97,11,5,"80392e")
	oval(72,95,9,2,"fff4dc")
	if not female and (seed_id%3!=0 or person.name=="Esteban Bigote"):
		for side in [-1,1]:
			oval(72+side*11,92,15,5,hair,side*.16)
			oval(72+side*23,91,7,3,hair,-side*.6)
	if person.role in ["Scientist","Accountant","Botanist","Doctor"]:
		for x in [56,88]: draw_arc(Vector2(x,75),13,0,TAU,32,Color(hair),2.5,true)
		draw_line(Vector2(69,74),Vector2(75,74),Color(hair),3)
	if hat:
		shape([33,49,43,17,89,12,104,18,112,49],"bd803e")
		shape([39,37,106,32,111,49,35,52],shirt)
		oval(72,49,64,9,"94502a",-.05)
		oval(72,46,64,8,"ffd372",-.05)
		oval(74,33,6,6,"ffda68")
	draw_rect(Rect2(1,1,142,142),Color("93683e"),false,2)

