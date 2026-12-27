extends RefCounted
## One draw per landing. Coordinates run along each board so the joins, grain
## and dark nail heads stay fixed when viewed from the beach or from above.
const Art=preload("res://scripts/town/town_art.gd")
const Batch=preload("res://scripts/build/component_mesh.gd")
static var material:ShaderMaterial
static func deck(host,center:Vector3,span:Vector3,rows:int):
	if not material:
		material=ShaderMaterial.new()
		material.shader=Shader.new()
		material.shader.code="""
shader_type spatial;
varying vec3 wood;
varying vec3 tint;
void vertex(){
	wood=VERTEX;
	tint=pow(COLOR.rgb,vec3(1.95));
}
float hash(float x) { return fract(sin(x)*137.24); }
void fragment() {
	float row=floor(wood.z);
	float y=fract(wood.z);
	float salt=hash(row*4.56);
	float x=wood.x+salt*4.;
	float grain=y*105.+sin(2.8*x+row)*1.3+sin(x*5.+y*9.)*.62;
	float edge=min(y,1.-y);
	float seam=abs(fract(x*.225)-.5)*4.445;
	float grain_light=(sin(grain)+.5*sin(grain*2.3))*.055*(1.-smoothstep(.7,3.,fwidth(grain)));
	float sun=1.+grain_light+.12*sin(y*10.+sin(x*1.4)+row);
	sun*=mix(.58,1.,smoothstep(.0,.056,edge))*mix(.46,1.,smoothstep(0.,.025,seam));
	float nail=length(vec2(seam-.091,(edge-.22)*.31));
	sun*=mix(.26,1.,smoothstep(.012,.022+fwidth(nail),nail));
	ALBEDO=tint*sun;
	ROUGHNESS=.88-.09*salt;
}
"""
	var temp=Node3D.new()
	var spacing=span.z/rows
	for i in rows:
		Art._box(temp,Vector3(span.x,span.y,.994),["87593e","946747","a3734d","885e44","9e7052"][i%5],Vector3(0,0,i+.5))
	var inst=MeshInstance3D.new()
	inst.mesh=Batch.bake(temp.get_children())
	temp.free()
	host.add_child(inst)
	inst.material_override=material
	inst.position=center-Vector3(0,0,span.z*.5)
	inst.scale.z=spacing
	inst.visibility_range_end=220.
	return inst
