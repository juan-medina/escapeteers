# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name WorldPlan
extends RefCounted

enum RoomArchetype {
	SLIME_PIT,
	BONE_SWARM,
	ARCHER_GARRISON,
	NECRO_CRYPT,
	ORC_BARRACKS,
	HOUND_KENNEL,
	BAT_ROOST,
	GHOSTFIRE_SANCTUM,
}

enum KeyColor {
	NONE = -1,
	BLUE = 0,
	GREEN = 1,
	YELLOW = 2,
	RED = 3,
}

enum RoomShape {
	RECTANGLE,
	CUT_CORNERS,
	PILLARED,
	CROSS,
	L_SHAPE,
	T_SHAPE,
}

enum FloorPattern {
	BORDER_TRIM,
	CROSSROADS,
	ARENA_RINGS,
	CHECKERED_COURT,
	PILLAR_PLINTHS,
}

enum RoomEventType {
	NONE,
	CLOSING_SPIKES,
	WAVE_AMBUSH,
	CURSED_OBELISKS,
	RUNE_PLATES,
	BOSS_LAIR,
}

const MAX_DEPTH: int = 15
const QUICK_MAX_DEPTH: int = 9
const WORLD_SIZE_TILES: int = 4096
const HALF_WORLD_SIZE: int = 2048

const HERO_ROOM_SIZE: Vector2i = Vector2i(18, 18)
const INITIAL_ROOM_COUNT: int = 3
const ROOM_PADDING: int = 6
const CORRIDOR_WIDTH: int = 4
const MAX_PLACEMENT_ATTEMPTS: int = 120
const LOOP_CONNECT_MAX_DISTANCE: float = 64.0
const MIN_ROOM_GAP: float = 6.0
const MAX_ROOM_GAP: float = 12.0
const SECTOR_TARGET_ROOMS: Array[int] = [9, 10, 10, 10, 10]
const TARGET_TOTAL_ROOMS: int = 50
const QUICK_TARGET_ROOMS: int = 30
const STARTER_ESCAPEE_COUNT: int = 2
const SECTOR_ESCAPEE_QUOTAS: Array[int] = [7, 11, 14, 16, 19]
const TARGET_TOTAL_ESCAPEES: int = 69
const QUICK_TARGET_ESCAPEES: int = 34
const QUADRANT_SEAM_MARGIN: int = 4
const MAX_GENERATION_ATTEMPTS: int = 16
const MAX_ROOM_DEGREE: int = 3
const MAX_LOOPS_PER_SECTOR: int = 1
const SPIKE_PHASE_GROUPS: int = 4
const TILE_SET_COUNT: int = 8

var run_seed: int = 0
var hero_room: Rect2i = Rect2i()
var rooms: Array[Rect2i] = []
var carve_rects: Array[Rect2i] = []
var spatial_grid: SpatialGrid = SpatialGrid.new()
var room_children: Dictionary[Rect2i, Array] = {}
var baked_chunks: Dictionary[Vector2i, Dictionary] = {}
var spike_tile_sets: Dictionary[Vector2i, int] = {}
var sector_gates: Array[SectorGatePlanner.SectorGate] = []
var sector_quadrants: Dictionary[int, Vector2i] = {}
var key_color_order: Array[KeyColor] = []
var local_shortcuts: Array[ShortcutTunnelPlanner.LocalShortcut] = []
var door_cell_codes: Dictionary[Vector2i, int] = {}
var shortcut_blocker_cells: Dictionary[Vector2i, int] = {}
var lever_cells: Dictionary[Vector2i, int] = {}
var no_prop_cells: Dictionary[Vector2i, bool] = {}
var protected_neck_rects: Array[Rect2i] = []
var room_event_types: Dictionary[Rect2i, RoomEventType] = {}
var closing_spike_hazards: Dictionary[Rect2i, ClosingSpikeHazard] = {}
var wave_ambushes: Dictionary[Rect2i, WaveAmbush] = {}
var obelisk_encounters: Dictionary[Rect2i, ObeliskEncounter] = {}
var rune_encounters: Dictionary[Rect2i, RunePlateEncounter] = {}
var boss_encounters: Dictionary[Rect2i, BossEncounter] = {}
var event_spike_cell_rooms: Dictionary[Vector2i, Rect2i] = {}
var corridor_coin_cells: Array[Vector2i] = []
var corridor_potion_spawns: Array[Dictionary] = []
var escape_exit_room: Rect2i = Rect2i()
var escape_exit_door_cell: Vector2i = Vector2i.ZERO
var escape_exit_cell: Vector2i = Vector2i.ZERO

var _room_depths: Dictionary[Rect2i, int] = {}
var _room_sectors: Dictionary[Rect2i, int] = {}
var _room_in_dirs: Dictionary[Rect2i, Vector2] = {}
var _room_archetypes: Dictionary[Rect2i, RoomArchetype] = {}
var _room_tile_sets: Dictionary[Rect2i, int] = {}
var _room_shapes: Dictionary[Rect2i, RoomShape] = {}
var _room_floor_patterns: Dictionary[Rect2i, FloorPattern] = {}
var _room_pillars: Dictionary[Rect2i, Array] = {}
var _room_neighbors: Dictionary[Rect2i, Array] = {}
var _room_enemy_quotas: Dictionary[Rect2i, int] = {}
var _room_companion_spawns: Dictionary[Rect2i, Array] = {}
var _room_grid: SpatialGrid = SpatialGrid.new()
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _candle_post_bases: Dictionary[Vector2i, bool] = {}
var _candle_post_tops: Dictionary[Vector2i, bool] = {}
var _spike_cells: Dictionary[Vector2i, int] = {}
var _corridor_segments: Array[Dictionary] = []
var _corridor_rects: Array[Rect2i] = []
var _corridor_sectors: Array[int] = []
var _all_pillars: Array[Rect2i] = []
var _cut_corner_rects: Array[Rect2i] = []
var _reserved_pockets: Array[Rect2i] = []
var _carve_rect_sectors: Array[int] = []
var _next_spike_group: int = 0


static func get_target_wing_count(max_depth: int) -> int:
	if max_depth == QUICK_MAX_DEPTH:
		return 2
	return BossEncounter.WING_COUNT


static func get_target_room_count(max_depth: int) -> int:
	if max_depth == QUICK_MAX_DEPTH:
		return QUICK_TARGET_ROOMS
	return TARGET_TOTAL_ROOMS


static func get_target_escapee_count(max_depth: int) -> int:
	if max_depth == QUICK_MAX_DEPTH:
		return QUICK_TARGET_ESCAPEES
	return TARGET_TOTAL_ESCAPEES


func generate(seed_val: int = 0, max_depth: int = MAX_DEPTH) -> void:
	var base_seed: int = seed_val
	if base_seed == 0:
		_rng.randomize()
		base_seed = int(_rng.seed)

	for attempt: int in range(MAX_GENERATION_ATTEMPTS):
		var attempt_seed: int = base_seed if attempt == 0 else (base_seed + attempt * 7919)
		_generate_once(attempt_seed, max_depth)
		run_seed = base_seed
		if _is_plan_valid(max_depth):
			return

	push_error(&"WorldPlan solvability/budget check failed for seed %d" % run_seed)


func _is_plan_valid(max_depth: int) -> bool:
	if not SectorGatePlanner.verify_solvability(self):
		return false
	if max_depth == QUICK_MAX_DEPTH or max_depth >= MAX_DEPTH:
		if rooms.size() != get_target_room_count(max_depth) - 1 or sector_gates.size() != get_target_wing_count(max_depth):
			return false
		if boss_encounters.size() != get_target_wing_count(max_depth) or escape_exit_room.size == Vector2i.ZERO:
			return false
		if SpikePlanner.get_total_escapee_count(self) != get_target_escapee_count(max_depth):
			return false
	return true


func _generate_once(attempt_seed: int, max_depth: int) -> void:
	_rng.seed = attempt_seed
	run_seed = attempt_seed

	rooms.clear()
	carve_rects.clear()
	spatial_grid.clear()
	room_children.clear()
	baked_chunks.clear()
	spike_tile_sets.clear()
	sector_gates.clear()
	sector_quadrants.clear()
	key_color_order.clear()
	local_shortcuts.clear()
	door_cell_codes.clear()
	shortcut_blocker_cells.clear()
	lever_cells.clear()
	no_prop_cells.clear()
	protected_neck_rects.clear()
	room_event_types.clear()
	closing_spike_hazards.clear()
	wave_ambushes.clear()
	obelisk_encounters.clear()
	rune_encounters.clear()
	boss_encounters.clear()
	event_spike_cell_rooms.clear()
	corridor_coin_cells.clear()
	corridor_potion_spawns.clear()
	escape_exit_room = Rect2i()
	escape_exit_door_cell = Vector2i.ZERO
	escape_exit_cell = Vector2i.ZERO
	_room_grid.clear()
	_room_depths.clear()
	_room_sectors.clear()
	_room_in_dirs.clear()
	_room_archetypes.clear()
	_room_tile_sets.clear()
	_room_shapes.clear()
	_room_floor_patterns.clear()
	_room_pillars.clear()
	_room_neighbors.clear()
	_room_enemy_quotas.clear()
	_room_companion_spawns.clear()
	_candle_post_bases.clear()
	_candle_post_tops.clear()
	_spike_cells.clear()
	_corridor_segments.clear()
	_corridor_rects.clear()
	_corridor_sectors.clear()
	_all_pillars.clear()
	_cut_corner_rects.clear()
	_reserved_pockets.clear()
	_carve_rect_sectors.clear()
	_next_spike_group = 0

	_create_hero_room()
	SectorGatePlanner.generate_dungeon_sectors(self, max_depth)
	ShortcutTunnelPlanner.plan_local_shortcuts(self)
	_prune_clipped_pillars()
	_color_room_graph()
	RoomLayout.eliminate_narrow_gaps(self)
	_assign_wing_tile_sets()
	BossEncounter.plan_wing_boss_lairs(self)
	RoomLayout.plan_escape_exit_room(self)
	for room: Rect2i in rooms:
		_plan_candle_posts_for_room(room)
	SpikePlanner.plan_special_event_rooms(self)
	SpikePlanner.plan_companion_spawns(self)
	SpikePlanner.plan_hazards(self)
	CorridorLootPlanner.plan_loot(self)


func is_floor(cell: Vector2i) -> bool:
	if absi(cell.x) >= HALF_WORLD_SIZE or absi(cell.y) >= HALF_WORLD_SIZE:
		return false
	return spatial_grid.has_point(cell, carve_rects)


func get_child_rooms(parent_room: Rect2i) -> Array:
	if room_children.has(parent_room):
		return room_children[parent_room]
	return []


func get_depth_rooms(depth: int) -> Array[Rect2i]:
	var result: Array[Rect2i] = []
	for room: Rect2i in rooms:
		if get_room_depth(room) == depth:
			result.append(room)
	return result


func get_room_depth(room: Rect2i) -> int:
	if _room_depths.has(room):
		return _room_depths[room]
	var dist: float = Vector2(room.get_center()).length()
	return maxi(1, int(dist / 50.0))


func get_room_tier(room: Rect2i) -> int:
	var depth: int = get_room_depth(room)
	if depth <= 1:
		return 1
	if depth <= 3:
		return 2
	return 3


func get_room_archetype(room: Rect2i) -> RoomArchetype:
	if _room_archetypes.has(room):
		return _room_archetypes[room]
	return RoomArchetype.SLIME_PIT


func _get_room_sector(room: Rect2i) -> int:
	return _room_sectors.get(room, 0)


func is_event_room(room: Rect2i) -> bool:
	return room_event_types.get(room, RoomEventType.NONE) != RoomEventType.NONE


func are_all_doors_unlocked(color: KeyColor) -> bool:
	for gate: SectorGatePlanner.SectorGate in sector_gates:
		if gate.color == color and not gate.door_unlocked:
			return false
	return true


func get_room_tile_set(room: Rect2i) -> int:
	return _room_tile_sets.get(room, 1)


func get_cell_tile_set(cell: Vector2i) -> int:
	var room: Rect2i = get_room_at(cell)
	if room.size != Vector2i.ZERO:
		return _room_tile_sets.get(room, 1)

	var best_room: Rect2i = hero_room
	var best_dist_sq: int = _dist_sq_to_rect(cell, hero_room)
	if best_dist_sq <= 2:
		return _room_tile_sets.get(best_room, 1)
	for idx: int in _room_grid.get_candidate_ids_for_rect(Rect2i(cell - Vector2i(64, 64), Vector2i(128, 128))):
		var dist_sq: int = _dist_sq_to_rect(cell, rooms[idx])
		if dist_sq < best_dist_sq:
			best_dist_sq = dist_sq
			best_room = rooms[idx]
			if best_dist_sq <= 2:
				break
	return _room_tile_sets.get(best_room, 1)


static func _dist_sq_to_rect(cell: Vector2i, rect: Rect2i) -> int:
	var dx: int = maxi(rect.position.x - cell.x, maxi(0, cell.x - (rect.end.x - 1)))
	var dy: int = maxi(rect.position.y - cell.y, maxi(0, cell.y - (rect.end.y - 1)))
	return dx * dx + dy * dy


func _color_room_graph() -> void:
	var all_colors: Array[RoomArchetype] = [
		RoomArchetype.SLIME_PIT,
		RoomArchetype.BONE_SWARM,
		RoomArchetype.ARCHER_GARRISON,
		RoomArchetype.NECRO_CRYPT,
		RoomArchetype.ORC_BARRACKS,
		RoomArchetype.HOUND_KENNEL,
		RoomArchetype.BAT_ROOST,
		RoomArchetype.GHOSTFIRE_SANCTUM,
	]
	var necro_at_depth: Dictionary[int, int] = {}
	for room: Rect2i in rooms:
		if _room_archetypes.has(room):
			continue
		var depth: int = get_room_depth(room)
		var sector: int = _get_room_sector(room)
		var forbidden: Array[RoomArchetype] = _get_neighbor_archetypes(room)
		var candidates: Array[RoomArchetype] = []
		for color: RoomArchetype in all_colors:
			if _get_archetype_weight_for_sector(color, sector) <= 0:
				continue
			if depth <= 1 and color == RoomArchetype.NECRO_CRYPT:
				continue
			if not forbidden.has(color):
				candidates.append(color)
		if candidates.is_empty():
			for color: RoomArchetype in all_colors:
				if _get_archetype_weight_for_sector(color, sector) <= 0:
					continue
				if depth <= 1 and color == RoomArchetype.NECRO_CRYPT:
					continue
				candidates.append(color)
		if candidates.is_empty():
			candidates.append_array(all_colors)
		var needs_necro: bool = not necro_at_depth.has(depth)
		var chosen: RoomArchetype = _pick_weighted_archetype(candidates, depth, sector, needs_necro)
		_room_archetypes[room] = chosen
		_apply_archetype_quota_multiplier(room, chosen)
		if chosen == RoomArchetype.NECRO_CRYPT:
			necro_at_depth[depth] = (necro_at_depth[depth] + 1) if necro_at_depth.has(depth) else 1


func _get_neighbor_archetypes(room: Rect2i) -> Array[RoomArchetype]:
	var used: Array[RoomArchetype] = []
	if not _room_neighbors.has(room):
		return used
	var neighbors: Array = _room_neighbors[room]
	for n_var: Variant in neighbors:
		if n_var is Rect2i:
			var n_room: Rect2i = n_var
			if _room_archetypes.has(n_room):
				var arch: RoomArchetype = _room_archetypes[n_room]
				if not used.has(arch):
					used.append(arch)
	return used


func _pick_weighted_archetype(candidates: Array[RoomArchetype], depth: int, sector: int, needs_necro: bool) -> RoomArchetype:
	if depth >= 2 and needs_necro and candidates.has(RoomArchetype.NECRO_CRYPT):
		return RoomArchetype.NECRO_CRYPT
	var total_weight: int = 0
	for c: RoomArchetype in candidates:
		total_weight += _get_archetype_weight_for_sector(c, sector)
	var roll: int = _rng.randi_range(1, maxi(1, total_weight))
	var accum: int = 0
	var chosen: RoomArchetype = candidates[0]
	for c: RoomArchetype in candidates:
		accum += _get_archetype_weight_for_sector(c, sector)
		if roll <= accum:
			chosen = c
			break
	return chosen


func _apply_archetype_quota_multiplier(room: Rect2i, archetype: RoomArchetype) -> void:
	var base_quota: int = get_room_enemy_quota(room)
	var mult: float = 1.0
	match archetype:
		RoomArchetype.ORC_BARRACKS:
			mult = 0.65
		RoomArchetype.GHOSTFIRE_SANCTUM:
			mult = 0.70
		RoomArchetype.HOUND_KENNEL:
			mult = 0.95
		RoomArchetype.BAT_ROOST:
			mult = 1.25
	if not is_equal_approx(mult, 1.0):
		_room_enemy_quotas[room] = clampi(roundi(float(base_quota) * mult), 4, 60)


static func _get_archetype_weight_for_sector(archetype: RoomArchetype, sector: int) -> int:
	match sector:
		0:
			match archetype:
				RoomArchetype.SLIME_PIT:
					return 20
				RoomArchetype.BONE_SWARM:
					return 25
				RoomArchetype.ARCHER_GARRISON:
					return 20
				RoomArchetype.NECRO_CRYPT:
					return 20
				RoomArchetype.BAT_ROOST:
					return 20
				_:
					return 0
		1:
			match archetype:
				RoomArchetype.ORC_BARRACKS:
					return 25
				RoomArchetype.HOUND_KENNEL:
					return 25
				RoomArchetype.BONE_SWARM:
					return 15
				RoomArchetype.ARCHER_GARRISON:
					return 15
				RoomArchetype.NECRO_CRYPT:
					return 25
				RoomArchetype.SLIME_PIT:
					return 10
				RoomArchetype.BAT_ROOST:
					return 15
				_:
					return 0
		2:
			match archetype:
				RoomArchetype.GHOSTFIRE_SANCTUM:
					return 25
				RoomArchetype.HOUND_KENNEL:
					return 20
				RoomArchetype.BAT_ROOST:
					return 20
				RoomArchetype.NECRO_CRYPT:
					return 25
				RoomArchetype.ORC_BARRACKS:
					return 15
				RoomArchetype.ARCHER_GARRISON:
					return 12
				RoomArchetype.SLIME_PIT:
					return 10
				_:
					return 8
		3:
			match archetype:
				RoomArchetype.GHOSTFIRE_SANCTUM:
					return 25
				RoomArchetype.ORC_BARRACKS:
					return 22
				RoomArchetype.NECRO_CRYPT:
					return 25
				RoomArchetype.HOUND_KENNEL:
					return 20
				RoomArchetype.BAT_ROOST:
					return 15
				RoomArchetype.ARCHER_GARRISON:
					return 12
				_:
					return 8
		_:
			match archetype:
				RoomArchetype.GHOSTFIRE_SANCTUM:
					return 24
				RoomArchetype.ORC_BARRACKS:
					return 24
				RoomArchetype.HOUND_KENNEL:
					return 20
				RoomArchetype.BAT_ROOST:
					return 18
				RoomArchetype.NECRO_CRYPT:
					return 24
				RoomArchetype.ARCHER_GARRISON:
					return 10
				_:
					return 8


func _add_neighbor_edge(room_a: Rect2i, room_b: Rect2i) -> void:
	if not _room_neighbors.has(room_a):
		_room_neighbors[room_a] = []
	if not _room_neighbors[room_a].has(room_b):
		_room_neighbors[room_a].append(room_b)
	if not _room_neighbors.has(room_b):
		_room_neighbors[room_b] = []
	if not _room_neighbors[room_b].has(room_a):
		_room_neighbors[room_b].append(room_a)


func get_room_enemy_quota(room: Rect2i) -> int:
	if _room_enemy_quotas.has(room):
		return _room_enemy_quotas[room]
	var depth: int = get_room_depth(room)
	var area_factor: float = float(room.size.x * room.size.y) / (28.0 * 28.0)
	var steps: int = depth - 1
	var base_min: int = 4 + steps * 3 + floori(float(steps * steps) / 8.0)
	var base_max: int = 6 + steps * 4 + floori(float(steps * steps) / 5.0)
	var scaled_min: int = int(roundf(float(base_min) * clampf(area_factor * 0.65, 0.8, 2.2)))
	var scaled_max: int = int(roundf(float(base_max) * clampf(area_factor * 0.65, 0.8, 2.2)))
	var quota: int = clampi(_rng.randi_range(scaled_min, maxi(scaled_min, scaled_max)), 4, 48)
	_room_enemy_quotas[room] = quota
	return quota


func get_companion_spawns_for_room(room: Rect2i) -> Array:
	if is_event_room(room):
		return []
	return _room_companion_spawns.get(room, [])


func get_room_at(cell: Vector2i) -> Rect2i:
	if hero_room.has_point(cell):
		return hero_room
	var candidate_ids: Array = _room_grid.get_candidate_ids_for_point(cell)
	for idx: int in candidate_ids:
		if idx >= 0 and idx < rooms.size():
			if rooms[idx].has_point(cell):
				return rooms[idx]
	return Rect2i()


func is_candle_post_top(cell: Vector2i) -> bool:
	return _candle_post_tops.has(cell)


func is_candle_post_base(cell: Vector2i) -> bool:
	return _candle_post_bases.has(cell)


func is_spike_cell(cell: Vector2i) -> bool:
	return _spike_cells.has(cell)


func get_spike_group(cell: Vector2i) -> int:
	return _spike_cells.get(cell, 0)


func get_floor_plate_index(cell: Vector2i) -> int:
	var room: Rect2i = get_room_at(cell)
	if room.size == Vector2i.ZERO:
		return -1

	var pattern: FloorPattern = _room_floor_patterns.get(room, FloorPattern.BORDER_TRIM)
	if pattern == FloorPattern.PILLAR_PLINTHS:
		var plinth_idx: int = _get_pillar_plinth_plate(cell, room)
		if plinth_idx >= 0:
			return plinth_idx

	if not _is_wall_buffer_free(cell):
		return -1

	var center: Vector2i = room.get_center()
	var result: int = -1
	match pattern:
		FloorPattern.BORDER_TRIM, FloorPattern.PILLAR_PLINTHS:
			result = 0 if _is_border_trim_cell(cell, room) else -1
		FloorPattern.CROSSROADS:
			var dx: int = absi(cell.x - center.x)
			var dy: int = absi(cell.y - center.y)
			var cheb: int = maxi(dx, dy)
			if cheb == 3:
				result = 0
			elif cheb > 3 and (dx == 2 or dy == 2):
				result = 1
		FloorPattern.ARENA_RINGS:
			var cheb: int = maxi(absi(cell.x - center.x), absi(cell.y - center.y))
			if cheb == 4:
				result = 0
			elif mini(room.size.x, room.size.y) >= 24 and cheb == 8:
				result = 1
		FloorPattern.CHECKERED_COURT:
			if absi(cell.x - center.x) % 3 == 0 and absi(cell.y - center.y) % 3 == 0:
				result = 2 if absi(cell.x + cell.y) % 2 == 0 else 3
	return result


func _get_pillar_plinth_plate(cell: Vector2i, room: Rect2i) -> int:
	if not is_floor(cell) or not is_floor(cell + Vector2i(0, -1)):
		return -1
	var pillars: Array = _room_pillars.get(room, [])
	for p_var: Variant in pillars:
		if p_var is Rect2i:
			var p: Rect2i = p_var
			var ring: Rect2i = Rect2i(p.position.x - 1, p.position.y - 1, p.size.x + 2, p.size.y + 3)
			if ring.has_point(cell):
				var on_side: bool = cell.x == ring.position.x or cell.x == ring.end.x - 1
				var on_cap: bool = cell.y == ring.position.y or cell.y == ring.end.y - 1
				return 2 if (on_side and on_cap) else 0
	return -1


func _is_wall_buffer_free(cell: Vector2i) -> bool:
	return (
		is_floor(cell)
		and is_floor(cell + Vector2i(0, -1))
		and is_floor(cell + Vector2i(0, -2))
		and is_floor(cell + Vector2i(0, 1))
		and is_floor(cell + Vector2i(-1, 0))
		and is_floor(cell + Vector2i(1, 0))
	)


func _is_border_trim_cell(cell: Vector2i, room: Rect2i) -> bool:
	var room_pillars: Array = _room_pillars.get(room, [])
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if (dx != 0 or dy != 0) and not _is_wall_buffer_free(cell + Vector2i(dx, dy)):
				var n_cell: Vector2i = cell + Vector2i(dx, dy)
				var in_pillar: bool = false
				for p_var: Variant in room_pillars:
					var p: Rect2i = p_var
					if Rect2i(p.position.x - 1, p.position.y - 1, p.size.x + 2, p.size.y + 3).has_point(n_cell):
						in_pillar = true
						break
				if not in_pillar:
					return true
	return false


func _create_hero_room() -> void:
	var top_left: Vector2i = Vector2i(Vector2(-HERO_ROOM_SIZE) * 0.5)
	hero_room = Rect2i(top_left, HERO_ROOM_SIZE)
	_room_depths[hero_room] = 0
	_room_sectors[hero_room] = 0
	_room_tile_sets[hero_room] = _rng.randi_range(0, TILE_SET_COUNT - 1)
	_room_shapes[hero_room] = RoomShape.RECTANGLE
	_room_floor_patterns[hero_room] = FloorPattern.ARENA_RINGS
	_add_carve_rect(hero_room, 0)


func _get_room_degree(room: Rect2i) -> int:
	if not _room_neighbors.has(room):
		return 0
	return _room_neighbors[room].size()


static func _is_inside_quadrant(rect: Rect2i, q_sign: Vector2i) -> bool:
	if q_sign.x > 0 and rect.position.x < QUADRANT_SEAM_MARGIN:
		return false
	if q_sign.x < 0 and rect.end.x > -QUADRANT_SEAM_MARGIN:
		return false
	if q_sign.y > 0 and rect.position.y < QUADRANT_SEAM_MARGIN:
		return false
	if q_sign.y < 0 and rect.end.y > -QUADRANT_SEAM_MARGIN:
		return false
	return true


static func _compute_depth_for_hop(sector_idx: int, hop: int, max_depth: int) -> int:
	var raw_depth: int = 15
	match sector_idx:
		0:
			raw_depth = 1 if hop <= 1 else (2 if hop == 2 else 3)
		1:
			raw_depth = 4 if hop == 0 else (5 if hop <= 2 else 6)
		2:
			raw_depth = 7 if hop == 0 else (8 if hop <= 2 else 9)
		3:
			raw_depth = 10 if hop == 0 else (11 if hop <= 2 else 12)
		_:
			raw_depth = 13 if hop == 0 else (14 if hop <= 2 else 15)
	return mini(raw_depth, max_depth)


func _add_room(room: Rect2i, depth: int, sector_idx: int = -1) -> void:
	var shape: RoomShape = RoomLayout.pick_room_shape(_rng, room.size)
	var cutouts: Array[Rect2i] = RoomLayout.build_room_cutouts(_rng, room, shape)
	var resolved_sector: int = sector_idx if sector_idx >= 0 else SectorGatePlanner.get_sector_for_depth(depth)
	_add_room_with_layout(room, depth, resolved_sector, shape, cutouts)


func _add_room_with_layout(
	room: Rect2i,
	depth: int,
	sector_idx: int,
	shape: RoomShape,
	cutouts: Array[Rect2i],
) -> void:
	rooms.append(room)
	_room_depths[room] = depth
	_room_sectors[room] = sector_idx
	_room_tile_sets[room] = _rng.randi_range(0, TILE_SET_COUNT - 1)
	_room_shapes[room] = shape
	_room_floor_patterns[room] = RoomLayout.pick_floor_pattern(_rng, shape)

	_room_grid.add_rect(rooms.size() - 1, room)
	RoomLayout.carve_room_layout(self, room, shape, cutouts)
	get_room_enemy_quota(room)


func _prune_clipped_pillars() -> void:
	for room: Rect2i in rooms:
		if not _room_pillars.has(room):
			continue
		var pillars: Array = _room_pillars[room]
		var kept: Array[Rect2i] = []
		for p_var: Variant in pillars:
			if p_var is Rect2i:
				var p: Rect2i = p_var
				var padded: Rect2i = p.grow(1)
				var touched: bool = false
				for c_rect: Rect2i in _corridor_rects:
					if c_rect.intersects(padded):
						touched = true
						break
				if touched:
					var room_sector: int = _room_sectors.get(room, 0)
					_add_carve_rect(p, room_sector)
					_all_pillars.erase(p)
				else:
					kept.append(p)
		_room_pillars[room] = kept


func _add_carve_rect(rect: Rect2i, sector_idx: int = 0) -> void:
	carve_rects.append(rect)
	_carve_rect_sectors.append(sector_idx)
	spatial_grid.add_rect(carve_rects.size() - 1, rect)


func _plan_candle_posts_for_room(room: Rect2i) -> void:
	var cols: int = maxi(1, roundi(float(room.size.x - 6) / 14.0))
	var rows: int = maxi(1, roundi(float(room.size.y - 6) / 14.0))
	var center: Vector2i = room.get_center()

	var step_x: float = float(room.size.x - 6) / float(cols + 1)
	var step_y: float = float(room.size.y - 6) / float(rows + 1)
	var nudges: Array[Vector2i] = [Vector2i.ZERO, Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2), Vector2i(2, 2), Vector2i(-2, -2)]

	for r_idx: int in range(rows):
		var target_y: int = room.position.y + 3 + int(roundf(float(r_idx + 1) * step_y))
		for c_idx: int in range(cols):
			var target_x: int = room.position.x + 3 + int(roundf(float(c_idx + 1) * step_x))
			var base_cell: Vector2i = Vector2i(target_x, target_y)

			if base_cell.distance_squared_to(center) <= 6:
				base_cell.x += 2 if (c_idx % 2 == 0) else -2

			for offset: Vector2i in nudges:
				var candidate: Vector2i = base_cell + offset
				if _is_valid_candle_base(candidate, center):
					_candle_post_bases[candidate] = true
					_candle_post_tops[candidate + Vector2i(0, -1)] = true
					break


func _is_valid_candle_base(cell: Vector2i, center: Vector2i) -> bool:
	if cell.distance_squared_to(center) <= 6 or no_prop_cells.has(cell):
		return false
	var top_cell: Vector2i = cell + Vector2i(0, -1)
	if no_prop_cells.has(top_cell):
		return false
	if not is_floor(cell) or not is_floor(top_cell) or not is_floor(top_cell + Vector2i(0, -1)):
		return false
	return not _is_near_pillar(cell, 1) and not _is_near_pillar(top_cell, 1)


func _is_near_pillar(cell: Vector2i, margin: int) -> bool:
	for p: Rect2i in _all_pillars:
		if p.grow(margin).has_point(cell):
			return true
	return false


func has_candle_post_near(cell: Vector2i, radius_sq: int = 81) -> bool:
	return _has_cell_near(cell, _candle_post_tops, radius_sq)


static func _has_cell_near(cell: Vector2i, lookup: Dictionary, radius_sq: int) -> bool:
	var r: int = int(ceilf(sqrt(float(radius_sq))))
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			if dx * dx + dy * dy <= radius_sq:
				if lookup.has(cell + Vector2i(dx, dy)):
					return true
	return false


func _overlaps_any_room(candidate: Rect2i) -> bool:
	if hero_room.grow(ROOM_PADDING).intersects(candidate):
		return true
	if _room_grid.intersects_any(candidate, rooms, ROOM_PADDING):
		return true
	return _intersects_any_rect(candidate.grow(3), _corridor_rects)


func _is_outside_world_bounds(rect: Rect2i) -> bool:
	var limit: int = HALF_WORLD_SIZE - ROOM_PADDING - 100
	return absi(rect.position.x) > limit or absi(rect.position.y) > limit or absi(rect.end.x) > limit or absi(rect.end.y) > limit


func _add_horizontal_corridor_rect(x_start: int, x_end: int, y: int, half_width: int, sector_idx: int = 0) -> void:
	var min_x: int = mini(x_start, x_end)
	var max_x: int = maxi(x_start, x_end)
	var rect: Rect2i = Rect2i(min_x, y - half_width, (max_x - min_x) + 1, half_width * 2 + 1)
	_add_carve_rect(rect, sector_idx)
	_corridor_rects.append(rect)
	_corridor_sectors.append(sector_idx)
	_corridor_segments.append({&"is_horizontal": true, &"min": min_x, &"max": max_x, &"fixed": y, &"half_width": half_width})


func _add_vertical_corridor_rect(y_start: int, y_end: int, x: int, half_width: int, sector_idx: int = 0) -> void:
	var min_y: int = mini(y_start, y_end)
	var max_y: int = maxi(y_start, y_end)
	var rect: Rect2i = Rect2i(x - half_width, min_y, half_width * 2 + 1, (max_y - min_y) + 1)
	_add_carve_rect(rect, sector_idx)
	_corridor_rects.append(rect)
	_corridor_sectors.append(sector_idx)
	_corridor_segments.append({&"is_horizontal": false, &"min": min_y, &"max": max_y, &"fixed": x, &"half_width": half_width})


static func _intersects_any_point(point: Vector2i, rects: Array[Rect2i]) -> bool:
	for other: Rect2i in rects:
		if other.has_point(point):
			return true
	return false


static func _intersects_any_rect(rect: Rect2i, rects: Array[Rect2i]) -> bool:
	for other: Rect2i in rects:
		if rect.intersects(other):
			return true
	return false


func _commit_spike_cells(cells: Array[Vector2i]) -> void:
	var group_id: int = _next_spike_group % SPIKE_PHASE_GROUPS
	_next_spike_group += 1
	for cell: Vector2i in cells:
		_spike_cells[cell] = group_id
		spike_tile_sets[cell] = get_cell_tile_set(cell)


func _assign_wing_tile_sets() -> void:
	var hero_ts: int = _room_tile_sets.get(hero_room, 0)
	var assigned: Dictionary[Rect2i, bool] = {hero_room: true}

	var s0_wings: Array[Rect2i] = []
	for child_var: Variant in get_child_rooms(hero_room):
		if child_var is Rect2i:
			var child: Rect2i = child_var
			if _room_sectors.get(child, -1) == 0:
				s0_wings.append(child)

	var s0_pool: Array[int] = _build_shuffled_tile_set_pool(hero_ts)
	for i: int in range(s0_wings.size()):
		_propagate_wing_tile_set(s0_wings[i], 0, s0_pool[i % s0_pool.size()], assigned)

	var quad_pool: Array[int] = _build_shuffled_tile_set_pool(hero_ts)
	for s_idx: int in range(1, 5):
		var q_ts: int = quad_pool[(s_idx - 1) % quad_pool.size()]
		for room: Rect2i in rooms:
			if _room_sectors.get(room, -1) == s_idx:
				_room_tile_sets[room] = q_ts
				assigned[room] = true

	for room: Rect2i in rooms:
		if not assigned.has(room):
			var r_sec: int = _room_sectors.get(room, 0)
			for n_var: Variant in _room_neighbors.get(room, []):
				if n_var is Rect2i:
					var nb: Rect2i = n_var
					if _room_sectors.get(nb, -1) == r_sec and assigned.has(nb):
						_room_tile_sets[room] = _room_tile_sets[nb]
						assigned[room] = true
						break


func _build_shuffled_tile_set_pool(excluded: int) -> Array[int]:
	var pool: Array[int] = []
	for ts: int in range(TILE_SET_COUNT):
		if ts != excluded:
			pool.append(ts)
	for i: int in range(pool.size() - 1, 0, -1):
		var swap_idx: int = _rng.randi_range(0, i)
		var tmp: int = pool[i]
		pool[i] = pool[swap_idx]
		pool[swap_idx] = tmp
	return pool


func _propagate_wing_tile_set(
	root_room: Rect2i,
	sector_idx: int,
	tile_set: int,
	assigned: Dictionary[Rect2i, bool],
) -> void:
	var queue: Array[Rect2i] = [root_room]
	var head: int = 0
	while head < queue.size():
		var cur: Rect2i = queue[head]
		head += 1
		if assigned.has(cur):
			continue
		assigned[cur] = true
		_room_tile_sets[cur] = tile_set
		for child_var: Variant in get_child_rooms(cur):
			if child_var is Rect2i:
				var child: Rect2i = child_var
				if _room_sectors.get(child, -1) == sector_idx and not assigned.has(child):
					queue.append(child)
		for n_var: Variant in _room_neighbors.get(cur, []):
			if n_var is Rect2i:
				var nb: Rect2i = n_var
				if _room_sectors.get(nb, -1) == sector_idx and not assigned.has(nb):
					queue.append(nb)
