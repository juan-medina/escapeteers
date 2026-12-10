# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Fast mounted cavalry vanguard who flanks ranged threats and skewers lined-up foes.
class_name Lancer
extends Hero

const ANIM_CHARGE_RUN: StringName = &"charge_run"


func can_reach_target(target_char: Character) -> bool:
	if not CombatAction.is_valid_target(target_char):
		return false
	for action: CombatAction in combat_actions:
		if target_char is Enemy and action is HealAction:
			continue
		if not (target_char is Enemy) and not (action is HealAction):
			continue
		if action is RangedAction and not action.is_ready():
			continue
		if action.can_reach(self, target_char):
			return true
	return false


func update_visuals(movement_vector: Vector2) -> void:
	super.update_visuals(movement_vector)
	if (
		not is_dead
		and combat_state != CombatState.ATTACKING
		and active_target is Enemy
		and movement_state == MovementState.NAVIGATING
		and movement_vector.length_squared() > MIN_MOVEMENT_THRESHOLD_SQUARED
		and animation != ANIM_CHARGE_RUN
	):
		play(ANIM_CHARGE_RUN)


func _is_preferred_target(enemy: Enemy) -> bool:
	return enemy.can_ranged or enemy.can_summon
