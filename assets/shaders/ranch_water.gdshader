shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
varying vec3 world_position;
void vertex(){
 world_position=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 VERTEX.y+=.006*sin(world_position.x*1.73+world_position.z*.83+TIME*.87);
}
float surface_z(vec2 uv,mat4 inv){
 float d=textureLod(scene_depth,uv,0.).r;
 vec4 v=inv*vec4(uv*2.-1.,d,1.);
 return v.z/max(v.w,.00001);
}
// March a short reflected ray towards the bank. At the edge of the screen
// or over open sky let the environment reflection take over.
vec4 bank(vec3 origin,vec3 ray,mat4 proj,mat4 inv){
 float travel=.09;
 float stride=.11;
 for(int i=0;i<17;i++){
   travel+=stride;
   vec3 p=origin+ray*travel;
   vec4 clip=proj*vec4(p,1.);
   vec2 uv=clip.xy/clip.w*.5+.5;
   if(clip.w<=0. || any(lessThan(uv,vec2(.001))) || any(greaterThan(uv,vec2(.999)))) break;
   float gap=surface_z(uv,inv)-p.z;
   if(gap>0. && gap<.18+stride*1.55){
     vec2 edge=min(uv,1.-uv);
     float valid=smoothstep(.0,.085,min(edge.x,edge.y))*(1.-smoothstep(8.,18.,travel));
     return vec4(textureLod(scene_color,uv,0.).rgb,valid);
   }
   stride*=1.225;
 }
 return vec4(0.);
}
void fragment(){
 float thickness=max(0.,VERTEX.z-surface_z(SCREEN_UV,INV_PROJECTION_MATRIX));
 float dist=length(VERTEX);
 vec2 p=world_position.xz;
 float t=TIME*.015;
 vec2 drift=vec2(t,-.27*t);
 vec2 u=p*vec2(.049,.145)+drift;
 vec2 v=vec2(p.y+p.x*.28,p.x-p.y*.31)*vec2(.041,.097)-drift*.68;
 vec2 turbulence=vec2(texture(weather,u).r,texture(weather,v).r)-.5;
 float wrinkle=texture(weather,u*2.66-drift+turbulence*.036).r-.5;
 vec3 chop=vec3(.19*turbulence.x+.059*wrinkle,1.,.16*turbulence.y+.065*wrinkle);
 vec3 n=normalize((VIEW_MATRIX*vec4(chop,0.)).xyz);
 NORMAL=n;
 float grazing=clamp(1.-dot(n,VIEW),0.,1.);
 float fresnel=.06+.9*pow(grazing,3.1);
 float reflective=1.-smoothstep(19.,39.,dist);
 vec4 reflected=vec4(0.);
 if(reflective>.01){
   reflected=bank(VERTEX,reflect(-VIEW,n),PROJECTION_MATRIX,INV_PROJECTION_MATRIX);
 }
 float bank_mix=reflected.a*reflective;
 float deep=1.-exp(-thickness*1.68);
 ALBEDO=mix(vec3(.077,.106,.075),vec3(.013,.043,.043),deep)*(1.-fresnel*bank_mix);
 EMISSION=reflected.rgb*fresnel*bank_mix*.88;
 ROUGHNESS=.156+.121*wrinkle+.085*deep;
 SPECULAR=.62*(1.-.92*bank_mix);
 ALPHA=(.16+.56*deep+.26*fresnel)*smoothstep(.0,.062,thickness);
}
