shader_type canvas_item;
render_mode unshaded;

uniform float motion_time;

void fragment() {
	vec2 p = UV;
	float shore = 0.973 - 0.318 * p.x;
	float depth = smoothstep(0.437, 0.52, p.y);
	float behind_rocks = 1.0 - smoothstep(0.82, 0.93, p.x) * (1.0 - smoothstep(0.49, 0.65, p.y));
	float wet = depth * (1.0 - smoothstep(shore - 0.005, shore + 0.012, p.y)) * behind_rocks;
	float ripple = sin(p.y * 386.0 - motion_time * 2.0 + sin(p.x * 21.0)) * 0.63
		+ sin(p.y * 633.0 + p.x * 31.0 - motion_time * 2.8) * 0.37;
	vec2 drift = vec2(ripple * 0.0023, ripple * 0.0007) * wet;
	vec3 paint = texture(TEXTURE, p + drift).rgb;
	float near_shore = 1.0 - smoothstep(0.002, 0.012, abs(p.y - shore + 0.011 + 0.004 * sin(motion_time * 0.85 + p.x * 5.0)));
	float surface_glint = max(0.0, ripple) * 0.07 * max(0.0, paint.r - paint.b) * wet;
	paint += vec3(1.0, 0.63, 0.34) * surface_glint;
	paint += vec3(0.020, 0.032, 0.037) * near_shore * behind_rocks * (0.54 + 0.46 * sin(motion_time * 1.25 + p.x * 27.0));
	COLOR = vec4(paint, 1.0);
}
