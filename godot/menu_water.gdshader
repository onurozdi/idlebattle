shader_type canvas_item;
render_mode unshaded;

uniform float motion_time;

float shore_height(float x) {
	return 0.986 - x * (0.102 + x * 0.207);
}

float grain(float x) {
	float left = floor(x);
	float blend = smoothstep(0.0, 1.0, fract(x));
	return mix(fract(sin(left * 123.5) * 15843.1), fract(sin((left + 1.0) * 123.5) * 15843.1), blend);
}

float broken_crest(float x, float distance_to_shore, float phase) {
	float advance = smoothstep(0.0, 0.65, phase);
	float ebb = smoothstep(0.71, 1.0, phase);
	float breakup = grain(x * 63.0 + phase * 1.4);
	float edge = mix(-0.070, 0.011, advance) - ebb * 0.028 + (breakup - 0.5) * 0.009;
	float width = mix(0.0016, 0.0052, smoothstep(0.29, 0.70, phase)) * mix(0.53, 1.28, breakup);
	float band = 1.0 - smoothstep(width * 0.20, width, abs(distance_to_shore - edge));
	float life = smoothstep(0.08, 0.29, phase) * (1.0 - smoothstep(0.72, 1.0, phase));
	float lacing = smoothstep(0.28, 0.67, grain(x * 199.0 + advance * 3.4) * 0.56 + breakup * 0.44);
	float swash = 1.0 - smoothstep(width, width * 2.9, abs(distance_to_shore - edge + width * 0.6));
	return life * (band * mix(0.14, 0.96, lacing) + swash * lacing * 0.22 * advance);
}

void fragment() {
	vec2 p = UV;
	float distance_to_shore = p.y - shore_height(p.x);
	float water = smoothstep(0.431, 0.493, p.y) * (1.0 - smoothstep(-0.014, 0.012, distance_to_shore));
	float band = 1.0 - smoothstep(0.014, 0.064, abs(distance_to_shore + 0.024));
	float phase = fract(motion_time / 5.65 + 0.24 + p.x * 0.22 + grain(p.x * 8.5) * 0.05);
	float wash = smoothstep(0.11, 0.67, phase) - smoothstep(0.69, 1.0, phase);
	float ripple = sin(p.y * 352.0 - motion_time * 1.8 + sin(p.x * 22.0)) * 0.66
		+ sin(p.y * 682.0 + p.x * 33.0 - motion_time * 2.53) * 0.34;
	// Move the painted break line too, so the overlay and the wet margin follow the same wash.
	vec2 drift = vec2(ripple * 0.0028, ripple * 0.00075) * water;
	drift.y -= band * (wash - 0.34) * 0.023;
	vec3 paint = texture(TEXTURE, p + drift).rgb;
	float reflected_sun = max(0.0, paint.r - paint.b) * water;
	paint += vec3(1.0, 0.56, 0.23) * ripple * reflected_sun * 0.11;
	if (abs(distance_to_shore) < 0.095) {
		float foam = broken_crest(p.x, distance_to_shore, phase);
		float trailing = broken_crest(p.x + 0.024, distance_to_shore - 0.008, fract(phase - 0.56));
		float film = wash * (1.0 - smoothstep(0.006, 0.020, abs(distance_to_shore + 0.002)));
		vec3 foam_tint = mix(vec3(0.42, 0.53, 0.52), vec3(0.91, 0.79, 0.62),
			smoothstep(0.10, 0.43, paint.r - paint.b));
		paint = mix(paint, foam_tint, clamp(foam * 0.78 + trailing * 0.25 + film * 0.09, 0.0, 0.82));
	}
	COLOR = vec4(paint, 1.0);
}
