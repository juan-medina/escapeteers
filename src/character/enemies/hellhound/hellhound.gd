# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name Hellhound
extends Enemy

const HEALER_WEIGHT: float = 0.08
const RANGED_WEIGHT: float = 0.22
const FLANK_MIN_DIST: float = 40.0
const FLANK_MAX_DIST: float = 160.0
const FLANK_OFFSET_MIN: float = 24.0
const FLANK_OFFSET_MAX: float = 56.0

var _flank_sign: float = 1.0


func _ready() -> void:
	enemy_id = &"hellhound"
	_flank_sign = -1.0 if randf() < 0.5 else 1.0
	super._ready()


func reset_for_pool() -> void:
	_flank_sign = -1.0 if randf() < 0.5 else 1.0
	super.reset_for_pool()


func get_effective_target_dist_sq(hero_candidate: Hero) -> float:
	if hero_candidate.hero_data != null and hero_candidate.hero_data.id == &"knight":
		return super.get_effective_target_dist_sq(hero_candidate)
	var dist_sq: float = global_position.distance_squared_to(hero_candidate.global_position)
	match hero_candidate.hero_data.role:
		HeroData.Role.HEALER:
			return dist_sq * HEALER_WEIGHT
		HeroData.Role.RANGED:
			return dist_sq * RANGED_WEIGHT
		_:
			return dist_sq


func _get_chase_goal(_delta: float) -> Vector2:
	var base_goal: Vector2 = super._get_chase_goal(_delta)
	var to_target: Vector2 = base_goal - global_position
	var dist: float = to_target.length()
	if dist < FLANK_MIN_DIST or dist > FLANK_MAX_DIST or map == null:
		return base_goal
	var dir: Vector2 = to_target / dist
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	var flank_offset: float = clampf(dist * 0.55, FLANK_OFFSET_MIN, FLANK_OFFSET_MAX)
	var cand: Vector2 = base_goal + perp * (_flank_sign * flank_offset)
	if not map.is_cell_walkable(map.local_to_map(cand)):
		_flank_sign = -_flank_sign
		cand = base_goal + perp * (_flank_sign * flank_offset)
		if not map.is_cell_walkable(map.local_to_map(cand)):
			return base_goal
	if stay_in_home_room and home_room != Rect2i():
		return _clamp_to_home_room(cand)
	return cand
