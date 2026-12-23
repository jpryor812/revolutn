extends RefCounted
## Where the village's working places are: the one shared contract between the world art,
## the first-day gameplay and the overhead town view. Everything is hilltop-local x/z metres
## (ranch_layout.gd: -z is north, where soldiers come from; +z is south, the sea side).
## Use at()/rect_world() rather than adding the hill's centre yourself.

const RL = preload("res://scripts/world/ranch_layout.gd")

const DOCK := Vector2(1.0, 122.0)          # end of the road, where the cart unloads
const PIER_END := Vector2(1.0, 135.5)      # where you step off the ship on Day 1
const SHIP := Vector2(13.0, 146.0)         # moored steamship, broadside across the pier's end
const GATE := Vector2(1.0, 80.0)           # top of the road down to the dock
const ELDER := Vector2(-3.0, 31.0)         # Dona Remedios waits here, in the plaza
const PLAZA := Vector2(0.0, 32.0)
const CART_YARD := Vector2(-14.0, 38.0)    # where the cart is built and parked
const STOREHOUSE := Vector2(14.0, 46.0)    # barn front: picked bananas are stacked here
const WORKBENCH := Vector2(-15.0, 61.5)    # inside the house: where banana guns are crafted
const FIELD := Rect2(4.0, -14.0, 24.0, 34.0)   # banana rows; nothing else stands here
const SMALL_FIELD := Rect2(12.0, 3.0, 8.0, 17.0)   # the starting patch: two rows, four mounds deep (half the field's length)
const LOT := Vector2(-25,10)
const FAMILY := Vector2(5,36)
const BOULDER := Vector2(3,-5)
const HUTS: Array[Vector2] = [Vector2(-25, 24), Vector2(-25, -4), Vector2(-14, 16), Vector2(-14, 2)]
const GUARD_POSTS: Array[Vector2] = [Vector2(-6, -62), Vector2(8.5, -63.6), Vector2(-1, -47.4)]
## The ground under the posts is raised (ranch_pass.gd earthworks): metres above the hilltop.
## Anything placed by ground height or a downward ray stands right.
const GUARD_RISE: Array[float] = [2.4, 2.4, 4.3]
## Centre lines (local x) of the field's six raised soil rows, which run north-south.
const FIELD_ROWS: Array[float] = [6., 10., 14., 18., 22., 26.]
## The cart's road from the yard to the dock, in order.
const CART_ROAD: Array[Vector2] = [Vector2(-14, 38), Vector2(-9.5, 41.5), Vector2(-4, 47), Vector2(-0.6, 52), Vector2(1, 58), Vector2(1, 80), Vector2(-0.6, 91), Vector2(-2, 99), Vector2(-0.6, 107), Vector2(1, 116), Vector2(1, 122)]

## Landmarks (world lane).
const CHAPEL := Vector2(-25.0, 37.0)        # doors face the plaza; the bell tower is its north-east corner
const FOUNTAIN := Vector2(1.6, 31.8)        # General Bombardon's boots, funds pending
const BANDSTAND := Vector2(7.6, 23.9)
const SHRINE := Vector2(3.6, 98.5)          # on the bend of the dock road
const ORCHARD := Rect2(17.5, 25.0, 12.0, 7.4)
const SHED := Vector2(26.0, 22.6)           # field tools
const DONKEY := Vector2(-17.6, 46.2)

## Ground that's taken: no grass, plants or rocks here. Gardens, chapel, bandstand, shed...
const SOLID_PLOTS: Array[Rect2] = [Rect2(-30.0, 31.2, 10.0, 9.4), Rect2(-18.0, 6.3, 8.0, 5.5), Rect2(-18.0, -10.4, 8.0, 7.4), Rect2(24.6, 21.4, 2.8, 2.4), Rect2(5.2, 21.5, 4.8, 4.8), Rect2(-19.6, 44.4, 4.0, 3.6), Rect2(-34.0, 34.6, 4.8, 5.2)]   # the last: the chapel's back room
## Level lawn with nothing on it, for the player to build on.
const BUILD_PLOTS: Array[Rect2] = [Rect2(-17.0, -34.0, 14.0, 19.0), Rect2(-9.2, -10.5, 7.6, 11.0), Rect2(-30.0, 48.0, 10.0, 11.0), Rect2(21.6, 43.0, 8.4, 24.0), Rect2(-17.0, -34.0, 10.0, 18.0)]

## Clear places to stand beside each scene, for villagers with nothing to do:
## name -> [local x/z, point to look at].
const SPOTS := {
	"fisherman_boat": [Vector2(-25.4, 28.4), Vector2(-27.0, 30.2)],
	"fisherman_nets": [Vector2(-21.4, 28.9), Vector2(-20.4, 30.2)],
	"seamstress_table": [Vector2(-20.6, 5.4), Vector2(-21.8, 5.4)],
	"seamstress_line": [Vector2(-25.0, 15.6), Vector2(-25.0, 17.0)],
	"cook_oven": [Vector2(-21.4, -9.0), Vector2(-23.0, -9.4)],
	"cook_hens": [Vector2(-20.8, -12.6), Vector2(-23.5, -13.0)],
	"musician_stool": [Vector2(-13.0, 21.6), Vector2(-10.0, 24.0)],
	"musician_listener": [Vector2(-11.0, 23.0), Vector2(-13.0, 21.6)],
	"gardener_beds": [Vector2(-9.2, 9.0), Vector2(-13.0, 9.0)],
	"gardener_maize": [Vector2(-9.2, -6.6), Vector2(-13.0, -6.6)],
	"donkey": [Vector2(-15.0, 45.2), Vector2(-17.4, 46.2)],
	"chapel_steps": [Vector2(-18.6, 35.4), Vector2(-21.0, 37.0)],
	"fountain_rim": [Vector2(4.8, 33.6), Vector2(1.6, 31.8)],
	"bandstand": [Vector2(4.6, 26.6), Vector2(7.6, 23.9)],
	"market_fruit": [Vector2(6.0, 31.6), Vector2(8.0, 31.6)],
	"orchard": [Vector2(16.4, 28.0), Vector2(20.0, 28.0)],
	"shrine": [Vector2(1.9, 98.5), Vector2(3.6, 98.5)],
	"beach_boats": [Vector2(-8.4, 106.2), Vector2(-11.0, 107.5)],
	"beach_fish": [Vector2(-19.2, 98.6), Vector2(-21.0, 99.6)],
	"pier_trolley": [Vector2(0.9, 128.2), Vector2(2.7, 128.8)],
}

## Local x/z -> world position. `ground` is any callable (x, z) -> height.
static func at(local: Vector2, ground := Callable()) -> Vector3:
	var p := RL.to_world(local)
	return Vector3(p.x, float(ground.call(p.x, p.y)) if ground.is_valid() else RL.HILL, p.y)

static func rect_world(r: Rect2) -> Rect2:
	return Rect2(RL.to_world(r.position), r.size)

# Fill two central lanes lengthwise. Each later lane opens four mounds at a time.
static func depth(slots:int,col:int) -> int:
	if col in [2,3]: return mini(8,slots/2)
	return clampi(slots-16-8*[1,4,0,5].find(col),0,8)

static func lane_start(rows:int) -> float:
	return FIELD.end.y-FIELD.size.y*rows/8.

static func cultivated(slots:int) -> Rect2:
	var rect:=Rect2(12.,lane_start(depth(slots,2)),8.,FIELD.end.y-lane_start(depth(slots,2)))
	for col in [1,4,0,5]:
		if depth(slots,col)>0: rect=rect.merge(Rect2(4.+4.*col,3.,4.,17.))
	return rect

static func boundary(slots:int,pad:=0.) -> Array[Vector2]:
	var rect:=cultivated(slots).grow(pad)
	var a:=rect.position
	var b:=rect.end
	var edge:Array[Vector2]=[]
	if slots>16 and slots%8==4:
		var step:=3.-pad
		if slots in [20,36]:
			edge.assign([Vector2(a.x,step),Vector2(a.x+4,step),Vector2(a.x+4,a.y),Vector2(b.x,a.y)])
		else:
			edge.assign([a,Vector2(b.x-4,a.y),Vector2(b.x-4,step),Vector2(b.x,step)])
	else:
		edge.assign([a,Vector2(b.x,a.y)])
	edge.append_array([b,Vector2(a.x,b.y),edge[0]])
	return edge
