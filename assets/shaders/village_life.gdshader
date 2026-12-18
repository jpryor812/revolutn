shader_type spatial;
render_mode cull_back;
// Animals, washing and flags, all moved here so a whole yard of hens is one draw.
// UV.x says which part a face belongs to: 0 body, 1 head, 2 left wing, 3 right wing, 4 tail
// or cloth; UV.y how far out on it. INSTANCE_CUSTOM: phase, radius of its stroll, speed, bob.
uniform vec3 head = vec3(0.0);        // neck joint
uniform float head_amp = 0.0;         // + pecks or nods down
uniform float look = 0.0;             // turns the head
uniform float pause_ = 0.0;           // 1: pecks in bursts
uniform vec3 wing = vec3(0.0);
uniform float wing_amp = 0.0;
uniform float wing_rate = 6.0;
uniform float glide = 0.0;            // 1: flaps in bursts, then sails
uniform vec3 tail = vec3(0.0);
uniform float tail_amp = 0.0;
uniform float breathe = 0.0;
uniform float bank = 0.0;
uniform float stop_go = 0.0;
uniform int cloth = 0;                // 1 washing (hangs), 2 flag (flies along +x)
uniform bool paint_by_phase = false;  // butterflies
varying float ph;
mat3 rx(float a){ float c = cos(a), s = sin(a); return mat3(vec3(1,0,0), vec3(0,c,s), vec3(0,-s,c)); }
mat3 ry(float a){ float c = cos(a), s = sin(a); return mat3(vec3(c,0,-s), vec3(0,1,0), vec3(s,0,c)); }
mat3 rz(float a){ float c = cos(a), s = sin(a); return mat3(vec3(c,s,0), vec3(-s,c,0), vec3(0,0,1)); }
void vertex(){
	ph = INSTANCE_CUSTOM.x;
	float t = TIME + ph * 47.0;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	float part = floor(UV.x + .5);
	if (cloth == 0) {
		v *= 1.0 + breathe * sin(t * 1.7) * vec3(1.0, 1.6, 1.0);
		if (part > .5 && part < 1.5) {
			float beat = pause_ > .5 ? smoothstep(.0, .9, sin(t * 4.3)) * smoothstep(-.1, .5, sin(t * .9 + 2.0 * sin(t * .23))) : .5 + .5 * sin(t * .9 + sin(t * .31) * 2.0);
			mat3 m = ry(look * sin(t * .53 + 1.7 * sin(t * .29))) * rx(head_amp * beat);
			v = m * (v - head) + head; n = m * n;
		} else if (part > 1.5 && part < 3.5) {
			float go = mix(1.0, .18 + .82 * smoothstep(-.2, .5, sin(t * .37)), glide);
			float a = (wing_amp * sin(t * wing_rate) * go + .12 * glide) * (part > 2.5 ? 1.0 : -1.0);
			mat3 m = rz(a * mix(.6, 1.25, UV.y)); v = m * (v - wing) + wing; n = m * n;
		} else if (part > 3.5) {
			mat3 m = ry(tail_amp * sin(t * 2.1 + sin(t * .6) * 2.0)); v = m * (v - tail) + tail; n = m * n;
		}
		float R = INSTANCE_CUSTOM.y;
		if (R > .001) {
			float a = TIME * INSTANCE_CUSTOM.z + ph * 6.2832 + stop_go * sin(TIME * .6 + ph * 20.0);
			mat3 m = ry(a + 1.5708) * rz(-bank);
			v = m * v + vec3(sin(a), 0.0, cos(a)) * R; n = m * n;
		}
		v.y += INSTANCE_CUSTOM.w * sin(t * 1.15);
	} else {
		vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float out_ = cloth == 1 ? UV.y : clamp(VERTEX.x / 2.2, 0.0, 1.0);
		float gust = .6 + .4 * sin(TIME * .55 - at.x * .045 - at.z * .06);
		float w = sin(TIME * (cloth == 1 ? 2.3 : 5.0) + at.x * 1.3 + at.z * 1.1 - out_ * 4.5 + ph * 6.28);
		float amp = (cloth == 1 ? .16 : .20) * out_ * gust;
		v.z += amp * w + (cloth == 1 ? .16 * out_ * out_ * gust : 0.0);
		v.y += (cloth == 1 ? .05 : -.10) * out_ * out_ * gust;
		n = normalize(n + vec3(-cos(TIME * (cloth == 1 ? 2.3 : 5.0) + at.x * 1.3 + at.z * 1.1 - out_ * 4.5 + ph * 6.28) * .35 * out_ * sign(n.z), 0.0, 0.0));
	}
	VERTEX = v; NORMAL = n;
}
void fragment(){
	vec3 col = COLOR.rgb;
	if (paint_by_phase) col *= mix(mix(vec3(.95, .55, .02), vec3(.04, .30, .85), step(.45, ph)), vec3(1.0, .95, .8), step(.8, ph));
	ALBEDO = col;
	ROUGHNESS = .82;
	SPECULAR = .25;
	BACKLIGHT = cloth > 0 || paint_by_phase ? col * .45 : vec3(0.0);
}
