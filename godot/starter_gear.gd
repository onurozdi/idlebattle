extends RefCounted

const ROD_ART := preload("res://casting_rod.gd")
const INVENTORY_ART := preload("res://assets/inventory-art.webp")
const ROD_ICONS := [Rect2(2, 2, 224, 75), Rect2(2, 83, 224, 76), Rect2(2, 166, 224, 84)]
const PISTOL := "pistol"
const ROD := "casting_rod"
const LANTERN := "cave_lantern"
const SHOVEL := "shovel"
# Tune newly introduced three-level gear at Lv. 2 before tuning Lv. 1 and Lv. 3.
const TUNING_LEVEL := 2


static func pistol_shapes() -> Array:
	return [
		[PackedVector2Array([Vector2(-7, -8), Vector2(18, -8), Vector2(18, -2), Vector2(4, -2), Vector2(2, 7), Vector2(-6, 7), Vector2(-5, 0), Vector2(-7, 0)]), Color("#16212b")],
		[PackedVector2Array([Vector2(-5, -7), Vector2(17, -7), Vector2(17, -4), Vector2(-5, -4)]), Color("#64717f")],
		[PackedVector2Array([Vector2(-5, 0), Vector2(1, 0), Vector2(0, 6), Vector2(-6, 6)]), Color("#845b41")],
	]


static func pistol() -> Dictionary:
	var image := Image.create_empty(25, 15, false, Image.FORMAT_RGBA8)
	for detail in pistol_shapes():
		for y in image.get_height():
			for x in image.get_width():
				if Geometry2D.is_point_in_polygon(Vector2(x - 6.5, y - 7.5), detail[0]):
					image.set_pixel(x, y, detail[1])
	return {"gear": PISTOL, "label": "Pistol · Lv. 1", "cells": 1, "length": 21.0,
		"texture": ImageTexture.create_from_image(image), "icon_texture": INVENTORY_ART, "icon_region": Rect2(248, 2, 82, 70)}


static func casting_rod(level: int) -> Dictionary:
	return {"gear": ROD, "label": "Casting Rod · Lv. %d" % level, "level": level,
		"cells": 4, "length": 55.0, "texture": ROD_ART.ATLAS, "region": ROD_ART.REGIONS[level - 1],
		"icon_texture": INVENTORY_ART, "icon_region": ROD_ICONS[level - 1]}


static func cave_tool(kind: String, level: int = TUNING_LEVEL) -> Dictionary:
	var image := Image.create_empty(24, 15, false, Image.FORMAT_RGBA8)
	var label := "Shovel"
	if kind == LANTERN:
		label = "Cave Flashlight"
		image.fill_rect(Rect2i(1, 5, 17, 6), Color("#222a31"))
		image.fill_rect(Rect2i(3, 6, 13, 2), Color("#776c58"))
		for x in [4, 7, 10]:
			image.fill_rect(Rect2i(x, 7, 1, 3), Color("#424348"))
		image.fill_rect(Rect2i(15, 3, 7, 10), Color("#4e514d"))
		image.fill_rect(Rect2i(16, 4, 5, 2), Color("#b2976d"))
		image.fill_rect(Rect2i(21, 4, 2, 8), Color("#f3cb84"))
	else:
		image.fill_rect(Rect2i(3, 6, 15, 3), Color("#543724"))
		image.fill_rect(Rect2i(4, 6, 13, 1), Color("#b78d57"))
		image.fill_rect(Rect2i(1, 4, 3, 7), Color("#4c3c32"))
		image.fill_rect(Rect2i(16, 3, 5, 9), Color("#606668"))
		image.fill_rect(Rect2i(21, 4, 2, 7), Color("#7d8790"))
		image.fill_rect(Rect2i(18, 4, 3, 2), Color("#abb2ac"))
	return {"gear": kind, "level": level, "label": "%s · Lv. %d" % [label, level],
		"cells": 1, "length": 25.0, "texture": ImageTexture.create_from_image(image)}


static func cave_relic() -> Dictionary:
	var image := Image.create_empty(20, 14, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(1, 5, 18, 7), Color("#4f3429"))
	image.fill_rect(Rect2i(4, 2, 12, 3), Color("#76533d"))
	image.fill_rect(Rect2i(2, 5, 16, 2), Color("#a67749"))
	image.fill_rect(Rect2i(5, 6, 11, 4), Color("#956048"))
	image.fill_rect(Rect2i(9, 3, 3, 6), Color("#c4a368"))
	image.set_pixel(10, 8, Color("#573826"))
	return {"id": "brass_fitting", "label": "Brass Fitting", "cells": 1, "length": 20.0,
		"texture": ImageTexture.create_from_image(image)}
