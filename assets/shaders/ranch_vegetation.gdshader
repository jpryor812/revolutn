shader_type spatial;
render_mode cull_disabled;
uniform sampler2D sprays : filter_linear_mipmap, repeat_disable;
uniform bool botanical = false;
uniform bool grass = false;
uniform bool tuft = false;
uniform float fade_start = 43.0;
uniform float fade_end = 60.0;
varying vec4 vertex_tint;
varying vec3 local_p;
varying vec3 season;
varying float view_distance;
void vertex(){
 vertex_tint=COLOR; local_p=VERTEX;
 vec2 root=MODEL_MATRIX[3].xz;
 float dry=.5+.5*sin(dot(root,vec2(.57,.35)));
 season=mix(vec3(.54,.72,.64),vec3(.87,.76,.53),dry);
 season*=mix(.52,1.06,smoothstep(.03,1.16,VERTEX.y));
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
 view_distance=distance(CAMERA_POSITION_WORLD,p);
 float strength=COLOR.a;
 float gust=sin(TIME*1.25+p.x*.31+p.z*.18)+.35*sin(TIME*2.7+p.z*.62);
 if(grass){
   // World-oriented gusts cross the track regardless of each clump's yaw.
   float wave=sin(TIME*1.66-p.x*.71-p.z*.32+.64*gust);
   vec2 bend=vec2(.034+.026*wave+.024*gust,.013*gust-.011);
   vec3 x=normalize(MODEL_MATRIX[0].xyz);
   vec3 z=normalize(MODEL_MATRIX[2].xyz);
   VERTEX.xz+=vec2(dot(x.xz,bend),dot(z.xz,bend))*strength*strength;
   if(tuft) season=mix(vec3(.56,.72,.57),vec3(1.07,.87,.71),.5+.5*sin(root.x*.34+root.y*.76));
 }else{
   VERTEX.x+=gust*strength*.065;
   VERTEX.z+=sin(TIME*1.1+p.z*.21)*strength*.025;
 }
}
void fragment(){
 if(grass){float fade=1.0-smoothstep(fade_start,fade_end,view_distance);float d=fract(dot(FRAGCOORD.xy,vec2(.754877,.569840)));if(d>fade){discard;}}
 float grain=sin(local_p.y*65.0+sin(local_p.x*32.0)*2.5)*sin(local_p.x*87.0+local_p.z*73.0);
 float leaf=vertex_tint.a;
 float spray=1.0;
 if(botanical && leaf>.5){
   spray=texture(sprays,UV,-.4).r;
   if(spray < mix(.42,.147,smoothstep(15.0,155.0,view_distance))) discard;
   spray=mix(.56,1.16,spray);
   float vein=sin(local_p.x*43.+local_p.z*17.+local_p.y*64.);
   spray*=.87+.16*vein+.13*sin(local_p.y*6.5+local_p.x*3.);
   // The normals were baked to follow the volume of the crown, independent
   // of which side of an individual leaf cluster faces the camera.
   vec3 top=(VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz;
   NORMAL=normalize(mix(NORMAL,top,.31)+.06*VIEW);
 }
 float bark=sin(local_p.y*2.0+sin(local_p.x*68.0+local_p.z*57.0)*3.0);
 ALBEDO=pow(vertex_tint.rgb,vec3(1.65))*mix(.76+bark*.12,.91+grain*.055,leaf)*spray;
 if(botanical) {
   ALBEDO*=mix(vec3(1.),season,leaf);
   if(leaf>.5){
     float glow=smoothstep(.18,.9,local_p.y*.25);
     ALBEDO=mix(ALBEDO,vec3(.129,.126,.097),.115);
     ALBEDO*=.78+.26*glow;
   }
   if(leaf<.5){
     vec2 knots=local_p.xz*vec2(54.,68.)+.43*sin(local_p.y*5.+local_p.xz*19.);
     float groove=sin(knots.x+knots.y+sin(knots.y*2.1));
     float relief=1.-smoothstep(.13,.63,abs(groove));
     float scale=1.-smoothstep(9.,39.,view_distance);
     float crack=sin(knots.x*1.65-knots.y*1.3+knots.y*.59+2.*groove);
     ALBEDO*=vec3(.73,.84,.88)*(1.-(.44*relief+.15*crack)*scale);
     NORMAL=normalize(NORMAL+vec3(.16*crack,-.02*relief,.11*groove)*scale);
   }
 }
 if(grass){
   vec3 up=(VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz;
   NORMAL=normalize(mix(NORMAL,up,.69));
   if(tuft) ALBEDO=mix(ALBEDO*season,vec3(.17,.126,.046),.27+.21*(1.-leaf));
   ALBEDO*=.77+.29*leaf;
 }
 ROUGHNESS=.88+grain*.06;
 BACKLIGHT=(grass?vec3(.11,.091,.04):vec3(.046,.057,.018))*leaf;
 if(botanical){
    EMISSION=ALBEDO*.048*leaf;
    ALBEDO*=mix(1.,.54+.43*spray,leaf);
 }
 SPECULAR=.18;
}
