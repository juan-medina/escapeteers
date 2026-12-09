# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Plans optional Boss Lairs (1 per wing) off the main key route and tracks encounter state.
class_name BossEncounter
extends RefCounted

const WING_COUNT: int = 4
const NO_PROP_CENTER_RADIUS: int = 3
const MIN_PREFERRED_AXIS_TILES: int = 24
const MIN_COMFORTABLE_EXIT_TILES: float = 12.0
const SPAWN_EXIT_OFFSET_TILES: int = 4
const SPAWN_WALL_MARGIN_TILES: int = 6

var room: Rect2i = Rect2i()
var wing_index: int = 1
var depth: int = 1
var boss_id: StringName = &""
var spawn_cell: Vector2i = Vector2i.ZERO
var exits: Array[WaveAmbush.ExitOpening] = []
var is_triggered: bool = false
var is_cleared: bool = false


static func plan_wing_boss_lairs(plan: WorldPlan) -> void:
	var pool: Array[StringName] = BossData.get_pool_ids()
	if pool.is_empty():
		return

	for i: int in range(pool.size() - 1, 0, -1):
		var swap_idx: int = plan._rng.randi_range(0, i)
		var tmp: StringName = pool[i]
		pool[i] = pool[swap_idx]
		pool[swap_idx] = tmp

	var gate_rooms: Dictionary[Rect2i, bool] = {}
	var shortcut_rooms: Dictionary[Rect2i, bool] = {}
	var shortcut_edges: Dictionary[Rect2i, Array] = {}
	for gate: SectorGatePlanner.SectorGate in plan.sector_gates:
		gate_rooms[gate.gate_room] = true
	for sc: ShortcutTunnelPlanner.LocalShortcut in plan.local_shortcuts:
		shortcut_rooms[sc.room_near] = true
		shortcut_rooms[sc.room_far] = true
		_add_edge(shortcut_edges, sc.room_near, sc.room_far)

	var wing_count: int = mini(WING_COUNT, plan.sector_gates.size())
	for wing_idx: int in range(1, wing_count + 1):
		var chosen_room: Rect2i = _pick_wing_lair_room(plan, wing_idx, gate_rooms, shortcut_rooms, shortcut_edges)
		if chosen_room.size == Vector2i.ZERO:
			continue

		if plan._room_pillars.has(chosen_room):
			for p_var: Variant in plan._room_pillars[chosen_room]:
				if p_var is Rect2i:
					var p: Rect2i = p_var
					plan._add_carve_rect(p, wing_idx)
					plan._all_pillars.erase(p)
			plan._room_pillars.erase(chosen_room)

		plan._room_floor_patterns[chosen_room] = WorldPlan.FloorPattern.ARENA_RINGS
		var enc: BossEncounter = BossEncounter.new()
		enc.room = chosen_room
		enc.wing_index = wing_idx
		enc.depth = plan.get_room_depth(chosen_room)
		enc.boss_id = pool[(wing_idx - 1) % pool.size()]
		enc.exits = WaveAmbush._collect_exit_openings(plan, chosen_room)
		enc.spawn_cell = _pick_spawn_cell(plan, chosen_room, enc.exits)

		plan.room_event_types[chosen_room] = WorldPlan.RoomEventType.BOSS_LAIR
		plan.boss_encounters[chosen_room] = enc
		SectorGatePlanner._mark_no_prop_radius(plan, enc.spawn_cell, NO_PROP_CENTER_RADIUS)


static func _pick_wing_lair_room(
	plan: WorldPlan,
	wing_idx: int,
	gate_rooms: Dictionary[Rect2i, bool],
	shortcut_rooms: Dictionary[Rect2i, bool],
	shortcut_edges: Dictionary[Rect2i, Array],
) -> Rect2i:
	var wing_rooms: Array[Rect2i] = []
	for r: Rect2i in plan.rooms:
		if plan._get_room_sector(r) == wing_idx:
			wing_rooms.append(r)
	if wing_rooms.is_empty():
		return Rect2i()

	var entry_room: Rect2i = Rect2i()
	var key_room: Rect2i = Rect2i()
	for gate: SectorGatePlanner.SectorGate in plan.sector_gates:
		if plan._get_room_sector(gate.next_room) == wing_idx:
			entry_room = gate.next_room
		if gate.has_key and gate.key_sector == wing_idx:
			key_room = gate.key_room

	var hop_dists: Dictionary[Rect2i, int] = {}
	var key_path_rooms: Dictionary[Rect2i, bool] = {}
	if entry_room.size != Vector2i.ZERO:
		var bfs: Dictionary = _wing_bfs(plan, entry_room, wing_rooms, Rect2i(), shortcut_edges)
		hop_dists = bfs[&"dists"]
		if key_room.size != Vector2i.ZERO:
			var parents: Dictionary = bfs[&"parents"]
			var cur: Rect2i = key_room
			while cur.size != Vector2i.ZERO:
				key_path_rooms[cur] = true
				if cur == entry_room:
					break
				cur = parents.get(cur, Rect2i())

	var best_room: Rect2i = Rect2i()
	var best_score: int = -999999999
	for r: Rect2i in wing_rooms:
		if r == entry_room or r == key_room or gate_rooms.has(r) or plan.is_event_room(r):
			continue
		var exits_list: Array[WaveAmbush.ExitOpening] = WaveAmbush._collect_exit_openings(plan, r)
		if not _are_exits_clean(plan, exits_list):
			continue
		if key_room.size != Vector2i.ZERO and entry_room.size != Vector2i.ZERO:
			var check_bfs: Dictionary = _wing_bfs(plan, entry_room, wing_rooms, r, shortcut_edges)
			var check_dists: Dictionary = check_bfs[&"dists"]
			if not check_dists.has(key_room):
				continue

		var deg: int = SectorGatePlanner._get_sector_degree(plan, r, wing_rooms)
		var shape: WorldPlan.RoomShape = plan._room_shapes.get(r, WorldPlan.RoomShape.RECTANGLE)
		var candidate_spawn: Vector2i = _pick_spawn_cell(plan, r, exits_list)
		var min_exit_dist: float = _min_exit_distance_tiles(exits_list, candidate_spawn)
		var score: int = 0
		if deg <= 1:
			score += 2000
		if not key_path_rooms.has(r):
			score += 1000
		if not shortcut_rooms.has(r):
			score += 900
		if shape == WorldPlan.RoomShape.RECTANGLE or shape == WorldPlan.RoomShape.CUT_CORNERS:
			score += 500
		var min_axis: int = mini(r.size.x, r.size.y)
		if min_axis >= MIN_PREFERRED_AXIS_TILES:
			score += 400
		elif min_axis < 22:
			score -= 300
		score += mini(int(roundf(min_exit_dist)), 20) * 30
		if min_exit_dist < MIN_COMFORTABLE_EXIT_TILES:
			score -= 600
		score += hop_dists.get(r, 1) * 40
		if score > best_score:
			best_score = score
			best_room = r

	return best_room


static func _are_exits_clean(plan: WorldPlan, exits_list: Array[WaveAmbush.ExitOpening]) -> bool:
	if exits_list.is_empty():
		return false
	for ex: WaveAmbush.ExitOpening in exits_list:
		for c: Vector2i in ex.cells:
			if plan.shortcut_blocker_cells.has(c) or plan.door_cell_codes.has(c):
				return false
	return true


static func _wing_bfs(
	plan: WorldPlan,
	origin: Rect2i,
	wing_rooms: Array[Rect2i],
	excluded_room: Rect2i,
	shortcut_edges: Dictionary[Rect2i, Array],
) -> Dictionary:
	var allowed: Dictionary[Rect2i, bool] = {}
	for r: Rect2i in wing_rooms:
		if r != excluded_room:
			allowed[r] = true

	var dists: Dictionary[Rect2i, int] = {}
	var parents: Dictionary[Rect2i, Rect2i] = {}
	if not allowed.has(origin):
		return {&"dists": dists, &"parents": parents}

	dists[origin] = 0
	var queue: Array[Rect2i] = [origin]
	var head: int = 0
	while head < queue.size():
		var cur: Rect2i = queue[head]
		head += 1
		var cur_d: int = dists[cur]
		var blocked_sc: Array = shortcut_edges.get(cur, [])
		for n_var: Variant in plan._room_neighbors.get(cur, []):
			if n_var is Rect2i:
				var nb: Rect2i = n_var
				if not allowed.has(nb) or dists.has(nb) or blocked_sc.has(nb):
					continue
				dists[nb] = cur_d + 1
				parents[nb] = cur
				queue.append(nb)
	return {&"dists": dists, &"parents": parents}


static func _add_edge(adj: Dictionary[Rect2i, Array], room_a: Rect2i, room_b: Rect2i) -> void:
	if not adj.has(room_a):
		adj[room_a] = []
	if not adj[room_a].has(room_b):
		adj[room_a].append(room_b)
	if not adj.has(room_b):
		adj[room_b] = []
	if not adj[room_b].has(room_a):
		adj[room_b].append(room_a)


static func _pick_spawn_cell(plan: WorldPlan, room_rect: Rect2i, room_exits: Array[WaveAmbush.ExitOpening]) -> Vector2i:
	var center: Vector2i = room_rect.get_center()
	var away_dir: Vector2 = Vector2.ZERO
	for ex: WaveAmbush.ExitOpening in room_exits:
		if ex.cells.is_empty():
			continue
		var ex_center: Vector2 = _exit_midpoint(ex.cells)
		var delta: Vector2 = Vector2(center) - ex_center
		if delta.length_squared() > 0.001:
			away_dir += delta.normalized()

	var target: Vector2i = center
	if away_dir.length_squared() > 0.01:
		var offset: Vector2 = away_dir.normalized() * float(SPAWN_EXIT_OFFSET_TILES)
		target = center + Vector2i(roundi(offset.x), roundi(offset.y))
		var safe_rect: Rect2i = room_rect.grow(-SPAWN_WALL_MARGIN_TILES)
		if safe_rect.size.x > 0 and safe_rect.size.y > 0:
			target.x = clampi(target.x, safe_rect.position.x, safe_rect.end.x - 1)
			target.y = clampi(target.y, safe_rect.position.y, safe_rect.end.y - 1)

	if _is_valid_boss_spawn_cell(plan, target):
		return target

	var inner: Rect2i = room_rect.grow(-2)
	var best: Vector2i = target
	var best_dist_sq: int = 2147483647
	var found_valid: bool = false
	for y: int in range(inner.position.y, inner.end.y):
		for x: int in range(inner.position.x, inner.end.x):
			var c: Vector2i = Vector2i(x, y)
			if not _is_valid_boss_spawn_cell(plan, c):
				continue
			var d_sq: int = c.distance_squared_to(target)
			if d_sq < best_dist_sq:
				best_dist_sq = d_sq
				best = c
				found_valid = true
	if found_valid:
		return best

	var fallback: Vector2i = center
	var fallback_dist_sq: int = 2147483647
	for y: int in range(inner.position.y, inner.end.y):
		for x: int in range(inner.position.x, inner.end.x):
			var c: Vector2i = Vector2i(x, y)
			if not plan.is_floor(c) or not plan.is_floor(c + Vector2i(0, -1)):
				continue
			var d_sq: int = c.distance_squared_to(center)
			if d_sq < fallback_dist_sq:
				fallback_dist_sq = d_sq
				fallback = c
	return fallback


static func _exit_midpoint(cells: Array[Vector2i]) -> Vector2:
	var sum: Vector2 = Vector2.ZERO
	for c: Vector2i in cells:
		sum += Vector2(c)
	return sum / float(maxi(1, cells.size()))


static func _min_exit_distance_tiles(room_exits: Array[WaveAmbush.ExitOpening], origin_cell: Vector2i) -> float:
	var spawn_vec: Vector2 = Vector2(origin_cell)
	var best_dist_sq: float = INF
	for ex: WaveAmbush.ExitOpening in room_exits:
		for c: Vector2i in ex.cells:
			var d_sq: float = spawn_vec.distance_squared_to(Vector2(c))
			if d_sq < best_dist_sq:
				best_dist_sq = d_sq
	if best_dist_sq == INF:
		return 0.0
	return sqrt(best_dist_sq)


static func _is_valid_boss_spawn_cell(plan: WorldPlan, cell: Vector2i) -> bool:
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if not plan.is_floor(cell + Vector2i(dx, dy)):
				return false
	return true


func clear() -> void:
	is_cleared = true
