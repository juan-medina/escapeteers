# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name Coin
extends Node2D

const REROLL_COST: int = 2
const CHOOSE_COST: int = 6
const PICKUP_DISTANCE: float = 20.0
const MAGNET_DISTANCE: float = 56.0
const MAGNET_MIN_SPEED: float = 130.0
const MAGNET_MAX_SPEED: float = 280.0
const BASE_SPRITE_Y: float = -2.0
const POP_OFFSET_Y: float = -10.0

@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D


func is_touching(hero: Hero) -> bool:
	return position.distance_squared_to(hero.position) <= PICKUP_DISTANCE * PICKUP_DISTANCE


func play_drop_pop() -> void:
	scale = Vector2(0.35, 0.35)
	_sprite.position.y = BASE_SPRITE_Y + POP_OFFSET_Y
	var tween: Tween = create_tween().set_parallel(true)
	tween.tween_property(self, ^"scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_sprite, ^"position:y", BASE_SPRITE_Y, 0.30).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
