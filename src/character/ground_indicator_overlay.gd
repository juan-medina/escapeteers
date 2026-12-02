# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Draws the active player's ground ring and facing chevron in a single unshaded overlay.
class_name GroundIndicatorOverlay
extends Node2D

const UNSHADED_MATERIAL: CanvasItemMaterial = preload("res://character/unshaded_material.tres")

var _player_indicator: GroundIndicator = null
var _ring_poly: PackedVector2Array = PackedVector2Array()
var _chevron_poly: PackedVector2Array = PackedVector2Array()
var _border_poly: PackedVector2Array = PackedVector2Array()


func _enter_tree() -> void:
	GroundIndicator.set_overlay(self)


func _ready() -> void:
	z_index = 0
	material = UNSHADED_MATERIAL
	process_priority = 10
	_chevron_poly.resize(4)
	_border_poly.resize(5)


func _exit_tree() -> void:
	_player_indicator = null
	GroundIndicator.set_overlay(null)


func set_player_indicator(ind: GroundIndicator) -> void:
	_player_indicator = ind
	queue_redraw()


func clear_player_indicator(ind: GroundIndicator) -> void:
	if _player_indicator == ind:
		_player_indicator = null
		queue_redraw()


func _process(_delta: float) -> void:
	if _player_indicator != null:
		queue_redraw()


func _draw() -> void:
	if _player_indicator == null or not _player_indicator.is_visible_in_tree() or _player_indicator.modulate.a <= 0.001:
		return

	var pts: PackedVector2Array = _player_indicator.get_ring_points()
	var pt_count: int = pts.size()
	if pt_count < 2:
		return

	var center: Vector2 = _player_indicator.global_position
	if _ring_poly.size() != pt_count:
		_ring_poly.resize(pt_count)
	for i: int in range(pt_count):
		_ring_poly[i] = center + pts[i]

	var alpha: float = _player_indicator.modulate.a
	var base_ring: Color = _player_indicator.get_ring_color()
	var ring_col: Color = Color(base_ring.r, base_ring.g, base_ring.b, base_ring.a * alpha)
	draw_polyline(_ring_poly, ring_col, GroundIndicator.RING_WIDTH, true)

	if _player_indicator.facing_direction != Vector2.ZERO:
		_draw_facing_arrow(_player_indicator, center)


func _draw_facing_arrow(ind: GroundIndicator, center: Vector2) -> void:
	var dir: Vector2 = ind.facing_direction.normalized()
	var rim_point: Vector2 = Vector2(dir.x * ind.radius_x, dir.y * ind.radius_y)
	var anchor: Vector2 = center + rim_point + dir * GroundIndicator.CHEVRON_OFFSET
	var perp: Vector2 = Vector2(-dir.y, dir.x)

	var tip: Vector2 = anchor + dir * GroundIndicator.CHEVRON_LENGTH
	var left: Vector2 = anchor - dir * GroundIndicator.CHEVRON_WING_BACK + perp * GroundIndicator.CHEVRON_WING_WIDTH
	var right: Vector2 = anchor - dir * GroundIndicator.CHEVRON_WING_BACK - perp * GroundIndicator.CHEVRON_WING_WIDTH
	var notch: Vector2 = anchor + dir * GroundIndicator.CHEVRON_NOTCH_FORWARD

	_chevron_poly[0] = tip
	_chevron_poly[1] = left
	_chevron_poly[2] = notch
	_chevron_poly[3] = right

	_border_poly[0] = left
	_border_poly[1] = tip
	_border_poly[2] = right
	_border_poly[3] = notch
	_border_poly[4] = left

	var alpha: float = ind.modulate.a
	var border_base: Color = GroundIndicator.ARROW_BORDER_COLOR
	var arrow_base: Color = GroundIndicator.PLAYER_ARROW_COLOR
	var border_col: Color = Color(border_base.r, border_base.g, border_base.b, border_base.a * alpha)
	var arrow_col: Color = Color(arrow_base.r, arrow_base.g, arrow_base.b, arrow_base.a * alpha)
	draw_polyline(_border_poly, border_col, 1.5, true)
	draw_colored_polygon(_chevron_poly, arrow_col)
