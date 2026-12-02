# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Expanding circular-sector arc telegraph for wide sweeping melee cleaves.
class_name TelegraphArc
extends Telegraph

signal telegraph_completed(telegraph: TelegraphArc)

const DEFAULT_RADIUS: float = 86.0
const DEFAULT_ARC_ANGLE: float = deg_to_rad(145.0)
const ARC_SEGMENTS: int = 24
const BORDER_WIDTH: float = 1.5
const DEFAULT_FILL_COLOR: Color = Color(0.95, 0.20, 0.22, 0.22)
const DEFAULT_BORDER_COLOR: Color = Color(1.0, 0.34, 0.28, 0.84)
const DEFAULT_LOCKED_FILL_COLOR: Color = Color(1.0, 0.16, 0.18, 0.42)
const DEFAULT_LOCKED_BORDER_COLOR: Color = Color(1.0, 0.86, 0.32, 0.96)

var radius: float = DEFAULT_RADIUS
var arc_angle: float = DEFAULT_ARC_ANGLE
var direction: Vector2 = Vector2.RIGHT
var fill_color: Color = DEFAULT_FILL_COLOR
var border_color: Color = DEFAULT_BORDER_COLOR
var locked_fill_color: Color = DEFAULT_LOCKED_FILL_COLOR
var locked_border_color: Color = DEFAULT_LOCKED_BORDER_COLOR
var progress: float = 0.0


func configure(dir: Vector2, new_radius: float, new_arc_angle: float) -> void:
	direction = dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT
	radius = maxf(4.0, new_radius)
	arc_angle = clampf(new_arc_angle, 0.2, TAU)
	queue_redraw()


func is_point_in_arc(world_point: Vector2, extra_radius: float = 0.0) -> bool:
	var diff: Vector2 = world_point - global_position
	var max_dist: float = radius + extra_radius
	var dist_sq: float = diff.length_squared()
	if dist_sq > max_dist * max_dist:
		return false
	if dist_sq <= 1.0:
		return true
	var dir: Vector2 = direction.normalized() if direction.length_squared() > 0.001 else Vector2.RIGHT
	var half_arc: float = arc_angle * 0.5 + atan2(extra_radius, maxf(1.0, sqrt(dist_sq)))
	return absf(dir.angle_to(diff)) <= half_arc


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
	var dir: Vector2 = direction.normalized() if direction.length_squared() > 0.001 else Vector2.RIGHT
	var base_angle: float = dir.angle()
	var half_arc: float = arc_angle * 0.5
	var cur_fill: Color = locked_fill_color if is_locked else fill_color
	var cur_border: Color = locked_border_color if is_locked else border_color

	var outer_pts: PackedVector2Array = _build_sector_points(base_angle, half_arc, radius)
	draw_colored_polygon(outer_pts, cur_fill)

	if progress > 0.01:
		var inner_color: Color = Color(cur_border.r, cur_border.g, cur_border.b, cur_fill.a * 1.45)
		var inner_pts: PackedVector2Array = _build_sector_points(base_angle, half_arc, radius * progress)
		draw_colored_polygon(inner_pts, inner_color)

	var loop_pts: PackedVector2Array = outer_pts.duplicate()
	loop_pts.append(Vector2.ZERO)
	draw_polyline(loop_pts, cur_border, BORDER_WIDTH, false)


static func _build_sector_points(base_angle: float, half_arc: float, r: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array([Vector2.ZERO])
	var start_a: float = base_angle - half_arc
	var step_a: float = (half_arc * 2.0) / float(ARC_SEGMENTS)
	for i: int in range(ARC_SEGMENTS + 1):
		pts.append(Vector2.from_angle(start_a + step_a * float(i)) * r)
	return pts
