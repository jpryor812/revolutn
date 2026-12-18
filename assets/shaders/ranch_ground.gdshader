shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_rough : filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_rough : filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_rough : filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_rough : filter_linear_mipmap, repeat_enable;
uniform bool ranch_masks = false;
uniform bool rock_only = false;
uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
varying vec3 world_position;
varying vec3 world_normal;
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise(vec2 p){vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.0-2.0*f);return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);}
vec3 trip(sampler2D tex,vec3 p,vec3 w){return texture(tex,p.zy).rgb*w.x+texture(tex,p.xz).rgb*w.y+texture(tex,p.xy).rgb*w.z;}
void vertex(){world_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;world_normal=normalize(MODEL_NORMAL_MATRIX*NORMAL);}
void fragment(){
 vec3 n=normalize(world_normal);
 vec3 w=pow(abs(n),vec3(5.0));w/=max(w.x+w.y+w.z,0.001);
 float distance_to_view=distance(CAMERA_POSITION_WORLD,world_position);
 float macro=noise(world_position.xz*.017);
 float patches=noise(world_position.xz*.10+vec2(3.1,7.7));
 float bare=ranch_masks?COLOR.a:smoothstep(.32,.75,patches);
 float north=smoothstep(180.0,1000.0,-world_position.z);
 float sand=clamp(north*.8+smoothstep(.62,.86,patches)*.22,0.0,1.0);
 float steep=rock_only?1.0:smoothstep(.15,.55,1.0-abs(n.y));
 float high=smoothstep(45.0,120.0,world_position.y);
 // Break up repeating patches across the plateau and feather the hard edge of the road.
 vec2 uv=world_position.xz*.42;
 if(ranch_masks){
  float mottling=noise(world_position.xz*.37);
  float edge=noise(world_position.xz*1.23);
  uv+=.21*vec2(patches+mottling,macro-edge*.24);
  bare=clamp(bare+(mottling-.53)*bare*(1.-bare)*2.9,0.,1.);
  bare=max(bare,smoothstep(.56,.85,patches*.66+mottling*.34)*.42);
 }
 vec3 grass=texture(grass_albedo,uv,0.5).rgb*vec3(1.03,.96,.79);
 vec3 dirt=texture(dirt_albedo,uv*.8,0.5).rgb*vec3(1.06,.99,.88);
 vec3 red=texture(sand_albedo,uv*.75,0.5).rgb*vec3(1.12,.92,.76);
 vec3 rock=trip(rock_albedo,world_position*.25,w);
 // A second mineral scale breaks up the repeated pattern on cliffs.
 if(rock_only || steep>.01){
   vec3 grit=trip(rock_albedo,world_position*.646+3.73,w);
   rock=mix(rock,grit,.38);
   float y=world_position.y+.14*noise(world_position.xz*.78)+.46*noise(world_position.xz*.116);
   float beds=noise(vec2(y*3.81,world_position.x*.13-world_position.z*.086));
   float damp=noise(vec2(y*.76,world_position.x+world_position.z*.81));
   rock*=mix(vec3(.68,.56,.48),vec3(1.06,1.,.94),smoothstep(.09,.59,beds*.67+damp*.33));
   rock*=mix(.66,1.05,smoothstep(-.52,.56,n.y));
 }
 float strata=noise(vec2(world_position.y*.37+noise(world_position.xz*.013)*.8,world_position.x*.006+world_position.z*.005));
 vec3 band=mix(vec3(.68,.50,.36),vec3(1.,.89,.74),smoothstep(.25,.72,strata));
 band=mix(band,vec3(.72,.74,.73),high*.78);
 rock*=band;
 if(ranch_masks){
   float cut=smoothstep(.025,.23,1.-n.y);
   float dried=noise(world_position.xz*.18+vec2(2.,3.));
   bare=max(bare,cut*smoothstep(.12,.85,dried)*.79);
   vec2 alt=mat2(vec2(.8,.6),vec2(-.6,.8))*uv*.54;
   grass=mix(grass,texture(grass_albedo,alt).rgb*vec3(.86,.85,.59),.65*patches+.12);
   dirt=mix(dirt,texture(dirt_albedo,alt).rgb*vec3(1.13,1.02,.81),macro*.56);
   grass*=mix(vec3(.66,.74,.53),vec3(1.28,1.07,.89),smoothstep(.15,.81,patches));
 }
 vec3 base=mix(mix(grass,dirt,bare),red,sand);
 base=mix(base,rock,steep);
 vec2 macro_uv=mat2(vec2(.8,.6),vec2(-.6,.8))*world_position.xz*.053;
 float coarse=dot(texture(dirt_albedo,macro_uv).rgb,vec3(.333));
 // Soften high-frequency scan contrast at distance instead of showing a gravel carpet.
 float far_blend=smoothstep(18.0,135.0,distance_to_view)*.48;
 vec3 field_tone=mix(vec3(.23,.205,.145),vec3(.32,.20,.125),sand);
 // Broad vertical erosion channels break the level bedding of distant slopes.
 vec2 spur_uv=vec2((world_position.x+world_position.z)*.062,world_position.y*.029);
 float channel=noise(spur_uv+vec2(macro*.55,0.));
 float terraces=noise(vec2(spur_uv.x*.28,world_position.y*.16+channel));
 vec3 bluff=mix(vec3(.11,.073,.05),vec3(.36,.268,.173),.6*channel+.4*terraces);
 field_tone=mix(field_tone,mix(band*.29,bluff,smoothstep(65.,170.,distance_to_view)),steep);
 // Replace moire beyond the playable hill with broad sediment colour.
 float horizon=smoothstep(105.,325.,distance_to_view);
 field_tone*=.79+.29*patches+.18*macro;
 base=mix(base,field_tone,mix(far_blend,.92,horizon));
 // Wheel marks meander independently and wear away over exposed gravel.
 float rut=0.;
 float packed=0.;
 float wet=0.;
 if(ranch_masks){
   float z=world_position.z;
   vec2 q=world_position.xz;
   float grit=texture(weather,q*.096).r-.5;
   wet=smoothstep(.18,.89,COLOR.r+grit*.37);
   float tide=1.-smoothstep(.05,.14,abs(COLOR.r+grit*.23-.69));
   base*=mix(vec3(1.),vec3(.32,.39,.37),wet)*(1.-.18*tide);
   if(z<11. && abs(UV2.x)<4.){
     float centre=.145*sin(z*.21)+.11*cos(z*.43)+.037*sin(z*1.75)+grit*.105;
     float across=UV2.x-centre;
     float delta=abs(across)-.84+.039*sin(z*.56+2.*sign(across))+.057*grit;
     float dx=abs(delta);
     float track=smoothstep(-218.,-203.,z)*(1.-smoothstep(-21.,11.,z));
     float wear=texture(weather,vec2(across*.039,z*.014)).r;
     packed=track*smoothstep(.21,.63,wear+.39*grit);
     float width=.143+grit*.062+.071*wear;
     rut=(1.-smoothstep(width*.18,width,dx))*packed;
     float lip=(1.-smoothstep(.016,.085,abs(dx-width)))*packed;
     float horse=(1.-smoothstep(.13,.69,abs(across)))*track;
     base*=1.-rut*(.53-.16*patches)+lip*.18-.16*horse*(.62+grit);
     base=mix(base,base*vec3(.76,.86,.61),horse*smoothstep(.44,.69,patches+grit*.32));
   }
 }
 if(ranch_masks && distance_to_view<64.){
   // The same islands as the short grass. Keep the two wagon ruts exposed.
   vec2 q=world_position.xz;
   float bed=.47+.25*sin(q.x*.69+sin(q.y*.38)*1.8)+.21*cos(q.y*.81-q.x*.35)+.105*cos(q.y*2.7+q.x*2.1);
   float litter=smoothstep(.35,.99,bed+.35*(coarse-.45))*(1.-bare)*(1.-smoothstep(27.,64.,distance_to_view));
   base*=mix(vec3(1.),vec3(.46,.63,.48),litter);
 }
 if(rock_only){base*=mix(vec3(1.),COLOR.rgb,.86);}
 if(ranch_masks){
   float drift=texture(weather,world_position.xz*.0021-TIME*vec2(.00063,.00017)).r;
   base*=.83+.22*smoothstep(.29,.63,drift);
 }
 ALBEDO=base*(.86+macro*.23+coarse*.16);
 if(!ranch_masks && !rock_only && distance_to_view>100.){
   float ridges=smoothstep(100.,325.,distance_to_view)*steep;
   ALBEDO*=mix(1.,.62+channel*.77,ridges);
   NORMAL=normalize(NORMAL+vec3(.35*(channel-.5),.24*(terraces-.5),0.)*ridges);
 }
 ROUGHNESS=mix(mix(texture(grass_rough,uv).r,texture(dirt_rough,uv*.8).r,bare),texture(sand_rough,uv*.75).r,sand);
 ROUGHNESS=mix(clamp(ROUGHNESS,.83,1.0),clamp((texture(rock_rough,world_position.zy*.25).r*w.x+texture(rock_rough,world_position.xz*.25).r*w.y+texture(rock_rough,world_position.xy*.25).r*w.z),.78,1.0),steep);
 ROUGHNESS=mix(ROUGHNESS,.43,wet);
 if(distance_to_view<65.0){
  vec3 detail=mix(mix(texture(grass_normal,uv).rgb,texture(dirt_normal,uv*.8).rgb,bare),texture(sand_normal,uv*.75).rgb,sand)*2.0-1.0;
  vec3 nx=texture(rock_normal,world_position.zy*.25).rgb*2.0-1.0;
  vec3 ny=texture(rock_normal,world_position.xz*.25).rgb*2.0-1.0;
  vec3 nz=texture(rock_normal,world_position.xy*.25).rgb*2.0-1.0;
  vec3 rock_n=normalize(vec3(nx.z*sign(n.x),nx.y,nx.x)*w.x+vec3(ny.x,ny.z*sign(n.y),ny.y)*w.y+vec3(nz.x,nz.y,nz.z*sign(n.z))*w.z);
  vec3 ground_n=normalize(n+vec3(detail.x,0.0,detail.y)*(.36-.18*rut));
  if(ranch_masks){
   vec3 slope=vec3(dFdx(rut),0.,dFdy(rut));
   vec3 sx=dFdx(world_position);
   vec3 sz=dFdy(world_position);
   vec3 relief=(slope.x*normalize(sx)/max(.003,length(sx))+slope.z*normalize(sz)/max(.003,length(sz)));
   ground_n=normalize(ground_n+relief*.036);
  }
  vec3 bumped=normalize(mix(ground_n,normalize(mix(n,rock_n,.48)),steep));
  NORMAL=normalize((VIEW_MATRIX*vec4(mix(n,bumped,1.0-smoothstep(30.0,65.0,distance_to_view)),0.0)).xyz);
 }
 SPECULAR=.22;
}
