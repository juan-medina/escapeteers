# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Expanding annular ring ground telegraph for outer perimeter flame rings.
class_name TelegraphRing
extends Telegraph

signal telegraph_completed(telegraph: TelegraphRing)

const DEFAULT_INNER_RADIUS: float = 74.0
const DEFAULT_OUTER_RADIUS: float = 196.0
const RING_SEGMENTS: int = 48
const BORDER_WIDTH: float = 1.5
const DEFAULT_FILL_COLOR: Color = Color(1.0, 0.32, 0.10, 0.22)
const DEFAULT_BORDER_COLOR: Color = Color(1.0, 0.50, 0.16, 0.86)
const DEFAULT_LOCKED_FILL_COLOR: Color = Color(1.0, 0.24, 0.08, 0.42)
const DEFAULT_LOCKED_BORDER_COLOR: Color = Color(1.0, 0.90, 0.34, 0.96)

var inner_radius: float = DEFAULT_INNER_RADIUS
var outer_radius: float = DEFAULT_OUTER_RADIUS
var fill_color: Color = DEFAULT_FILL_COLOR
var border_color: Color = DEFAULT_BORDER_COLOR
var locked_fill_color: Color = DEFAULT_LOCKED_FILL_COLOR
var locked_border_color: Color = DEFAULT_LOCKED_BORDER_COLOR
var progress: float = 0.0


func configure(new_inner_radius: float, new_outer_radius: float) -> void:
	inner_radius = maxf(4.0, new_inner_radius)
	outer_radius = maxf(inner_radius + 4.0, new_outer_radius)
	queue_redraw()


func is_point_in_ring(world_point: Vector2, extra_radius: float = 0.0) -> bool:
	var dist: float = global_position.distance_to(world_point)
	return dist + extra_radius >= inner_radius and dist - extra_radius <= outer_radius


func start(new_duration: float = -1.0, new_lock_time: float = -1.0) -> void:
	progress = 0.0
	super.start(new_duration, new_lock_time)


func update_telegraph(delta: float) -> void:
	if not is_active:
		return
	_elapsed += delta
	progress = clampf(_elapsed / maxf(0.01, duration), 0.0, 1.0)
	if not is_locked and _elapsed >= _lock_delay:
		is_locked = true
		telegraph_locked.emit(self)
	if _elapsed >= duration:
		progress = 1.0
		telegraph_completed.emit(self)
		finish()
		return
	queue_redraw()


func _draw() -> void:
	if not is_active:
		return
	var cur_fill: Color = locked_fill_color if is_locked else fill_color
	var cur_border: Color = locked_border_color if is_locked else border_color
	var band_width: float = maxf(1.0, outer_radius - inner_radius)
	draw_arc(Vector2.ZERO, (inner_radius + outer_radius) * 0.5, 0.0, TAU, RING_SEGMENTS, cur_fill, band_width, false)
	if progress > 0.01:
		var fill_outer: float = lerpf(inner_radius, outer_radius, progress)
		var fill_width: float = maxf(1.0, fill_outer - inner_radius)
		var inner_color: Color = Color(cur_border.r, cur_border.g, cur_border.b, cur_fill.a * 1.45)
		draw_arc(Vector2.ZERO, (inner_radius + fill_outer) * 0.5, 0.0, TAU, RING_SEGMENTS, inner_color, fill_width, false)
	draw_arc(Vector2.ZERO, inner_radius, 0.0, TAU, RING_SEGMENTS, cur_border, BORDER_WIDTH, false)
	draw_arc(Vector2.ZERO, outer_radius, 0.0, TAU, RING_SEGMENTS, cur_border, BORDER_WIDTH, false)
