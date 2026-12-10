# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Delayed solar flame pillar strike with expanding ground telegraph and radial AoE impact.
class_name SolarPillar
extends Node2D

signal impacted(pillar: SolarPillar, impact_pos: Vector2)

const MIN_WINDUP: float = 0.25

var _windup_duration: float = 1.0
var _elapsed: float = 0.0
var _impact_radius: float = 30.0
var _damage: float = 14.0
var _knockback: float = 120.0
var _source_boss: Boss = null
var _launched: bool = false
var _has_impacted: bool = false
var _play_sfx: bool = true

@onready var _telegraph: TelegraphCircle = $Telegraph
@onready var _pillar_sprite: AnimatedSprite2D = $PillarSprite
@onready var _ember_particles: CPUParticles2D = $EmberParticles


func _ready() -> void:
	set_process(false)
	_pillar_sprite.animation_finished.connect(_on_pillar_animation_finished)


func launch(
	target_world: Vector2,
	impact_radius: float,
	windup_duration: float,
	impact_damage: float,
	impact_knockback: float,
	source_boss: Boss,
	play_sfx: bool = true,
) -> void:
	global_position = target_world
	_impact_radius = impact_radius
	_windup_duration = maxf(MIN_WINDUP, windup_duration)
	_elapsed = 0.0
	_damage = impact_damage
	_knockback = impact_knockback
	_source_boss = source_boss
	_play_sfx = play_sfx
	_launched = true
	_has_impacted = false

	_pillar_sprite.visible = false
	_pillar_sprite.stop()
	_telegraph.radius = _impact_radius
	_telegraph.start(_windup_duration, minf(0.25, _windup_duration * 0.25))
	set_process(true)


func cancel() -> void:
	set_process(false)
	_telegraph.cancel()
	queue_free()


func _process(delta: float) -> void:
	if not _launched or _has_impacted:
		return
	_elapsed += delta
	if _elapsed >= _windup_duration:
		_trigger_impact()


func _trigger_impact() -> void:
	_has_impacted = true
	set_process(false)
	_telegraph.finish()
	_pillar_sprite.visible = true
	_pillar_sprite.play(&"erupt")
	_ember_particles.restart()
	if _play_sfx:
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


func _on_pillar_animation_finished() -> void:
	if _has_impacted:
		queue_free()
