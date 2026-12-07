# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name Necromancer
extends Enemy

const KITE_DISTANCE: float = 95.0
const SUMMON_FRAME: int = 6
const SUMMON_RADIUS_MIN: float = 22.0
const SUMMON_RADIUS_MAX: float = 48.0

var _summoned_this_cast: bool = false


func _ready() -> void:
	enemy_id = &"necromancer"
	kite_distance = KITE_DISTANCE
	super._ready()
	_animated_sprite.frame_changed.connect(_on_frame_changed)


func reset_for_pool() -> void:
	_summoned_this_cast = false
	super.reset_for_pool()


func _check_combat_actions() -> void:
	var prev_state: CombatState = combat_state
	super._check_combat_actions()
	if prev_state != CombatState.ATTACKING and combat_state == CombatState.ATTACKING:
		_summoned_this_cast = false


func _on_frame_changed() -> void:
	if is_dead or combat_state != CombatState.ATTACKING or _summoned_this_cast:
		return
	if animation == ANIM_SUMMON and frame == SUMMON_FRAME:
		_summoned_this_cast = true
		_emit_summons()


func _on_animation_finished() -> void:
	if not is_dead and current_action is SummonAction and not _summoned_this_cast:
		_summoned_this_cast = true
		_emit_summons()
	super._on_animation_finished()


func _emit_summons() -> void:
	Audio.play_sfx(Audio.Sfx.NECRO_SUMMON)
	var base_angle: float = randf() * TAU
	var count: int = maxi(1, summon_count)
	var step_angle: float = TAU / float(count)
	var restrict_to_room: bool = (
		home_room != Rect2i()
		and (_is_in_active_event_room() or map.barriers.get_locked_room() == home_room or home_room.has_point(map.local_to_map(global_position)))
	)
	for i: int in range(count):
		var angle: float = base_angle + float(i) * step_angle + randf_range(-0.35, 0.35)
		var dist: float = randf_range(SUMMON_RADIUS_MIN, SUMMON_RADIUS_MAX)
		var raw_pos: Vector2 = global_position + Vector2.from_angle(angle) * dist
		var candidate_pos: Vector2 = (
			map.clamp_to_walkable(raw_pos, home_room, 1, global_position) if restrict_to_room else map.clamp_to_walkable(raw_pos)
		)
		minion_summon_requested.emit(candidate_pos, home_room, level)
