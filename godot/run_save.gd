extends RefCounted

const SAVE_PATH := "user://soundings-run.cfg"
const SETTINGS_PATH := "user://soundings-settings.cfg"
const VERSION := 1
const GEAR := preload("res://starter_gear.gd")
const FIND_BANDS := [Vector2(552, 707), Vector2(1020, 1390)]


static func new_run(previous: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var seed := rng.seed
	var positions: Array = []
	var old_positions: Array = previous.get("mounds", [])
	for i in FIND_BANDS.size():
		var band: Vector2 = FIND_BANDS[i]
		var position := rng.randi_range(roundi(band.x), roundi(band.y))
		if i < old_positions.size() and absf(position - float(old_positions[i])) < 48.0:
			position = roundi(band.x) if float(old_positions[i]) > (band.x + band.y) * .5 else roundi(band.y)
		positions.append(position)
	return {"seed": seed, "mounds": positions, "mound_states": []}


static func read_run() -> Dictionary:
	var file := ConfigFile.new()
	if file.load(SAVE_PATH) != OK or file.get_value("game", "version", 0) != VERSION:
		return {}
	var data: Variant = file.get_value("game", "checkpoint", {})
	return data if data is Dictionary and data.has("mounds") and data.has("inventory") else {}


static func write_run(data: Dictionary) -> Error:
	var file := ConfigFile.new()
	file.set_value("game", "version", VERSION)
	file.set_value("game", "checkpoint", data)
	return file.save(SAVE_PATH)


static func motion_enabled() -> bool:
	var file := ConfigFile.new()
	file.load(SETTINGS_PATH)
	return bool(file.get_value("display", "background_motion", true))


static func set_motion(enabled: bool) -> void:
	var file := ConfigFile.new()
	file.set_value("display", "background_motion", enabled)
	file.save(SETTINGS_PATH)


static func pack_item(item: Dictionary) -> Dictionary:
	var data := item.duplicate(true)
	data.erase("texture")
	data.erase("icon_texture")
	return data


static func unpack_item(data: Dictionary) -> Dictionary:
	var item: Dictionary
	var level := clampi(int(data.get("level", 1)), 1, 3)
	match data.get("gear"):
		GEAR.PISTOL: item = GEAR.pistol()
		GEAR.ROD: item = GEAR.casting_rod(level)
		GEAR.LANTERN, GEAR.SHOVEL: item = GEAR.cave_tool(data.gear, level)
		_:
			if data.get("id") == "brass_fitting":
				item = GEAR.cave_relic()
			else:
				item = {}
				if data.has("kg"):
					item.icon_texture = GEAR.INVENTORY_ART
	item.merge(data, true)
	return item
