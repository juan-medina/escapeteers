# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name SpikePlanner
extends RefCounted

const CORRIDOR_MIN_SPIKE_LEN: int = 8
const CORRIDOR_END_MARGIN: int = 3
const CORRIDOR_SPIKE_INTERVAL: int = 16
const CORRIDOR_MAX_PATCHES: int = 5
const RANGED_EVENT_MAX_ROOM_DIM: int = 30


static func plan_spike_traps(plan: WorldPlan) -> void:
	plan_special_event_rooms(plan)
	plan_hazards(plan)


static func plan_special_event_rooms(plan: WorldPlan) -> void:
	_plan_special_event_rooms(plan)


static func plan_hazards(plan: WorldPlan) -> void:
	for room: Rect2i in plan.rooms:
		if not plan.is_event_room(room):
			_plan_room_spike_traps(plan, room)
	_plan_corridor_spike_traps(plan)


static func plan_companion_spawns(plan: WorldPlan) -> void:
	plan._room_companion_spawns.clear()
	for sector_idx: int in range(WorldPlan.SECTOR_ESCAPEE_QUOTAS.size()):
		var eligible: Array[Rect2i] = []
		for room: Rect2i in plan.rooms:
			if plan._room_sectors.get(room, 0) == sector_idx and not plan.is_event_room(room):
				eligible.append(room)
		if eligible.is_empty():
			continue

		for i: int in range(eligible.size() - 1, 0, -1):
			var swap_idx: int = plan._rng.randi_range(0, i)
			var tmp: Rect2i = eligible[i]
			eligible[i] = eligible[swap_idx]
			eligible[swap_idx] = tmp
		for i: int in range(1, eligible.size()):
			var cur: Rect2i = eligible[i]
			var cur_d: int = plan.get_room_depth(cur)
			var j: int = i - 1
			while j >= 0 and plan.get_room_depth(eligible[j]) < cur_d:
				eligible[j + 1] = eligible[j]
				j -= 1
			eligible[j + 1] = cur

		var quota: int = WorldPlan.SECTOR_ESCAPEE_QUOTAS[sector_idx]
		var counts: Dictionary[Rect2i, int] = {}
		if eligible.size() <= quota:
			for room: Rect2i in eligible:
				counts[room] = 1
			var remaining: int = quota - eligible.size()
			for cap: int in [2, 3, 4]:
				if remaining <= 0:
					break
				for room: Rect2i in eligible:
					if remaining <= 0:
						break
					if counts[room] < cap:
						counts[room] += 1
						remaining -= 1
		else:
			for i: int in range(mini(quota, eligible.size())):
				counts[eligible[i]] = 1

		for room: Rect2i in eligible:
			var count: int = counts.get(room, 0)
			if count > 0:
				plan._room_companion_spawns[room] = _pick_companion_spawn_cells(plan, room, count)


static func get_total_escapee_count(plan: WorldPlan) -> int:
	var total: int = WorldPlan.STARTER_ESCAPEE_COUNT
	for room: Rect2i in plan.rooms:
		total += plan.get_companion_spawns_for_room(room).size()
	return total


static func _pick_companion_spawn_cells(plan: WorldPlan, room: Rect2i, count: int) -> Array[Vector2i]:
	var center: Vector2i = room.get_center()
	var offsets: Array[Vector2i] = [
		Vector2i.ZERO,
		Vector2i(-2, 0),
		Vector2i(2, 0),
		Vector2i(0, 2),
		Vector2i(0, -2),
		Vector2i(-2, 2),
		Vector2i(2, 2),
		Vector2i(-2, -2),
		Vector2i(2, -2),
		Vector2i(-3, 0),
		Vector2i(3, 0),
		Vector2i(0, 3),
		Vector2i(0, -3),
		Vector2i(-3, 2),
		Vector2i(3, 2),
		Vector2i(-3, -2),
		Vector2i(3, -2),
		Vector2i(-4, 0),
		Vector2i(4, 0),
	]
	var chosen: Array[Vector2i] = []
	for off: Vector2i in offsets:
		if chosen.size() >= count:
			break
		var cand: Vector2i = center + off
		if _is_valid_companion_cell(plan, room, cand, chosen, true):
			chosen.append(cand)

	if chosen.size() < count:
		var inner: Rect2i = room.grow(-2)
		for y: int in range(inner.position.y, inner.end.y):
			for x: int in range(inner.position.x, inner.end.x):
				if chosen.size() >= count:
					break
				var cand: Vector2i = Vector2i(x, y)
				if _is_valid_companion_cell(plan, room, cand, chosen, true):
					chosen.append(cand)
			if chosen.size() >= count:
				break

	if chosen.size() < count:
		var inner_relaxed: Rect2i = room.grow(-1)
		for y: int in range(inner_relaxed.position.y, inner_relaxed.end.y):
			for x: int in range(inner_relaxed.position.x, inner_relaxed.end.x):
				if chosen.size() >= count:
					break
				var cand: Vector2i = Vector2i(x, y)
				if _is_valid_companion_cell(plan, room, cand, chosen, false):
					chosen.append(cand)
			if chosen.size() >= count:
				break

	return chosen


static func _is_valid_companion_cell(
	plan: WorldPlan,
	room: Rect2i,
	cand: Vector2i,
	chosen: Array[Vector2i],
	respect_no_prop: bool,
) -> bool:
	var base_ok: bool = (
		room.has_point(cand)
		and plan.is_floor(cand)
		and plan.is_floor(cand + Vector2i(0, -1))
		and not plan.door_cell_codes.has(cand)
		and not plan.shortcut_blocker_cells.has(cand)
		and not plan.lever_cells.has(cand)
	)
	if not base_ok:
		return false
	if respect_no_prop and plan.no_prop_cells.has(cand):
		return false
	if plan._is_near_pillar(cand, 1) or plan.is_candle_post_base(cand) or plan.is_candle_post_top(cand):
		return false
	for gate: SectorGatePlanner.SectorGate in plan.sector_gates:
		if gate.has_key and gate.key_room == room and cand.distance_squared_to(gate.key_cell) < 4:
			return false
	for existing: Vector2i in chosen:
		if cand.distance_squared_to(existing) < 4:
			return false
	return true


static func _plan_special_event_rooms(plan: WorldPlan) -> void:
	var sector_candidates: Dictionary[int, Array] = _collect_shuffled_event_candidates(plan, 16)
	var event_order: Array[WorldPlan.RoomEventType] = [
		WorldPlan.RoomEventType.CLOSING_SPIKES,
		WorldPlan.RoomEventType.WAVE_AMBUSH,
		WorldPlan.RoomEventType.CURSED_OBELISKS,
		WorldPlan.RoomEventType.RUNE_PLATES,
	]
	for i: int in range(event_order.size() - 1, 0, -1):
		var swap_idx: int = plan._rng.randi_range(0, i)
		var tmp: WorldPlan.RoomEventType = event_order[i]
		event_order[i] = event_order[swap_idx]
		event_order[swap_idx] = tmp

	for sector_idx: int in range(5):
		if not sector_candidates.has(sector_idx):
			continue
		var candidates: Array = sector_candidates[sector_idx]
		var used_types: Dictionary[WorldPlan.RoomEventType, bool] = {}
		var placed: int = 0
		for slot: int in range(2):
			var start_idx: int = (sector_idx * 2 + slot) % event_order.size()
			for step: int in range(event_order.size()):
				var ev_type: WorldPlan.RoomEventType = event_order[(start_idx + step) % event_order.size()]
				if used_types.has(ev_type):
					continue
				if _try_place_event_type_in_sector(plan, candidates, ev_type):
					used_types[ev_type] = true
					placed += 1
					break
			if placed >= 2:
				break


static func _try_place_event_type_in_sector(plan: WorldPlan, candidates: Array, event_type: WorldPlan.RoomEventType) -> bool:
	for r_var: Variant in candidates:
		var room: Rect2i = r_var
		if plan.is_event_room(room) or _has_event_neighbor(plan, room):
			continue
		if _try_place_event_room(plan, room, event_type):
			return true
	return false


static func _try_place_event_room(plan: WorldPlan, room: Rect2i, event_type: WorldPlan.RoomEventType) -> bool:
	match event_type:
		WorldPlan.RoomEventType.CLOSING_SPIKES:
			if not ClosingSpikeHazard.can_fit_room(room):
				return false
			var arch: WorldPlan.RoomArchetype = plan.get_room_archetype(room)
			if arch == WorldPlan.RoomArchetype.ARCHER_GARRISON or arch == WorldPlan.RoomArchetype.NECRO_CRYPT:
				if room.size.x > RANGED_EVENT_MAX_ROOM_DIM or room.size.y > RANGED_EVENT_MAX_ROOM_DIM:
					return false
			var hazard: ClosingSpikeHazard = ClosingSpikeHazard.build_for_room(plan, room)
			if hazard.rings.size() < 2 or hazard.cell_to_ring.is_empty():
				return false
			plan.room_event_types[room] = WorldPlan.RoomEventType.CLOSING_SPIKES
			plan.closing_spike_hazards[room] = hazard
			plan.no_prop_cells[hazard.bait_cell] = true
			for cell: Vector2i in hazard.cell_to_ring:
				plan.event_spike_cell_rooms[cell] = room
				plan.spike_tile_sets[cell] = plan.get_cell_tile_set(cell)
			return true
		WorldPlan.RoomEventType.WAVE_AMBUSH:
			if not WaveAmbush.can_fit_room(room):
				return false
			var ambush: WaveAmbush = WaveAmbush.build_for_room(plan, room)
			if ambush.exits.is_empty():
				return false
			plan.room_event_types[room] = WorldPlan.RoomEventType.WAVE_AMBUSH
			plan.wave_ambushes[room] = ambush
			plan.no_prop_cells[ambush.bait_cell] = true
			plan.no_prop_cells[ambush.bait_cell + Vector2i(1, 0)] = true
			return true
		WorldPlan.RoomEventType.CURSED_OBELISKS:
			if not ObeliskEncounter.can_fit_room(room):
				return false
			var ob_enc: ObeliskEncounter = ObeliskEncounter.build_for_room(plan, room)
			if ob_enc.obelisk_cells.size() != 4:
				return false
			plan.room_event_types[room] = WorldPlan.RoomEventType.CURSED_OBELISKS
			plan.obelisk_encounters[room] = ob_enc
			plan.no_prop_cells[ob_enc.bait_cell] = true
			for cell: Vector2i in ob_enc.obelisk_cells:
				plan.no_prop_cells[cell] = true
			return true
		WorldPlan.RoomEventType.RUNE_PLATES:
			if not RunePlateEncounter.can_fit_room(room):
				return false
			var rune_enc: RunePlateEncounter = RunePlateEncounter.build_for_room(plan, room)
			if rune_enc.plate_cells.size() != RunePlateEncounter.PLATE_COUNT:
				return false
			plan.room_event_types[room] = WorldPlan.RoomEventType.RUNE_PLATES
			plan.rune_encounters[room] = rune_enc
			plan.no_prop_cells[rune_enc.bait_cell] = true
			for cell: Vector2i in rune_enc.plate_cells:
				for dy: int in range(-1, 2):
					for dx: int in range(-1, 2):
						plan.no_prop_cells[cell + Vector2i(dx, dy)] = true
			return true
		_:
			return false


static func _has_event_neighbor(plan: WorldPlan, room: Rect2i) -> bool:
	if not plan._room_neighbors.has(room):
		return false
	for n_var: Variant in plan._room_neighbors[room]:
		if n_var is Rect2i:
			var n_room: Rect2i = n_var
			if plan.is_event_room(n_room):
				return true
	return false


static func _collect_shuffled_event_candidates(plan: WorldPlan, min_dim: int) -> Dictionary[int, Array]:
	var excluded: Dictionary[Rect2i, bool] = {plan.hero_room: true}
	if plan.escape_exit_room.size != Vector2i.ZERO:
		excluded[plan.escape_exit_room] = true
	for gate: SectorGatePlanner.SectorGate in plan.sector_gates:
		excluded[gate.gate_room] = true
		excluded[gate.key_room] = true

	var sector_candidates: Dictionary[int, Array] = {}
	for room: Rect2i in plan.rooms:
		if excluded.has(room) or plan.is_event_room(room) or plan.get_room_depth(room) < 2:
			continue
		var sector_idx: int = plan._room_sectors.get(room, 0)
		if sector_idx >= 5:
			continue
		var shape: WorldPlan.RoomShape = plan._room_shapes.get(room, WorldPlan.RoomShape.RECTANGLE)
		if shape != WorldPlan.RoomShape.RECTANGLE and shape != WorldPlan.RoomShape.CUT_CORNERS:
			continue
		if room.size.x < min_dim or room.size.y < min_dim:
			continue
		if not sector_candidates.has(sector_idx):
			sector_candidates[sector_idx] = []
		sector_candidates[sector_idx].append(room)

	for sector_idx: int in sector_candidates:
		var list: Array = sector_candidates[sector_idx]
		for i: int in range(list.size() - 1, 0, -1):
			var swap_idx: int = plan._rng.randi_range(0, i)
			var tmp: Rect2i = list[i]
			list[i] = list[swap_idx]
			list[swap_idx] = tmp
	return sector_candidates


static func _plan_room_spike_traps(plan: WorldPlan, room: Rect2i) -> void:
	var depth: int = plan.get_room_depth(room)
	if depth <= 0:
		return

	var chance: float = 0.80 if depth >= 4 else (0.60 if depth >= 2 else 0.35)
	var max_patches: int = plan._rng.randi_range(2, 3) if depth >= 4 else (plan._rng.randi_range(1, 2) if depth >= 2 else 1)
	if plan._rng.randf() > chance:
		return

	var margin: int = 4
	var min_x: int = room.position.x + margin
	var max_x: int = room.end.x - margin - 1
	var min_y: int = room.position.y + margin
	var max_y: int = room.end.y - margin - 1
	if min_x >= max_x or min_y >= max_y:
		return

	var center: Vector2i = room.get_center()
	var qx1: int = int(lerpf(float(min_x), float(center.x), 0.45))
	var qx2: int = int(lerpf(float(max_x), float(center.x), 0.45))
	var qy1: int = int(lerpf(float(min_y), float(center.y), 0.45))
	var qy2: int = int(lerpf(float(max_y), float(center.y), 0.45))
	var anchors: Array[Vector2i] = [Vector2i(qx1, qy1), Vector2i(qx2, qy1), Vector2i(qx1, qy2), Vector2i(qx2, qy2)]
	for i: int in range(anchors.size() - 1, 0, -1):
		var swap_idx: int = plan._rng.randi_range(0, i)
		var tmp: Vector2i = anchors[i]
		anchors[i] = anchors[swap_idx]
		anchors[swap_idx] = tmp

	var placed: int = 0
	for base_anchor: Vector2i in anchors:
		if placed >= max_patches:
			break
		var anchor: Vector2i = base_anchor + Vector2i(plan._rng.randi_range(-1, 1), plan._rng.randi_range(-1, 1))
		if _try_place_spike_patch(plan, anchor, _pick_room_spike_pattern(plan, depth), room):
			placed += 1


static func _pick_room_spike_pattern(plan: WorldPlan, depth: int) -> Array[Vector2i]:
	var roll: float = plan._rng.randf()
	var offsets: Array[Vector2i] = []
	if (depth <= 1 and roll < 0.65) or (depth > 1 and (roll < 0.30 or roll >= 0.80)):
		var size: int = 2 if (depth <= 1 or (depth == 2 and roll < 0.30)) else 3
		var start: int = -int(float(size) * 0.5)
		for dy: int in range(size):
			for dx: int in range(size):
				offsets.append(Vector2i(start + dx, start + dy))
		return offsets
	if depth <= 1 or roll < 0.60:
		var arm: int = 1 if depth <= 1 else 2
		offsets.append(Vector2i.ZERO)
		for d: int in range(1, arm + 1):
			offsets.append(Vector2i(d, 0))
			offsets.append(Vector2i(-d, 0))
			offsets.append(Vector2i(0, d))
			offsets.append(Vector2i(0, -d))
		return offsets
	var sx: int = -1 if plan._rng.randf() < 0.5 else 1
	return [Vector2i(-sx, -1), Vector2i(0, -1), Vector2i(0, 0), Vector2i(sx, 0), Vector2i(sx, 1), Vector2i(2 * sx, 1)]


static func _plan_corridor_spike_traps(plan: WorldPlan) -> void:
	for seg: Dictionary in plan._corridor_segments:
		var is_horiz: bool = seg[&"is_horizontal"]
		var fixed_c: int = seg[&"fixed"]
		var half_w: int = seg[&"half_width"]
		var is_shortcut: bool = seg.get(&"is_shortcut", false)

		var run: Vector2i = RoomLayout.get_usable_corridor_run(plan, seg)
		var best_start: int = run.x
		var best_len: int = run.y
		if best_len < CORRIDOR_MIN_SPIKE_LEN:
			continue

		var usable_start: int = best_start + CORRIDOR_END_MARGIN
		var usable_end: int = best_start + best_len - 1 - CORRIDOR_END_MARGIN
		if usable_start > usable_end:
			continue

		var mid_c: int = best_start + floori(float(best_len) * 0.5)
		var mid_cell: Vector2i = Vector2i(mid_c, fixed_c) if is_horiz else Vector2i(fixed_c, mid_c)
		var approx_depth: int = _get_cell_depth(plan, mid_cell)
		var chance: float = 0.45 if is_shortcut else (0.30 if approx_depth <= 1 else (0.45 if approx_depth <= 3 else 0.60))
		if not is_shortcut and best_len >= 24:
			chance = minf(0.85, chance + 0.20)
		if plan._rng.randf() > chance:
			continue

		var patch_count: int = 1
		if not is_shortcut and best_len >= 18:
			patch_count = clampi(floori(float(best_len) / float(CORRIDOR_SPIKE_INTERVAL)) + 1, 1, CORRIDOR_MAX_PATCHES)

		var side_first: int = -1 if plan._rng.randf() < 0.5 else 1
		for i: int in range(patch_count):
			var t: float = float(i + 1) / float(patch_count + 1)
			var along_c: int = clampi(
				roundi(lerpf(float(usable_start), float(usable_end), t)) + plan._rng.randi_range(-1, 1),
				usable_start,
				usable_end,
			)
			var side: int = side_first if (i % 2) == 0 else -side_first
			var patch_len: int = 2 if (is_shortcut or patch_count > 1) else 3
			_place_corridor_half_block(plan, is_horiz, along_c, fixed_c, half_w, side, patch_len)


static func _place_corridor_half_block(
	plan: WorldPlan,
	is_horiz: bool,
	along_center: int,
	fixed_c: int,
	half_w: int,
	side: int,
	length: int,
) -> void:
	var cells: Array[Vector2i] = []
	var start_along: int = along_center - int(float(length) * 0.5)
	if half_w <= 1:
		if is_horiz:
			var y_row: int = fixed_c if side < 0 else (fixed_c + 1)
			for dx: int in range(length):
				cells.append(Vector2i(start_along + dx, y_row))
		else:
			var x_col: int = fixed_c if side < 0 else (fixed_c + 1)
			for dy: int in range(length):
				cells.append(Vector2i(x_col, start_along + dy))
	elif is_horiz:
		var y_base: int = (fixed_c - half_w + 1) if side < 0 else (fixed_c + half_w - 1)
		for dx: int in range(length):
			for dy: int in range(2):
				cells.append(Vector2i(start_along + dx, y_base + dy))
	else:
		var x_base: int = (fixed_c - half_w) if side < 0 else (fixed_c + half_w - 1)
		for dy: int in range(length):
			for dx: int in range(2):
				cells.append(Vector2i(x_base + dx, start_along + dy))

	for cell: Vector2i in cells:
		if plan.hero_room.grow(4).has_point(cell) or plan.get_room_at(cell) != Rect2i():
			return
		if plan.no_prop_cells.has(cell):
			return
		if half_w > 1 and WorldPlan._intersects_any_point(cell, plan.protected_neck_rects):
			return
		if not plan.is_floor(cell) or not plan.is_floor(cell + Vector2i(0, -1)) or plan.has_candle_post_near(cell, 6):
			return
		if WorldPlan._has_cell_near(cell, plan._spike_cells, 9):
			return

	plan._commit_spike_cells(cells)


static func _try_place_spike_patch(plan: WorldPlan, anchor: Vector2i, offsets: Array[Vector2i], room: Rect2i) -> bool:
	var cells: Array[Vector2i] = []
	var center: Vector2i = room.get_center()
	var recruits: Array = plan.get_companion_spawns_for_room(room)
	var inner_rect: Rect2i = room.grow(-3)

	for offset: Vector2i in offsets:
		var cell: Vector2i = anchor + offset
		if not inner_rect.has_point(cell) or not plan.is_floor(cell) or not plan.is_floor(cell + Vector2i(0, -1)):
			return false
		if plan.no_prop_cells.has(cell):
			return false
		if cell.distance_squared_to(center) < 25 or plan.has_candle_post_near(cell, 6) or WorldPlan._has_cell_near(cell, plan._spike_cells, 25):
			return false
		for r_var: Variant in recruits:
			if r_var is Vector2i:
				var r_cell: Vector2i = r_var
				if cell.distance_squared_to(r_cell) < 25:
					return false
		cells.append(cell)

	plan._commit_spike_cells(cells)
	return true


static func _get_cell_depth(plan: WorldPlan, cell: Vector2i) -> int:
	var room: Rect2i = plan.get_room_at(cell)
	if room.size != Vector2i.ZERO:
		return plan.get_room_depth(room)
	var best_room: Rect2i = plan.hero_room
	var best_dist_sq: int = WorldPlan._dist_sq_to_rect(cell, plan.hero_room)
	for idx: int in plan._room_grid.get_candidate_ids_for_rect(Rect2i(cell - Vector2i(32, 32), Vector2i(64, 64))):
		if idx >= 0 and idx < plan.rooms.size():
			var d_sq: int = WorldPlan._dist_sq_to_rect(cell, plan.rooms[idx])
			if d_sq < best_dist_sq:
				best_dist_sq = d_sq
				best_room = plan.rooms[idx]
	return maxi(1, plan.get_room_depth(best_room))
