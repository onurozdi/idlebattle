shader_type canvas_item;
render_mode unshaded;

uniform vec2 view_size;
uniform vec2 lamp_position;
uniform vec2 lamp_direction = vec2(1.0, 0.0);
uniform vec2 flash_position;
uniform vec2 player_position;
uniform float mouth_x;
uniform float daylight_reach;
uniform float lamp_reach;
uniform float lamp_spread;
uniform float lamp_glow_radius;
uniform float flash_radius;
uniform float flash_strength;
uniform float ambient_radius;
uniform float dig_radius;
uniform sampler2D player_mask : filter_linear, repeat_disable;
uniform vec2 player_mask_origin;
uniform vec2 player_mask_size = vec2(1.0);

float softened_silhouette(vec2 uv) {
	vec2 d = vec2(2.8) / vec2(textureSize(player_mask, 0));
	return texture(player_mask, uv).a * 0.40
		+ (texture(player_mask, uv + vec2(d.x, 0.0)).a + texture(player_mask, uv - vec2(d.x, 0.0)).a
		+ texture(player_mask, uv + vec2(0.0, d.y)).a + texture(player_mask, uv - vec2(0.0, d.y)).a) * 0.15;
}

void fragment() {
	vec2 pixel = UV * view_size;
	float daylight = 1.0 - smoothstep(daylight_reach * 0.16, daylight_reach, pixel.x - mouth_x);
	vec2 to_pixel = pixel - lamp_position;
	float forward = dot(to_pixel, lamp_direction);
	float sideways = abs(dot(to_pixel, vec2(-lamp_direction.y, lamp_direction.x)));
	float lamp_distance = length(to_pixel);
	float lamp_on = step(1.0, lamp_reach);
	float cone_width = max(3.0, forward * lamp_spread);
	float cone = step(0.0, forward) * (1.0 - smoothstep(cone_width * 0.73, cone_width, sideways));
	float lamp = lamp_on * cone * (1.0 - smoothstep(lamp_reach * 0.66, max(1.0, lamp_reach), lamp_distance));
	float spill = lamp_on * (1.0 - smoothstep(lamp_glow_radius * 0.17, max(1.0, lamp_glow_radius), lamp_distance));
	float flash = flash_strength * (1.0 - smoothstep(flash_radius * 0.10, max(1.0, flash_radius), distance(pixel, flash_position)));
	float player_distance = distance(pixel, player_position);
	float digging = step(1.0, dig_radius);
	float dig_glimpse = digging * 0.73 * (1.0 - smoothstep(dig_radius * 0.36, max(1.0, dig_radius), player_distance));
	vec2 mask_uv = (pixel - player_mask_origin) / player_mask_size;
	float player = 0.0;
	float silhouette = 0.0;
	if (all(greaterThanEqual(mask_uv, vec2(0.0))) && all(lessThanEqual(mask_uv, vec2(1.0)))) {
		player = texture(player_mask, mask_uv).a;
		if (spill > 0.0) {
			silhouette = softened_silhouette(mask_uv) * spill;
		}
	}
	float falloff = 1.0 - smoothstep(0.0, max(1.0, ambient_radius), player_distance);
	float ambient = mix(0.145, 0.055, player * (1.0 - spill)) * falloff * (1.0 - digging);
	float exposure = max(max(ambient, daylight * 0.91), max(max(lamp * 0.98, flash), max(dig_glimpse, spill * 0.32)));
	silhouette *= 1.0 - smoothstep(0.29, 0.67, exposure);
	vec3 tint = vec3(0.012, 0.014, 0.025) * smoothstep(0.0, 0.075, exposure);
	vec3 darkness = mix(tint, vec3(0.12, 0.15, 0.19), silhouette);
	COLOR = vec4(darkness, 1.0 - exposure);
}
