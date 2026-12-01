# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name ArmoredOrc
extends Enemy

const KNOCKBACK_RESISTANCE: float = 0.75
const BLOCK_COOLDOWN: float = 0.9
const BLOCK_FLASH_COLOR: Color = Color(1.45, 1.55, 1.75, 1.0)

var _is_blocking: bool = false
var _block_cooldown_timer: float = 0.0


func _ready() -> void:
	enemy_id = &"armored_orc"
	knockback_resistance = KNOCKBACK_RESISTANCE
	has_three_melee_anims = true
	melee_vertical_tolerance = 14.0
	super._ready()
	attacked.connect(_on_orc_attacked)


func _physics_process(delta: float) -> void:
	if _block_cooldown_timer > 0.0:
		_block_cooldown_timer = maxf(0.0, _block_cooldown_timer - delta)
	super._physics_process(delta)


func apply_knockback(force: Vector2) -> void:
	super.apply_knockback(force)
	if force.length_squared() >= StatusVfx.KB_MIN_FORCE_SQ and not is_dead and not _is_stunned() and _block_cooldown_timer <= 0.0:
		_block_cooldown_timer = BLOCK_COOLDOWN
		var tween: Tween = create_tween()
		_animated_sprite.modulate = BLOCK_FLASH_COLOR
		tween.tween_property(_animated_sprite, ^"modulate", _base_modulate, 0.12)
		Audio.play_sfx(Audio.Sfx.HIT_IMPACT)
		if combat_state != CombatState.ATTACKING:
			_is_blocking = true
			play(ANIM_BLOCK)


func update_visuals(movement_vector: Vector2) -> void:
	if _is_blocking and animation == ANIM_BLOCK:
		if not is_dead and movement_vector.length_squared() > MIN_MOVEMENT_THRESHOLD_SQUARED:
			if absf(movement_vector.x) > FLIP_THRESHOLD_X:
				flip_h = movement_vector.x < 0.0
		return
	super.update_visuals(movement_vector)


func apply_stun(duration: float) -> void:
	_is_blocking = false
	super.apply_stun(duration)


func deactivate_for_pool() -> void:
	_is_blocking = false
	_block_cooldown_timer = 0.0
	super.deactivate_for_pool()


func reset_for_pool() -> void:
	_is_blocking = false
	_block_cooldown_timer = 0.0
	super.reset_for_pool()


func _check_combat_actions() -> void:
	super._check_combat_actions()
	if combat_state == CombatState.ATTACKING:
		_is_blocking = false


func _on_death() -> void:
	_is_blocking = false
	super._on_death()


func _on_animation_finished() -> void:
	if not is_dead and _is_blocking and animation == ANIM_BLOCK:
		_is_blocking = false
		play(ANIM_IDLE)
		return
	super._on_animation_finished()


func _on_orc_attacked(_hit_target: Hero, _damage_amount: float) -> void:
	if current_action is MeleeAction and (current_action as MeleeAction).current_is_heavy and is_on_screen:
		Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
