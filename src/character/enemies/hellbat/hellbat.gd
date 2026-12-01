# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name Hellbat
extends Enemy

const WEAVE_SPEED: float = 5.5
const WEAVE_AMPLITUDE: float = 18.0
const WEAVE_MIN_DIST: float = 34.0

var _weave_phase: float = 0.0


func _ready() -> void:
	enemy_id = &"hellbat"
	is_flying = true
	_weave_phase = randf() * TAU
	super._ready()


func reset_for_pool() -> void:
	_weave_phase = randf() * TAU
	super.reset_for_pool()


func _get_chase_goal(delta: float) -> Vector2:
	var base_goal: Vector2 = super._get_chase_goal(delta)
	_weave_phase += delta * WEAVE_SPEED
	var to_target: Vector2 = base_goal - global_position
	var dist: float = to_target.length()
	if dist <= WEAVE_MIN_DIST or map == null:
		return base_goal
	var dir: Vector2 = to_target / dist
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	var cand: Vector2 = base_goal + perp * (sin(_weave_phase) * WEAVE_AMPLITUDE)
	if not map.is_cell_walkable(map.local_to_map(cand)):
		return base_goal
	if stay_in_home_room and home_room != Rect2i():
		return _clamp_to_home_room(cand)
	return cand
