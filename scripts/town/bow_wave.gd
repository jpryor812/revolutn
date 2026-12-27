extends RefCounted
## A pair of ribbons at water level, torn into foam toward the stern.
static var water:ShaderMaterial

static func attach(host:Node3D,width:float,length:float,level:float):
	if not water:
		water=ShaderMaterial.new()
		water.shader=Shader.new()
		water.shader.code="""
shader_type spatial;
render_mode cull_disabled, unshaded, depth_draw_never;
void fragment() {
	float x=UV.x;
	float z=UV.y;
	float run=32.*z-4.2*TIME;
	float ripples=sin(run+x*8.)+sin(run*2.12-x*6.1);
	float line=abs(x-.35-.065*ripples);
	float front=1.-smoothstep(.01,.12,line);
	float broken=.5+.5*sin(31.*x-run*.7+1.1*ripples);
	float haze=(1.-smoothstep(.15,.54,line))*(.19+.5*broken);
	ALBEDO=mix(vec3(.17,.62,.59),vec3(.96,1.,.97),front+.43*broken);
	ALPHA=clamp(front*.77+haze,0.,.92)*smoothstep(.0,.09,z)*(1.-smoothstep(.51,1.,z));
}
"""
	var ribbon=SurfaceTool.new()
	ribbon.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.,1.]:
		for i in 18:
			for uv in [Vector2(0,0),Vector2(0,1),Vector2(1,1),Vector2(0,0),Vector2(1,1),Vector2(1,0)]:
				var z=(i+uv.y)/18.
				var distance=width*(.19+.33*(1.-pow(1.-z,8.))+.53*z*z)
				ribbon.set_uv(Vector2(uv.x,z))
				ribbon.add_vertex(Vector3(side*(distance+width*(uv.x-.38)*(.06+.46*z)),level,(z*1.41-.47)*length))
	var mesh=MeshInstance3D.new()
	mesh.mesh=ribbon.commit()
	mesh.material_override=water
	mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.visibility_range_end=170.
	host.add_child(mesh)
