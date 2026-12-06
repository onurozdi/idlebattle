shader_type canvas_item;
render_mode unshaded;

uniform vec2 view_size;
uniform vec2 lamp_position;
uniform float mouth_x;
uniform float daylight_reach;
uniform float lamp_radius;

void fragment() {
	vec2 pixel = UV * view_size;
	float daylight = 1.0 - smoothstep(daylight_reach * 0.16, daylight_reach, pixel.x - mouth_x);
	float lamp = 1.0 - smoothstep(lamp_radius * 0.28, max(lamp_radius, 1.0), distance(lamp_position, pixel));
	float exposure = max(0.025, max(daylight * 0.91, lamp * 0.99));
	COLOR = vec4(0.012, 0.014, 0.025, 1.0 - exposure);
}
