shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
// A batch of camera-facing flecks. Their velocity is in emitter space, with
// gravity in world space. Kind 0 smoke, 1 debris, 2 sparks, 3 flare, 4 tracer, 5 drifting smoke.
uniform int kind;
uniform float age;
uniform float span;
uniform float diameter;
uniform float stretch;
uniform float gravity;
uniform float power;
uniform vec4 tint : source_color;
varying float phase;
varying float jitter;
void vertex(){
 vec3 velocity=mat3(MODEL_MATRIX)*INSTANCE_CUSTOM.xyz;
 jitter=INSTANCE_CUSTOM.w;
 float life=span*((kind==3 || kind==4)?1.:mix(.55,1.,jitter));
 phase=clamp(age/life,0.,1.);
 bool cloud=kind==0 || kind==5;
 float t=cloud?age/(1.+age*3.):age;
 vec3 at=MODEL_MATRIX[3].xyz+velocity*t;
 at.y-=.5*gravity*age*age;
 if(kind==5){
   // Brief forward jet, then carry broken wisps up and downwind.
   at+=vec3(.42+.18*jitter,.29+jitter*.26,-.12)*age;
 }
 vec3 move=velocity-vec3(0.,gravity*age,0.);
 float width=diameter*mix(.57,1.,jitter);
 float height=width*stretch;
 if(cloud){width*=.29+1.12*sqrt(phase);height=width;}
 if(kind==3){width*=1.-phase*.7;height=width;}
 if(kind==4){
   float reach=length(velocity);
   float head=min(reach,reach*(phase*1.44+.04));
   float tail=max(0.,reach*(phase*1.44-.4));
   at=MODEL_MATRIX[3].xyz+normalize(velocity)*mix(tail,head,UV.y);
   height=0.;
   width*=1.+.014*length(at-CAMERA_POSITION_WORLD);
 }
 vec2 dir=(VIEW_MATRIX*vec4(move,0.)).xy;
 dir=dot(dir,dir)>.000001?normalize(dir):vec2(0.,1.);
 if(cloud || kind==3) dir=vec2(cos(jitter*23.+phase),sin(jitter*23.+phase));
 vec3 center=(VIEW_MATRIX*vec4(at,1.)).xyz;
 VERTEX=vec3(center.xy+dir*VERTEX.y*height+vec2(-dir.y,dir.x)*VERTEX.x*width,center.z);
 // Position is already in view space.
 POSITION=PROJECTION_MATRIX*vec4(VERTEX,1.);
}
// A few octaves of advected density give the edges of the smoke room
// to break apart, even when several sprites overlap near the camera.
float hash21(vec2 p){
  vec3 q=fract(p.xyx*vec3(.1031,.103,.0973));
  q+=dot(q,q.yzx+33.33);
  return fract((q.x+q.y)*q.z);
}
float cloud_noise(vec2 p){
  vec2 i=floor(p);
  vec2 u=fract(p);
  u*=u*(3.-2.*u);
  return mix(mix(hash21(i),hash21(i+vec2(1.,0.)),u.x),mix(hash21(i+vec2(0.,1.)),hash21(i+1.),u.x),u.y);
}
void fragment(){
 vec2 p=UV*2.-1.;
 float r=length(p);
 float alpha=1.-smoothstep(.22,1.,r);
 float energy=power;
 if(kind==0 || kind==5){
   float v=jitter*17.+phase*2.;
   float n=sin(p.x*8.+v)*cos(p.y*11.+v)+.52*sin(p.y*29.+p.x*13.+v)*cos(p.x*19.-v);
   alpha=(1.-smoothstep(.02,.99,r+.114*n))*(.89+.11*n);
   if(kind==5){
     vec2 drift=vec2(.57,-.87)*phase;
     vec2 cell=p*3.6+vec2(jitter*127.,jitter*67.);
     float bulk=cloud_noise(cell+drift);
     float eddy=cloud_noise(cell*2.44+vec2(bulk,phase)-drift);
     float fiber=cloud_noise(cell*6.+2.*drift+eddy);
     float density=bulk*.49+eddy*.33+fiber*.18;
     float scallop=r+.61*(.48-density);
     alpha=(1.-smoothstep(.07,.94,scallop))*smoothstep(.15+.29*phase,.7,density)*smoothstep(0.,.052,phase);
     energy*=.68+.46*eddy;
   }
 }else if(kind==1){
   alpha=1.-smoothstep(.64,1.,r);
   energy*=.61+.6*jitter;
 }else if(kind==3){
   float a=atan(p.y,p.x+.0001)+jitter*5.;
   float petals=pow(.5+.5*cos(7.*a+1.8*sin(3.*a+phase*2.)),5.);
   petals*=.66+.31*cos(3.*a-2.);
   r*=1.+.14*sin(13.*a+phase*2.)+.08*cos(19.*a);
   alpha=max(.58*pow(max(1.-r,0.),2.),1.-smoothstep(.083,.31+.69*petals,r));
   energy*=.6+7.*exp(-r*11.);
 }else if(kind==4){
   alpha=(1.-smoothstep(.02,1.,abs(p.x)))*(.13+.87*UV.y);
 }
 ALBEDO=tint.rgb*energy;
 ALPHA=alpha*tint.a*(1.-smoothstep(kind==4?.72:.06,1.,phase));
}
