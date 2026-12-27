extends RefCounted
## The village's shape, shared by the terrain, the buildings, the build grid and gameplay.
## The plot is a flat-topped hill (CLAIM_SIZE, HILL metres up) that narrows like a funnel
## toward the front (north, where soldiers come from). A shallow creek runs from a land
## bridge at the funnel's mouth down both sides of the hill and out into the lagoon, so the
## back of the hill is beach, with one road down to the dock.
## All positions here are Godot x/z; "local" means relative to CENTER, with -z = north.

const CENTER := Vector2(0.0, -20.0)          # world x/z of the claim's middle
const CLAIM_SIZE := Vector2(64.0, 170.0)     # 12 s across the back, 33 s front to back at a jog
const HALF := CLAIM_SIZE * 0.5
## The front of the claim narrows like a funnel down to the land bridge.
const FRONT_HALF := 12.0                     # half-width at the very front (24 m across)
const FUNNEL := 75.0                         # how far back from the front it reaches full width
const CORNER := 7.0                          # rounded corners of the hilltop
const HILL := 6.0                            # the hilltop is this far above the plain
const SLOPE := 26.0                          # typical metres from the hilltop edge to the plain
const MOAT_D := 30.0                         # creek centreline, metres outside the hilltop edge
const MOAT_HALF := 2.2                       # half the creek's width
const MOAT_SURFACE := -0.3
const MOAT_BED := -1.05                      # wading depth ~0.75 m
const BRIDGE_HALF := 6.0                     # the land bridge is 12 m wide
const RAMP := 36.0                           # gentle ramp down the bridge
const WADE_SPEED := 0.55                     # move speed in the creek

## Where things stand on the hilltop (local x/z, metres) and which way they face.
const HOUSE := Vector2(-12.0, 60.0)           # porch faces north, toward the yard
const BARN := Vector2(14.0, 60.0)             # big doors face north
const WELL := Vector2(0.0, 39.0)
const WINDMILL := Vector2(20.0, 35.0)         # its base; it fell over beside the storehouse
const TROUGH := Vector2(-5.0, 43.0)
const SPAWN := Vector2(-12.0, 51.5)           # by the porch steps, looking out at the yard
const GUN_RACK := Vector2(-15.0, 61.5)        # inside the house, on the back wall

## The coast. Local z of the waterline is shore_z(x): a point of land at the dock, a beach
## cove on each side of it, then two headlands that hold the lagoon.
const SEA := MOAT_SURFACE                    # sea and creek share one level
const DOCK_X := 1.0
const ROAD_TOP := 77.0                       # the dock road leaves the hilltop here...
const ROAD_FOOT := 113.0                     # ...and is down at the beach here
const ROAD_LOW := 0.72                       # height of the road at the dock
const ROAD_HALF := 3.0                       # half the road's flat width: two carts can pass

static func to_world(local: Vector2) -> Vector2:
	return CENTER + local

static func to_local(x: float, z: float) -> Vector2:
	return Vector2(x, z) - CENTER

## Half the hilltop's width `y` metres from the middle (local, -y is the front): narrow
## at the front, full width from FUNNEL metres back, with a gentle natural wobble.
static func half_width(y: float) -> float:
	var t := smoothstep(-HALF.y, -HALF.y + FUNNEL, y)
	return lerpf(FRONT_HALF, HALF.x, t) + 1.4 * sin(y * 0.083 + 0.7) + 0.9 * sin(y * 0.19 + 2.1)

## Signed distance to the hilltop edge: negative on top, positive outside.
static func edge_distance(x: float, z: float) -> float:
	var p := to_local(x, z)
	var w := half_width(p.y)
	var dw := half_width(p.y + 0.5) - half_width(p.y - 0.5)
	var side := (absf(p.x) - w) / sqrt(1.0 + dw * dw)   # measured square to the slanted side
	var ends := absf(p.y) - (HALF.y + 0.9 * sin(p.x * 0.13 + 0.4))
	var q := Vector2(side + CORNER, ends + CORNER)
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - CORNER

## 1 on the land bridge, 0 away from it (only off the north edge).
static func bridge(x: float, z: float) -> float:
	var p := to_local(x, z)
	if p.y > 0.0:
		return 0.0
	return 1.0 - smoothstep(BRIDGE_HALF, BRIDGE_HALF + 5.0, absf(p.x))

## How much creek there is here: 0 on the land bridge, 1 elsewhere around the ring.
static func moat_amount(x: float, z: float) -> float:
	var p := to_local(x, z)
	if p.y > 0.0:
		# The creek opens into the sea; the point of land under the dock road is dry.
		return smoothstep(17.0, 30.0, absf(p.x - DOCK_X)) if p.y > 88.0 else 1.0
	# Right up to the causeway's stone sides, where the arches are.
	return smoothstep(BRIDGE_HALF - 1.0, BRIDGE_HALF, absf(p.x))

## Height the hill adds here: HILL on the flat top, then a long uneven slope down to the
## creek (shorter here, longer there), and a gentle ramp down the land bridge.
static func hill_height(x: float, z: float) -> float:
	var d := edge_distance(x, z)
	if d <= 0.0:
		return HILL
	var p := to_local(x, z)
	var wobble := 1.0 + 0.15 * sin(p.x * 0.071 + p.y * 0.043 + 1.1) + 0.08 * sin(p.y * 0.17 - p.x * 0.11)
	var side := minf(SLOPE * wobble, MOAT_D - MOAT_HALF - 1.0)
	var length := lerpf(side, RAMP, bridge(x, z))
	if p.y > 0.0:
		# A longer, gentler foot on the beach side.
		side = minf(SLOPE * wobble, 27.0)
	var t := clampf(d / length, 0.0, 1.0)
	# Rounded shoulder, long toe, and a little unevenness partway down.
	var h := HILL * (1.0 - smoothstep(0.0, 1.0, t))
	return h + 0.35 * sin(p.x * 0.23 + p.y * 0.19) * t * (1.0 - t) * 4.0 * (1.0 - bridge(x, z))

## Carves the creek bed into `h`.
static func carve_moat(x: float, z: float, h: float) -> float:
	var m := moat_amount(x, z)
	if m <= 0.0:
		return h
	var md := absf(edge_distance(x, z) - MOAT_D)
	if md > MOAT_HALF + 1.0:
		return h
	# Flat bed in the middle; the banks rise to meet the water's edge at MOAT_HALF.
	var bed := lerpf(MOAT_BED, h, smoothstep(MOAT_HALF - 1.4, MOAT_HALF + 0.9, md))
	return lerpf(h, minf(h, bed), m)

## True where the creek's water is (for wading and placement checks).
static func in_moat(x: float, z: float) -> bool:
	return moat_amount(x, z) > 0.5 and absf(edge_distance(x, z) - MOAT_D) < MOAT_HALF

static func in_claim(x: float, z: float, margin := 0.0) -> bool:
	return edge_distance(x, z) <= -margin

## The creek's centreline as one open polyline (world x/z), every `step` metres, starting
## at the east end of the land bridge and running clockwise round to its west end.
static func moat_line(step := 2.0) -> PackedVector2Array:
	return contour(MOAT_D, step, true)

## The line `offset` metres outside the hilltop edge (0 = the edge itself), world x/z,
## evenly spaced, clockwise from due north. With `open_at_bridge` it skips the land bridge
## and starts at the bridge's east end.
static func contour(offset: float, step := 2.0, open_at_bridge := false) -> PackedVector2Array:
	# Walk round the claim by angle, finding where each ray from the middle crosses `offset`.
	var raw := PackedVector2Array()
	var samples := 900
	for i in range(samples + 1):
		var a := -PI * 0.5 + TAU * float(i) / samples   # from due north, clockwise
		var dir := Vector2(cos(a), sin(a))
		var lo := 0.0
		var hi := 400.0
		for k in range(30):
			var mid := (lo + hi) * 0.5
			var w := to_world(dir * mid)
			if edge_distance(w.x, w.y) < offset:
				lo = mid
			else:
				hi = mid
		var at := dir * lo
		if open_at_bridge and at.y < 0.0 and absf(at.x) < BRIDGE_HALF:
			continue  # the land bridge: the ring is open here (its ends run on under the bank)
		raw.append(at)
	# Even spacing.
	var pts := PackedVector2Array([raw[0]])
	var carry := 0.0
	for i in range(1, raw.size()):
		var a: Vector2 = raw[i - 1]
		var b: Vector2 = raw[i]
		var seg := a.distance_to(b)
		var t := step - carry
		while t <= seg:
			pts.append(a.lerp(b, t / seg))
			t += step
		carry = seg - (t - step)
	if pts[pts.size() - 1].distance_to(raw[raw.size() - 1]) > 0.2:
		pts.append(raw[raw.size() - 1])
	for i in range(pts.size()):
		pts[i] = to_world(pts[i])
	return pts

## Where the land bridge meets the plain (world x/z): aliens funnel through here.
static func bridge_foot() -> Vector2:
	return to_world(Vector2(0.0, -HALF.y - RAMP - 4.0))


# ---------------------------------------------------------------- the coast

## Local z of the waterline at local x.
static func shore_z(x: float) -> float:
	var ax := absf(x)
	var y := 102.0 + 18.5 * exp(-pow((x - DOCK_X) / 15.0, 2.0))
	y += (2.6 * sin(x * 0.083 + 0.6) + 1.3 * sin(x * 0.21 + 2.0)) * smoothstep(16.0, 46.0, ax)
	if x > 0.0:
		y += 150.0 * smoothstep(182.0, 270.0, x) - 11.0 * smoothstep(50.0, 84.0, x)
	else:
		y += 168.0 * smoothstep(86.0, 172.0, ax) - 9.0 * smoothstep(48.0, 80.0, ax)
	return y

## Metres inland from the waterline: positive on land, negative out at sea.
static func inland(x: float, z: float) -> float:
	var p := to_local(x, z)
	if p.y < 40.0:
		return 60.0
	var slope := shore_z(p.x + 1.0) - shore_z(p.x - 1.0)
	# Blend into the coastal shelf instead of dropping the inland hills
	# discontinuously at local y = 40 on the sides of each cove.
	var distance := (shore_z(p.x) - p.y) / sqrt(1.0 + slope * slope * 0.25)
	return lerpf(60.,distance,smoothstep(40.,78.,p.y))

static func in_sea(x: float, z: float) -> bool:
	return inland(x, z) < 0.0

## Shelves the land `h` down a beach and into the lagoon. Waist deep for the first 30 m or
## so, then it drops away.
static func carve_coast(x: float, z: float, h: float) -> float:
	var s := inland(x, z)
	if s > 24.0:
		return h
	var beach: float
	if s >= 0.0:
		beach = SEA + s * 0.075 + 0.35 * smoothstep(5.0, 14.0, s)
	else:
		# A wide sandy shelf, then a long fall to blue water measured from the coves' line.
		var p := to_local(x, z)
		var off := maxf(p.y - 152.0 - 4.0 * sin(x * 0.045), 0.0)
		if absf(p.x) > 90.0:
			off = maxf(off, minf(-s - 30.0, 60.0))
		beach = SEA - 1.45 * (1.0 - exp(s / 16.0)) - 0.085 * maxf(off, 0.0)
		beach = maxf(beach, -9.0)
	return lerpf(beach, h, smoothstep(5.0, 21.0, s))

## Height of the dock road at local z (valid between ROAD_TOP and the pier).
static func road_height(y: float) -> float:
	var t := clampf((y - ROAD_TOP) / (ROAD_FOOT - ROAD_TOP), 0.0, 1.0)
	# Even grade with short rounded ends: about 10 degrees, easy for a loaded cart.
	var e := t * t * (3.0 - 2.0 * t)
	return lerpf(HILL, ROAD_LOW, lerpf(t, e, 0.45))

## Local x of the dock road's middle at local z: one easy bend on the way down.
static func road_x(y: float) -> float:
	return DOCK_X - 3.0 * sin(PI * clampf((y - 82.0) / 34.0, 0.0, 1.0)) ** 2

## 1 on the dock road's bed, fading to 0 across its shoulders.
static func road_amount(x: float, z: float) -> float:
	var p := to_local(x, z)
	if p.y < ROAD_TOP - 1.0 or p.y > 122.5:
		return 0.0
	return 1.0 - smoothstep(ROAD_HALF + 0.6, ROAD_HALF + 8.0, absf(p.x - road_x(p.y)))
