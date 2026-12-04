# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Wing 4 north-wall sunlit exit doorway that triggers the squad escape march-in sequence on contact.
class_name EscapeExit
extends Node2D

const TRIGGER_HALF_WIDTH: float = 18.0
const TRIGGER_MIN_Y: float = 2.0
const TRIGGER_MAX_Y: float = 24.0
const SHIMMER_SPEED: float = 2.2
const BASE_LIGHT_ENERGY: float = 1.6

var room: Rect2i = Rect2i()

var _time: float = 0.0

@onready var _daylight_light: PointLight2D = $DaylightLight
@onready var _cone_outer: Polygon2D = $LightConeOuter
@onready var _cone_inner: Polygon2D = $LightConeInner


func _process(delta: float) -> void:
	_time += delta
	var wave: float = sin(_time * SHIMMER_SPEED)
	_daylight_light.energy = BASE_LIGHT_ENERGY + wave * 0.08
	_cone_outer.modulate.a = 0.94 + wave * 0.06
	_cone_inner.modulate.a = 0.94 - wave * 0.06


func is_leader_entering(world_pos: Vector2) -> bool:
	var d: Vector2 = world_pos - global_position
	return absf(d.x) <= TRIGGER_HALF_WIDTH and d.y >= TRIGGER_MIN_Y and d.y <= TRIGGER_MAX_Y


func get_entry_world_position() -> Vector2:
	return global_position + Vector2(0.0, 2.0)
