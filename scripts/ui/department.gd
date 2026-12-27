extends Control
## Engraved index symbols, 20-unit plate.
var kind=""
var color=Color.WHITE
func _init():
	mouse_filter=MOUSE_FILTER_IGNORE
	size=Vector2(20,20)
func line(a:Array):
	var pts=PackedVector2Array()
	for j in range(0,a.size(),2): pts.append(Vector2(a[j],a[j+1]))
	draw_polyline(pts,color,1.7,true)
func ring(x,y,r):
	draw_arc(Vector2(x,y),r,0,TAU,22,color,1.65,true)
func _draw():
	match kind:
		"Production":
			line([10,19,10,10,5,9,2,4,7,4,10,10,13,4,18,2,17,7,10,10])
			line([4,18,10,15,16,18])
		"Hiring":
			ring(10,6,3.5)
			line([2,18,4,13,8,11,10,15,12,11,16,13,18,18])
			line([2,6,18,6])
		"Shipping":
			line([1,11,19,10,15,15,5,15,1,11,4,11,4,7,15,7,15,10])
			line([8,7,8,3,11,3,11,7])
			line([2,18,6,17,10,18,14,17,18,18])
		"Manifest":
			line([3,6,10,2,17,6,17,15,10,19,3,15,3,6,10,10,17,6])
			line([10,10,10,19])
			line([6,4,13,8,13,12])
		"Logistics":
			ring(5,15,2.6)
			ring(15,5,2.6)
			line([8,15,16,15,18,12,16,10,5,10,3,7,5,5,12,5])
		"Markets":
			ring(10,10,8)
			meridian()
			line([2,10,18,10])
		"Ledger":
			line([4,2,17,2,17,18,4,18,4,2,7,2,7,18])
			for y in [6,10,14]: line([10,y,14,y])
		"Settlement":
			line([1,10,10,2,19,10,16,10,16,18,12,18,12,12,8,12,8,18,4,18,4,10,1,10])
		"Skills":
			line([10,1,12,7,19,8,14,12,15,18,10,15,5,18,6,12,1,8,8,7,10,1])
		"Lab":
			line([6,2,14,2,12,2,12,8,18,17,2,17,8,8,8,2])
			line([6,12,14,12])
		"Tasks in progress":
			ring(10,11,7)
			line([7,1,13,1,10,1,10,4])
			line([10,6,10,11,14,13])
		"Missions":
			line([4,19,4,2,18,5,4,10])
			line([1,18,8,18])
		"Revolution":
			line([3,3,10,5,17,3,16,12,10,18,4,12,3,3])
			line([6,10,9,13,14,7])
		"Competition":
			line([1,18,1,11,7,11,7,6,13,6,13,13,19,13,19,18,1,18])
			line([10,1,10,4])
func meridian():
	line([10,2,7,6,7,14,10,18,13,14,13,6,10,2])
