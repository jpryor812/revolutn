shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;
uniform sampler2D depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D chart : repeat_disable, filter_linear;
uniform float extent;
uniform float drift;
uniform float strength;
void vertex() {
	POSITION = vec4(VERTEX.xy, 1., 1.);
}
float hash(vec2 p) {
	vec3 a = fract(p.xyx * vec3(.1031, .11369, .13787));
	a += dot(a, a.yzx + 19.19);
	return fract((a.x + a.y) * a.z);
}
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(hash(i), hash(i+vec2(1,0)), f.x),
		mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
void fragment() {
	float d = texture(depth, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV*2.-1., d, 1.);
	vec3 w = (INV_VIEW_MATRIX * vec4(v.xyz/v.w, 1.)).xyz;
	// Shade the banks at a common height so the cloud texture flows over trees.
	vec3 ray = normalize(w-CAMERA_POSITION_WORLD);
	vec2 p = CAMERA_POSITION_WORLD.xz + ray.xz * (5.-CAMERA_POSITION_WORLD.y)/min(ray.y,-.1);
	vec2 uv = w.xz/extent+.5;
	float clear = texture(chart,uv).r;
	vec2 a = (p+vec2(drift*.48,drift*.18))*.047;
	float billow = .55*noise(a)+.28*noise(a*2.3)+.12*noise(a*5.)+.05*noise(a*11.);
	float shade = smoothstep(.16,.82,billow);
	ALBEDO = mix(vec3(.22,.41,.53),vec3(.91,.98,1.01),shade);
	ALPHA = strength * (1.-smoothstep(.04,.83,clear+.34*(.5-billow))) ;
	if(clear < .08 || d == 0.) { ALPHA = strength; }
}
