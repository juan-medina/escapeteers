# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Expanding circular ground telegraph for area attacks and artillery strikes.
class_name TelegraphCircle
extends Telegraph

signal telegraph_completed(telegraph: TelegraphCircle)

const DEFAULT_RADIUS: float = 28.0
const RING_WIDTH: float = 1.5
const ARC_SEGMENTS: int = 36
const DEFAULT_FILL_COLOR: Color = Color(1.0, 0.24, 0.16, 0.18)
const DEFAULT_RING_COLOR: Color = Color(1.0, 0.36, 0.22, 0.78)
const DEFAULT_LOCKED_FILL_COLOR: Color = Color(1.0, 0.22, 0.14, 0.36)
const DEFAULT_LOCKED_RING_COLOR: Color = Color(1.0, 0.88, 0.35, 0.95)

var radius: float = DEFAULT_RADIUS
var fill_color: Color = DEFAULT_FILL_COLOR
var ring_color: Color = DEFAULT_RING_COLOR
var locked_fill_color: Color = DEFAULT_LOCKED_FILL_COLOR
var locked_ring_color: Color = DEFAULT_LOCKED_RING_COLOR
var progress: float = 0.0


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
	var cur_ring: Color = locked_ring_color if is_locked else ring_color
	draw_circle(Vector2.ZERO, radius, cur_fill)
	if progress > 0.01:
		var inner_color: Color = Color(cur_ring.r, cur_ring.g, cur_ring.b, cur_fill.a * 1.45)
		draw_circle(Vector2.ZERO, radius * progress, inner_color)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, ARC_SEGMENTS, cur_ring, RING_WIDTH, false)
