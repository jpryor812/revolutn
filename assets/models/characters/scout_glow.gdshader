shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled;
// Overlay for the existing single-surface gunslinger UV layout (both LODs).
// Instance uniforms keep the shared material independent per scout.
instance uniform float heartbeat : hint_range(0.,1.) = 1.;
instance uniform float hit_pulse : hint_range(0.,1.) = 0.;
varying vec3 local_position;
void vertex(){local_position=VERTEX;}
void fragment(){
 float range_factor=smoothstep(8.,67.,length(VERTEX));
 vec2 a=UV-vec2(.684,.179);
 vec2 b=UV-vec2(.813,.663);
 vec2 e=mat2(vec2(.76,.65),vec2(.65,-.76))*a;
 vec2 f=mat2(vec2(.96,-.28),vec2(.28,.96))*b;
 float eyes=min(length(e*vec2(1.,1.87)),length(f*vec2(1.,1.87)));
 float face=step(.681,local_position.y)*step(local_position.y,.833)*step(.074,local_position.z);
 float hot=1.-smoothstep(.002,.007+.012*range_factor,eyes);
 float aura=exp(-eyes*105.);
 float breath=.92+.08*sin(TIME*3.+MODEL_MATRIX[3].x);
 vec3 lilac=vec3(.46,.127,1.);
 vec3 glow=(lilac*aura*1.5+vec3(.61,.39,1.)*hot*4.1)*face*breath;
 float edge=pow(1.-max(0.,dot(NORMAL,VIEW)),3.);
 glow+=lilac*edge*range_factor*.19*smoothstep(-.35,.54,local_position.y);
 ALBEDO=glow*heartbeat+hit_pulse*(vec3(.22,.12,.33)+edge*vec3(1.,.76,1.));
 ALPHA=1.;
}
