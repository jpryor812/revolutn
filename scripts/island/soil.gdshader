shader_type spatial;
render_mode cull_disabled;
uniform int edges = 0;

float grain(vec2 p){
	vec2 i=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.0-2.0*f);
	vec4 h=fract(sin(dot(i,vec2(73.23,19.41))+vec4(0.,73.23,19.41,92.64))*5431.32);
	return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
varying vec2 ground;
void vertex(){ ground=(MODEL_MATRIX * vec4(VERTEX,1.)).xz; }
void fragment(){
	vec2 p=UV*2.-1.;
	bool right=(edges & 1)!=0;
	bool left=(edges & 2)!=0;
	bool front=(edges & 4)!=0;
	bool back=(edges & 8)!=0;
	vec2 q=abs(p);
	if ((p.x>0. && right)||(p.x<0. && left)) q.x=0.;
	if ((p.y>0. && front)||(p.y<0. && back)) q.y=0.;
	float low=grain(ground*2.5);
	float hi=grain(ground*17.);
	float rim=length(max(q-.52,0.))-.33+(low-.5)*.23+(hi-.5)*.10;
	if (rim>0.) discard;
	float m=.43*grain(ground*.93)+.32*low+.25*hi;
	ALBEDO=mix(vec3(.085,.023,.007),vec3(.46,.174,.055),m);
	ALBEDO*=1.-.36*smoothstep(-.1,.0,rim);
	ROUGHNESS=.98;
}
