# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Crimson crescent wave projectile launched by Starnatz in spreading fans.
class_name CrescentWave
extends Area2D

var _direction: Vector2 = Vector2.RIGHT
var _speed: float = 145.0
var _damage: float = 13.0
var _knockback: float = 130.0
var _lifetime: float = 2.6
var _elapsed: float = 0.0
var _source_boss: Boss = null
var _launched: bool = false
var _hit_heroes: Dictionary[int, bool] = {}

@onready var _trail_particles: CPUParticles2D = $TrailParticles
@onready var _collision_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	monitorable = false
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	set_physics_process(false)


func launch(
	origin_world: Vector2,
	fire_dir: Vector2,
	proj_speed: float,
	proj_damage: float,
	proj_knockback: float,
	max_lifetime: float,
	source_boss: Boss,
) -> void:
	global_position = origin_world
	_direction = fire_dir.normalized() if fire_dir.length_squared() > 0.001 else Vector2.RIGHT
	rotation = _direction.angle()
	_speed = proj_speed
	_damage = proj_damage
	_knockback = proj_knockback
	_lifetime = max_lifetime
	_elapsed = 0.0
	_source_boss = source_boss
	_launched = true
	_hit_heroes.clear()
	_trail_particles.emitting = true
	_collision_shape.set_deferred(&"disabled", false)
	set_deferred(&"monitoring", true)
	set_physics_process(true)


func cancel() -> void:
	set_physics_process(false)
	_collision_shape.set_deferred(&"disabled", true)
	set_deferred(&"monitoring", false)
	queue_free()


func _physics_process(delta: float) -> void:
	if not _launched:
		return
	position += _direction * _speed * delta
	_elapsed += delta
	if _elapsed >= _lifetime:
		queue_free()


func _on_body_entered(_body: Node2D) -> void:
	queue_free()


func _on_area_entered(area: Area2D) -> void:
	if not _launched:
		return
	if area is Hurtbox:
		var hurtbox: Hurtbox = area as Hurtbox
		var hero: Hero = hurtbox.owner_character as Hero
		if hero == null or not CombatAction.is_valid_target(hero):
			return
		var id: int = hero.get_instance_id()
		if _hit_heroes.has(id):
			return
		_hit_heroes[id] = true
		hero.take_damage(_damage)
		if _knockback > 0.0:
			hero.apply_knockback(_direction * _knockback)
		if is_instance_valid(_source_boss) and not _source_boss.is_dead:
			_source_boss.attacked.emit(hero, _damage)
