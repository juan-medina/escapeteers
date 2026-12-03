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
signal boss_enraged(stacks: int)
@warning_ignore("unused_signal")
signal boss_split_requested(parent_boss: Boss, children_specs: Array[Dictionary])

const WAKE_TRIGGER_RADIUS: float = 112.0
const BOSS_KNOCKBACK_RESISTANCE: float = 0.92
const STUN_DURATION_MULT: float = 0.35
const STUN_IMMUNITY_COOLDOWN: float = 4.5
const MIN_SLOW_MULTIPLIER: float = 0.72
const ENRAGE_HP_THRESHOLD: float = 0.50
const ENRAGE_STACK_INTERVAL: float = 8.0
const ENRAGE_DAMAGE_PER_STACK: float = 0.38
const ENRAGE_COOLDOWN_REDUCTION_PER_STACK: float = 0.12
const ENRAGE_MIN_COOLDOWN_MULT: float = 0.45
const ENRAGE_SPEED_PER_STACK: float = 0.08
const ENRAGE_MAX_SPEED_MULT: float = 1.50
const ENRAGED_MODULATE: Color = Color(1.25, 0.78, 0.72, 1.0)
const MAX_ENRAGED_MODULATE: Color = Color(1.60, 0.42, 0.38, 1.0)
const ENRAGED_COLOR: Color = Color(1.0, 0.42, 0.22, 1.0)
const HIGH_ENRAGED_COLOR: Color = Color(1.0, 0.14, 0.14, 1.0)

var boss_id: StringName = &""
var boss_data: BossData = null
var boss_scale: float = 2.5
var boss_hurtbox_radius: float = 22.0
var boss_hurtbox_offset: Vector2 = Vector2(0.0, 2.0)
var is_awakened: bool = false
var is_enraged: bool = false
var projectiles_container: Node2D = null
var enrage_stacks: int = 0
var enrage_damage_mult: float = 1.0
var enrage_cooldown_mult: float = 1.0
var enrage_speed_mult: float = 1.0
var uses_shared_enrage: bool = false
var show_individual_health_bar: bool = false

var _stun_immunity_timer: float = 0.0
var _enrage_stack_timer: float = 0.0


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
	_health_bar.visible = show_individual_health_bar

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
	_health_bar.visible = show_individual_health_bar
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
	is_enraged = false
	enrage_stacks = 0
	enrage_damage_mult = 1.0
	enrage_cooldown_mult = 1.0
	enrage_speed_mult = 1.0
	_enrage_stack_timer = 0.0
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
	_health_bar.visible = show_individual_health_bar and not is_dead
	boss_health_changed.emit(health, max_health)
	if not uses_shared_enrage and not is_dead and not is_enraged and health <= max_health * ENRAGE_HP_THRESHOLD:
		_trigger_enrage()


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


func get_encounter_max_hp() -> float:
	return max_health


func get_unborn_hp() -> float:
	return 0.0


func get_boss_bar_current_hp() -> float:
	return health + get_unborn_hp()


func configure_split(_boss_level: int, _spec: Dictionary) -> void:
	pass


func awaken_split(_initial_target: Hero, _current_enrage_stacks: int) -> void:
	pass


func sync_shared_enrage(stacks: int, flash_visual: bool = true) -> void:
	var was_enraged: bool = is_enraged
	is_enraged = stacks > 0
	enrage_stacks = stacks
	enrage_damage_mult = 1.0 + float(enrage_stacks) * ENRAGE_DAMAGE_PER_STACK
	enrage_cooldown_mult = maxf(ENRAGE_MIN_COOLDOWN_MULT, 1.0 - float(enrage_stacks) * ENRAGE_COOLDOWN_REDUCTION_PER_STACK)
	enrage_speed_mult = minf(ENRAGE_MAX_SPEED_MULT, 1.0 + float(enrage_stacks) * ENRAGE_SPEED_PER_STACK)
	_update_status_visuals()
	if flash_visual:
		_animated_sprite.modulate = Color(2.0, 0.65, 0.55, 1.0)
		var tween: Tween = create_tween()
		tween.tween_property(_animated_sprite, ^"modulate", _base_modulate, 0.28)
	if not was_enraged and is_enraged:
		_on_boss_enraged()


func _update_enrage(delta: float) -> void:
	if not is_enraged or uses_shared_enrage:
		return
	_enrage_stack_timer += delta
	while _enrage_stack_timer >= ENRAGE_STACK_INTERVAL:
		_enrage_stack_timer -= ENRAGE_STACK_INTERVAL
		_add_enrage_stack()


func _trigger_enrage() -> void:
	is_enraged = true
	_enrage_stack_timer = 0.0
	_add_enrage_stack()
	_on_boss_enraged()


func _add_enrage_stack() -> void:
	enrage_stacks += 1
	enrage_damage_mult = 1.0 + float(enrage_stacks) * ENRAGE_DAMAGE_PER_STACK
	enrage_cooldown_mult = maxf(ENRAGE_MIN_COOLDOWN_MULT, 1.0 - float(enrage_stacks) * ENRAGE_COOLDOWN_REDUCTION_PER_STACK)
	enrage_speed_mult = minf(ENRAGE_MAX_SPEED_MULT, 1.0 + float(enrage_stacks) * ENRAGE_SPEED_PER_STACK)
	_update_status_visuals()
	_animated_sprite.modulate = Color(2.0, 0.65, 0.55, 1.0)
	var tween: Tween = create_tween()
	tween.tween_property(_animated_sprite, ^"modulate", _base_modulate, 0.28)
	var bname: String = boss_data.name if boss_data != null else String(boss_id)
	boss_shake_requested.emit(4.5 if enrage_stacks == 1 else 5.5, 0.28)
	if enrage_stacks == 1:
		boss_action_announced.emit("%s ENRAGES! Damage escalates over time!" % bname, ENRAGED_COLOR)
	else:
		var msg: String = "%s grows fiercer! (ENRAGED x%d)" % [bname, enrage_stacks]
		boss_action_announced.emit(msg, HIGH_ENRAGED_COLOR if enrage_stacks >= 3 else ENRAGED_COLOR)
	boss_enraged.emit(enrage_stacks)


func _update_status_visuals() -> void:
	super._update_status_visuals()
	if is_enraged and not is_damage_immune and not is_slowed():
		var t: float = clampf(float(enrage_stacks - 1) / 3.0, 0.0, 1.0)
		var enrage_mod: Color = ENRAGED_MODULATE.lerp(MAX_ENRAGED_MODULATE, t)
		_base_modulate = enrage_mod
		_animated_sprite.modulate = enrage_mod


func _on_death() -> void:
	_cleanup_boss_effects()
	super._on_death()


func _setup_actions() -> void:
	pass


func _on_boss_awakened() -> void:
	pass


func _on_boss_enraged() -> void:
	pass


func _is_uninterruptible() -> bool:
	return false


func _process_boss_ai(_delta: float) -> void:
	pass


func _cleanup_boss_effects() -> void:
	pass


func _on_boss_stunned() -> void:
	pass
