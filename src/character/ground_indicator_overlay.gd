# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Batches all visible ground shadows, rings, and player facing chevron into a single unshaded overlay.
class_name GroundIndicatorOverlay
extends Node2D

const UNSHADED_MATERIAL: CanvasItemMaterial = preload("res://character/unshaded_material.tres")
const CULL_HALF_WIDTH: float = 380.0
const CULL_HALF_HEIGHT: float = 240.0

var _camera: Camera2D = null
var _indicators: Array[GroundIndicator] = []
var _shadow_verts: PackedVector2Array = PackedVector2Array()
var _shadow_colors: PackedColorArray = PackedColorArray()
var _shadow_indices: PackedInt32Array = PackedInt32Array()
var _ring_points: PackedVector2Array = PackedVector2Array()
var _ring_colors: PackedColorArray = PackedColorArray()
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
	for ind: GroundIndicator in _indicators:
		ind.overlay_index = -1
	_indicators.clear()
	GroundIndicator.set_overlay(null)


func setup(camera: Camera2D) -> void:
	_camera = camera


func register(ind: GroundIndicator) -> void:
	if ind.overlay_index != -1:
		return
	ind.overlay_index = _indicators.size()
	_indicators.append(ind)


func unregister(ind: GroundIndicator) -> void:
	var idx: int = ind.overlay_index
	if idx == -1:
		return
	var last_idx: int = _indicators.size() - 1
	if idx != last_idx:
		var swapped: GroundIndicator = _indicators[last_idx]
		_indicators[idx] = swapped
		swapped.overlay_index = idx
	_indicators.pop_back()
	ind.overlay_index = -1


func _process(_delta: float) -> void:
	if not _indicators.is_empty():
		queue_redraw()


func _draw() -> void:
	_shadow_verts.clear()
	_shadow_colors.clear()
	_shadow_indices.clear()
	_ring_points.clear()
	_ring_colors.clear()

	var player_ind: GroundIndicator = null
	var player_center: Vector2 = Vector2.ZERO
	if _camera == null:
		_camera = get_viewport().get_camera_2d()
	var has_cam: bool = _camera != null
	var cam_x: float = _camera.global_position.x if has_cam else 0.0
	var cam_y: float = _camera.global_position.y if has_cam else 0.0

	for ind: GroundIndicator in _indicators:
		if not ind.is_visible_in_tree() or ind.modulate.a <= 0.001:
			continue
		var center: Vector2 = ind.global_position
		if has_cam and (absf(center.x - cam_x) > CULL_HALF_WIDTH or absf(center.y - cam_y) > CULL_HALF_HEIGHT):
			continue
		var pts: PackedVector2Array = ind.get_shadow_points()
		var pt_count: int = pts.size()
		if pt_count < 3:
			continue

		var alpha: float = ind.modulate.a
		var base_idx: int = _shadow_verts.size()
		var shadow_base: Color = GroundIndicator.SHADOW_COLOR
		var shadow_col: Color = Color(shadow_base.r, shadow_base.g, shadow_base.b, shadow_base.a * alpha)
		_shadow_verts.append(center)
		_shadow_colors.append(shadow_col)
		for i: int in range(pt_count):
			_shadow_verts.append(center + pts[i])
			_shadow_colors.append(shadow_col)
		for i: int in range(pt_count):
			var next_i: int = (i + 1) % pt_count
			_shadow_indices.append(base_idx)
			_shadow_indices.append(base_idx + 1 + i)
			_shadow_indices.append(base_idx + 1 + next_i)

		var base_ring: Color = ind.get_ring_color()
		var ring_col: Color = Color(base_ring.r, base_ring.g, base_ring.b, base_ring.a * alpha)
		for i: int in range(pt_count):
			var next_i: int = (i + 1) % pt_count
			_ring_points.append(center + pts[i])
			_ring_points.append(center + pts[next_i])
			_ring_colors.append(ring_col)

		if ind.is_player and ind.facing_direction != Vector2.ZERO:
			player_ind = ind
			player_center = center

	if not _shadow_indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _shadow_indices, _shadow_verts, _shadow_colors)
	if not _ring_points.is_empty():
		draw_multiline_colors(_ring_points, _ring_colors, GroundIndicator.RING_WIDTH, true)
	if player_ind != null:
		_draw_facing_arrow(player_ind, player_center)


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
