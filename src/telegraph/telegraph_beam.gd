# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Rotating sweeping laser telegraph and active beam renderer for RightBigEye.
class_name TelegraphBeam
extends Telegraph

const DEFAULT_LENGTH: float = 320.0
const DEFAULT_WIDTH: float = 20.0
const MIN_RAY_LENGTH: float = 16.0
const START_OFFSET: float = 26.0
const BORDER_WIDTH: float = 1.5
const SWEEP_ARROW_WIDTH: float = 2.5
const SWEEP_ARROW_LEN: float = 22.0
const SWEEP_ARROW_HEAD: float = 7.5
const WALL_COLLISION_MASK: int = 1
const SWEEP_ARROW_COLOR: Color = Color(1.0, 0.90, 0.35, 0.95)

const DEFAULT_FILL_COLOR: Color = Color(0.88, 0.14, 0.56, 0.22)
const DEFAULT_BORDER_COLOR: Color = Color(0.98, 0.34, 0.88, 0.85)
const DEFAULT_LOCKED_FILL_COLOR: Color = Color(0.98, 0.16, 0.48, 0.40)
const DEFAULT_LOCKED_BORDER_COLOR: Color = Color(1.0, 0.84, 0.38, 0.96)
const BEAM_OUTER_COLOR: Color = Color(0.92, 0.14, 0.52, 0.42)
const BEAM_MID_COLOR: Color = Color(1.0, 0.22, 0.62, 0.88)
const BEAM_CORE_COLOR: Color = Color(1.0, 0.92, 0.96, 0.98)

static var _ray_query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.new()

var beam_angle: float = 0.0
var beam_width: float = DEFAULT_WIDTH
var max_length: float = DEFAULT_LENGTH
var sweep_dir: float = 1.0
var is_twin: bool = false
var is_firing: bool = false
var progress: float = 0.0
var primary_length: float = DEFAULT_LENGTH
var secondary_length: float = DEFAULT_LENGTH

var _pulse_time: float = 0.0


func configure(start_angle: float, new_max_length: float, new_width: float, new_sweep_dir: float, twin: bool) -> void:
	beam_angle = start_angle
	max_length = maxf(MIN_RAY_LENGTH, new_max_length)
	beam_width = maxf(4.0, new_width)
	sweep_dir = -1.0 if new_sweep_dir < 0.0 else 1.0
	is_twin = twin
	_refresh_ray_lengths()
	queue_redraw()


func start(new_duration: float = -1.0, new_lock_time: float = -1.0) -> void:
	is_firing = false
	z_index = -1
	progress = 0.0
	_pulse_time = 0.0
	_refresh_ray_lengths()
	super.start(new_duration, new_lock_time)


func begin_firing() -> void:
	is_firing = true
	is_locked = true
	z_index = 2
	_pulse_time = 0.0
	_refresh_ray_lengths()
	queue_redraw()


func set_beam_angle(new_angle: float) -> void:
	beam_angle = new_angle
	_refresh_ray_lengths()
	queue_redraw()


func update_telegraph(delta: float) -> void:
	if not is_active:
		return
	if is_firing:
		_pulse_time += delta
		queue_redraw()
		return
	_elapsed += delta
	progress = clampf(_elapsed / maxf(0.01, duration), 0.0, 1.0)
	if not is_locked and _elapsed >= _lock_delay:
		is_locked = true
		telegraph_locked.emit(self)
	queue_redraw()


func cancel() -> void:
	is_firing = false
	z_index = -1
	super.cancel()


func is_point_in_beam(world_pos: Vector2, extra_radius: float = 0.0) -> bool:
	var half_w: float = beam_width * 0.5 + extra_radius
	var dir: Vector2 = Vector2.from_angle(beam_angle)
	var origin: Vector2 = global_position
	var primary_start: Vector2 = origin + dir * minf(START_OFFSET, primary_length)
	var primary_end: Vector2 = origin + dir * primary_length
	var closest_primary: Vector2 = Geometry2D.get_closest_point_to_segment(world_pos, primary_start, primary_end)
	if world_pos.distance_squared_to(closest_primary) <= half_w * half_w:
		return true
	if is_twin:
		var secondary_start: Vector2 = origin - dir * minf(START_OFFSET, secondary_length)
		var secondary_end: Vector2 = origin - dir * secondary_length
		var closest_secondary: Vector2 = Geometry2D.get_closest_point_to_segment(world_pos, secondary_start, secondary_end)
		if world_pos.distance_squared_to(closest_secondary) <= half_w * half_w:
			return true
	return false


func _refresh_ray_lengths() -> void:
	if not is_inside_tree():
		primary_length = max_length
		secondary_length = max_length
		return
	var dir: Vector2 = Vector2.from_angle(beam_angle)
	primary_length = _raycast_length(dir)
	secondary_length = _raycast_length(-dir) if is_twin else max_length


func _raycast_length(dir: Vector2) -> float:
	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	_ray_query.from = global_position
	_ray_query.to = global_position + dir * max_length
	_ray_query.collision_mask = WALL_COLLISION_MASK
	var hit: Dictionary = space_state.intersect_ray(_ray_query)
	if not hit.is_empty():
		var hit_pos: Vector2 = hit[&"position"]
		return clampf(global_position.distance_to(hit_pos), MIN_RAY_LENGTH, max_length)
	return max_length


func _draw() -> void:
	if not is_active:
		return
	var dir: Vector2 = Vector2.from_angle(beam_angle)
	_draw_beam_ray(dir, primary_length)
	if is_twin:
		_draw_beam_ray(-dir, secondary_length)
	if is_firing:
		var muzzle_pulse: float = 1.0 + 0.16 * sin(_pulse_time * 24.0)
		draw_circle(Vector2.ZERO, beam_width * 0.55 * muzzle_pulse, BEAM_MID_COLOR)
		draw_circle(Vector2.ZERO, beam_width * 0.28 * muzzle_pulse, BEAM_CORE_COLOR)


func _draw_beam_ray(dir: Vector2, length: float) -> void:
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	var half_w: float = beam_width * 0.5
	var end_pt: Vector2 = dir * length

	if is_firing:
		var pulse: float = 1.0 + 0.12 * sin(_pulse_time * 26.0)
		var outer_w: float = beam_width * 1.45 * pulse
		var mid_w: float = beam_width * 0.92 * pulse
		var core_w: float = maxf(3.0, beam_width * 0.34 * pulse)
		draw_line(Vector2.ZERO, end_pt, BEAM_OUTER_COLOR, outer_w, false)
		draw_line(Vector2.ZERO, end_pt, BEAM_MID_COLOR, mid_w, false)
		draw_line(Vector2.ZERO, end_pt, BEAM_CORE_COLOR, core_w, false)
		draw_circle(end_pt, half_w * 0.65 * pulse, BEAM_MID_COLOR)
		draw_circle(end_pt, half_w * 0.30 * pulse, BEAM_CORE_COLOR)
		return

	var start_pt: Vector2 = dir * minf(START_OFFSET, length)
	var cur_fill: Color = DEFAULT_LOCKED_FILL_COLOR if is_locked else DEFAULT_FILL_COLOR
	var cur_border: Color = DEFAULT_LOCKED_BORDER_COLOR if is_locked else DEFAULT_BORDER_COLOR
	var outer_pts: PackedVector2Array = PackedVector2Array(
		[
			start_pt - perp * half_w,
			end_pt - perp * half_w,
			end_pt + perp * half_w,
			start_pt + perp * half_w,
		]
	)
	draw_colored_polygon(outer_pts, cur_fill)

	if progress > 0.01:
		var prog_end: Vector2 = start_pt.lerp(end_pt, progress)
		var inner_color: Color = Color(cur_border.r, cur_border.g, cur_border.b, cur_fill.a * 1.45)
		var inner_pts: PackedVector2Array = PackedVector2Array(
			[
				start_pt - perp * half_w,
				prog_end - perp * half_w,
				prog_end + perp * half_w,
				start_pt + perp * half_w,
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

	var arrow_dists: Array[float] = [minf(length * 0.40, 74.0)]
	if length >= 110.0:
		arrow_dists.append(minf(length * 0.72, 148.0))
	var sweep_vec: Vector2 = perp * sweep_dir
	for arrow_dist: float in arrow_dists:
		var arrow_base: Vector2 = dir * arrow_dist
		var arrow_start: Vector2 = arrow_base + sweep_vec * (half_w + 3.0)
		var arrow_tip: Vector2 = arrow_base + sweep_vec * (half_w + SWEEP_ARROW_LEN)
		draw_line(arrow_start, arrow_tip, SWEEP_ARROW_COLOR, SWEEP_ARROW_WIDTH, false)
		draw_line(arrow_tip, arrow_tip - sweep_vec * SWEEP_ARROW_HEAD + dir * SWEEP_ARROW_HEAD, SWEEP_ARROW_COLOR, SWEEP_ARROW_WIDTH, false)
		draw_line(arrow_tip, arrow_tip - sweep_vec * SWEEP_ARROW_HEAD - dir * SWEEP_ARROW_HEAD, SWEEP_ARROW_COLOR, SWEEP_ARROW_WIDTH, false)
