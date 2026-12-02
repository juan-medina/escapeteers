# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name LightManager
extends Node2D

const MAX_ENABLED_LIGHTS: int = 16
const CULL_HALF_WIDTH: float = 500.0
const CULL_HALF_HEIGHT: float = 360.0
const FLICKER_SPEED: float = 8.0
const JITTER_SPEED: float = 14.0

var _all_lights: Array[TorchLight] = []
var _chunk_lights: Dictionary[Vector2i, Array] = {}
var _cell_lights: Dictionary[Vector2i, TorchLight] = {}
var _enabled_lights: Array[TorchLight] = []
var _enabled_set: Dictionary[TorchLight, bool] = {}
var _next_enabled_set: Dictionary[TorchLight, bool] = {}
var _candidates: Array[TorchLight] = []
var _light_pool: Array[TorchLight] = []

var _focus_pos: Vector2 = Vector2.ZERO
var _time: float = 0.0
var _jitter: float = 0.0
var _target_jitter: float = 0.0
var _jitter_timer: float = 0.0
var _run_seed: int = 0


func setup(run_seed: int) -> void:
	clear()
	_run_seed = run_seed


func set_focus(pos: Vector2) -> void:
	_focus_pos = pos


func add_light(chunk_coord: Vector2i, cell_pos: Vector2i, world_pos: Vector2) -> TorchLight:
	if _cell_lights.has(cell_pos):
		return _cell_lights[cell_pos]

	var torch: TorchLight
	if not _light_pool.is_empty():
		torch = _light_pool.pop_back()
	else:
		torch = TorchLight.new()
		add_child(torch)

	var phase_hash: int = hash([_run_seed, cell_pos.x, cell_pos.y])
	var phase: float = float(absi(phase_hash) % 6283) / 1000.0
	torch.reset(world_pos, cell_pos, phase)

	if not _chunk_lights.has(chunk_coord):
		_chunk_lights[chunk_coord] = []
	_chunk_lights[chunk_coord].append(torch)
	_cell_lights[cell_pos] = torch
	_all_lights.append(torch)
	return torch


func has_light(cell_pos: Vector2i) -> bool:
	return _cell_lights.has(cell_pos)


func set_light_blinking(cell_pos: Vector2i, blinking: bool) -> void:
	var torch: TorchLight = _cell_lights.get(cell_pos, null)
	if torch != null and is_instance_valid(torch):
		torch.is_blinking = blinking


func remove_light_at(cell_pos: Vector2i) -> void:
	var torch: TorchLight = _cell_lights.get(cell_pos, null)
	if torch == null:
		return
	var chunk_coord: Vector2i = MapStreamer.cell_to_chunk(cell_pos)
	if _chunk_lights.has(chunk_coord):
		_chunk_lights[chunk_coord].erase(torch)
	_release_light(torch)


func get_lights_in_rect(rect: Rect2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell_pos: Vector2i in _cell_lights:
		if rect.has_point(cell_pos):
			cells.append(cell_pos)
	return cells


func remove_chunk_lights(chunk_coord: Vector2i) -> void:
	if not _chunk_lights.has(chunk_coord):
		return

	var lights: Array = _chunk_lights[chunk_coord]
	for torch_var: Variant in lights:
		@warning_ignore("unsafe_cast")
		var torch: TorchLight = torch_var as TorchLight
		if torch != null and is_instance_valid(torch):
			_release_light(torch)

	_chunk_lights.erase(chunk_coord)


func clear() -> void:
	for torch: TorchLight in _all_lights:
		if is_instance_valid(torch):
			torch.deactivate()
			_light_pool.append(torch)
	_all_lights.clear()
	_chunk_lights.clear()
	_cell_lights.clear()
	_enabled_lights.clear()
	_enabled_set.clear()
	_next_enabled_set.clear()
	_candidates.clear()


func _process(delta: float) -> void:
	_time += delta
	_jitter_timer -= delta
	if _jitter_timer <= 0.0:
		_jitter_timer = randf_range(0.05, 0.12)
		_target_jitter = randf_range(-0.08, 0.08)
	_jitter = lerpf(_jitter, _target_jitter, delta * JITTER_SPEED)

	_update_culling_and_flicker()


func _release_light(torch: TorchLight) -> void:
	_cell_lights.erase(torch.cell_pos)
	_enabled_set.erase(torch)
	var enabled_idx: int = _enabled_lights.find(torch)
	if enabled_idx != -1:
		_enabled_lights.remove_at(enabled_idx)
	var all_idx: int = _all_lights.find(torch)
	if all_idx != -1:
		_all_lights.remove_at(all_idx)
	torch.deactivate()
	_light_pool.append(torch)


func _update_culling_and_flicker() -> void:
	_candidates.clear()
	var focus_x: float = _focus_pos.x
	var focus_y: float = _focus_pos.y
	for torch: TorchLight in _all_lights:
		var dx: float = torch.position.x - focus_x
		if absf(dx) > CULL_HALF_WIDTH:
			continue
		var dy: float = torch.position.y - focus_y
		if absf(dy) > CULL_HALF_HEIGHT:
			continue
		torch.current_dist_sq = dx * dx + dy * dy
		_candidates.append(torch)

	if _candidates.size() > MAX_ENABLED_LIGHTS:
		_candidates.sort_custom(_compare_candidate_distance)

	_next_enabled_set.clear()
	var limit: int = mini(_candidates.size(), MAX_ENABLED_LIGHTS)
	for i: int in range(limit):
		var torch: TorchLight = _candidates[i]
		_next_enabled_set[torch] = true
		if not _enabled_set.has(torch):
			torch.enabled = true
		var wave: float = sin(_time * FLICKER_SPEED + torch.phase_offset) * 0.04
		torch.apply_flicker(wave, _jitter, _time)

	for old_torch: TorchLight in _enabled_lights:
		if not _next_enabled_set.has(old_torch):
			old_torch.enabled = false

	_enabled_lights.clear()
	for torch: TorchLight in _next_enabled_set:
		_enabled_lights.append(torch)
	var prev_set: Dictionary[TorchLight, bool] = _enabled_set
	_enabled_set = _next_enabled_set
	_next_enabled_set = prev_set


static func _compare_candidate_distance(a: TorchLight, b: TorchLight) -> bool:
	return a.current_dist_sq < b.current_dist_sq
