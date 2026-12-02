# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name Character
extends CharacterBody2D

signal damaged(amount: float, current_health: float)
signal healed(amount: float, current_health: float)
signal died
signal death_completed
signal projectile_spawn_requested(projectile: Projectile)

enum MovementState {
	IDLE,
	NAVIGATING,
	FALL_BACK,
}

enum CombatState {
	READY,
	ATTACKING,
	COOLDOWN,
}

const FLIP_THRESHOLD_X: float = 0.35
const MIN_MOVEMENT_THRESHOLD_SQUARED: float = 0.04
const RECRUIT_DISTANCE: float = 20.0
const STRIDE_DISTANCE: float = 38.0

const ANIM_IDLE: StringName = &"idle"
const ANIM_RUN: StringName = &"run"
const ANIM_HIT: StringName = &"hit"
const ANIM_DEATH: StringName = &"death"
const ANIM_ATTACK_MELEE1: StringName = &"attack_melee1"
const ANIM_ATTACK_MELEE2: StringName = &"attack_melee2"
const ANIM_ATTACK_MELEE3: StringName = &"attack_melee3"
const ANIM_ATTACK_RANGED1: StringName = &"attack_ranged1"
const ANIM_BLOCK: StringName = &"block"
const ANIM_HEAL: StringName = &"heal"
const ANIM_SUMMON: StringName = &"summon"

const BASE_SPEED: float = 100.0

var max_health: float = 100.0
var speed: float = BASE_SPEED
var can_melee: bool = false
var melee_range: float = 20.0
var can_ranged: bool = false
var ranged_min_range: float = 45.0
var ranged_range: float = 140.0
var can_heal: bool = false
var heal_range: float = 140.0

var health: float = 100.0
var is_dead: bool = false
var is_on_screen: bool = false
var has_footsteps: bool = true
var movement_state: MovementState = MovementState.IDLE
var combat_state: CombatState = CombatState.READY
var combat_actions: Array[CombatAction] = []
var current_action: CombatAction = null

var flip_h: bool:
	get:
		return _animated_sprite.flip_h
	set(value):
		_animated_sprite.flip_h = value

var frame: int:
	get:
		return _animated_sprite.frame
	set(value):
		_animated_sprite.frame = value

var frame_progress: float:
	get:
		return _animated_sprite.frame_progress
	set(value):
		_animated_sprite.frame_progress = value

var animation: StringName:
	get:
		return _animated_sprite.animation

var is_attacking: bool:
	get:
		return combat_state == CombatState.ATTACKING

var sprite_frames: SpriteFrames:
	get:
		return _animated_sprite.sprite_frames
	set(value):
		_animated_sprite.sprite_frames = value

var _base_modulate: Color = Color.WHITE
var _stride_accumulator: float = 0.0

@onready var hurtbox: Hurtbox = $Hurtbox
@onready var _animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var _collision_shape: CollisionShape2D = $CollisionShape2D
@onready var _spawn_point: Marker2D = $SpawnPoint
@onready var _health_bar: HealthBar = $HealthBar
@onready var _notifier: VisibleOnScreenNotifier2D = $VisibleOnScreenNotifier2D


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	health = max_health
	_health_bar.update_health(health, max_health)
	_animated_sprite.animation_finished.connect(_on_animation_finished)
	_notifier.screen_entered.connect(_on_screen_entered)
	_notifier.screen_exited.connect(_on_screen_exited)
	is_on_screen = _notifier.is_on_screen()
	play(ANIM_IDLE)


func play(anim_name: StringName = ANIM_IDLE) -> void:
	if anim_name != ANIM_RUN:
		_animated_sprite.speed_scale = 1.0
	_animated_sprite.play(anim_name)


func get_animation_duration(anim_name: StringName) -> float:
	if not _animated_sprite.sprite_frames.has_animation(anim_name):
		return 0.0
	var anim_speed: float = _animated_sprite.sprite_frames.get_animation_speed(anim_name)
	if anim_speed <= 0.0:
		return 0.0
	var frame_count: int = _animated_sprite.sprite_frames.get_frame_count(anim_name)
	return float(frame_count) / anim_speed


func disable_collisions(immediate: bool = false) -> void:
	if immediate:
		_collision_shape.disabled = true
	else:
		_collision_shape.set_deferred(&"disabled", true)
	hurtbox.set_disabled(true, immediate)


func enable_collisions() -> void:
	_collision_shape.set_deferred(&"disabled", false)
	hurtbox.set_disabled(false)


func get_hurtbox_position() -> Vector2:
	return hurtbox.get_center_global_position()


func get_hurtbox_radius() -> float:
	return hurtbox.radius


func is_touching(other: Character) -> bool:
	return position.distance_squared_to(other.position) <= RECRUIT_DISTANCE * RECRUIT_DISTANCE


func update_visuals(movement_vector: Vector2) -> void:
	if is_dead:
		_stride_accumulator = 0.0
		return
	if movement_vector.length_squared() > MIN_MOVEMENT_THRESHOLD_SQUARED:
		if absf(movement_vector.x) > FLIP_THRESHOLD_X:
			flip_h = movement_vector.x < 0.0
		if combat_state != CombatState.ATTACKING and animation != ANIM_RUN:
			play(ANIM_RUN)
		if animation == ANIM_RUN:
			var sprint_ratio: float = maxf(0.0, (speed - BASE_SPEED) / BASE_SPEED)
			_animated_sprite.speed_scale = 1.0 + sprint_ratio * 1.5
		if has_footsteps:
			_stride_accumulator += movement_vector.length()
			if _stride_accumulator >= STRIDE_DISTANCE:
				_stride_accumulator = 0.0
				_trigger_footstep()
	else:
		if combat_state != CombatState.ATTACKING and animation != ANIM_IDLE:
			play(ANIM_IDLE)
		_animated_sprite.speed_scale = 1.0
		_stride_accumulator = 0.0


func is_visible_on_screen() -> bool:
	return is_on_screen


func _trigger_footstep() -> void:
	if not is_visible_on_screen():
		return
	Audio.play_sfx(Audio.Sfx.FOOTSTEP)


func get_spawn_position() -> Vector2:
	return _spawn_point.global_position


func spawn_projectile(projectile: Projectile) -> void:
	projectile_spawn_requested.emit(projectile)


func heal(amount: float) -> void:
	if is_dead:
		return

	health = minf(max_health, health + amount)
	healed.emit(amount, health)
	_health_bar.update_health(health, max_health)


func take_damage(amount: float, flash_hurt: bool = true) -> void:
	if is_dead:
		return

	health = maxf(0.0, health - amount)
	damaged.emit(amount, health)
	_health_bar.update_health(health, max_health)
	if health <= 0.0:
		is_dead = true
		movement_state = MovementState.IDLE
		combat_state = CombatState.READY
		died.emit()
		_on_death()
	elif flash_hurt:
		_flash_hurt()


func _update_combat_cooldowns(delta: float) -> void:
	for action: CombatAction in combat_actions:
		action.update(delta)

	if combat_state == CombatState.COOLDOWN:
		for action: CombatAction in combat_actions:
			if action.is_ready():
				combat_state = CombatState.READY
				return


func _on_screen_entered() -> void:
	is_on_screen = true
	_on_screen_visibility_changed()


func _on_screen_exited() -> void:
	is_on_screen = false
	_on_screen_visibility_changed()


func _on_screen_visibility_changed() -> void:
	pass


func _on_death() -> void:
	disable_collisions()
	velocity = Vector2.ZERO
	_health_bar.visible = false
	play(ANIM_DEATH)


func _flash_hurt() -> void:
	var tween: Tween = create_tween()
	_animated_sprite.modulate = Color(2.5, 0.4, 0.4)
	tween.tween_property(_animated_sprite, ^"modulate", _base_modulate, 0.08)


func _on_animation_finished() -> void:
	if is_dead:
		death_completed.emit()
		return

	if combat_state == CombatState.ATTACKING:
		combat_state = CombatState.COOLDOWN
		if velocity.length_squared() > MIN_MOVEMENT_THRESHOLD_SQUARED:
			play(ANIM_RUN)
		else:
			play(ANIM_IDLE)
