extends RefCounted
## Quartermaster's patterns. Draft in the actor's bind space or the gun's
## grip space. Fuse the trim and fittings once per moving part, across raids.
const Art=preload("res://scripts/town/town_art.gd")
const Batch=preload("res://scripts/build/component_mesh.gd")
const INK="161c2c"
const GUN="293743"
const STEEL="657d82"
const SILVER="9fbdba"
const BRASS="d99e37"
const GOLD="ebba5f"
const LEATHER="653820"
const RED="bb3227"
const IVORY="ffedbf"
const LENS="1ec3d1"
const Z=Vector3(PI*.5,0,0)
const X=Vector3(0,0,PI*.5)
var parts:Node3D

func mount(host,key,draw:Callable):
	var id="army_"+key
	if not Batch.cache.has(id):
		parts=Node3D.new()
		draw.call()
		Batch.store(id,parts)
		parts=null
	var mesh=Batch.install(host,id,null)[0]
	mesh.visibility_range_end=100.
	return mesh

func box(at,size,dye,rot:=Vector3.ZERO):
	return Art._box(parts,size,dye,at,rot)

func tube(at,r,h,dye,rot:=Vector3.ZERO,top:=-1.,sides:=16):
	return Art._tube(parts,r,r if top<0. else top,h,dye,at,rot,sides)

func oval(at,size,dye):
	var m=SphereMesh.new()
	m.radial_segments=16
	m.rings=8
	return Art._part(parts,m,dye,at,Vector3.ZERO,size)

func ring(at,r,width,dye,rot:=Vector3.ZERO):
	var m=TorusMesh.new()
	m.inner_radius=r-width
	m.outer_radius=r+width
	m.rings=24
	m.ring_segments=8
	return Art._part(parts,m,dye,at,rot)

func rod(a:Vector3,b:Vector3,r,dye,top:=-1.):
	var t=tube((a+b)*.5,r,a.distance_to(b),dye,Vector3.ZERO,top,10)
	t.basis=Basis(Quaternion(Vector3.UP,a.direction_to(b)))

func cross_badge(at,span,field,mark):
	tube(at,span*.7,.02,field,Z,-1.,24)
	ring(at+Vector3(0,0,.01),span*.65,.004,GOLD,Z)
	box(at+Vector3(0,0,.013),Vector3(span*.31,span,.014),mark)
	box(at+Vector3(0,0,.013),Vector3(span,span*.31,.014),mark)
