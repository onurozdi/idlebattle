shader_type canvas_item;
render_mode unshaded;

uniform sampler2D boat_atlas : source_color, filter_linear, repeat_disable;
uniform sampler2D flow_atlas : filter_linear, repeat_disable;
uniform vec2 frame_size;
uniform vec2 display_size;
uniform vec4 frame_origins;
uniform vec4 first_hull;
uniform vec4 second_hull;
uniform vec4 blended_hull;
uniform vec4 midpoint_hull;
uniform float heading_weight;

vec2 perpendicular(vec2 axis) {
	return vec2(-axis.y, axis.x);
}

vec2 hull_coordinates(vec2 displacement, vec2 axis) {
	return vec2(dot(displacement, axis), dot(displacement, perpendicular(axis))) / dot(axis, axis);
}

vec2 frame_pixel(vec4 hull, vec2 hull_uv) {
	return frame_size * 0.5 + hull.xy + hull_uv.x * hull.zw + hull_uv.y * perpendicular(hull.zw);
}

vec4 sample_hull(vec2 origin, vec4 hull, vec2 hull_uv) {
	vec2 pixel = frame_pixel(hull, hull_uv);
	vec2 inside = step(vec2(0.5), pixel) * step(pixel, frame_size - 0.5);
	pixel = clamp(pixel, vec2(0.5), frame_size - 0.5);
	vec4 ink = texture(boat_atlas, (origin + pixel) / vec2(textureSize(boat_atlas, 0)));
	ink.a *= inside.x * inside.y;
	return vec4(ink.rgb * ink.a, ink.a);
}

vec4 sample_flow(vec2 pixel) {
	vec2 clamped = clamp(pixel, vec2(0.5), frame_size - 0.5);
	// RG stores forward displacement and BA stores backward displacement from the aligned pair.
	return (texture(flow_atlas, (frame_origins.xy + clamped) / vec2(textureSize(flow_atlas, 0))) * 2.0 - 1.0) * 32.0;
}

void fragment() {
	vec2 from_stern = (UV - 0.5) * display_size - blended_hull.xy;
	vec2 hull_uv = hull_coordinates(from_stern, blended_hull.zw);
	vec4 premultiplied;
	if (heading_weight <= 0.0001) {
		premultiplied = sample_hull(frame_origins.xy, first_hull, hull_uv);
	} else if (heading_weight >= 0.9999) {
		premultiplied = sample_hull(frame_origins.zw, second_hull, hull_uv);
	} else {
		// The two pixel displacement fields align details such as the mast and cabin.
		float t = heading_weight;
		vec2 pixel = frame_pixel(midpoint_hull, hull_uv);
		vec4 flow = sample_flow(pixel);
		vec2 forward = sample_flow(pixel - flow.xy * t).xy * t;
		vec2 backward = sample_flow(pixel - flow.zw * (1.0 - t)).zw * (1.0 - t);
		vec4 first = sample_hull(frame_origins.xy, first_hull, hull_uv - hull_coordinates(forward, midpoint_hull.zw));
		vec4 second = sample_hull(frame_origins.zw, second_hull, hull_uv - hull_coordinates(backward, midpoint_hull.zw));
		premultiplied = mix(first, second, smoothstep(0.0, 1.0, t));
	}
	COLOR = vec4(premultiplied.rgb / max(premultiplied.a, 0.0001), premultiplied.a);
}
