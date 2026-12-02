# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Expanding rectangular lane telegraph with directional chevrons for charge attacks.
class_name TelegraphLane
extends Telegraph

signal telegraph_completed(telegraph: TelegraphLane)

const DEFAULT_LENGTH: float = 180.0
const DEFAULT_WIDTH: float = 44.0
const BORDER_WIDTH: float = 1.5
const CHEVRON_SPACING: float = 34.0
const CHEVRON_HALF_SPAN: float = 7.0
const CHEVRON_BACK_OFFSET: float = 6.0
const DEFAULT_FILL_COLOR: Color = Color(0.95, 0.16, 0.16, 0.22)
const DEFAULT_BORDER_COLOR: Color = Color(1.0, 0.28, 0.24, 0.82)
const DEFAULT_LOCKED_FILL_COLOR: Color = Color(1.0, 0.14, 0.14, 0.42)
const DEFAULT_LOCKED_BORDER_COLOR: Color = Color(1.0, 0.86, 0.32, 0.96)

var lane_length: float = DEFAULT_LENGTH
var lane_width: float = DEFAULT_WIDTH
var direction: Vector2 = Vector2.RIGHT
var fill_color: Color = DEFAULT_FILL_COLOR
var border_color: Color = DEFAULT_BORDER_COLOR
var locked_fill_color: Color = DEFAULT_LOCKED_FILL_COLOR
var locked_border_color: Color = DEFAULT_LOCKED_BORDER_COLOR
var progress: float = 0.0


func configure(dir: Vector2, length: float, width: float) -> void:
	direction = dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT
	lane_length = maxf(1.0, length)
	lane_width = maxf(2.0, width)
	queue_redraw()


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
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	var half_w: float = lane_width * 0.5
	var cur_fill: Color = locked_fill_color if is_locked else fill_color
	var cur_border: Color = locked_border_color if is_locked else border_color

	var end_center: Vector2 = dir * lane_length
	var outer_pts: PackedVector2Array = PackedVector2Array(
		[
			-perp * half_w,
			end_center - perp * half_w,
			end_center + perp * half_w,
			perp * half_w,
		]
	)
	draw_colored_polygon(outer_pts, cur_fill)

	if progress > 0.01:
		var prog_end: Vector2 = dir * (lane_length * progress)
		var inner_color: Color = Color(cur_border.r, cur_border.g, cur_border.b, cur_fill.a * 1.45)
		var inner_pts: PackedVector2Array = PackedVector2Array(
			[
				-perp * half_w,
				prog_end - perp * half_w,
				prog_end + perp * half_w,
				perp * half_w,
			]
		)
		draw_colored_polygon(inner_pts, inner_color)

	var loop_pts: PackedVector2Array = PackedVector2Array(
		[
			outer_pts[0],
			outer_pts[1],
			outer_pts[2],
			outer_pts[3],
			outer_pts[0],
		]
	)
	draw_polyline(loop_pts, cur_border, BORDER_WIDTH, false)

	var chevron_span: float = minf(CHEVRON_HALF_SPAN, half_w * 0.6)
	var dist: float = CHEVRON_SPACING * 0.5
	while dist < lane_length - CHEVRON_BACK_OFFSET:
		var tip: Vector2 = dir * (dist + CHEVRON_BACK_OFFSET * 0.5)
		var base: Vector2 = dir * (dist - CHEVRON_BACK_OFFSET * 0.5)
		draw_line(base - perp * chevron_span, tip, cur_border, BORDER_WIDTH, false)
		draw_line(base + perp * chevron_span, tip, cur_border, BORDER_WIDTH, false)
		dist += CHEVRON_SPACING
