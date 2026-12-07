# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Per-frame out-of-bounds leader detector and report aggregator for headless Autoplay runs.
class_name AutoplayOob
extends RefCounted

const ROOM_SHAPE_NAMES: Dictionary[int, StringName] = {
	WorldPlan.RoomShape.RECTANGLE: &"RECTANGLE",
	WorldPlan.RoomShape.CUT_CORNERS: &"CUT_CORNERS",
	WorldPlan.RoomShape.PILLARED: &"PILLARED",
	WorldPlan.RoomShape.CROSS: &"CROSS",
	WorldPlan.RoomShape.L_SHAPE: &"L_SHAPE",
	WorldPlan.RoomShape.T_SHAPE: &"T_SHAPE",
}
const HERO_FEET_OFFSET: Vector2 = Vector2(0.0, 3.0)
const MAX_OOB_SAMPLES_PER_RUN: int = 25

var _events: int = 0
var _frames: int = 0
var _active_kind: StringName = &""
var _active_enemy_oob: Dictionary[int, bool] = {}
var _samples: Array[Dictionary] = []


func reset() -> void:
	_events = 0
	_frames = 0
	_active_kind = &""
	_active_enemy_oob.clear()
	_samples.clear()


func update(game: Game, map: Map, sim_time: float, seed_val: int, active_room: Rect2i) -> void:
	if game._run_tracker.has_escaped:
		return
	var leader: Hero = game._character
	if not is_instance_valid(leader) or leader.is_dead:
		return
	var locked_room: Rect2i = map.barriers.get_locked_room()
	var feet_pos: Vector2 = leader.global_position + HERO_FEET_OFFSET
	var cell: Vector2i = map.local_to_map(feet_pos)
	var kind: StringName = &""
	if not map.plan.is_floor(cell):
		kind = &"void"
	elif locked_room != Rect2i() and not locked_room.has_point(cell):
		kind = &"outside_locked_room"
	else:
		var chunk: Vector2i = map.streamer.get_chunk_coord(cell)
		if map.streamer.is_chunk_loaded(chunk) and not map._walkable_cells.get(cell, false):
			kind = &"unwalkable_cell"

	if kind == &"":
		_active_kind = &""
	else:
		_frames += 1
		if kind != _active_kind:
			_active_kind = kind
			_events += 1
			var hero_id: String = String(leader.hero_data.id) if leader.hero_data != null else "unknown"
			_record_incident(hero_id, leader.global_position, cell, kind, locked_room, map, sim_time, seed_val, active_room)

	if locked_room == Rect2i():
		_active_enemy_oob.clear()
		return

	var current_enemy_oob: Dictionary[int, bool] = {}
	var any_enemy_oob: bool = false
	for enemy: Enemy in game._enemies:
		if not is_instance_valid(enemy) or enemy.is_dead or enemy.home_room != locked_room:
			continue
		var e_cell: Vector2i = map.local_to_map(enemy.global_position)
		if locked_room.has_point(e_cell) and map.plan.is_floor(e_cell):
			continue
		any_enemy_oob = true
		var eid: int = enemy.get_instance_id()
		current_enemy_oob[eid] = true
		if not _active_enemy_oob.has(eid):
			_events += 1
			var enemy_label: String = "enemy:%s" % String(enemy.enemy_id)
			_record_incident(
				enemy_label,
				enemy.global_position,
				e_cell,
				&"enemy_outside_locked_room",
				locked_room,
				map,
				sim_time,
				seed_val,
				locked_room,
			)
	if any_enemy_oob and kind == &"":
		_frames += 1
	_active_enemy_oob = current_enemy_oob


func write_summary(summary: Dictionary) -> void:
	summary[&"oob_events"] = _events
	summary[&"oob_frames"] = _frames
	summary[&"oob_samples"] = _samples.duplicate()


func _record_incident(
	subject_label: String,
	world_pos: Vector2,
	cell: Vector2i,
	kind: StringName,
	locked_room: Rect2i,
	map: Map,
	sim_time: float,
	seed_val: int,
	active_room: Rect2i,
) -> void:
	var ctx_room: Rect2i = locked_room if locked_room != Rect2i() else map.plan.get_room_at(cell)
	if ctx_room == Rect2i():
		ctx_room = active_room
	var room_type: String = "CORRIDOR"
	var boss_id: String = ""
	var room_shape: String = "NONE"
	if ctx_room != Rect2i():
		var ev_type: WorldPlan.RoomEventType = map.plan.room_event_types.get(ctx_room, WorldPlan.RoomEventType.NONE)
		room_type = String(AutoplayBalance.EVENT_TYPE_NAMES[ev_type]) if AutoplayBalance.EVENT_TYPE_NAMES.has(ev_type) else "ROOM"
		if map.plan.boss_encounters.has(ctx_room):
			var enc: BossEncounter = map.plan.boss_encounters[ctx_room]
			boss_id = String(enc.boss_id) if enc != null else ""
		var shape_enum: WorldPlan.RoomShape = map.plan._room_shapes.get(ctx_room, WorldPlan.RoomShape.RECTANGLE)
		room_shape = String(ROOM_SHAPE_NAMES.get(shape_enum, &"RECTANGLE"))
	var locked: bool = locked_room != Rect2i()
	if _samples.size() < MAX_OOB_SAMPLES_PER_RUN:
		(
			_samples
			. append(
				{
					&"seed": seed_val,
					&"time": snappedf(sim_time, 0.01),
					&"kind": String(kind),
					&"hero": subject_label,
					&"cell": [cell.x, cell.y],
					&"pos": [snappedf(world_pos.x, 0.1), snappedf(world_pos.y, 0.1)],
					&"room_type": room_type,
					&"boss_id": boss_id,
					&"room_shape": room_shape,
					&"locked": locked,
				}
			)
		)
	var log_args: Array = [
		seed_val,
		sim_time,
		subject_label,
		String(kind),
		cell.x,
		cell.y,
		world_pos.x,
		world_pos.y,
		room_type,
		boss_id,
		room_shape,
		str(locked),
	]
	print(&"[Autoplay OOB] seed=%d t=%.2fs actor(%s) kind=%s cell=(%d,%d) pos=(%.1f,%.1f) ctx=%s boss=%s shape=%s locked=%s" % log_args)


static func aggregate(runs: Array[Dictionary]) -> Dictionary:
	var runs_with_oob: int = 0
	var total_events: int = 0
	var total_frames: int = 0
	var by_kind: Dictionary[String, int] = {}
	var samples: Array[Dictionary] = []

	for run: Dictionary in runs:
		var ev_count: int = run.get(&"oob_events", 0)
		var fr_count: int = run.get(&"oob_frames", 0)
		if ev_count > 0:
			runs_with_oob += 1
		total_events += ev_count
		total_frames += fr_count
		var run_samples: Array = run.get(&"oob_samples", [])
		for s_var: Variant in run_samples:
			var s: Dictionary = s_var
			var k: String = s.get(&"kind", "unknown")
			var prev_k: int = by_kind.get(k, 0)
			by_kind[k] = prev_k + 1
			if samples.size() < 20:
				samples.append(s)

	return {
		&"runs_with_oob": runs_with_oob,
		&"total_events": total_events,
		&"total_frames": total_frames,
		&"by_kind": by_kind,
		&"samples": samples,
	}


static func print_summary(oob: Dictionary) -> void:
	var by_kind: Dictionary = oob.get(&"by_kind", {})
	var kind_parts: Array[String] = []
	for k: String in by_kind:
		kind_parts.append("%s=%d" % [k, by_kind[k]])
	var kinds_str: String = ", ".join(kind_parts) if not kind_parts.is_empty() else "none"
	var summary_args: Array = [
		oob.get(&"runs_with_oob", 0),
		oob.get(&"total_events", 0),
		oob.get(&"total_frames", 0),
		kinds_str,
	]
	print(&"Out-Of-Bounds Check (Leader & Locked Events): runs=%d events=%d frames=%d kinds=%s" % summary_args)
	var samples: Array = oob.get(&"samples", [])
	var max_print: int = mini(samples.size(), 10)
	for i: int in range(max_print):
		var s: Dictionary = samples[i]
		var cell_arr: Array = s.get(&"cell", [0, 0])
		var sample_args: Array = [
			s.get(&"seed", 0),
			s.get(&"time", 0.0),
			s.get(&"hero", ""),
			s.get(&"kind", ""),
			cell_arr[0],
			cell_arr[1],
			s.get(&"room_type", ""),
			s.get(&"boss_id", ""),
			s.get(&"room_shape", ""),
		]
		print(&"  [OOB Sample] seed=%d t=%.2fs leader(%s) kind=%s cell=(%d,%d) ctx=%s boss=%s shape=%s" % sample_args)
