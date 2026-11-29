extends Panel

signal catch_placed(label: String)
signal ground_placed
signal item_dropped(item: Dictionary, from_catch: bool)
signal held_changed(item: Dictionary)

const FISH_ATLAS := preload("res://assets/lake-fish.webp")
const STARTER_GEAR := preload("res://starter_gear.gd")
const GRID_SIZE := Vector2i(5, 3)
const CELL := 51
const GRID_ORIGIN := Vector2(76, 107)

var items: Array[Dictionary] = []
var held_entry: Dictionary = {}
var pending: Dictionary = {}
var cursor := Vector2i.ZERO
var vertical := false
var moving_index := -1
var pending_ground := false
var summary: Label
var footprint_label: Label
var rotate_button: Button
var place_button: Button
var drop_button: Button
var stow_button: Button
var held_label: Label


func _ready() -> void:
	position = Vector2(276, 105)
	size = Vector2(408, 315)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#092034f5")
	style.border_color = Color("#ad8250")
	style.set_border_width_all(1)
	add_theme_stylebox_override("panel", style)
	var title := _label(Vector2(20, 14))
	title.text = "Backpack"
	title.add_theme_color_override("font_color", Color("#ffd698"))
	_button("Close", Vector2(323, 12), 65, close)
	stow_button = _button("Stow  G / Y", Vector2(220, 12), 97, stow_held)
	held_label = _label(Vector2(20, 32))
	held_label.add_theme_color_override("font_color", Color("#e9c27e"))
	summary = _label(Vector2(20, 53))
	footprint_label = _label(Vector2(20, 76))
	footprint_label.add_theme_color_override("font_color", Color("#b7d2dc"))
	rotate_button = _button("Rotate  R / RB", Vector2(20, 274), 124, rotate)
	place_button = _button("Place  E / X", Vector2(152, 274), 120, confirm)
	drop_button = _button("Drop  F / B", Vector2(280, 274), 108, drop_selection)
	items.assign([
		{"fish": STARTER_GEAR.casting_rod(1), "cell": Vector2i(0, GRID_SIZE.y - 1), "vertical": false},
		{"fish": STARTER_GEAR.pistol(), "cell": Vector2i(GRID_SIZE.x - 1, GRID_SIZE.y - 1), "vertical": false},
	])
	_refresh()
	hide()


func open_catch(fish: Dictionary, from_ground := false) -> void:
	pending = fish
	moving_index = -1
	pending_ground = from_ground
	vertical = false
	var space := _first_fit(fish, false)
	if space == Vector2i(-1, -1):
		space = _first_fit(fish, true)
		vertical = space != Vector2i(-1, -1)
	cursor = space if space != Vector2i(-1, -1) else Vector2i.ZERO
	open()


func open() -> void:
	show()
	_refresh()


func close() -> void:
	pending = {}
	moving_index = -1
	pending_ground = false
	hide()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func rotate() -> void:
	if pending.is_empty():
		return
	vertical = not vertical
	_refresh()


func move_cursor(direction: Vector2i) -> void:
	cursor = (cursor + direction).clamp(Vector2i.ZERO, GRID_SIZE - Vector2i.ONE)
	_refresh()


func use_selected() -> void:
	if pending.is_empty():
		_equip_at(cursor)
	else:
		confirm()


func select_for_move() -> void:
	if pending.is_empty():
		_pick_up(cursor)


func held_item() -> Dictionary:
	return held_entry.get("fish", {})


func equip_gear(kind: String) -> bool:
	if held_item().get("gear") == kind:
		return true
	for entry in items:
		if entry.fish.get("gear") == kind:
			return _equip_at(entry.cell)
	return false


func _equip_at(cell: Vector2i) -> bool:
	for index in items.size():
		var entry := items[index]
		if not _entry_tiles(entry).has(cell):
			continue
		items.remove_at(index)
		if not held_entry.is_empty() and not _store_entry(held_entry):
			items.insert(index, entry)
			footprint_label.text = "No room to stow the item in hand"
			return false
		held_entry = entry
		_refresh()
		held_changed.emit(held_item())
		return true
	return false


func stow_held() -> bool:
	if held_entry.is_empty():
		return true
	if not pending.is_empty() or not _store_entry(held_entry):
		footprint_label.text = "No room to stow the item in hand"
		return false
	held_entry = {}
	_refresh()
	held_changed.emit({})
	return true


func _store_entry(entry: Dictionary) -> bool:
	var cell: Vector2i = entry.cell
	if not _fits(entry.fish, cell, entry.vertical):
		cell = _first_fit(entry.fish, entry.vertical)
	if cell == Vector2i(-1, -1):
		return false
	entry.cell = cell
	items.append(entry)
	return true


func _first_fit(item: Dictionary, rotated: bool) -> Vector2i:
	for y in GRID_SIZE.y:
		for x in GRID_SIZE.x:
			var cell := Vector2i(x, y)
			if _fits(item, cell, rotated):
				return cell
	return Vector2i(-1, -1)


func confirm() -> void:
	if pending.is_empty():
		_pick_up(cursor)
		return
	if not can_place():
		return
	var entry := {"fish": pending, "cell": cursor, "vertical": vertical}
	var from_lake := moving_index < 0 and not pending_ground
	var from_ground := pending_ground
	if moving_index < 0:
		items.append(entry)
	else:
		items[moving_index] = entry
	pending = {}
	moving_index = -1
	pending_ground = false
	_refresh()
	if from_ground:
		ground_placed.emit()
	elif from_lake:
		catch_placed.emit(entry.fish.label)


func footprint() -> Vector2i:
	if pending.is_empty():
		return Vector2i.ZERO
	return _item_size(pending, vertical)


func can_place() -> bool:
	if pending.is_empty():
		return false
	return _fits(pending, cursor, vertical, moving_index)


func _fits(item: Dictionary, cell: Vector2i, rotated: bool, omit := -1) -> bool:
	var used := _occupied(omit)
	for tile in _tiles(item, cell, rotated):
		if not Rect2i(Vector2i.ZERO, GRID_SIZE).has_point(tile) or used.has(tile):
			return false
	return true


func _pick_up(cell: Vector2i) -> void:
	for index in items.size():
		var entry := items[index]
		if _entry_tiles(entry).has(cell):
			pending = entry.fish
			cursor = entry.cell
			vertical = entry.vertical
			moving_index = index
			break
	_refresh()


func drop_selection() -> void:
	if pending.is_empty() and not held_entry.is_empty():
		var held := held_item()
		held_entry = {}
		close()
		held_changed.emit({})
		item_dropped.emit(held, false)
		return
	if pending.is_empty() or pending_ground:
		close()
		return
	var item := pending
	var from_catch := moving_index < 0
	if not from_catch:
		items.remove_at(moving_index)
	close()
	item_dropped.emit(item, from_catch)


func fish_sale_value() -> int:
	var value := 0
	for entry in items:
		if entry.fish.has("kg"):
			value += int(entry.fish.price)
	return value


func gear_item(kind: String) -> Dictionary:
	for entry in items:
		if entry.fish.get("gear") == kind:
			return entry.fish
	return {}


func sell_fish() -> int:
	var value := fish_sale_value()
	for index in range(items.size() - 1, -1, -1):
		if items[index].fish.has("kg"):
			items.remove_at(index)
	_refresh()
	return value


func _item_size(item: Dictionary, rotated: bool) -> Vector2i:
	var extent := Vector2i.ZERO
	for tile in _tiles(item, Vector2i.ZERO, rotated):
		extent = extent.max(tile + Vector2i.ONE)
	return extent


func _tiles(item: Dictionary, origin: Vector2i, rotated: bool) -> Array[Vector2i]:
	var shape: Array = item.get("inventory_shape", [])
	var result: Array[Vector2i] = []
	if shape.is_empty():
		for i in int(item.get("cells", 1)):
			result.append(origin + (Vector2i(0, i) if rotated else Vector2i(i, 0)))
		return result
	var bottom := 0
	if rotated:
		for tile: Vector2i in shape:
			bottom = maxi(bottom, tile.y)
	for tile: Vector2i in shape:
		result.append(origin + (Vector2i(bottom - tile.y, tile.x) if rotated else tile))
	return result


func _entry_tiles(entry: Dictionary) -> Array[Vector2i]:
	return _tiles(entry.fish, entry.cell, entry.vertical)


func _occupied(omit: int) -> Dictionary:
	var used := {}
	for index in items.size():
		if index != omit:
			for tile in _entry_tiles(items[index]):
				used[tile] = true
	return used


func _item_rect(entry: Dictionary) -> Rect2i:
	return Rect2i(entry.cell, _item_size(entry.fish, entry.vertical))


func _label(at: Vector2) -> Label:
	var label := Label.new()
	label.position = at
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


func _button(label: String, at: Vector2, width: float, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.position = at
	button.custom_minimum_size = Vector2(width, 29)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	add_child(button)
	return button


func _refresh() -> void:
	var placing := not pending.is_empty()
	var fits := can_place()
	rotate_button.disabled = not placing
	place_button.disabled = not fits
	drop_button.disabled = not placing and held_entry.is_empty()
	stow_button.disabled = held_entry.is_empty() or placing
	held_label.text = "In hand · %s" % held_item().label if not held_entry.is_empty() else ""
	if placing:
		if pending.has("kg"):
			summary.text = "%s · %s Lv. %d · %.2f kg · $%d" % [pending.label, pending.size_label, pending.level, pending.kg, pending.price]
		else:
			summary.text = pending.label
		var cells := footprint()
		var status := "Select a cell, then Place" if fits else "Doesn't fit here"
		var unit := "cell" if pending.cells == 1 else "cells"
		footprint_label.text = "%d × %d · %d %s · %s" % [cells.x, cells.y, pending.cells, unit, status]
		footprint_label.modulate = Color.WHITE if fits else Color("#ff9788")
	else:
		summary.text = "Click to equip · Right-click to move or drop" if not items.is_empty() else "Empty backpack"
		footprint_label.text = ""
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and event.pressed):
		return
	var point: Vector2 = event.position - GRID_ORIGIN
	var cell := Vector2i((point / CELL).floor())
	if not Rect2i(Vector2i.ZERO, GRID_SIZE).has_point(cell):
		return
	cursor = cell
	if pending.is_empty():
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_pick_up(cell)
		else:
			_refresh()
			_equip_at(cell)
	else:
		_refresh()
	accept_event()


func _draw() -> void:
	var candidate := Rect2i(cursor, footprint())
	var fits := can_place()
	var used := _occupied(moving_index)
	var preview: Array[Vector2i] = []
	if not pending.is_empty():
		preview = _tiles(pending, cursor, vertical)
	for y in GRID_SIZE.y:
		for x in GRID_SIZE.x:
			var at := Vector2i(x, y)
			var tile := Rect2(GRID_ORIGIN + Vector2(at) * CELL, Vector2.ONE * CELL).grow(-1)
			var color := Color("#102a40")
			if used.has(at):
				color = Color("#23516a")
			if preview.has(at):
				color = Color("#327057") if fits else Color("#843e45")
			elif at == cursor and pending.is_empty():
				color = color.lightened(.18)
			draw_rect(tile, color)
			draw_rect(tile, Color("#50788d"), false)
	for index in items.size():
		if index != moving_index:
			var entry := items[index]
			_draw_icon(entry.fish, _item_rect(entry), entry.vertical, Color.WHITE)
	if not pending.is_empty():
		draw_rect(Rect2(GRID_ORIGIN, Vector2(GRID_SIZE) * CELL), Color("#ad8250"), false)
		if Rect2i(Vector2i.ZERO, GRID_SIZE).encloses(candidate):
			_draw_icon(pending, candidate, vertical, Color(1, 1, 1, .8) if fits else Color(1, .5, .5, .72))
		else:
			_draw_item_icon(pending, Vector2(39, 138), Vector2(47, 42), false, Color(1, .68, .56))


func _draw_icon(fish: Dictionary, bounds: Rect2i, rotated: bool, tint: Color) -> void:
	var center := GRID_ORIGIN + (Vector2(bounds.position) + Vector2(bounds.size) * .5) * CELL
	var size := Vector2(bounds.size.y, bounds.size.x) if rotated else Vector2(bounds.size)
	_draw_item_icon(fish, center, size * CELL - Vector2(10, 8), rotated, tint)


func _draw_item_icon(fish: Dictionary, center: Vector2, box: Vector2, rotated: bool, tint: Color) -> void:
	var texture: Texture2D = fish.get("icon_texture", fish.get("texture", FISH_ATLAS))
	var region: Rect2 = fish.get("icon_region", fish.get("region", Rect2()))
	var source_size := region.size if region.has_area() else texture.get_size()
	var size_scale: float = fish.get("icon_scale", 1.0)
	var icon_scale := minf(box.x / source_size.x, box.y / source_size.y) * size_scale
	var icon := source_size * icon_scale
	draw_set_transform(center, PI * .5 if rotated else 0.0)
	if region.has_area():
		draw_texture_rect_region(texture, Rect2(-icon * .5, icon), region, tint)
	elif fish.has("texture"):
		draw_texture_rect(texture, Rect2(-icon * .5, icon), false, tint)
	else:
		draw_rect(Rect2(Vector2(-12.0, -8.0), Vector2(24.0, 16.0)), Color(.64, .45, .29, tint.a))
	draw_set_transform(Vector2.ZERO)
