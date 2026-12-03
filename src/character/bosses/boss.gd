# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Base class for scaled-up wing Boss Lair encounters with shared CC caps, awakening, and HUD hooks.
class_name Boss
extends Enemy

signal boss_awakened(boss: Boss)
signal boss_health_changed(current_hp: float, max_hp: float)
@warning_ignore("unused_signal")
signal boss_action_announced(message: String, color: Color)
@warning_ignore("unused_signal")
signal boss_shake_requested(strength: float, duration: float)
signal boss_enraged(stage: int)

const WAKE_TRIGGER_RADIUS: float = 112.0
const BOSS_KNOCKBACK_RESISTANCE: float = 0.92
const STUN_DURATION_MULT: float = 0.35
const STUN_IMMUNITY_COOLDOWN: float = 4.5
const MIN_SLOW_MULTIPLIER: float = 0.72
const PHASE_TWO_THRESHOLD: float = 0.50
const ENRAGE_TIME_STAGE1: float = 60.0
const ENRAGE_TIME_STAGE2: float = 90.0
const ENRAGE_DAMAGE_MULT_STAGE1: float = 1.40
const ENRAGE_DAMAGE_MULT_STAGE2: float = 2.20
const ENRAGE_COOLDOWN_MULT_STAGE1: float = 0.75
const ENRAGE_COOLDOWN_MULT_STAGE2: float = 0.55
const ENRAGE_SPEED_MULT_STAGE1: float = 1.20
const ENRAGE_SPEED_MULT_STAGE2: float = 1.35
const ENRAGED_MODULATE: Color = Color(1.25, 0.78, 0.72, 1.0)
const BERSERK_MODULATE: Color = Color(1.45, 0.52, 0.45, 1.0)
const ENRAGED_COLOR: Color = Color(1.0, 0.32, 0.22, 1.0)
const BERSERK_COLOR: Color = Color(1.0, 0.14, 0.14, 1.0)

var boss_id: StringName = &""
var boss_data: BossData = null
var boss_scale: float = 2.5
var boss_hurtbox_radius: float = 22.0
var boss_hurtbox_offset: Vector2 = Vector2(0.0, 2.0)
var is_awakened: bool = false
var is_phase_two: bool = false
var projectiles_container: Node2D = null
var enrage_stage: int = 0
var enrage_damage_mult: float = 1.0
var enrage_cooldown_mult: float = 1.0
var enrage_speed_mult: float = 1.0

var _stun_immunity_timer: float = 0.0
var _enrage_elapsed: float = 0.0


func _ready() -> void:
	enemy_id = &""
	super._ready()
	enemy_id = boss_id
	knockback_resistance = BOSS_KNOCKBACK_RESISTANCE
	stay_in_home_room = true

	if boss_id != &"":
		var data: BossData = BossData.get_boss(boss_id)
		if data != null:
			data.apply_to_boss(self, level)

	_animated_sprite.scale = Vector2(boss_scale, boss_scale)
	hurtbox.setup(self, boss_hurtbox_radius, boss_hurtbox_offset, 128)
	_health_bar.visible = false

	var scale_ratio: float = boss_scale / 2.5
	_status_vfx.head_y = -24.0 * scale_ratio
	_status_vfx.feet_y = 12.0 * scale_ratio
	_set_sleeping(false, true)


func _exit_tree() -> void:
	_cleanup_boss_effects()
	super._exit_tree()


func set_level(new_level: int, _is_patrol: bool = false) -> void:
	level = new_level
	is_patrol_respawn = false
	if boss_id != &"":
		var data: BossData = BossData.get_boss(boss_id)
		if data != null:
			data.apply_to_boss(self, level)
	_health_bar.visible = false
	boss_health_changed.emit(health, max_health)


func sync_screen_state(camera_pos: Vector2) -> void:
	var diff: Vector2 = (global_position - camera_pos).abs()
	var prev_on_screen: bool = is_on_screen
	if is_on_screen:
		is_on_screen = diff.x <= SLEEP_HALF_EXTENT.x and diff.y <= SLEEP_HALF_EXTENT.y
	else:
		is_on_screen = diff.x <= WAKE_HALF_EXTENT.x and diff.y <= WAKE_HALF_EXTENT.y
	if is_on_screen != prev_on_screen:
		_status_vfx.set_on_screen(is_on_screen)


func set_target_candidate(hero_candidate: Hero, force: bool = false) -> void:
	if not is_awakened:
		return
	if not CombatAction.is_valid_target(hero_candidate) or target == hero_candidate:
		return
	if CombatAction.is_valid_target(target):
		if force:
			return
		var candidate_eff_sq: float = get_effective_target_dist_sq(hero_candidate)
		var current_eff_sq: float = get_effective_target_dist_sq(target)
		if candidate_eff_sq >= current_eff_sq * 0.85:
			return
	target = hero_candidate
	_navigator.reset()


func awaken(initial_target: Hero) -> void:
	if is_awakened or is_dead:
		return
	is_awakened = true
	enrage_stage = 0
	enrage_damage_mult = 1.0
	enrage_cooldown_mult = 1.0
	enrage_speed_mult = 1.0
	_enrage_elapsed = 0.0
	Codex.discover(Codex.Category.BOSSES, boss_id)
	_set_sleeping(false)
	target = initial_target if CombatAction.is_valid_target(initial_target) else _find_nearest_active_hero()
	current_state = State.CHASE
	_on_boss_awakened()
	boss_awakened.emit(self)
	boss_health_changed.emit(health, max_health)


func take_damage(amount: float, flash_hurt: bool = true) -> void:
	if is_dead or not visible:
		return
	if not is_awakened:
		awaken(_find_nearest_active_hero())
	super.take_damage(amount, flash_hurt)
	_health_bar.visible = false
	boss_health_changed.emit(health, max_health)
	if not is_dead and not is_phase_two and health <= max_health * PHASE_TWO_THRESHOLD:
		is_phase_two = true
		_enter_phase_two()


func apply_stun(duration: float) -> void:
	if not is_awakened or _stun_immunity_timer > 0.0 or _is_uninterruptible():
		return
	var scaled_duration: float = duration * STUN_DURATION_MULT
	if scaled_duration <= 0.0:
		return
	_stun_immunity_timer = STUN_IMMUNITY_COOLDOWN
	super.apply_stun(scaled_duration)
	_on_boss_stunned()


func apply_slow(factor: float, duration: float) -> void:
	super.apply_slow(maxf(factor, MIN_SLOW_MULTIPLIER), duration)


func is_engaged() -> bool:
	return is_awakened and not is_dead and visible


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	if _stun_immunity_timer > 0.0:
		_stun_immunity_timer = maxf(0.0, _stun_immunity_timer - delta)
	if _knockback_velocity.length_squared() > 1.0:
		_knockback_velocity = _knockback_velocity.move_toward(Vector2.ZERO, KNOCKBACK_DECAY * delta)
	if _update_statuses(delta):
		return
	if not is_awakened:
		velocity = Vector2.ZERO
		update_visuals(Vector2.ZERO)
		return
	_update_enrage(delta)
	if _is_stunned():
		velocity = _knockback_velocity
		move_and_slide()
		_enforce_home_room_bounds()
		return
	_process_boss_ai(delta)


func get_enraged_damage(base_damage: float) -> float:
	return base_damage * enrage_damage_mult


func get_enraged_speed() -> float:
	return speed * _slow_multiplier * enrage_speed_mult


func _update_enrage(delta: float) -> void:
	if enrage_stage >= 2:
		return
	_enrage_elapsed += delta
	if enrage_stage < 1 and _enrage_elapsed >= ENRAGE_TIME_STAGE1:
		_enter_enrage_stage(1)
	elif enrage_stage < 2 and _enrage_elapsed >= ENRAGE_TIME_STAGE2:
		_enter_enrage_stage(2)


func _enter_enrage_stage(stage: int) -> void:
	enrage_stage = stage
	if stage >= 2:
		enrage_damage_mult = ENRAGE_DAMAGE_MULT_STAGE2
		enrage_cooldown_mult = ENRAGE_COOLDOWN_MULT_STAGE2
		enrage_speed_mult = ENRAGE_SPEED_MULT_STAGE2
	else:
		enrage_damage_mult = ENRAGE_DAMAGE_MULT_STAGE1
		enrage_cooldown_mult = ENRAGE_COOLDOWN_MULT_STAGE1
		enrage_speed_mult = ENRAGE_SPEED_MULT_STAGE1
	_update_status_visuals()
	_animated_sprite.modulate = Color(2.0, 0.65, 0.55, 1.0)
	var tween: Tween = create_tween()
	tween.tween_property(_animated_sprite, ^"modulate", _base_modulate, 0.30)
	var bname: String = boss_data.name if boss_data != null else String(boss_id)
	boss_shake_requested.emit(4.5 if stage == 1 else 6.0, 0.30)
	if stage >= 2:
		boss_action_announced.emit("%s goes BERSERK! Kill it fast!" % bname, BERSERK_COLOR)
	else:
		boss_action_announced.emit("%s is ENRAGED! Attacks speed up!" % bname, ENRAGED_COLOR)
	boss_enraged.emit(stage)


func _update_status_visuals() -> void:
	super._update_status_visuals()
	if enrage_stage > 0 and not is_damage_immune and not is_slowed():
		var enrage_mod: Color = BERSERK_MODULATE if enrage_stage >= 2 else ENRAGED_MODULATE
		_base_modulate = enrage_mod
		_animated_sprite.modulate = enrage_mod


func _on_death() -> void:
	_cleanup_boss_effects()
	super._on_death()


func _setup_actions() -> void:
	pass


func _on_boss_awakened() -> void:
	pass


func _enter_phase_two() -> void:
	pass


func _is_uninterruptible() -> bool:
	return false


func _process_boss_ai(_delta: float) -> void:
	pass


func _cleanup_boss_effects() -> void:
	pass


func _on_boss_stunned() -> void:
	pass
