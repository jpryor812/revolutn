shader_type spatial;
render_mode cull_disabled;
uniform sampler2D reference : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool scout;
instance uniform float life = 1.;
instance uniform float hit = 0.;
instance uniform vec3 right_elbow = vec3(-.25,1.166,0.);
instance uniform vec3 left_elbow = vec3(.25,1.166,0.);
instance uniform float blink = 0.;
instance uniform float effort = 0.;
instance uniform vec3 wind = vec3(0.);
instance uniform vec3 head_up = vec3(0.,1.,0.);
instance uniform vec4 keeper = vec4(-.129,.992,.184,0.);
instance uniform vec3 hinge = vec3(1.,0.,0.);
varying float cavity;
varying vec3 cut;
varying flat float panel;
float hash(vec3 p){
 p=fract(p*.1031);
 p+=dot(p,p.zyx+31.32);
 return fract((p.x+p.y)*p.z);
}
void vertex(){
 cut=CUSTOM0.xyz;
 cavity=CUSTOM0.w;
 panel=floor(COLOR.a*255.+.5);
 if(panel==10. || panel==11.){
    float lid=max(blink,.24*effort);
    VERTEX+=head_up*(panel==10.?-.005*lid:(1.707-cut.y)*lid);
 }
 if(panel==3. && cut.z>.058){
    float mouth=1.-smoothstep(.003,.018,abs(cut.y-1.628));
    VERTEX-=head_up*(mouth*.0025*effort*(1.-smoothstep(.019,.037,abs(cut.x))));
 }
 // Flutter the full hem, binding, stitching and fringe as one.
 if(!scout && cut.y<1.40 && ((cut.z<-.104 && cut.y>.54) || cut.x>.29)){
    float slack=1.-smoothstep(.61,1.37,cut.y);
    float ripple=sin(cut.x*17.+wind.z*6.+cut.y*4.)+.44*sin(cut.x*35.-wind.z*7.);
    VERTEX.x+=slack*wind.x;
    VERTEX.z+=slack*wind.y*ripple;
    VERTEX.y+=slack*abs(wind.x)*.53*ripple;
 }
 if(panel==5. && cut.y<1.69){
    float weight=1.-smoothstep(1.40,1.70,cut.y);
    VERTEX.x+=weight*wind.x*.47;
    VERTEX.z-=weight*(wind.y+.004)*sin(wind.z*4.+cut.x*18.);
 }
 if(scout && (panel==8. || (panel==9. && cut.y<1.1))){
    vec3 offset=VERTEX-keeper.xyz;
    float c=cos(keeper.w);
    VERTEX=keeper.xyz+offset*c+cross(hinge,offset)*sin(keeper.w)+hinge*dot(hinge,offset)*(1.-c);
    float loose=1.-smoothstep(.67,.983,cut.y);
    VERTEX+=vec3(.52*wind.x,.007*sin(wind.z*4.1),abs(wind.y)*2.)*loose;
 }
 if(panel==7. && cut.z<-.045){
    vec3 elbow=cut.x<0.?right_elbow:left_elbow;
    float influence=1.-smoothstep(.062,.202,length(VERTEX.xy-elbow.xy));
    VERTEX.z-=max(0.,VERTEX.z-elbow.z+.113)*influence;
 }
}
float blanket(vec2 q){
 // Stepped woven key along the two folded edges.
 if(cut.z>.072 && cut.y>1.165){
    float p=fract(q.x*3.5);
    vec2 g=floor(vec2(p*16.,q.y*11.));
    float up=float(g.y==3. && g.x<10. || g.y==7. && g.x>=6.);
    float bar=float(g.x==6. && g.y>3. && g.y<7. || g.x==10. && g.y>3. && g.y<7.);
    return max(up+bar,float(g.y==1. || g.y==9.))*.81;
 }
 float edge=min(q.x,1.-q.x);
 float bottom=min(q.y,1.-q.y);
 float border=min(edge,bottom);
 float stripe=1.-smoothstep(.003,.006,abs(border-.041));
 stripe+=1.-smoothstep(.002,.004,abs(border-.058));
 vec2 p=abs(fract(vec2(q.x*4.,q.y*5.))-.5);
 vec2 block=floor(p*15.);
 float dist=block.x+block.y;
 float tile=step(4.,dist)*(1.-step(6.,dist))+float(dist<1.5);
 float band=1.-smoothstep(.082,.106,abs(q.y-.104));
 band=max(band,1.-smoothstep(.082,.106,abs(q.y-.896)));
 float centre=1.-smoothstep(.17,.181,abs(q.y-.50));
 vec2 c=floor(abs(q-vec2(.5))*vec2(40.,52.));
 float medallion=step(6.,c.x+c.y)*(1.-step(8.,c.x+c.y))+float(c.x+c.y<3.);
 return clamp(max(stripe, max(tile*band,medallion*centre)),0.,1.);
}
void fragment(){
 vec3 shade=pow(COLOR.rgb,vec3(2.1));
 vec3 swatch=texture(reference,UV,-.6).rgb;
 bool plain=UV.x==0. && UV.y==0.;
 vec3 base=shade*(plain?vec3(1.):swatch*1.12);
 if(panel==3.){
   float fade=smoothstep(.039,.074,abs(cut.x))*.6+1.-smoothstep(.036,.069,cut.z);
   vec3 skin=scout?vec3(.24,.209,.218):vec3(.327,.138,.074);
   base=mix(swatch*.93,skin,clamp(fade,0.,1.));
   if(!scout){
     float eye=length((vec2(abs(cut.x),cut.y)-vec2(.032,1.708))*vec2(54.,120.));
     base=mix(base,skin*.69,(1.-smoothstep(.51,1.04,eye))*smoothstep(.18,1.,blink));
     float stubble=1.-smoothstep(1.618,1.641,cut.y-abs(cut.x)*.34);
     base*=1.-stubble*(.26+.29*hash(floor(cut*890.)));
   }
   if(cut.z<-.017) base*=.26;
 }
 vec3 cell=floor(cut*480.);
 float noise=hash(cell)-.5;
 float weave=sin(cut.y*1700.)*sin((cut.x+cut.z)*1890.);
 float near=1.-smoothstep(1.65,5.,length(VERTEX));
 if(panel==7.){
   float motif=blanket(UV2);
   base=mix(mix(base,vec3(dot(base,vec3(.333))),.24)*.62,vec3(.40,.31,.19),motif*.78);
   base*=.93+.07*sin(cut.y*38.+cut.x*13.);
   base*=1.+near*(weave*.19+noise*.38);
 }else if(panel==1. || panel==2.){
   base*=1.+near*(noise*.48+weave*.12);
 }
 ROUGHNESS=panel==6.?.36:(panel==1.?.58:.88);
 METALLIC=panel==6.?.77:0.;
 SPECULAR=panel==7.?.23:.39;
 if(panel==5.){
    float strand=sin(atan(cut.x,cut.z)*217.+cut.y*75.+sin(cut.y*47.));
    base*=.61+.24*strand+.19*noise;
    ROUGHNESS=.57;
 }
 if(panel==4.) base*=.74;
 if(panel==1. || panel==2. || panel==7.){
    base*=.90+near*(.102*hash(floor(cut*210.))+.04*sin(cut.y*532.));
    if(panel==2. && cut.y<1.03 && cut.y>.118 && abs(cut.x)<.211){
      vec3 twill=scout?vec3(.088,.057,.042):vec3(.103,.08,.065);
      base=mix(base,twill,.36);
      base*=1.+.13*near*sin(1920.*(cut.x+cut.y))+.18*noise;
    }
    if(panel==2. && cut.y>1.74){
      float dust=smoothstep(.075,.092,length(cut.xz*vec2(1.,.82)));
      base=mix(base*.62,vec3(.20,.132,.079),dust*(.21+.11*noise));
    }
    // Ground dust on hems and boots.
    base=mix(base,vec3(.21,.146,.09),(.28+noise*.12)*(1.-smoothstep(.05,.36,cut.y)));
    ROUGHNESS+=.14*noise;
 }
 if(!FRONT_FACING) NORMAL=-NORMAL;
 float occlusion=smoothstep(.0,.94,cavity);
 base*=mix(panel==3.?.80:.58,1.04,occlusion);
 AO=mix(.47,1.,occlusion);
 if(panel==1. || panel==2. || panel==7.){
    // Filter fine nap and scuffs out as they become subpixel.
    float fade=1.-smoothstep(.0008,.006,length(fwidth(cut)));
    float speck=hash(floor(cut*235.))-.5;
    float nick=sin(115.*cut.y+5.*sin(cut.x*22.)+14.*cut.z);
    vec3 micro=vec3(noise,speck,.42*nick);
    NORMAL=normalize(NORMAL+fade*.092*(micro-dot(micro,NORMAL)*NORMAL));
    base*=1.+(.15*speck+.08*nick)*fade;
    if(panel==1.) base+=vec3(.028,.018,.009)*(.65+.35*speck);
    if(panel==7.) {
      base+=vec3(.013,.010,.007)*(.8+.2*noise);
      ROUGHNESS=.95;
    }
 }
 // Retain the coat texture during a hit, with the strongest pulse at its edges.
 float impact=pow(1.-abs(dot(normalize(NORMAL),VIEW)),1.6);
 EMISSION=vec3(.49,.21,.94)*hit*(.33+.79*impact);
 // Violet light on the yoke and hat brim picks out a moving silhouette through brush.
 if(scout){
    float far=smoothstep(13.,36.,length(VERTEX));
    float rim=pow(1.-abs(dot(normalize(NORMAL),VIEW)),2.);
    float shoulder=smoothstep(1.23,1.43,cut.y)*(1.-smoothstep(1.51,1.59,cut.y));
    float brim=1.-smoothstep(.012,.039,abs(cut.y-1.754));
    EMISSION+=life*far*vec3(.35,.105,.94)*((.09+.9*rim)*shoulder+.64*brim+.145*rim);
 }
 if(panel==8. || panel==9.){
    float pulse=.96+.12*sin(TIME*3.3+cut.y*46.);
    float gain=cut.y>1.6?2.65:((panel==9.?1.96:1.23)*pulse);
    EMISSION+=shade*life*gain;
    base*=.21+life*.52;
 }
 ALBEDO=base;
 if(scout && panel==3. && cut.z>.065){
   vec2 q=(vec2(abs(cut.x),cut.y)-vec2(.032,1.709))*vec2(112.,216.);
   EMISSION+=life*vec3(.55,.19,1.)*(.33*exp(-dot(q,q)*.19)+2.1*exp(-dot(q,q)*1.6));
 }
}
