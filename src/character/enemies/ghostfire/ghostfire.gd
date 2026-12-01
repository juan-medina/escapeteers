# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name Ghostfire
extends Enemy

const GHOSTFIRE_BEAM_SCENE: PackedScene = preload("res://projectile/ghostfire_beam/ghostfire_beam.tscn")
const KITE_DISTANCE: float = 55.0
const BEAM_TELEGRAPH_COLOR: Color = Color(1.0, 0.55, 0.25, 0.45)
const BEAM_TELEGRAPH_LOCKED_COLOR: Color = Color(1.0, 0.28, 0.12, 0.95)
const BEAM_TELEGRAPH_LOCK_TIME: float = 0.30


func _ready() -> void:
	enemy_id = &"ghostfire"
	is_flying = true
	kite_distance = KITE_DISTANCE
	ranged_projectile_scene = GHOSTFIRE_BEAM_SCENE
	telegraph_color = BEAM_TELEGRAPH_COLOR
	telegraph_locked_color = BEAM_TELEGRAPH_LOCKED_COLOR
	telegraph_lock_time = BEAM_TELEGRAPH_LOCK_TIME
	super._ready()
