extends Button

const TRACK := Color("#394852")
const ALERT := Color("#ff4848")
const OVERLOAD := Color("#ff3737")
const BRASS := Color("#c3a16b")
const CENTER := Vector2(74, 73)
const ARC_RADIUS := 61.0

var drag_percent := 60
var load_percent := 0.0
var arc_color := Color("#e8b364")
var track_color := TRACK
var arc_shake := 0.0
var spool_angle := 0.0


func _ready() -> void:
	size = Vector2(148, 139)
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "Drag · G / LB"
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())


func display(drag: float, tension: float, overload: float, slack_warning: float, turn: float) -> void:
	drag_percent = roundi(drag)
	load_percent = tension
	spool_angle = turn
	arc_color = Color("#e06a55") if tension >= 75.0 else Color("#e8b364")
	track_color = TRACK
	arc_shake = 0.0
	if tension >= 100.0:
		arc_color = OVERLOAD
		arc_shake = sin(overload * TAU * 16.0) * 3.0
	elif slack_warning >= 0.0:
		track_color = ALERT.lerp(TRACK, .25 + .25 * cos(slack_warning * TAU * 5.0))
		arc_shake = sin(slack_warning * TAU * 16.0) * 3.0
	queue_redraw()


func _draw() -> void:
	draw_circle(CENTER + Vector2(0, 3), 49, Color("#06111dbe"), true, -1.0, true)
	draw_circle(CENTER, 48, BRASS, true, -1.0, true)
	draw_circle(CENTER, 46, Color("#182d3b"), true, -1.0, true)
	draw_circle(CENTER, 41, Color("#53616a"), false, 1.0, true)
	for i in 6:
		var axis := Vector2.from_angle(spool_angle + i * TAU / 6.0)
		draw_line(CENTER + axis * 29, CENTER + axis * 39, Color("#7b8990"), 2.0, true)
	draw_circle(CENTER, 28, Color("#142530"), true, -1.0, true)
	draw_circle(CENTER, 28, BRASS, false, 1.0, true)
	var setting_tick := Vector2.from_angle(lerpf(PI * 1.2, PI * 1.8, (drag_percent - 40) / 40.0))
	draw_line(CENTER + setting_tick * 31, CENTER + setting_tick * 38, Color("#f3ce8c"), 2.5, true)
	_center_text("Drag", 10, -3, Color("#b6c6ce"))
	_center_text("%d%%" % drag_percent, 17, 15, Color("#ffe0a2"))
	_center_text("G / LB", 11, 64, Color("#f5e8c9"))
	var arc_center := CENTER + Vector2(arc_shake, 0)
	_rounded_arc(arc_center, TAU, Color("#08131d"), 12.0)
	_rounded_arc(arc_center, TAU, track_color, 8.0)
	if load_percent > 0.0:
		_rounded_arc(arc_center, PI + PI * load_percent / 100.0, arc_color, 8.0)


func _rounded_arc(center: Vector2, end: float, color: Color, width: float) -> void:
	draw_arc(center, ARC_RADIUS, PI, end, 56, color, width, true)
	draw_circle(center + Vector2.LEFT * ARC_RADIUS, width * .5, color, true, -1.0, true)
	draw_circle(center + Vector2.from_angle(end) * ARC_RADIUS, width * .5, color, true, -1.0, true)


func _center_text(caption: String, font_size: int, y: float, color: Color) -> void:
	var font := get_theme_default_font()
	var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, CENTER + Vector2(-width * .5, y), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
