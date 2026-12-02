# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Batches all visible character health bars and Roman numeral level badges into two draw passes.
class_name HealthBarOverlay
extends Node2D

const UNSHADED_MATERIAL: CanvasItemMaterial = preload("res://character/unshaded_material.tres")
const CULL_HALF_WIDTH: float = 360.0
const CULL_HALF_HEIGHT: float = 220.0

var _camera: Camera2D = null
var _bars: Array[HealthBar] = []
var _visible_bars: Array[HealthBar] = []
var _visible_positions: PackedVector2Array = PackedVector2Array()


func _enter_tree() -> void:
	HealthBar.set_overlay(self)


func _ready() -> void:
	z_index = 2
	material = UNSHADED_MATERIAL
	process_priority = 10


func _exit_tree() -> void:
	for bar: HealthBar in _bars:
		bar.overlay_index = -1
	_bars.clear()
	_visible_bars.clear()
	_visible_positions.clear()
	HealthBar.set_overlay(null)


func setup(camera: Camera2D) -> void:
	_camera = camera


func register(bar: HealthBar) -> void:
	if bar.overlay_index != -1:
		return
	bar.overlay_index = _bars.size()
	_bars.append(bar)


func unregister(bar: HealthBar) -> void:
	var idx: int = bar.overlay_index
	if idx == -1:
		return
	var last_idx: int = _bars.size() - 1
	if idx != last_idx:
		var swapped: HealthBar = _bars[last_idx]
		_bars[idx] = swapped
		swapped.overlay_index = idx
	_bars.pop_back()
	bar.overlay_index = -1


func _process(_delta: float) -> void:
	if not _bars.is_empty():
		queue_redraw()


func _draw() -> void:
	_visible_bars.clear()
	_visible_positions.clear()

	if _camera == null:
		_camera = get_viewport().get_camera_2d()
	var has_cam: bool = _camera != null
	var cam_x: float = _camera.global_position.x if has_cam else 0.0
	var cam_y: float = _camera.global_position.y if has_cam else 0.0

	for bar: HealthBar in _bars:
		if not bar.is_visible_in_tree():
			continue
		if bar.get_lag_health() <= 0.0 and bar.current_health <= 0.0:
			continue
		var pos: Vector2 = bar.global_position
		if has_cam and (absf(pos.x - cam_x) > CULL_HALF_WIDTH or absf(pos.y - cam_y) > CULL_HALF_HEIGHT):
			continue
		_visible_bars.append(bar)
		_visible_positions.append(pos)

	if _visible_bars.is_empty():
		return

	var count: int = _visible_bars.size()
	for i: int in range(count):
		var bar: HealthBar = _visible_bars[i]
		var pos: Vector2 = _visible_positions[i]
		var half_width: float = bar.bar_width * 0.5
		var start_x: float = pos.x - half_width
		draw_rect(Rect2(start_x, pos.y, bar.bar_width, HealthBar.BAR_HEIGHT), bar.background_color, true)

		var curr_ratio: float = clampf(bar.current_health / bar.max_health, 0.0, 1.0)
		var curr_pixels: float = floorf(bar.bar_width * curr_ratio)
		if curr_ratio > 0.0 and curr_pixels < 1.0:
			curr_pixels = 1.0

		var lag_ratio: float = clampf(bar.get_lag_health() / bar.max_health, 0.0, 1.0)
		var lag_pixels: float = floorf(bar.bar_width * lag_ratio)
		if lag_ratio > 0.0 and lag_pixels < 1.0:
			lag_pixels = 1.0

		if lag_pixels > curr_pixels:
			draw_rect(Rect2(start_x, pos.y, lag_pixels, HealthBar.BAR_HEIGHT), bar.catchup_color, true)

		if curr_pixels > 0.0:
			draw_rect(Rect2(start_x, pos.y, curr_pixels, HealthBar.BAR_HEIGHT), bar.fill_color, true)

		if bar.get_heal_flash_timer() > 0.0 and curr_pixels > 0.0:
			var prev_ratio: float = clampf(bar.get_heal_previous_health() / bar.max_health, 0.0, 1.0)
			var prev_pixels: float = floorf(bar.bar_width * prev_ratio)
			if curr_pixels > prev_pixels:
				var flash_w: float = curr_pixels - prev_pixels
				draw_rect(Rect2(start_x + prev_pixels, pos.y, flash_w, HealthBar.BAR_HEIGHT), bar.catchup_color, true)

	for i: int in range(count):
		var bar: HealthBar = _visible_bars[i]
		if bar.level <= 0 or bar.roman_str.is_empty():
			continue
		var pos: Vector2 = _visible_positions[i]
		var half_width: float = bar.bar_width * 0.5
		var cursor_x: float = pos.x - half_width - 2.0 - bar.roman_width
		for j: int in range(bar.roman_str.length()):
			var ch: String = bar.roman_str[j]
			if HealthBar.GLYPH_RECTS.has(ch):
				var region: Rect2 = HealthBar.GLYPH_RECTS[ch]
				var dest_rect: Rect2 = Rect2(cursor_x, pos.y - 2.0, region.size.x, region.size.y)
				draw_texture_rect_region(HealthBar.NUMERALS_TEXTURE, dest_rect, region, bar.level_color)
			cursor_x += 2.0 if ch == "I" else 4.0
