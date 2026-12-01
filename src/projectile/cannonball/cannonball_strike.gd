# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Parabolic artillery projectile with ground telegraph circle and radial AoE impact.
class_name CannonballStrike
extends Node2D

signal impacted(strike: CannonballStrike, impact_pos: Vector2)

const MIN_ARC_HEIGHT: float = 56.0
const MAX_ARC_HEIGHT: float = 128.0
const ARC_HEIGHT_RATIO: float = 0.45
const SPIN_SPEED: float = 9.0
const CLEANUP_DELAY: float = 0.45

var _start_local: Vector2 = Vector2.ZERO
var _arc_height: float = MIN_ARC_HEIGHT
var _flight_duration: float = 1.2
var _elapsed: float = 0.0
var _impact_radius: float = 28.0
var _damage: float = 16.0
var _knockback: float = 145.0
var _source_boss: Boss = null
var _launched: bool = false
var _has_impacted: bool = false

@onready var _telegraph: TelegraphCircle = $Telegraph
@onready var _shadow: Polygon2D = $Shadow
@onready var _ball_sprite: Sprite2D = $BallSprite
@onready var _explosion_particles: CPUParticles2D = $ExplosionParticles


func _ready() -> void:
	set_process(false)


func launch(
	origin_world: Vector2,
	target_world: Vector2,
	impact_radius: float,
	flight_duration: float,
	impact_damage: float,
	impact_knockback: float,
	source_boss: Boss,
) -> void:
	global_position = target_world
	_start_local = to_local(origin_world)
	_arc_height = clampf(_start_local.length() * ARC_HEIGHT_RATIO, MIN_ARC_HEIGHT, MAX_ARC_HEIGHT)
	_flight_duration = maxf(0.25, flight_duration)
	_elapsed = 0.0
	_impact_radius = impact_radius
	_damage = impact_damage
	_knockback = impact_knockback
	_source_boss = source_boss
	_launched = true
	_has_impacted = false

	_ball_sprite.position = _start_local
	_ball_sprite.scale = Vector2.ONE
	_ball_sprite.visible = true
	_shadow.scale = Vector2(0.35, 0.35)
	_shadow.visible = true

	_telegraph.radius = _impact_radius
	_telegraph.start(_flight_duration, minf(0.25, _flight_duration * 0.25))
	set_process(true)


func cancel() -> void:
	set_process(false)
	_telegraph.cancel()
	queue_free()


func _process(delta: float) -> void:
	if not _launched or _has_impacted:
		return
	_elapsed += delta
	var t: float = clampf(_elapsed / _flight_duration, 0.0, 1.0)
	var arc_y: float = sin(t * PI) * _arc_height
	_ball_sprite.position = _start_local.lerp(Vector2.ZERO, t) + Vector2(0.0, -arc_y)
	_ball_sprite.rotation += SPIN_SPEED * delta
	var scale_boost: float = 1.0 + sin(t * PI) * 0.35
	_ball_sprite.scale = Vector2(scale_boost, scale_boost)
	var shadow_scale: float = lerpf(0.35, 1.0, t)
	_shadow.scale = Vector2(shadow_scale, shadow_scale)

	if t >= 1.0:
		_trigger_impact()


func _trigger_impact() -> void:
	_has_impacted = true
	set_process(false)
	_ball_sprite.visible = false
	_shadow.visible = false
	_telegraph.finish()
	_explosion_particles.restart()
	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)

	for hero: Hero in Hero.active_heroes.duplicate():
		if not CombatAction.is_valid_target(hero):
			continue
		var hero_pos: Vector2 = hero.get_hurtbox_position()
		var hit_range: float = _impact_radius + hero.get_hurtbox_radius()
		if global_position.distance_squared_to(hero_pos) <= hit_range * hit_range:
			hero.take_damage(_damage)
			if _knockback > 0.0:
				var push_dir: Vector2 = (hero.global_position - global_position).normalized()
				if push_dir.length_squared() < 0.01:
					push_dir = Vector2.RIGHT
				hero.apply_knockback(push_dir * _knockback)
			if is_instance_valid(_source_boss) and not _source_boss.is_dead:
				_source_boss.attacked.emit(hero, _damage)

	impacted.emit(self, global_position)
	get_tree().create_timer(CLEANUP_DELAY).timeout.connect(queue_free)
