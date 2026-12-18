shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never;
varying vec3 p;
void vertex(){p=VERTEX;}
void fragment(){
 float rim=pow(1.0-abs(dot(normalize(NORMAL),normalize(VIEW))),3.0);
 float ribs=pow(max(0.0,sin(atan(p.x,p.z)*64.0+p.y*.018)),24.0);
 float wave=pow(max(0.0,sin(p.y*.09-TIME*.25)),36.0);
 ALBEDO=vec3(.34,.55,.61);
 ALPHA=clamp(.004+rim*.13+ribs*.07+wave*.018,0.0,.28);
}
