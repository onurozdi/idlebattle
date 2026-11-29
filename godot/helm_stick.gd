extends Control

const CENTER := Vector2(47, 47)
const TRAVEL := 31.0
const DEAD_ZONE := .15

var course := Vector2.ZERO
var _dragging := false


func _ready() -> void:
	size = CENTER * 2.0
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	hide()


func release() -> void:
	_dragging = false
	course = Vector2.ZERO
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	# The project also delivers touch as mouse input.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_dragging = true
			_steer(event.position)
		else:
			release()
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_steer(event.position)
		accept_event()


func _steer(at: Vector2) -> void:
	var axis := ((at - CENTER) / TRAVEL).limit_length()
	course = Vector2.ZERO if axis.length_squared() < DEAD_ZONE * DEAD_ZONE else axis
	queue_redraw()


func _draw() -> void:
	draw_circle(CENTER, 43.0, Color("#102939cb"), true, -1, true)
	draw_circle(CENTER, 43.0, Color("#c5a778"), false, 1.4, true)
	draw_circle(CENTER + course * TRAVEL, 18.0, Color("#d5b880dc"), true, -1, true)
	draw_circle(CENTER + course * TRAVEL, 18.0, Color("#f0d4a1"), false, 1.0, true)
