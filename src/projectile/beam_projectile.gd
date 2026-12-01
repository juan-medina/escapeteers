# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name BeamProjectile
extends Projectile

static var _beam_ray_query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.new()

@export var beam_length: float = 100.0


func launch() -> void:
	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	_beam_ray_query.from = global_position
	_beam_ray_query.to = global_position + direction * beam_length
	_beam_ray_query.collision_mask = 1
	var hit: Dictionary = space_state.intersect_ray(_beam_ray_query)
	var actual_length: float = beam_length
	if not hit.is_empty():
		var hit_pos: Vector2 = hit[&"position"]
		actual_length = clampf(global_position.distance_to(hit_pos), 12.0, beam_length)
	var scale_x: float = actual_length / beam_length
	_animated_sprite.scale = Vector2(scale_x, 1.0)
	_collision_shape.position = Vector2(actual_length * 0.5, 0.0)
	_collision_shape.scale = Vector2(scale_x, 1.0)
	super.launch()
	Audio.play_sfx(Audio.Sfx.MAGIC_CAST)


func reset_for_pool() -> void:
	_animated_sprite.scale = Vector2.ONE
	_collision_shape.scale = Vector2.ONE
	_collision_shape.position = Vector2(beam_length * 0.5, 0.0)
	super.reset_for_pool()
