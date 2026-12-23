shader_type canvas_item;
uniform sampler2D explored : filter_linear, repeat_disable;
uniform sampler2D trail : filter_linear, repeat_disable;
uniform vec4 region;
uniform vec2 origin;
uniform float extent;

void fragment() {
	vec2 local_uv = (region.xy + UV * region.zw - origin) / extent;
	float seen = texture(explored, local_uv).r;
	vec3 relief = textureLod(TEXTURE, UV, 3.0).rgb;
	vec3 mist = mix(relief, vec3(0.77, 0.81, 0.71), 0.64);
	vec3 ground = mix(mist, texture(TEXTURE, UV).rgb, seen);
	float walked = smoothstep(0.32, 0.76, texture(trail, local_uv).r);
	COLOR = vec4(mix(ground, vec3(1.0, 0.85, 0.47), walked * 0.78), 1.0);
}
