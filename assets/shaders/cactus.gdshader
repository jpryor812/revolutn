shader_type spatial;
render_mode cull_disabled;
varying vec3 local;
varying float distance_to_camera;
varying float age;
void vertex(){
 local=VERTEX;
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 age=.5+.5*sin(MODEL_MATRIX[3].x*2.43+MODEL_MATRIX[3].z);
 distance_to_camera=distance(CAMERA_POSITION_WORLD,p);
}
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
void fragment(){
 if(!FRONT_FACING) NORMAL=-NORMAL;
 vec3 color=pow(COLOR.rgb,vec3(1.86));
 float fade=1.-smoothstep(4.,16.,distance_to_camera);
 if(COLOR.a>.2){
  vec2 grid=UV*vec2(22.,19.);
  grid.x+=.5*mod(floor(grid.y),2.);
  vec2 id=floor(grid);
  vec2 p=fract(grid)-.5;
  p+=.17*(vec2(hash(id),hash(id+37.))-.5);
  float d=length(p);
  float aa=clamp(fwidth(d),.014,.13);
  float tuft=1.-smoothstep(.046,.057+aa,d);
  float spine=1.-smoothstep(.008,.014+aa,abs(abs(p.x)-abs(p.y)*.61));
  spine*=1.-smoothstep(.065,.18,d);
  color*=mix(vec3(.75,.90,1.05),vec3(1.09,1.,.79),age);
  color*=.93+.13*hash(floor(UV*480.));
  color=mix(color,vec3(.18,.076,.022),fade*(1.-smoothstep(.06,.145,d)));
  color=mix(color,vec3(.92,.75,.43),fade*(tuft*.7+spine*.28));
  color+=vec3(.044,.044,.028)*pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
 }
 ALBEDO=color*mix(.47,1.,smoothstep(0.,.34,local.y));
 BACKLIGHT=vec3(.064,.078,.016);
 ROUGHNESS=.66;
 SPECULAR=.21;
}
