shader_type canvas_item;
render_mode unshaded;

uniform vec2 view_size;
uniform vec2 lamp_position;
uniform vec2 lamp_direction = vec2(1.0, 0.0);
uniform vec2 flash_position;
uniform vec2 dig_position;
uniform float mouth_x;
uniform float daylight_reach;
uniform float lamp_reach;
uniform float flash_radius;
uniform float flash_strength;
uniform float dig_radius;
uniform sampler2D player_mask : filter_linear, repeat_disable;
uniform vec2 player_mask_origin;
uniform vec2 player_mask_size = vec2(1.0);

float softened_silhouette(vec2 uv) {
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		return 0.0;
	}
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
	float cone_width = max(3.0, forward * 0.40);
	float cone = step(0.0, forward) * (1.0 - smoothstep(cone_width * 0.73, cone_width, sideways));
	float lamp = step(1.0, lamp_reach) * cone * (1.0 - smoothstep(lamp_reach * 0.66, max(1.0, lamp_reach), length(to_pixel)));
	float flash = flash_strength * (1.0 - smoothstep(flash_radius * 0.10, max(1.0, flash_radius), distance(pixel, flash_position)));
	float dig_glimpse = step(1.0, dig_radius) * 0.73 * (1.0 - smoothstep(dig_radius * 0.36, max(1.0, dig_radius), distance(pixel, dig_position)));
	float exposure = max(max(0.035, daylight * 0.91), max(max(lamp * 0.98, flash), dig_glimpse));
	float silhouette = softened_silhouette((pixel - player_mask_origin) / player_mask_size);
	silhouette *= 1.0 - smoothstep(0.15, 0.57, exposure);
	vec3 darkness = mix(vec3(0.012, 0.014, 0.025), vec3(0.17, 0.21, 0.28), silhouette);
	COLOR = vec4(darkness, 1.0 - exposure);
}
