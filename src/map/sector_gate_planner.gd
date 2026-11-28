# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name SectorGatePlanner
extends RefCounted


class SectorGate:
	extends RefCounted
	var color: WorldPlan.KeyColor = WorldPlan.KeyColor.BLUE
	var gate_depth: int = 2
	var gate_room: Rect2i = Rect2i()
	var next_room: Rect2i = Rect2i()
	var door_face: RoomLayout.Face = RoomLayout.Face.NORTH
	var door_cells: Array[Vector2i] = []
	var key_room: Rect2i = Rect2i()
	var key_cell: Vector2i = Vector2i.ZERO
	var door_unlocked: bool = false
	var has_key: bool = true
	var key_sector: int = 0


const GATE_DEPTHS: Array[int] = [3, 6, 9, 12]
const MIN_KEY_HOPS: int = 3
const MAX_KEY_EXTEND_STEPS: int = 4
const POCKET_SIZE: int = 56
const QUADRANT_SIGNS: Array[Vector2i] = [
	Vector2i(-1, -1),
	Vector2i(1, -1),
	Vector2i(1, 1),
	Vector2i(-1, 1),
]
const ALL_FACES: Array[RoomLayout.Face] = [
	RoomLayout.Face.NORTH,
	RoomLayout.Face.SOUTH,
	RoomLayout.Face.EAST,
	RoomLayout.Face.WEST,
]


static func get_sector_for_depth(depth: int) -> int:
	if depth <= 3:
		return 0
	if depth <= 6:
		return 1
	if depth <= 9:
		return 2
	if depth <= 12:
		return 3
	return 4


static func generate_dungeon_sectors(plan: WorldPlan, target_max_depth: int) -> void:
	var s0_rooms: Array[Rect2i] = _build_hub_sector_rooms(plan, target_max_depth)
	var outer_sectors: int = clampi(get_sector_for_depth(target_max_depth), 0, 4)
	if outer_sectors <= 0:
		return

	var start_q: int = plan._rng.randi_range(0, 3)
	var spin: int = 1 if plan._rng.randf() < 0.5 else -1
	var pinwheel_cw: bool = plan._rng.randf() < 0.5

	var colors: Array[WorldPlan.KeyColor] = [
		WorldPlan.KeyColor.BLUE,
		WorldPlan.KeyColor.GREEN,
		WorldPlan.KeyColor.YELLOW,
		WorldPlan.KeyColor.RED,
	]
	for i: int in range(colors.size() - 1, 0, -1):
		var swap_idx: int = plan._rng.randi_range(0, i)
		var tmp_c: WorldPlan.KeyColor = colors[i]
		colors[i] = colors[swap_idx]
		colors[swap_idx] = tmp_c
	plan.key_color_order = colors

	var used_gate_rooms: Dictionary[Rect2i, bool] = {}
	var sector_entry_gates: Dictionary[int, SectorGate] = {}
	for s: int in range(1, outer_sectors + 1):
		var q_sign: Vector2i = QUADRANT_SIGNS[(start_q + (s - 1) * spin + 4) % 4]
		plan.sector_quadrants[s] = q_sign

		var gate: SectorGate = SectorGate.new()
		gate.color = colors[s - 1]
		gate.gate_depth = GATE_DEPTHS[s - 1]
		gate.key_sector = s - 1

		var hub_cands: Array[Dictionary] = _rank_hub_gate_candidates(plan, s0_rooms, q_sign, used_gate_rooms, pinwheel_cw)
		var entry_depth: int = WorldPlan._compute_depth_for_hop(s, 0, target_max_depth)
		var next_room: Rect2i = Rect2i()
		for cand: Dictionary in hub_cands:
			var cand_room: Rect2i = cand[&"room"]
			var cand_face: RoomLayout.Face = cand[&"face"]
			gate.gate_room = cand_room
			gate.door_face = cand_face
			next_room = _spawn_next_sector_room(plan, gate, cand_room, cand_face, entry_depth, s, q_sign)
			if next_room.size != Vector2i.ZERO:
				break
		if next_room.size == Vector2i.ZERO:
			continue

		gate.next_room = next_room
		_register_door_cells(plan, gate)
		used_gate_rooms[gate.gate_room] = true
		sector_entry_gates[s] = gate
		plan.sector_gates.append(gate)

	if plan.sector_gates.is_empty():
		return

	var gate0: SectorGate = plan.sector_gates[0]
	var excluded_s0: Array[Rect2i] = [plan.hero_room]
	for g: SectorGate in plan.sector_gates:
		if not excluded_s0.has(g.gate_room):
			excluded_s0.append(g.gate_room)
	var s0_bfs_rooms: Array[Rect2i] = s0_rooms.duplicate()
	s0_bfs_rooms.append(plan.hero_room)
	var s0_dist_entry: Dictionary[Rect2i, int] = _bfs_sector_distances(plan, plan.hero_room, s0_bfs_rooms)
	var s0_dist_gate: Dictionary[Rect2i, int] = _bfs_sector_distances(plan, gate0.gate_room, s0_bfs_rooms)
	var s0_valid: Array[Rect2i] = _collect_valid_key_candidates(excluded_s0, s0_rooms)
	if s0_valid.is_empty():
		s0_valid = s0_rooms.duplicate()
	gate0.key_room = _pick_best_key_room(plan, gate0.gate_room, s0_rooms, s0_valid, s0_dist_gate, s0_dist_entry)
	gate0.key_cell = ShortcutTunnelPlanner.find_safe_key_cell(plan, gate0.key_room, Vector2i(2147483647, 2147483647))
	_mark_no_prop_radius(plan, gate0.key_cell, 2)
	_add_safe_sector_loops(plan, s0_rooms, plan.hero_room, gate0.key_room, 0)

	for s: int in range(1, outer_sectors + 1):
		if not sector_entry_gates.has(s):
			continue
		var entry_gate: SectorGate = sector_entry_gates[s]
		var q_sign: Vector2i = plan.sector_quadrants[s]
		var q_rooms: Array[Rect2i] = _build_quadrant_sector_rooms(plan, entry_gate.next_room, s, target_max_depth, q_sign, entry_gate.door_face)
		var sector_key_room: Rect2i = Rect2i()
		if s < plan.sector_gates.size():
			var next_gate: SectorGate = plan.sector_gates[s]
			var q_dists: Dictionary[Rect2i, int] = _bfs_sector_distances(plan, entry_gate.next_room, q_rooms)
			var q_excluded: Array[Rect2i] = [entry_gate.next_room]
			var q_valid: Array[Rect2i] = _collect_valid_key_candidates(q_excluded, q_rooms)
			if q_valid.is_empty():
				q_valid = q_rooms.duplicate()
			sector_key_room = _pick_quadrant_key_room(plan, entry_gate.next_room, next_gate.gate_room, q_rooms, q_valid, q_dists)
			next_gate.key_room = sector_key_room
			next_gate.key_cell = ShortcutTunnelPlanner.find_safe_key_cell(plan, sector_key_room, Vector2i(2147483647, 2147483647))
			_mark_no_prop_radius(plan, next_gate.key_cell, 2)
		_add_safe_sector_loops(plan, q_rooms, entry_gate.next_room, sector_key_room, s)


static func _rank_hub_gate_candidates(
	plan: WorldPlan,
	s0_rooms: Array[Rect2i],
	q_sign: Vector2i,
	used_gate_rooms: Dictionary[Rect2i, bool],
	pinwheel_cw: bool,
) -> Array[Dictionary]:
	var horiz_face: RoomLayout.Face = RoomLayout.Face.EAST if q_sign.x > 0 else RoomLayout.Face.WEST
	var vert_face: RoomLayout.Face = RoomLayout.Face.SOUTH if q_sign.y > 0 else RoomLayout.Face.NORTH
	var prefer_horiz: bool = (q_sign.x * q_sign.y < 0) if pinwheel_cw else (q_sign.x * q_sign.y > 0)

	var scored: Array[Dictionary] = []
	for r: Rect2i in s0_rooms:
		if r == plan.hero_room or used_gate_rooms.has(r):
			continue
		var c: Vector2i = r.get_center()
		var depth: int = plan.get_room_depth(r)
		if c.y * q_sign.y > 0 and absi(c.x) <= 24:
			var s_h: int = depth * 100 + (0 if prefer_horiz else 30)
			if not _has_clear_face_strip(plan, r, horiz_face, 6):
				s_h += 2000
			scored.append({&"room": r, &"face": horiz_face, &"score": s_h})
		if c.x * q_sign.x > 0 and absi(c.y) <= 24:
			var s_v: int = depth * 100 + (30 if prefer_horiz else 0)
			if not _has_clear_face_strip(plan, r, vert_face, 6):
				s_v += 2000
			scored.append({&"room": r, &"face": vert_face, &"score": s_v})

	scored.sort_custom(_compare_scored_room_asc)
	return scored


static func _pick_quadrant_key_room(
	plan: WorldPlan,
	entry_room: Rect2i,
	next_gate_room: Rect2i,
	sector_rooms: Array[Rect2i],
	candidates: Array[Rect2i],
	dist_from_entry: Dictionary[Rect2i, int],
) -> Rect2i:
	var target_pt: Vector2 = Vector2(next_gate_room.get_center())
	var best: Rect2i = candidates[0]
	var best_score: int = -999999999

	for r: Rect2i in candidates:
		var hop_dist: int = dist_from_entry.get(r, 1)
		var reach_bonus: int = 3000 if hop_dist >= MIN_KEY_HOPS else 0
		var hop_score: int = mini(hop_dist, 6) * 550
		var leaf_bonus: int = 600 if _get_sector_degree(plan, r, sector_rooms) <= 1 else 0
		var gate_dist: int = int(roundf(Vector2(r.get_center()).distance_to(target_pt)))
		var entry_sep: int = 250 if r != entry_room else 0
		var score: int = reach_bonus + hop_score + leaf_bonus + entry_sep - gate_dist * 10
		if score > best_score:
			best_score = score
			best = r
	return best


static func verify_solvability(plan: WorldPlan) -> bool:
	return ShortcutTunnelPlanner.verify_solvability(plan)


static func _bfs_sector_distances(plan: WorldPlan, origin: Rect2i, sector_rooms: Array[Rect2i]) -> Dictionary[Rect2i, int]:
	var allowed: Dictionary[Rect2i, bool] = {origin: true}
	for r: Rect2i in sector_rooms:
		allowed[r] = true

	var dists: Dictionary[Rect2i, int] = {origin: 0}
	var queue: Array[Rect2i] = [origin]
	var head: int = 0
	while head < queue.size():
		var cur: Rect2i = queue[head]
		head += 1
		var cur_dist: int = dists[cur]
		var neighbors: Array = plan._room_neighbors.get(cur, [])
		for n_var: Variant in neighbors:
			if n_var is Rect2i:
				var n_room: Rect2i = n_var
				if allowed.has(n_room) and not dists.has(n_room):
					dists[n_room] = cur_dist + 1
					queue.append(n_room)
	return dists


static func _get_sector_degree(plan: WorldPlan, room: Rect2i, sector_rooms: Array[Rect2i]) -> int:
	var deg: int = 0
	var neighbors: Array = plan._room_neighbors.get(room, [])
	for n_var: Variant in neighbors:
		if n_var is Rect2i:
			var n_room: Rect2i = n_var
			if sector_rooms.has(n_room) or n_room == plan.hero_room:
				deg += 1
	return deg


static func _has_clear_face_strip(plan: WorldPlan, room: Rect2i, face: RoomLayout.Face, depth: int = 6) -> bool:
	var probe: Rect2i = _face_probe_rect(room, face, 8, depth, 0)
	if plan._is_outside_world_bounds(probe):
		return false
	if plan.spatial_grid.intersects_any(probe, plan.carve_rects, 0):
		return false
	if WorldPlan._intersects_any_rect(probe.grow(1), plan._reserved_pockets):
		return false
	return _is_face_socket_floor_ok(plan, room, face)


static func _face_probe_rect(room: Rect2i, face: RoomLayout.Face, span: int, depth: int, gap: int) -> Rect2i:
	var c: Vector2i = room.get_center()
	var half_span: int = int(float(span) * 0.5)
	match face:
		RoomLayout.Face.NORTH:
			return Rect2i(c.x - half_span, room.position.y - gap - depth, span, depth)
		RoomLayout.Face.SOUTH:
			return Rect2i(c.x - half_span, room.end.y + gap, span, depth)
		RoomLayout.Face.WEST:
			return Rect2i(room.position.x - gap - depth, c.y - half_span, depth, span)
		_:
			return Rect2i(room.end.x + gap, c.y - half_span, depth, span)


static func _is_face_socket_floor_ok(plan: WorldPlan, room: Rect2i, face: RoomLayout.Face) -> bool:
	var c: Vector2i = room.get_center()
	var check_rect: Rect2i = Rect2i()
	match face:
		RoomLayout.Face.NORTH:
			check_rect = Rect2i(c.x - 2, room.position.y, 4, 2)
		RoomLayout.Face.SOUTH:
			check_rect = Rect2i(c.x - 2, room.end.y - 2, 4, 2)
		RoomLayout.Face.WEST:
			check_rect = Rect2i(room.position.x, c.y - 2, 2, 4)
		_:
			check_rect = Rect2i(room.end.x - 2, c.y - 2, 2, 4)
	for cy: int in range(check_rect.position.y, check_rect.end.y):
		for cx: int in range(check_rect.position.x, check_rect.end.x):
			if not plan.is_floor(Vector2i(cx, cy)):
				return false
	return true


static func _compare_scored_room_asc(a: Dictionary, b: Dictionary) -> bool:
	var sa: int = a[&"score"]
	var sb: int = b[&"score"]
	return sa < sb


static func _collect_valid_key_candidates(
	excluded_rooms: Array[Rect2i],
	sector_rooms: Array[Rect2i],
) -> Array[Rect2i]:
	var valid: Array[Rect2i] = []
	for r: Rect2i in sector_rooms:
		if not excluded_rooms.has(r):
			valid.append(r)
	return valid


static func _pick_best_key_room(
	plan: WorldPlan,
	origin_room: Rect2i,
	sector_rooms: Array[Rect2i],
	candidates: Array[Rect2i],
	dist_from_origin: Dictionary[Rect2i, int],
	dist_from_entry: Dictionary[Rect2i, int],
) -> Rect2i:
	var origin_center: Vector2i = origin_room.get_center()
	var best: Rect2i = candidates[0]
	var best_score: int = -999999999

	for r: Rect2i in candidates:
		var hop_dist: int = dist_from_origin.get(r, 1)
		var reach_bonus: int = 3000 if hop_dist >= MIN_KEY_HOPS else 0
		var hop_score: int = mini(hop_dist, 6) * 700
		var leaf_bonus: int = 600 if _get_sector_degree(plan, r, sector_rooms) <= 1 else 0
		var entry_sep: int = 200 if dist_from_entry.get(r, 0) >= 2 else 0
		var euclid_dist: int = int(roundf(Vector2(r.get_center()).distance_to(Vector2(origin_center))))
		var score: int = reach_bonus + hop_score + leaf_bonus + entry_sep - euclid_dist * 4
		if score > best_score:
			best_score = score
			best = r
	return best


static func _add_safe_sector_loops(
	plan: WorldPlan,
	sector_rooms: Array[Rect2i],
	origin_room: Rect2i,
	key_room: Rect2i,
	sector_idx: int,
) -> void:
	if WorldPlan.MAX_LOOPS_PER_SECTOR <= 0:
		return
	var pairs: Array[Array] = []
	for i: int in range(sector_rooms.size()):
		var room_a: Rect2i = sector_rooms[i]
		if room_a == key_room:
			continue
		for j: int in range(i + 1, sector_rooms.size()):
			var room_b: Rect2i = sector_rooms[j]
			if room_b == key_room:
				continue
			var neighbors_a: Array = plan._room_neighbors.get(room_a, [])
			if neighbors_a.has(room_b):
				continue
			var d: float = Vector2(room_a.get_center()).distance_to(Vector2(room_b.get_center()))
			if d <= WorldPlan.LOOP_CONNECT_MAX_DISTANCE:
				pairs.append([room_a, room_b])

	if pairs.is_empty():
		return

	for i: int in range(pairs.size() - 1, 0, -1):
		var swap_idx: int = plan._rng.randi_range(0, i)
		var tmp: Array = pairs[i]
		pairs[i] = pairs[swap_idx]
		pairs[swap_idx] = tmp

	var dist_from_origin: Dictionary[Rect2i, int] = _bfs_sector_distances(plan, origin_room, sector_rooms)
	var dist_from_key: Dictionary[Rect2i, int] = {}
	if key_room.size != Vector2i.ZERO:
		dist_from_key = _bfs_sector_distances(plan, key_room, sector_rooms)
	var q_sign: Vector2i = plan.sector_quadrants.get(sector_idx, Vector2i.ZERO)
	var added: int = 0

	for pair: Array in pairs:
		if added >= WorldPlan.MAX_LOOPS_PER_SECTOR:
			break
		var room_a: Rect2i = pair[0]
		var room_b: Rect2i = pair[1]
		if key_room.size != Vector2i.ZERO:
			var path_a: int = dist_from_key.get(room_a, 999) + 1 + dist_from_origin.get(room_b, 999)
			var path_b: int = dist_from_key.get(room_b, 999) + 1 + dist_from_origin.get(room_a, 999)
			if mini(path_a, path_b) < MIN_KEY_HOPS:
				continue
		var segs: Array[Dictionary] = RoomLayout.plan_corridor(plan, room_a, room_b, [], sector_idx, true)
		if segs.is_empty():
			continue
		if q_sign != Vector2i.ZERO:
			var outside_quad: bool = false
			for seg: Dictionary in segs:
				var seg_rect: Rect2i = seg[&"rect"]
				if not WorldPlan._is_inside_quadrant(seg_rect, q_sign):
					outside_quad = true
					break
			if outside_quad:
				continue
		RoomLayout.commit_corridor(plan, segs, sector_idx)
		plan._add_neighbor_edge(room_a, room_b)
		added += 1
		dist_from_origin = _bfs_sector_distances(plan, origin_room, sector_rooms)
		if key_room.size != Vector2i.ZERO:
			dist_from_key = _bfs_sector_distances(plan, key_room, sector_rooms)


static func _spawn_next_sector_room(
	plan: WorldPlan,
	gate: SectorGate,
	gate_room: Rect2i,
	face: RoomLayout.Face,
	next_depth: int,
	next_sector: int,
	required_quadrant: Vector2i = Vector2i.ZERO,
) -> Rect2i:
	if face == RoomLayout.Face.NORTH or face == RoomLayout.Face.SOUTH:
		return _spawn_ns_sector_room(plan, gate, gate_room, face == RoomLayout.Face.NORTH, next_depth, next_sector, required_quadrant)
	return _spawn_ew_sector_room(plan, gate, gate_room, face == RoomLayout.Face.WEST, next_depth, next_sector, required_quadrant)


static func _spawn_ns_sector_room(
	plan: WorldPlan,
	gate: SectorGate,
	gate_room: Rect2i,
	is_north: bool,
	next_depth: int,
	next_sector: int,
	required_quadrant: Vector2i = Vector2i.ZERO,
) -> Rect2i:
	var min_dx: int = gate_room.position.x + 3
	var max_dx: int = gate_room.end.x - 5
	if min_dx > max_dx:
		return Rect2i()

	var center_dx: int = clampi(gate_room.get_center().x - 1, min_dx, max_dx)
	var dx_offsets: Array[int] = [0, -3, 3, -6, 6]
	var gaps: Array[int] = [8, 10, 14, 18, 24]
	var lat_shifts: Array[int] = [0, -4, 4, -8, 8]

	for gap: int in gaps:
		for dx_off: int in dx_offsets:
			var door_x: int = clampi(center_dx + dx_off, min_dx, max_dx)
			var door_y: int = (gate_room.position.y - floori(float(gap) * 0.5)) if is_north else (gate_room.end.y + floori(float(gap) * 0.5))
			var neck_y: int = (gate_room.position.y - gap - 2) if is_north else (gate_room.end.y - 2)
			var neck: Rect2i = Rect2i(door_x, neck_y, 2, gap + 4)
			var gap_rect: Rect2i = Rect2i(door_x, neck_y + 2, 2, gap)

			var size: Vector2i = RoomLayout.roll_room_size(plan._rng, next_depth)
			for lat: int in lat_shifts:
				var top_x: int = clampi(door_x + 1 - int(float(size.x) * 0.5) + lat, door_x - size.x + 5, door_x - 3)
				var top_y: int = (gate_room.position.y - gap - size.y) if is_north else (gate_room.end.y + gap)
				var candidate: Rect2i = Rect2i(top_x, top_y, size.x, size.y)
				if required_quadrant != Vector2i.ZERO and not WorldPlan._is_inside_quadrant(candidate, required_quadrant):
					continue
				if not _is_sector_candidate_clear(plan, gate_room, candidate, neck, gap_rect):
					continue
				var dest_sock: Rect2i = Rect2i(door_x - 1, candidate.end.y - 2, 4, 2) if is_north else Rect2i(door_x - 1, candidate.position.y, 4, 2)
				var src_sock: Rect2i = Rect2i(door_x - 1, gate_room.position.y, 4, 2) if is_north else Rect2i(door_x - 1, gate_room.end.y - 2, 4, 2)
				if not _is_socket_tiles_clear(plan, src_sock):
					continue

				var shape_cutouts: Dictionary = _pick_clear_room_shape(plan, candidate, dest_sock)
				gate.door_cells = [Vector2i(door_x, door_y), Vector2i(door_x + 1, door_y)]
				_commit_sector_room_and_neck(plan, gate, gate_room, candidate, neck, shape_cutouts, next_depth, next_sector, true)
				return candidate
	return Rect2i()


static func _spawn_ew_sector_room(
	plan: WorldPlan,
	gate: SectorGate,
	gate_room: Rect2i,
	is_west: bool,
	next_depth: int,
	next_sector: int,
	required_quadrant: Vector2i = Vector2i.ZERO,
) -> Rect2i:
	var min_y0: int = gate_room.position.y + 4
	var max_y0: int = gate_room.end.y - 7
	if min_y0 > max_y0:
		return Rect2i()

	var center_y0: int = clampi(gate_room.get_center().y - 1, min_y0, max_y0)
	var y_offsets: Array[int] = [0, -3, 3, -6, 6]
	var gaps: Array[int] = [8, 10, 14, 18, 24]
	var vert_shifts: Array[int] = [0, -4, 4, -8, 8]

	for gap: int in gaps:
		for y_off: int in y_offsets:
			var y0: int = clampi(center_y0 + y_off, min_y0, max_y0)
			var door_x: int = (gate_room.position.x - floori(float(gap) * 0.5)) if is_west else (gate_room.end.x + floori(float(gap) * 0.5))
			var neck_x: int = (gate_room.position.x - gap - 2) if is_west else (gate_room.end.x - 2)
			var neck: Rect2i = Rect2i(neck_x, y0, gap + 4, 3)
			var gap_rect: Rect2i = Rect2i(neck_x + 2, y0, gap, 3)

			var size: Vector2i = RoomLayout.roll_room_size(plan._rng, next_depth)
			for v_shift: int in vert_shifts:
				var top_y: int = clampi(y0 + 1 - int(float(size.y) * 0.5) + v_shift, y0 - size.y + 7, y0 - 4)
				var top_x: int = (gate_room.position.x - gap - size.x) if is_west else (gate_room.end.x + gap)
				var candidate: Rect2i = Rect2i(top_x, top_y, size.x, size.y)
				if required_quadrant != Vector2i.ZERO and not WorldPlan._is_inside_quadrant(candidate, required_quadrant):
					continue
				if not _is_sector_candidate_clear(plan, gate_room, candidate, neck, gap_rect):
					continue
				var dest_sock: Rect2i = Rect2i(candidate.end.x - 2, y0 - 1, 2, 5) if is_west else Rect2i(candidate.position.x, y0 - 1, 2, 5)
				var src_sock: Rect2i = Rect2i(gate_room.position.x, y0 - 1, 2, 5) if is_west else Rect2i(gate_room.end.x - 2, y0 - 1, 2, 5)
				if not _is_socket_tiles_clear(plan, src_sock):
					continue

				var shape_cutouts: Dictionary = _pick_clear_room_shape(plan, candidate, dest_sock)
				gate.door_cells = [Vector2i(door_x, y0 + 1), Vector2i(door_x, y0 + 2)]
				_commit_sector_room_and_neck(plan, gate, gate_room, candidate, neck, shape_cutouts, next_depth, next_sector, false)
				return candidate
	return Rect2i()


static func _is_sector_candidate_clear(
	plan: WorldPlan,
	gate_room: Rect2i,
	candidate: Rect2i,
	neck: Rect2i,
	gap_rect: Rect2i,
) -> bool:
	if plan._is_outside_world_bounds(candidate) or plan._is_outside_world_bounds(neck):
		return false
	if plan._overlaps_any_room(candidate) or WorldPlan._intersects_any_rect(candidate.grow(2), plan._reserved_pockets):
		return false
	if WorldPlan._intersects_any_rect(neck.grow(1), plan.protected_neck_rects):
		return false
	if WorldPlan._intersects_any_rect(neck.grow(1), plan._reserved_pockets):
		return false
	if WorldPlan._intersects_any_rect(neck.grow(2), plan._corridor_rects):
		return false
	var padded_gap: Rect2i = gap_rect.grow(3)
	if plan.hero_room != gate_room and plan.hero_room.intersects(padded_gap):
		return false
	for r_id: int in plan._room_grid.get_candidate_ids_for_rect(padded_gap):
		if r_id >= 0 and r_id < plan.rooms.size():
			var other: Rect2i = plan.rooms[r_id]
			if other != gate_room and other.intersects(padded_gap):
				return false
	return true


static func _is_socket_tiles_clear(plan: WorldPlan, sock: Rect2i) -> bool:
	if WorldPlan._intersects_any_rect(sock.grow(1), plan._all_pillars):
		return false
	for cy: int in range(sock.position.y, sock.end.y):
		for cx: int in range(sock.position.x, sock.end.x):
			var cell: Vector2i = Vector2i(cx, cy)
			if not plan.is_floor(cell) or plan.no_prop_cells.has(cell) or plan.door_cell_codes.has(cell):
				return false
	return true


static func _pick_clear_room_shape(plan: WorldPlan, candidate: Rect2i, dest_sock: Rect2i) -> Dictionary:
	var shape: WorldPlan.RoomShape = RoomLayout.pick_room_shape(plan._rng, candidate.size)
	var cutouts: Array[Rect2i] = RoomLayout.build_room_cutouts(plan._rng, candidate, shape)
	if WorldPlan._intersects_any_rect(dest_sock, cutouts):
		return {&"shape": WorldPlan.RoomShape.RECTANGLE, &"cutouts": [] as Array[Rect2i]}
	if shape == WorldPlan.RoomShape.PILLARED:
		var pillars: Array[Rect2i] = RoomLayout._build_pillars_for_room(candidate)
		if WorldPlan._intersects_any_rect(dest_sock.grow(1), pillars):
			return {&"shape": WorldPlan.RoomShape.RECTANGLE, &"cutouts": [] as Array[Rect2i]}
	return {&"shape": shape, &"cutouts": cutouts}


static func _commit_sector_room_and_neck(
	plan: WorldPlan,
	gate: SectorGate,
	gate_room: Rect2i,
	candidate: Rect2i,
	neck: Rect2i,
	shape_cutouts: Dictionary,
	next_depth: int,
	next_sector: int,
	is_ns: bool,
) -> void:
	plan._add_carve_rect(neck, next_sector)
	plan._corridor_rects.append(neck)
	plan._corridor_sectors.append(next_sector)
	plan.protected_neck_rects.append(neck.grow(1))
	var seg_def: Dictionary = {
		&"is_horizontal": not is_ns,
		&"min": neck.position.y if is_ns else neck.position.x,
		&"max": (neck.end.y - 1) if is_ns else (neck.end.x - 1),
		&"fixed": neck.position.x if is_ns else (neck.position.y + 1),
		&"half_width": 1,
	}
	plan._corridor_segments.append(seg_def)
	if not plan.room_children.has(gate_room):
		plan.room_children[gate_room] = []
	plan.room_children[gate_room].append(candidate)
	plan._add_neighbor_edge(gate_room, candidate)
	var shape: WorldPlan.RoomShape = shape_cutouts[&"shape"]
	var cutouts: Array[Rect2i] = shape_cutouts[&"cutouts"]
	plan._add_room_with_layout(candidate, next_depth, next_sector, shape, cutouts)
	if gate.door_cells.size() >= 2:
		_mark_no_prop_radius(plan, gate.door_cells[0], 2)
		_mark_no_prop_radius(plan, gate.door_cells[1], 2)


static func _register_door_cells(plan: WorldPlan, gate: SectorGate) -> void:
	var is_vert: bool = gate.door_face == RoomLayout.Face.EAST or gate.door_face == RoomLayout.Face.WEST
	var code_offset: int = TileClassifier.DOOR_CODE_VERT_OFFSET if is_vert else 0
	for i: int in range(gate.door_cells.size()):
		plan.door_cell_codes[gate.door_cells[i]] = code_offset + int(gate.color) * 2 + i
		_mark_no_prop_radius(plan, gate.door_cells[i], 2)


static func _mark_no_prop_radius(plan: WorldPlan, center: Vector2i, radius: int) -> void:
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			plan.no_prop_cells[center + Vector2i(dx, dy)] = true


static func _build_hub_sector_rooms(plan: WorldPlan, target_max_depth: int) -> Array[Rect2i]:
	var target_count: int = WorldPlan.SECTOR_TARGET_ROOMS[0]
	var hub_rooms: Array[Rect2i] = []
	var arm_dirs: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	for i: int in range(arm_dirs.size() - 1, 0, -1):
		var swap_idx: int = plan._rng.randi_range(0, i)
		var tmp: Vector2i = arm_dirs[i]
		arm_dirs[i] = arm_dirs[swap_idx]
		arm_dirs[swap_idx] = tmp

	var starter_archetypes: Array[WorldPlan.RoomArchetype] = [
		WorldPlan.RoomArchetype.SLIME_PIT,
		WorldPlan.RoomArchetype.BONE_SWARM,
		WorldPlan.RoomArchetype.ARCHER_GARRISON,
		WorldPlan.RoomArchetype.BONE_SWARM,
	]
	for i: int in range(starter_archetypes.size() - 1, 0, -1):
		var swap_idx: int = plan._rng.randi_range(0, i)
		var tmp_arch: WorldPlan.RoomArchetype = starter_archetypes[i]
		starter_archetypes[i] = starter_archetypes[swap_idx]
		starter_archetypes[swap_idx] = tmp_arch

	var inner_arms: Array[Rect2i] = []
	var inner_dirs: Array[Vector2i] = []
	var hop1_depth: int = WorldPlan._compute_depth_for_hop(0, 1, target_max_depth)
	for arm_idx: int in range(arm_dirs.size()):
		var dir_v: Vector2i = arm_dirs[arm_idx]
		var base_angle: float = Vector2(dir_v).angle()
		for attempt: int in range(36):
			var angle: float = base_angle + plan._rng.randf_range(-0.22, 0.22)
			var force_compact: bool = attempt >= 20
			var cand: Rect2i = _try_place_hub_child(plan, plan.hero_room, hop1_depth, angle, dir_v, force_compact)
			if cand.size != Vector2i.ZERO:
				plan._room_archetypes[cand] = starter_archetypes[arm_idx]
				hub_rooms.append(cand)
				inner_arms.append(cand)
				inner_dirs.append(dir_v)
				break

	var outer_arms: Array[Rect2i] = []
	var outer_dirs: Array[Vector2i] = []
	var hop2_depth: int = WorldPlan._compute_depth_for_hop(0, 2, target_max_depth)
	for i: int in range(inner_arms.size()):
		if hub_rooms.size() >= target_count:
			break
		var parent: Rect2i = inner_arms[i]
		var dir_v: Vector2i = inner_dirs[i]
		var base_angle: float = Vector2(dir_v).angle()
		for attempt: int in range(40):
			var spread: float = 0.22 if attempt < 20 else 0.48
			var angle: float = base_angle + plan._rng.randf_range(-spread, spread)
			var force_compact: bool = attempt >= 24
			var cand: Rect2i = _try_place_hub_child(plan, parent, hop2_depth, angle, dir_v, force_compact)
			if cand.size != Vector2i.ZERO:
				hub_rooms.append(cand)
				outer_arms.append(cand)
				outer_dirs.append(dir_v)
				break

	var hop3_depth: int = WorldPlan._compute_depth_for_hop(0, 3, target_max_depth)
	if hub_rooms.size() < target_count:
		var tip_indices: Array[int] = []
		for i: int in range(outer_arms.size()):
			tip_indices.append(i)
		for i: int in range(tip_indices.size() - 1, 0, -1):
			var swap_idx: int = plan._rng.randi_range(0, i)
			var tmp_i: int = tip_indices[i]
			tip_indices[i] = tip_indices[swap_idx]
			tip_indices[swap_idx] = tmp_i
		for idx: int in tip_indices:
			if hub_rooms.size() >= target_count:
				break
			var parent: Rect2i = outer_arms[idx]
			var dir_v: Vector2i = outer_dirs[idx]
			var base_angle: float = Vector2(dir_v).angle()
			for attempt: int in range(40):
				var spread: float = 0.85 if attempt < 20 else 1.5
				var angle: float = base_angle + plan._rng.randf_range(-spread, spread)
				var cand: Rect2i = _try_place_hub_child(plan, parent, hop3_depth, angle, dir_v, true)
				if cand.size != Vector2i.ZERO:
					hub_rooms.append(cand)
					break

	var guard: int = 0
	while hub_rooms.size() < target_count and guard < 60:
		guard += 1
		var parent: Rect2i = hub_rooms[plan._rng.randi_range(0, hub_rooms.size() - 1)] if not hub_rooms.is_empty() else plan.hero_room
		if plan._get_room_degree(parent) >= 4:
			continue
		var angle: float = plan._rng.randf_range(-PI, PI)
		var cand: Rect2i = _try_place_hub_child(plan, parent, hop3_depth, angle, Vector2i.ZERO, true)
		if cand.size != Vector2i.ZERO:
			hub_rooms.append(cand)

	return hub_rooms


static func _try_place_hub_child(
	plan: WorldPlan,
	parent_room: Rect2i,
	child_depth: int,
	angle: float,
	axis_dir: Vector2i,
	force_compact: bool,
) -> Rect2i:
	var dir: Vector2 = Vector2.from_angle(angle)
	var max_dim: int = 18 if force_compact else 20
	var size: Vector2i = Vector2i(plan._rng.randi_range(15, max_dim), plan._rng.randi_range(15, max_dim))
	var extent_a: float = absf(dir.x) * float(parent_room.size.x) * 0.5 + absf(dir.y) * float(parent_room.size.y) * 0.5
	var extent_b: float = absf(dir.x) * float(size.x) * 0.5 + absf(dir.y) * float(size.y) * 0.5
	var step_dist: float = extent_a + extent_b + plan._rng.randf_range(WorldPlan.MIN_ROOM_GAP, 8.5)
	var center_pos: Vector2 = Vector2(parent_room.get_center()) + dir * step_dist
	var top_left: Vector2i = Vector2i(center_pos.round()) - Vector2i(Vector2(size) * 0.5)
	var candidate: Rect2i = Rect2i(top_left, size)

	if not _is_hub_axial_room(candidate, axis_dir):
		return Rect2i()
	if (
		plan._is_outside_world_bounds(candidate)
		or plan._overlaps_any_room(candidate)
		or WorldPlan._intersects_any_rect(candidate.grow(2), plan._reserved_pockets)
	):
		return Rect2i()

	var shape: WorldPlan.RoomShape = RoomLayout.pick_room_shape(plan._rng, size)
	var cutouts: Array[Rect2i] = RoomLayout.build_room_cutouts(plan._rng, candidate, shape)
	var segs: Array[Dictionary] = RoomLayout.plan_corridor(plan, parent_room, candidate, cutouts, 0, false)
	if segs.is_empty():
		return Rect2i()

	if not plan.room_children.has(parent_room):
		plan.room_children[parent_room] = []
	plan.room_children[parent_room].append(candidate)
	plan._add_neighbor_edge(parent_room, candidate)
	plan._room_in_dirs[candidate] = dir
	plan._add_room_with_layout(candidate, child_depth, 0, shape, cutouts)
	RoomLayout.commit_corridor(plan, segs, 0)
	return candidate


static func _is_hub_axial_room(candidate: Rect2i, axis_dir: Vector2i) -> bool:
	var c: Vector2i = candidate.get_center()
	if maxi(absi(c.x), absi(c.y)) > 58:
		return false
	if axis_dir.x == 0 and axis_dir.y != 0:
		return absi(c.x) <= 20 and c.y * axis_dir.y > 0
	if axis_dir.y == 0 and axis_dir.x != 0:
		return absi(c.y) <= 20 and c.x * axis_dir.x > 0
	return mini(absi(c.x), absi(c.y)) <= 22


static func _build_quadrant_sector_rooms(
	plan: WorldPlan,
	entry_room: Rect2i,
	sector_idx: int,
	target_max_depth: int,
	q_sign: Vector2i,
	entry_face: RoomLayout.Face,
) -> Array[Rect2i]:
	var sector_rooms: Array[Rect2i] = [entry_room]
	var hop_from_entry: Dictionary[Rect2i, int] = {entry_room: 0}
	var entered_from_y_seam: bool = entry_face == RoomLayout.Face.EAST or entry_face == RoomLayout.Face.WEST
	var sx: float = float(q_sign.x)
	var sy: float = float(q_sign.y)
	var seam_a_goal: Vector2 = Vector2(sx * 20.0, sy * 100.0) if entered_from_y_seam else Vector2(sx * 100.0, sy * 20.0)
	var outer_corner_goal: Vector2 = Vector2(sx * 105.0, sy * 105.0)
	var seam_b_goal: Vector2 = Vector2(sx * 100.0, sy * 20.0) if entered_from_y_seam else Vector2(sx * 20.0, sy * 100.0)
	var hub_return_goal: Vector2 = Vector2(sx * 48.0, sy * 24.0) if entered_from_y_seam else Vector2(sx * 24.0, sy * 48.0)
	plan._room_in_dirs[entry_room] = Vector2(q_sign).normalized()

	var target_count: int = WorldPlan.SECTOR_TARGET_ROOMS[mini(sector_idx, WorldPlan.SECTOR_TARGET_ROOMS.size() - 1)]
	var active_tips: Array[Rect2i] = [entry_room]
	var exhausted: Dictionary[Rect2i, bool] = {}

	var guard: int = 0
	var max_iters: int = target_count * 32
	while sector_rooms.size() < target_count and guard < max_iters:
		guard += 1
		var placed_cnt: int = sector_rooms.size()
		var nav_goal: Vector2 = _get_quadrant_stage_goal(placed_cnt, seam_a_goal, outer_corner_goal, seam_b_goal, hub_return_goal)
		var parent: Rect2i = _pick_quadrant_parent(plan, active_tips, sector_rooms, exhausted, nav_goal, WorldPlan.MAX_ROOM_DEGREE)
		if parent.size == Vector2i.ZERO:
			break

		var parent_hop: int = hop_from_entry.get(parent, 0)
		var child_hop: int = parent_hop + 1
		var child_depth: int = WorldPlan._compute_depth_for_hop(sector_idx, child_hop, target_max_depth)
		var placed: bool = false

		for attempt: int in range(28):
			var angle: float = _pick_quadrant_angle(plan, parent, placed_cnt, q_sign, nav_goal, attempt)
			var cand: Rect2i = _try_place_quadrant_child(plan, parent, sector_idx, child_depth, angle, q_sign, attempt >= 20, placed_cnt)
			if cand.size != Vector2i.ZERO:
				sector_rooms.append(cand)
				hop_from_entry[cand] = child_hop
				active_tips.append(cand)
				placed = true
				break

		if not placed:
			active_tips.erase(parent)
			exhausted[parent] = true

	var rescue_guard: int = 0
	while sector_rooms.size() < target_count and rescue_guard < 80:
		rescue_guard += 1
		var parent_idx: int = rescue_guard % sector_rooms.size()
		var parent: Rect2i = sector_rooms[parent_idx]
		if plan._get_room_degree(parent) >= 4:
			continue
		var child_hop: int = hop_from_entry.get(parent, 0) + 1
		var child_depth: int = WorldPlan._compute_depth_for_hop(sector_idx, child_hop, target_max_depth)
		var angle_offset: float = plan._rng.randf_range(-PI, PI)
		for step: int in range(24):
			var angle: float = angle_offset + float(step) * (TAU / 24.0)
			var cand: Rect2i = _try_place_quadrant_child(plan, parent, sector_idx, child_depth, angle, q_sign, step >= 8, sector_rooms.size())
			if cand.size != Vector2i.ZERO:
				sector_rooms.append(cand)
				hop_from_entry[cand] = child_hop
				break

	return sector_rooms


static func _get_quadrant_stage_goal(
	placed_count: int,
	seam_a_goal: Vector2,
	outer_corner_goal: Vector2,
	seam_b_goal: Vector2,
	hub_return_goal: Vector2,
) -> Vector2:
	if placed_count <= 3:
		return seam_a_goal
	if placed_count <= 5:
		return outer_corner_goal
	if placed_count <= 8:
		return seam_b_goal
	return hub_return_goal


static func _pick_quadrant_parent(
	plan: WorldPlan,
	active_tips: Array[Rect2i],
	sector_rooms: Array[Rect2i],
	exhausted: Dictionary[Rect2i, bool],
	nav_goal: Vector2,
	max_degree: int,
) -> Rect2i:
	for i: int in range(active_tips.size() - 1, -1, -1):
		var tip: Rect2i = active_tips[i]
		if exhausted.has(tip) or plan._get_room_degree(tip) >= max_degree:
			active_tips.remove_at(i)

	if not active_tips.is_empty():
		var best_tip: Rect2i = active_tips[active_tips.size() - 1]
		var placed_cnt: int = sector_rooms.size()
		if placed_cnt <= 3 or placed_cnt >= 6:
			var best_dist_sq: float = INF
			for tip: Rect2i in active_tips:
				var d_sq: float = Vector2(tip.get_center()).distance_squared_to(nav_goal)
				if d_sq < best_dist_sq and plan._rng.randf() < 0.85:
					best_dist_sq = d_sq
					best_tip = tip
			return best_tip
		if active_tips.size() > 1 and plan._rng.randf() < 0.25:
			return active_tips[active_tips.size() - 2]
		return best_tip

	var open_rooms: Array[Rect2i] = []
	for r: Rect2i in sector_rooms:
		if not exhausted.has(r) and plan._get_room_degree(r) < max_degree:
			open_rooms.append(r)
	if not open_rooms.is_empty():
		return open_rooms[plan._rng.randi_range(0, open_rooms.size() - 1)]
	return Rect2i()


static func _pick_quadrant_angle(
	plan: WorldPlan,
	parent: Rect2i,
	placed_count: int,
	q_sign: Vector2i,
	nav_goal: Vector2,
	attempt: int,
) -> float:
	if attempt >= 18:
		return plan._rng.randf_range(-PI, PI)

	var parent_c: Vector2 = Vector2(parent.get_center())
	var to_goal: Vector2 = nav_goal - parent_c
	var base_angle: float = to_goal.angle() if to_goal.length_squared() > 1.0 else Vector2(q_sign).angle()
	var spread: float = 0.35 if (placed_count <= 3 or (placed_count >= 6 and placed_count <= 8)) else 0.55
	return base_angle + plan._rng.randf_range(-spread, spread)


static func _try_place_quadrant_child(
	plan: WorldPlan,
	parent_room: Rect2i,
	sector_idx: int,
	child_depth: int,
	angle: float,
	q_sign: Vector2i,
	force_compact: bool,
	placed_count: int = 0,
) -> Rect2i:
	var dir: Vector2 = Vector2.from_angle(angle)
	var size: Vector2i = (
		Vector2i(plan._rng.randi_range(16, 21), plan._rng.randi_range(16, 21)) if force_compact else RoomLayout.roll_room_size(plan._rng, child_depth)
	)
	var is_seam_stage: bool = placed_count <= 3 or (placed_count >= 6 and placed_count <= 8)
	if not force_compact and is_seam_stage:
		size = Vector2i(mini(size.x, 32), mini(size.y, 32))
	var extent_a: float = absf(dir.x) * float(parent_room.size.x) * 0.5 + absf(dir.y) * float(parent_room.size.y) * 0.5
	var extent_b: float = absf(dir.x) * float(size.x) * 0.5 + absf(dir.y) * float(size.y) * 0.5
	var max_gap: float = 9.0 if force_compact else WorldPlan.MAX_ROOM_GAP
	var step_dist: float = extent_a + extent_b + plan._rng.randf_range(WorldPlan.MIN_ROOM_GAP, max_gap)
	var center_pos: Vector2 = Vector2(parent_room.get_center()) + dir * step_dist
	var top_left: Vector2i = Vector2i(center_pos.round()) - Vector2i(Vector2(size) * 0.5)
	if is_seam_stage:
		if q_sign.x > 0 and top_left.x < WorldPlan.QUADRANT_SEAM_MARGIN and top_left.x >= -14:
			top_left.x = WorldPlan.QUADRANT_SEAM_MARGIN + plan._rng.randi_range(0, 3)
		elif q_sign.x < 0 and top_left.x + size.x > -WorldPlan.QUADRANT_SEAM_MARGIN and top_left.x + size.x <= 14:
			top_left.x = -WorldPlan.QUADRANT_SEAM_MARGIN - size.x - plan._rng.randi_range(0, 3)
		if q_sign.y > 0 and top_left.y < WorldPlan.QUADRANT_SEAM_MARGIN and top_left.y >= -14:
			top_left.y = WorldPlan.QUADRANT_SEAM_MARGIN + plan._rng.randi_range(0, 3)
		elif q_sign.y < 0 and top_left.y + size.y > -WorldPlan.QUADRANT_SEAM_MARGIN and top_left.y + size.y <= 14:
			top_left.y = -WorldPlan.QUADRANT_SEAM_MARGIN - size.y - plan._rng.randi_range(0, 3)
	var candidate: Rect2i = Rect2i(top_left, size)

	if not WorldPlan._is_inside_quadrant(candidate, q_sign):
		return Rect2i()
	if (
		plan._is_outside_world_bounds(candidate)
		or plan._overlaps_any_room(candidate)
		or WorldPlan._intersects_any_rect(candidate.grow(2), plan._reserved_pockets)
	):
		return Rect2i()

	var shape: WorldPlan.RoomShape = RoomLayout.pick_room_shape(plan._rng, size)
	var cutouts: Array[Rect2i] = RoomLayout.build_room_cutouts(plan._rng, candidate, shape)
	var segs: Array[Dictionary] = RoomLayout.plan_corridor(plan, parent_room, candidate, cutouts, sector_idx, false)
	if segs.is_empty():
		return Rect2i()
	for seg: Dictionary in segs:
		var seg_rect: Rect2i = seg[&"rect"]
		if not WorldPlan._is_inside_quadrant(seg_rect, q_sign):
			return Rect2i()

	if not plan.room_children.has(parent_room):
		plan.room_children[parent_room] = []
	plan.room_children[parent_room].append(candidate)
	plan._add_neighbor_edge(parent_room, candidate)
	plan._room_in_dirs[candidate] = dir
	plan._add_room_with_layout(candidate, child_depth, sector_idx, shape, cutouts)
	RoomLayout.commit_corridor(plan, segs, sector_idx)
	return candidate


static func collect_rects_chunks(rects: Array[Rect2i], chunk_size: int, padding: int = 1) -> Array[Vector2i]:
	var seen: Dictionary[Vector2i, bool] = {}
	var result: Array[Vector2i] = []
	for r: Rect2i in rects:
		var padded: Rect2i = r.grow(padding) if padding > 0 else r
		var min_cx: int = floori(float(padded.position.x) / float(chunk_size))
		var max_cx: int = floori(float(padded.end.x - 1) / float(chunk_size))
		var min_cy: int = floori(float(padded.position.y) / float(chunk_size))
		var max_cy: int = floori(float(padded.end.y - 1) / float(chunk_size))
		for cy: int in range(min_cy, max_cy + 1):
			for cx: int in range(min_cx, max_cx + 1):
				var coord: Vector2i = Vector2i(cx, cy)
				if not seen.has(coord):
					seen[coord] = true
					result.append(coord)
	return result
