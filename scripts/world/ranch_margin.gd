extends RefCounted
## Non-blocking riparian plants, alluvial fans and flowers beside the cart road.
## A separate stream leaves the gameplay scatter and the salvage map untouched.
const Pass = preload("res://scripts/world/ranch_pass.gd")
const RL = preload("res://scripts/world/ranch_layout.gd")
var r := RandomNumberGenerator.new()
var groups := {}
var heights := {}
var land: Node3D

# Follow the two triangles of the visible one-metre cells. Along the steep
# bank the analytic creek profile can be much lower than the rendered bed.
func _height(p: Vector2) -> float:
	var a:=p.floor()
	var uv:=p-a
	var sign_step:=1.
	if uv.x+uv.y>1.:
		a+=Vector2.ONE
		uv=Vector2.ONE-uv
		sign_step=-1.
	var b:=a+Vector2(sign_step,0.)
	var c:=a+Vector2(0.,sign_step)
	for q: Vector2 in [a,b,c]:
		if not heights.has(q): heights[q]=land.ground_height(q.x,q.y)
	return heights[a]*(1.-uv.x-uv.y)+heights[b]*uv.x+heights[c]*uv.y

func _put(kind: int, p: Vector2, size: Vector3, yaw: float, bury:=0.) -> void:
	var key:=Vector3i(floori(p.x/28.),kind,floori(p.y/28.))
	if not groups.has(key): groups[key]=[]
	var tilt:=r.randf_range(-.17,.17) if kind<2 else 0.
	var rot:=Basis.from_euler(Vector3(tilt,yaw,tilt*.65)).scaled_local(size)
	groups[key].append(Transform3D(rot,Vector3(p.x,_height(p)-bury,p.y)))

func _bank() -> void:
	for line in land.creek_lines:
		var pts: PackedVector2Array=line.points
		for j in range(pts.size()-1):
			var a:=pts[j]
			var b:=pts[j+1]
			var dir:=(b-a).normalized()
			var right:=Vector2(-dir.y,dir.x)
			var steps:=maxi(1,ceili(a.distance_to(b)/.87))
			for n in steps:
				var middle:=a.lerp(b,(n+r.randf())/steps)
				if absf(middle.x)>90. or middle.y < -126. or middle.y>88.: continue
				for side: float in [-1.,1.]:
					var normal:=right*side
					var phase:=middle.x*.67+middle.y*.46+side*3.1
					var gravel:=sin(phase*.61)+.59*sin(phase*2.3)
					var edge: Vector2=middle+normal*(line.width*.5-(.48 if line.moat else .12))
					# Gravel tongues reach furthest into the stream at the
					# inside of a bend. Keep a shallow corridor through them.
					if gravel>.09:
						for k in 7:
							var p:=edge+dir*r.randfn(0.,.55)+normal*r.randf_range(-.66*gravel,.44)
							var s:=r.randf_range(.047,.19) if k>0 else r.randf_range(.18,.34)
							_put(k%2,p,Vector3(s*1.19,s*.58,s),dir.angle()+r.randf_range(-1.,1.),s*.032)
					if gravel>.49 and r.randf()<.69: continue
					for k in r.randi_range(2,6):
						var p:=edge+dir*r.randfn(0.,.52)+normal*r.randf_range(-.39,.92)
						var rise: float=_height(p)-land._water_surface(p,line.moat)
						if rise<-.26 or rise>.54: continue
						var s:=r.randf_range(.49,1.25)*(.9+.22*cos(phase))
						_put(2,p,Vector3(s,s*r.randf_range(.68,1.23),s),r.randf()*TAU,.042)
						if k==1 and rise<.12 and sin(phase)>.0:
							_put(3,p,Vector3.ONE*r.randf_range(.67,1.34),r.randf()*TAU,.056)

func _bluff() -> void:
	for spec in Pass.CLAIM+Pass.CUT:
		var centre:=Vector2(spec[0],spec[1])
		if centre.y < -132.: continue
		for n in 8:
			var phi:=r.randf()*TAU
			var anchor:=centre+Vector2.from_angle(phi)*float(spec[2])*r.randf_range(1.16,1.91)
			if absf(Pass.offset(anchor))<3.85 or land._in_building_footprint(anchor,1.6) or land.near_water(anchor.x,anchor.y,1.1): continue
			if n<3:
				_put(4,anchor,Vector3.ONE*r.randf_range(.65,1.29),phi,.05)
			else:
				for j in r.randi_range(4,12):
					var p:=anchor+Vector2(r.randfn(0.,.62),r.randfn(0.,.45))
					_put(5,p,Vector3.ONE*r.randf_range(.48,1.19),r.randf()*TAU,.026)
	# Narrow scatter follows the two verges. The centre stays clear.
	for i in 370:
		var z:=r.randf_range(-119.,13.)
		var p:=Vector2(Pass.x_at(z),z)
		var dx:=Pass.x_at(z+.5)-Pass.x_at(z-.5)
		p.x+=sqrt(1.+dx*dx)*r.randf_range(1.52,3.92)*(-1. if i%2 else 1.)
		for k in r.randi_range(2,6):
			var s:=r.randf_range(.026,.108)
			_put(i%2,p+Vector2(r.randfn(0.,.23),r.randfn(0.,.47)),Vector3(s,s*.58,s*.8),r.randf()*TAU)

func _blade(st: SurfaceTool, root: Vector3, ray: Vector3, height: float, spread: float, width: float, color: Color, spear: bool) -> void:
	var side:=Vector3(-ray.z,0,ray.x)*width
	var bottom:=Color("494327")
	var last:=root
	var w:=side*.66
	for i in range(1,5):
		var t:=i*.25
		var next:=root+Vector3.UP*(height*(t+(0.08 if spear else .27)*sin(PI*t)))+ray*spread*t*(t*.65+.35)
		var ww:=side*(1.-t*t)*(.89+.17*sin(t*PI))
		for item in [[last-w,0],[last+w,0],[next+ww,1],[last-w,0],[next+ww,1],[next-ww,1]]:
			var f:=t-.25+float(item[1])*.25
			var shade:=bottom.lerp(color,sqrt(f))
			if spear and f>.9: shade=shade.lerp(Color("ebcb80"),.37)
			st.set_normal((Vector3.UP*.69+ray*(.78-f)).normalized())
			st.set_color(Color(shade.r,shade.g,shade.b,f*f*(.26 if spear else 1.)))
			st.add_vertex(item[0])
		last=next
		w=ww

func _leaves(spear: bool) -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count:=39 if spear else 22
	for k in count:
		var a:=k*2.4+r.randf_range(-.23,.23)
		var f:=(k+.5)/count
		var ray:=Vector3(cos(a),0,sin(a))
		var h:=(.78-.64*f if spear else .77-.49*f)*r.randf_range(.72,1.18)
		var spread:=(.08+.57*f if spear else .12+.33*f)*r.randf_range(.64,1.18)
		var col:=Color("8caa81").lerp(Color("678164"),r.randf()) if spear else Color("79904a").lerp(Color("beaf5c"),r.randf())
		if f>.86: col=col.lerp(Color("b58a53"),.76)
		_blade(st,ray*(.045 if spear else .13)*f,ray,h,spread,.034 if spear else .016,col,spear)
	st.index()
	return st.commit()

func _blooms() -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for stem in 4:
		var a:=stem*2.4
		var ray:=Vector3(cos(a),0,sin(a))
		var root:=ray*.073
		var tip:=ray*r.randf_range(.12,.29)+Vector3.UP*r.randf_range(.29,.59)
		land._tube(st,root,tip,.005,.002,Color("848142"),3)
		for j in 3:
			var base:=root.lerp(tip,.25+.14*j)
			var d:=ray.rotated(Vector3.UP,j*2.4)
			var width:=d.cross(Vector3.UP)*.017
			land._quad(st,base,base+d*.044-width,base+d*.12+Vector3.UP*.049,base+d*.07+width,Color(.47,.55,.26,.54))
		for j in 10:
			var d:=Vector3(cos(j*.628),0,sin(j*.628))
			var w:=d.cross(Vector3.UP)*.013
			var end:=tip+d*.047+Vector3.UP*(.022*d.dot(ray)-.013)
			land._quad(st,tip-w*.36,tip+w*.36,end+w,end-w,Color(1.,.66+.19*sin(j*2.),.09,.85))
		land._tube(st,tip,tip+Vector3.UP*.016,.016,.008,Color("763a16"),6)
	st.generate_normals()
	st.index()
	return st.commit()

func plant(terrain: Node3D) -> void:
	land=terrain
	r.seed=991702
	_bank()
	_bluff()
	var meshes:=[land.BOULDERS[1],land.BOULDERS[2],_leaves(false),land._reed_mesh(),_leaves(true),_blooms()]
	var labels:=["Shingle","Flint","Sedge","Cattail","Yucca","Coreopsis"]
	var ranges:=[36.,36.,47.,60.,57.,34.]
	for key: Vector3i in groups:
		var k:=key.y
		var mat: Material=land.stone_material if k<2 else land.grass_material
		var batch: MultiMeshInstance3D=land._make_multimesh(labels[k]+"_"+str(key.x)+"_"+str(key.z),meshes[k],mat,groups[key],0.,ranges[k])
		if k!=4: batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
