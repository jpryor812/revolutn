shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
// A depth-tested, distance-only supplement for subpixel irises. Mount on Mesh_0.
varying float fade;
varying float separation;
void vertex(){
 vec3 centre=(MODEL_MATRIX*vec4(-.014,.772,.177,1.)).xyz;
 vec3 ray=CAMERA_POSITION_WORLD-centre;
 float dist=length(ray);
 float facing=dot(normalize(ray),normalize(MODEL_MATRIX[2].xyz));
 fade=smoothstep(-.18,.68,facing)*smoothstep(8.,25.,dist)*(1.-smoothstep(92.,145.,dist));
 float width=max(.32,dist*.016);
 separation=.061/width;
 vec3 p=(VIEW_MATRIX*vec4(centre,1.)).xyz;
 POSITION=PROJECTION_MATRIX*vec4(p+vec3(VERTEX.xy*width,0.),1.);
}
void fragment(){
 vec2 p=abs(UV-.5);
 p.x-=separation;
 float r=length(p*vec2(1.,1.42));
 ALBEDO=vec3(.31,.07,1.)*exp(-r*r*18.)+vec3(.71,.45,1.)*exp(-r*r*175.)*2.;
 ALPHA=fade*(1.-smoothstep(.27,.47,r));
}
