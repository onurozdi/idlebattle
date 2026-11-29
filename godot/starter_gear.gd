extends RefCounted

const ROD_ART := preload("res://casting_rod.gd")
const INVENTORY_ART := preload("res://assets/inventory-art.webp")
const ROD_ICONS := [Rect2(2, 2, 224, 75), Rect2(2, 83, 224, 76), Rect2(2, 166, 224, 84)]
const PISTOL := "pistol"
const ROD := "casting_rod"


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
