shader_type spatial;
render_mode cull_disabled;
// One surface per furniture group. Alpha marks wood, wool, metal, straw or print.
uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D paper : source_color, filter_linear_mipmap;
varying vec3 p;
varying vec3 n;
void vertex(){
 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 n=abs(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
 vec2 plane=n.y>max(n.x,n.z)?p.xz:(n.x>n.z?p.zy:p.xy);
 vec3 tint=pow(COLOR.rgb,vec3(2.1));
 float fibers=texture(grain,plane*.72).g;
 float id=COLOR.a;
 ALBEDO=tint*(.39+2.65*fibers);
 ROUGHNESS=.91;
 if(id>.1 && id<.3) ALBEDO=mix(tint,vec3(.18,.12,.085),.23)*(.54+1.06*fibers);
 if(id>.3 && id<.5){
   METALLIC=.46;
   ROUGHNESS=.43+.24*fibers;
   ALBEDO=tint*(.83+.6*fibers);
 }
 if(id>.5 && id<.7) ALBEDO=tint*(.54+2.4*texture(grain,plane*vec2(.62,4.)).g);
 if(id>.7) ALBEDO=texture(paper,vec2(1.-UV.x,UV.y)).rgb;
}
