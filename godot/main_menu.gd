extends Node

const RUN_SAVE := preload("res://run_save.gd")
const GAME := "res://character_test.tscn"
const COAST := "res://menu_coast.gd"
const AUTOSAVE_INTERVAL := 5.0

var stage: Node2D
var screen: Control
var scenery: Control
var column: VBoxContainer
var shown_page := "menu"
var checkpoint: Dictionary = {}
var play_time := 0.0
var normal := StyleBoxFlat.new()
var hover := StyleBoxFlat.new()
var focus := StyleBoxFlat.new()


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--self-test" in args or "--harbor-start" in args or "--cave-start" in args or "--woods-start" in args:
		_start_stage({})
	else:
		_show_menu()


func _process(delta: float) -> void:
	if stage == null or stage.run_data.is_empty():
		return
	play_time += delta
	if play_time >= AUTOSAVE_INTERVAL:
		play_time = 0.0
		_save_active()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		_save_active()


func _show_menu() -> void:
	checkpoint = RUN_SAVE.read_run()
	if screen == null:
		_make_screen()
	screen.show()
	_set_page("menu")


func _make_screen() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 8
	add_child(layer)
	screen = Control.new()
	layer.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scenery = load(COAST).new()
	scenery.motion = RUN_SAVE.motion_enabled()
	screen.add_child(scenery)
	scenery.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	screen.add_child(column)
	screen.resized.connect(_place_column)
	column.minimum_size_changed.connect(_place_column)
	normal.bg_color = Color("#101f26bc")
	normal.border_color = Color("#b69a613e")
	normal.border_width_bottom = 1
	normal.content_margin_left = 14.0
	hover = normal.duplicate()
	hover.bg_color = Color("#30424be8")
	hover.border_color = Color("#d4aa79")
	focus.bg_color = Color.TRANSPARENT
	focus.border_color = Color("#c7a57f")
	focus.set_border_width_all(1)


func _set_page(page: String) -> void:
	shown_page = page
	for child in column.get_children():
		column.remove_child(child)
		child.queue_free()
	var first: Control
	match page:
		"menu":
			_title("Soundings", 46)
			first = _button("New Game", _request_new)
			var load_game := _button("Load Game", func(): _start_stage(checkpoint))
			load_game.disabled = checkpoint.is_empty()
			_button("Settings", _set_page.bind("settings"))
			_button("Quit", _quit_game)
		"settings":
			_title("Settings", 34)
			first = _button(_motion_label(), _toggle_motion)
			_button("Toggle Fullscreen", _toggle_fullscreen)
			_button("Back", _set_page.bind("menu"))
		"replace":
			_title("New Game", 34)
			_message("Start over and replace your current save?")
			first = _button("Cancel", _set_page.bind("menu"))
			_button("Start New Game", _begin_new)
		"quit":
			_title("Soundings", 46)
			_message("You can close this tab.")
			first = _button("Return to Menu", _set_page.bind("menu"))
	_place_column()
	first.grab_focus.call_deferred()


func _place_column() -> void:
	column.size = Vector2(236, column.get_combined_minimum_size().y)
	column.position = Vector2(screen.size.x * .068, (screen.size.y - column.size.y) * .5)


func _title(caption: String, points: int) -> void:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", Color("#f2dfbf"))
	label.add_theme_color_override("font_shadow_color", Color("#09141ae0"))
	label.add_theme_constant_override("shadow_offset_y", 2)
	column.add_child(label)


func _message(caption: String) -> void:
	var label := Label.new()
	label.text = caption
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", Color("#dce0d7"))
	column.add_child(label)


func _button(caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 38
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_color_override("font_color", Color("#eee3d0"))
	button.add_theme_color_override("font_disabled_color", Color("#819397"))
	for state in ["normal", "disabled"]:
		button.add_theme_stylebox_override(state, normal)
	for state in ["pressed", "hover"]:
		button.add_theme_stylebox_override(state, hover)
	button.add_theme_stylebox_override("focus", focus)
	button.pressed.connect(action)
	column.add_child(button)
	return button


func _request_new() -> void:
	if checkpoint.is_empty():
		_begin_new()
	else:
		_set_page("replace")


func _begin_new() -> void:
	_start_stage(RUN_SAVE.new_run(checkpoint))
	_save_active()


func _start_stage(data: Dictionary) -> void:
	if stage != null:
		return
	if screen != null:
		screen.hide()
		scenery.set_process(false)
	stage = load(GAME).instantiate()
	stage.run_data = data
	stage.menu_requested.connect(_return_to_menu)
	add_child(stage)
	play_time = 0.0


func _save_active() -> Error:
	if not is_instance_valid(stage) or stage.run_data.is_empty():
		return OK
	return RUN_SAVE.write_run(stage.checkpoint())


func _return_to_menu() -> void:
	if _save_active() != OK:
		stage._show_fishing_notice("Could not save the game")
		return
	var exiting := stage
	stage = null
	exiting.set_physics_process(false)
	remove_child(exiting)
	exiting.queue_free()
	_show_menu()
	scenery.set_process(true)


func _motion_label() -> String:
	return "Background Motion  On" if scenery.motion else "Background Motion  Off"


func _toggle_motion() -> void:
	scenery.motion = not scenery.motion
	RUN_SAVE.set_motion(scenery.motion)
	var button := get_viewport().gui_get_focus_owner() as Button
	if button != null:
		button.text = _motion_label()


func _toggle_fullscreen() -> void:
	var current := DisplayServer.window_get_mode()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if current == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)


func _quit_game() -> void:
	if OS.has_feature("web"):
		_set_page("quit")
	else:
		get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if stage == null and shown_page != "menu" and event.is_action_pressed("ui_cancel"):
		_set_page("menu")
		get_viewport().set_input_as_handled()
