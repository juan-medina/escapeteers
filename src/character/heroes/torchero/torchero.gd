# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name Torchero
extends Hero

const TORCH_FLICKER_SPEED: float = 8.0
const TORCH_FLICKER_AMP: float = 0.06
const BASE_LIGHT_SCALE: float = 1.4
const SCALE_PER_EXTRA_TORCHERO: float = 0.1
const MAX_LIGHT_SCALE: float = 1.8

static var _living_torcheros: Array[Torchero] = []

var _flicker_time: float = 0.0
var _base_light_energy: float = 1.1

@onready var _torch_light: PointLight2D = $PointLight2D


func _ready() -> void:
	super._ready()
	_base_light_energy = _torch_light.energy
	_flicker_time = randf() * TAU
	if not _living_torcheros.has(self):
		_living_torcheros.append(self)
	_sync_squad_lights()


func _exit_tree() -> void:
	_living_torcheros.erase(self)
	_sync_squad_lights()


func _process(delta: float) -> void:
	super._process(delta)
	if not is_dead and _torch_light.enabled:
		_flicker_time += delta
		_torch_light.energy = _base_light_energy + sin(_flicker_time * TORCH_FLICKER_SPEED) * TORCH_FLICKER_AMP


func _on_death() -> void:
	super._on_death()
	_torch_light.enabled = false
	_living_torcheros.erase(self)
	_sync_squad_lights()


static func _sync_squad_lights() -> void:
	for i: int in range(_living_torcheros.size() - 1, -1, -1):
		var t: Torchero = _living_torcheros[i]
		if not is_instance_valid(t) or t.is_dead:
			_living_torcheros.remove_at(i)

	if _living_torcheros.is_empty():
		return

	var bearer: Torchero = _living_torcheros[0]
	for t: Torchero in _living_torcheros:
		if t.is_player:
			bearer = t
			break

	var light_scale: float = minf(MAX_LIGHT_SCALE, BASE_LIGHT_SCALE + float(_living_torcheros.size() - 1) * SCALE_PER_EXTRA_TORCHERO)
	for t: Torchero in _living_torcheros:
		var is_bearer: bool = t == bearer
		t._torch_light.enabled = is_bearer
		if is_bearer:
			t._torch_light.texture_scale = light_scale


func _is_preferred_target(enemy: Enemy) -> bool:
	return not enemy.is_burning()
