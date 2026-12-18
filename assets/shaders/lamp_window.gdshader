shader_type spatial;
render_mode cull_back, depth_draw_opaque;
// Window panes you can see through by day; by night, from outside, lamplight fills them.
uniform float dusk=0.;
varying vec2 pane;
varying float outside;
void vertex(){pane=VERTEX.xy-vec2(0.,1.62); outside=step(0.,NORMAL.z);}
void fragment(){
 vec2 d=abs(pane);
 float wood=1.-smoothstep(.021,.032,min(min(d.y,d.x),abs(d.x-.35)));
 float glow=.95-.65*length(pane+vec2(.14,.2));
 float shine=smoothstep(.10,.0,abs(fract((pane.x+pane.y)*.9+.2)-.5)-.06)*.10;   // a slanting reflection
 float rim=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
 ALBEDO=mix(vec3(.62,.80,.84),vec3(.90,.84,.70),wood);
 ROUGHNESS=mix(.12,.8,wood);
 EMISSION=vec3(1.,.50,.16)*glow*(1.-wood)*dusk*outside*1.1;
 ALPHA=max(wood,clamp(.07+shine+rim*.35+dusk*outside*.55,0.,1.));
}
