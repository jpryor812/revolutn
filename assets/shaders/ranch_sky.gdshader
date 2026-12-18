shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
// The existing procedural sky still lights the scene and sets its gradient.
// Only the pixels beyond opaque scenery receive this high cloud layer.
uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
uniform vec3 daylight : source_color;
uniform vec3 shade : source_color;
uniform vec3 to_sun;
uniform float night;
uniform float amber;
varying vec3 world_ray;
void vertex(){
 POSITION=vec4(VERTEX.xy,.0000001,1.);
 world_ray=mat3(INV_VIEW_MATRIX)*(INV_PROJECTION_MATRIX*vec4(VERTEX.xy,.5,1.)).xyz;
}
float cumulus(vec2 p){
 // Heaps: rounded lumps on lumps, with blue between them.
 float major=texture(weather,p).r;
 float curl=1.-abs(2.*texture(weather,p*2.74+vec2(.27,.34)+major*.05).r-1.);
 float fringe=1.-abs(2.*texture(weather,p*6.9-curl*.05).r-1.);
 return major*.66+curl*.24*smoothstep(.3,.6,major)+fringe*.10;
}
float hash(vec2 p){
 vec3 v=fract(p.xyx*vec3(.153,.103,.171));
 v+=dot(v,v.yxz+33.33);
 return fract((v.x+v.y)*v.z);
}
void fragment(){
 vec3 d=normalize(world_ray);
 float y=max(0.,d.y);
 // Project onto an arched cloud deck. Low sun catches rims and warms
 // the underside before the shelf turns violet in the evening.
 vec2 p=d.xz/(.24+y)*vec2(.118,.128)+vec2(.44,.33)-TIME*vec2(.00086,.00021);
 float f=cumulus(p);
 float l=cumulus(p+to_sun.xz*.013-d.xz*.009);
 float lit=smoothstep(-.1,.11,f-l);
 float mass=smoothstep(.48,.64,f);
 float trans=smoothstep(.421,.552,f);
 float elevation=smoothstep(.013,.17,y);
 float sunward=pow(max(0.,dot(d,to_sun)),5.);
 float rim=(1.-smoothstep(.47,.533,f))*(.36+.74*sunward);
 vec3 cloud=mix(shade,daylight,clamp(.17+.73*lit+.31*mass-.29*(1.-smoothstep(.08,.45,y)),0.,1.));
 cloud+=daylight*(rim*(.58+1.5*amber)+sunward*.17);
 float alpha=elevation*trans*mix(.88,.59,night);
 // Sparse, fixed stars rather than moving noise in the moonlit sky.
 if(night>.01){
    vec2 uv=vec2(atan(d.z,d.x),asin(clamp(y,0.,1.)))*118.;
    vec2 cell=floor(uv);
    vec2 delta=fract(uv)-.19-vec2(hash(cell+36.),hash(cell-4.))*.62;
    float star=step(.968,hash(cell))*(1.-smoothstep(.018,.137,length(delta)));
    star*=night*(1.-trans)*elevation*(.18+.62*hash(cell+127.));
    cloud=mix(cloud,vec3(.78,.87,1.),star/(star+alpha+.0001));
    alpha+=star;
 }
 ALBEDO=cloud;
 ALPHA=clamp(alpha,0.,1.);
}
