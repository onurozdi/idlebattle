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
	COLOR = vec4(0.012, 0.014, 0.025, 1.0 - exposure);
}
