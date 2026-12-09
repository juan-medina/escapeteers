# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Non-cheating fog-of-war routing and human reaction/decision pacing for autoplay duration calibration.
class_name AutoplayHuman
extends RefCounted

const MODE_NONE: String = "none"
const MODE_NOVICE: String = "novice"
const MODE_EXPERIENCED: String = "experienced"
const MODE_VETERAN: String = "veteran"

const VALID_MODES: Array[String] = [MODE_NONE, MODE_NOVICE, MODE_EXPERIENCED, MODE_VETERAN]

const MODE_CONFIGS: Dictionary[String, Dictionary] = {
	MODE_NOVICE:
	{
		&"entry_min": 0.65,
		&"entry_max": 1.35,
		&"revisit_min": 0.15,
		&"revisit_max": 0.35,
		&"decision_min": 1.20,
		&"decision_max": 2.60,
		&"post_combat_min": 0.50,
		&"post_combat_max": 1.10,
		&"travel_int_min": 9.0,
		&"travel_int_max": 15.0,
		&"travel_dur_min": 0.25,
		&"travel_dur_max": 0.50,
		&"steer_drift": 0.22,
		&"wrong_turn": 0.45,
		&"sc_open": 0.45,
		&"sc_use": 0.55,
		&"menu_recruit": 7.0,
		&"menu_level_up": 6.0,
		&"menu_map_check": 4.0,
	},
	MODE_EXPERIENCED:
	{
		&"entry_min": 0.25,
		&"entry_max": 0.55,
		&"revisit_min": 0.0,
		&"revisit_max": 0.0,
		&"decision_min": 0.40,
		&"decision_max": 0.90,
		&"post_combat_min": 0.20,
		&"post_combat_max": 0.45,
		&"travel_int_min": 18.0,
		&"travel_int_max": 28.0,
		&"travel_dur_min": 0.15,
		&"travel_dur_max": 0.30,
		&"steer_drift": 0.12,
		&"wrong_turn": 0.15,
		&"sc_open": 0.85,
		&"sc_use": 0.85,
		&"menu_recruit": 3.5,
		&"menu_level_up": 3.0,
		&"menu_map_check": 2.0,
	},
	MODE_VETERAN:
	{
		&"entry_min": 0.08,
		&"entry_max": 0.18,
		&"revisit_min": 0.0,
		&"revisit_max": 0.0,
		&"decision_min": 0.10,
		&"decision_max": 0.25,
		&"post_combat_min": 0.05,
		&"post_combat_max": 0.12,
		&"travel_int_min": 0.0,
		&"travel_int_max": 0.0,
		&"travel_dur_min": 0.0,
		&"travel_dur_max": 0.0,
		&"steer_drift": 0.04,
		&"wrong_turn": 0.05,
		&"sc_open": 1.00,
		&"sc_use": 1.00,
		&"menu_recruit": 1.5,
		&"menu_level_up": 1.2,
		&"menu_map_check": 1.0,
	},
}

var mode: String = MODE_NONE
var map_checks_count: int = 0

var _cfg: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _pause_timer: float = 0.0
var _travel_hesitate_timer: float = 0.0
var _drift_phase: float = 0.0
var _open_shortcuts: Dictionary[int, bool] = {}
var _use_shortcuts: Dictionary[int, bool] = {}


func setup(human_mode: String, map: Map, run_seed: int) -> void:
	var norm_mode: String = human_mode.to_lower()
	mode = norm_mode if MODE_CONFIGS.has(norm_mode) else MODE_NONE
	map_checks_count = 0
	_pause_timer = 0.0
	_travel_hesitate_timer = 0.0
	_open_shortcuts.clear()
	_use_shortcuts.clear()
	if not is_enabled():
		_cfg = {}
		return

	_cfg = MODE_CONFIGS[mode]
	_rng = RandomNumberGenerator.new()
	_rng.seed = run_seed * 2654435761 + 17
	_drift_phase = _rng.randf_range(0.0, TAU)
	var sc_open_chance: float = _cfg[&"sc_open"]
	var sc_use_chance: float = _cfg[&"sc_use"]
	for i: int in range(map.plan.local_shortcuts.size()):
		_open_shortcuts[i] = _rng.randf() < sc_open_chance
		_use_shortcuts[i] = _rng.randf() < sc_use_chance
	_schedule_next_travel_hesitate()


func is_enabled() -> bool:
	return mode != MODE_NONE


func is_exit_known(bot: AutoplayBot, game: Game, map: Map) -> bool:
	if not is_enabled():
		return true
	if is_room_known(game, map, bot._visited_rooms, map.plan.escape_exit_room):
		return true
	return is_cell_revealed(game, map.plan.escape_exit_door_cell)


func is_paused() -> bool:
	return is_enabled() and _pause_timer > 0.0


func tick(delta: float, in_hazard_or_boss: bool, is_moving: bool) -> void:
	if not is_enabled():
		return
	if in_hazard_or_boss:
		_pause_timer = 0.0
		return
	if _pause_timer > 0.0:
		_pause_timer = maxf(0.0, _pause_timer - delta)
		return
	var int_max: float = _cfg[&"travel_int_max"]
	if int_max > 0.0 and is_moving:
		_travel_hesitate_timer -= delta
		if _travel_hesitate_timer <= 0.0:
			_queue_pause(_cfg[&"travel_dur_min"], _cfg[&"travel_dur_max"])
			_schedule_next_travel_hesitate()


func on_room_entered(was_visited: bool, in_hazard_or_boss: bool) -> void:
	if not is_enabled() or in_hazard_or_boss:
		return
	if was_visited:
		_queue_pause(_cfg[&"revisit_min"], _cfg[&"revisit_max"])
	else:
		_queue_pause(_cfg[&"entry_min"], _cfg[&"entry_max"])


func on_room_cleared(in_hazard_or_boss: bool) -> void:
	if not is_enabled() or in_hazard_or_boss:
		return
	_queue_pause(_cfg[&"post_combat_min"], _cfg[&"post_combat_max"])


func on_goal_assigned(hops: int, exit_count: int, in_hazard_or_boss: bool) -> void:
	if not is_enabled() or in_hazard_or_boss:
		return
	var mult: float = 1.35 if (hops > 1 or exit_count > 2) else 1.0
	_queue_pause(_cfg[&"decision_min"] * mult, _cfg[&"decision_max"] * mult)
	if hops > 1 or exit_count > 2:
		map_checks_count += 1


func apply_steering_imperfection(move_dir: Vector2, elapsed: float, in_combat_or_hazard: bool) -> Vector2:
	if not is_enabled() or in_combat_or_hazard or move_dir.length_squared() < 0.01:
		return move_dir
	var drift: float = _cfg[&"steer_drift"]
	if drift <= 0.0:
		return move_dir
	var angle: float = sin(elapsed * 1.9 + _drift_phase) * drift
	return move_dir.rotated(angle)


func should_open_shortcut(map: Map, shortcut: ShortcutTunnelPlanner.LocalShortcut) -> bool:
	if not is_enabled():
		return true
	var idx: int = map.plan.local_shortcuts.find(shortcut)
	if idx == -1:
		return true
	return _open_shortcuts.get(idx, true)


func can_use_shortcut(map: Map, shortcut: ShortcutTunnelPlanner.LocalShortcut) -> bool:
	if not is_enabled():
		return true
	var idx: int = map.plan.local_shortcuts.find(shortcut)
	if idx == -1:
		return true
	return _use_shortcuts.get(idx, true)


func estimate_menu_seconds(recruit_opens: int, level_up_opens: int) -> float:
	if not is_enabled():
		return 0.0
	var rec_s: float = _cfg[&"menu_recruit"]
	var lvl_s: float = _cfg[&"menu_level_up"]
	var map_s: float = _cfg[&"menu_map_check"]
	return float(recruit_opens) * rec_s + float(level_up_opens) * lvl_s + float(map_checks_count) * map_s


func find_room_chain(bot: AutoplayBot, game: Game, map: Map, start_room: Rect2i, target_room: Rect2i) -> Array[Rect2i]:
	if target_room == Rect2i():
		return []
	var origin: Rect2i = start_room if start_room != Rect2i() else map.hero_room
	if origin == target_room:
		return [target_room]

	var chain: Array[Rect2i] = _bfs_known_chain(bot, game, map, origin, target_room, false)
	if not chain.is_empty():
		return chain
	chain = _bfs_known_chain(bot, game, map, origin, target_room, true)
	if not chain.is_empty():
		return chain
	return [target_room]


func pick_goal_room(bot: AutoplayBot, game: Game, map: Map, leader: Hero) -> Rect2i:
	var origin: Rect2i = bot._last_known_room if bot._last_known_room != Rect2i() else map.hero_room
	var first_pick: Rect2i = _pick_goal_pass(bot, game, map, leader, origin, false)
	if first_pick != Rect2i():
		return first_pick
	var second_pick: Rect2i = _pick_goal_pass(bot, game, map, leader, origin, true)
	if second_pick != Rect2i():
		return second_pick
	return bot._pick_fallback_room(map, leader, bot._last_known_room)


static func is_room_known(game: Game, map: Map, visited: Dictionary[Rect2i, bool], room: Rect2i) -> bool:
	if room == Rect2i():
		return false
	if room == map.hero_room or visited.has(room):
		return true
	return game._hud._map_overlay._discovered_rooms.has(room)


static func is_cell_revealed(game: Game, cell: Vector2i) -> bool:
	var chunk: Vector2i = Vector2i(cell.x >> 1, cell.y >> 1)
	return game._hud._map_overlay._revealed_chunks.has(chunk)


func _queue_pause(min_sec: float, max_sec: float) -> void:
	if max_sec <= 0.0:
		return
	var dur: float = _rng.randf_range(min_sec, max_sec)
	_pause_timer = maxf(_pause_timer, dur)


func _schedule_next_travel_hesitate() -> void:
	var int_min: float = _cfg.get(&"travel_int_min", 0.0)
	var int_max: float = _cfg.get(&"travel_int_max", 0.0)
	if int_max > 0.0:
		_travel_hesitate_timer = _rng.randf_range(int_min, int_max)


func _pick_goal_pass(
	bot: AutoplayBot,
	game: Game,
	map: Map,
	leader: Hero,
	origin: Rect2i,
	allow_ignored_shortcuts: bool,
) -> Rect2i:
	var bfs: Dictionary = _scan_known_and_frontier(bot, game, map, origin, allow_ignored_shortcuts)
	var known_hops: Dictionary[Rect2i, int] = bfs[&"known_hops"]
	var frontier_hops: Dictionary[Rect2i, int] = bfs[&"frontier_hops"]
	var obj_room: Rect2i = _pick_known_objective_room(bot, game, map, leader, known_hops, frontier_hops)
	if obj_room != Rect2i():
		return obj_room
	return _pick_frontier_or_known_candidate(bot, game, map, leader, known_hops, frontier_hops)


func _is_edge_passable_human(
	bot: AutoplayBot,
	map: Map,
	room_a: Rect2i,
	room_b: Rect2i,
	allow_ignored_shortcuts: bool,
) -> bool:
	for gate: SectorGatePlanner.SectorGate in map.plan.sector_gates:
		if not gate.door_unlocked:
			if (room_a == gate.gate_room and room_b == gate.next_room) or (room_b == gate.gate_room and room_a == gate.next_room):
				return false
	for shortcut: ShortcutTunnelPlanner.LocalShortcut in map.plan.local_shortcuts:
		var matches_edge: bool = (
			(room_a == shortcut.room_near and room_b == shortcut.room_far) or (room_b == shortcut.room_near and room_a == shortcut.room_far)
		)
		if not matches_edge:
			continue
		if not shortcut.opened:
			return false
		if not allow_ignored_shortcuts and not can_use_shortcut(map, shortcut):
			return false
	return bot._is_room_in_unlocked_sector(map, room_b)


func _bfs_known_chain(
	bot: AutoplayBot,
	game: Game,
	map: Map,
	origin: Rect2i,
	target_room: Rect2i,
	allow_ignored_shortcuts: bool,
) -> Array[Rect2i]:
	var queue: Array[Rect2i] = [origin]
	var parents: Dictionary[Rect2i, Rect2i] = {}
	var seen: Dictionary[Rect2i, bool] = {origin: true}
	var found: bool = false

	while not queue.is_empty():
		var curr: Rect2i = queue.pop_front()
		if curr == target_room:
			found = true
			break
		var neighbors: Array = bot._room_graph.get(curr, [])
		for n_var: Variant in neighbors:
			if not (n_var is Rect2i):
				continue
			var n_room: Rect2i = n_var
			if seen.has(n_room):
				continue
			if n_room != target_room and not is_room_known(game, map, bot._visited_rooms, n_room):
				continue
			if not _is_edge_passable_human(bot, map, curr, n_room, allow_ignored_shortcuts):
				continue
			seen[n_room] = true
			parents[n_room] = curr
			queue.append(n_room)

	if not found:
		return []
	var chain: Array[Rect2i] = []
	var cursor: Rect2i = target_room
	while cursor != origin:
		chain.append(cursor)
		cursor = parents[cursor]
	chain.reverse()
	return chain


func _scan_known_and_frontier(
	bot: AutoplayBot,
	game: Game,
	map: Map,
	origin: Rect2i,
	allow_ignored_shortcuts: bool,
) -> Dictionary:
	var known_hops: Dictionary[Rect2i, int] = {origin: 0}
	var frontier_hops: Dictionary[Rect2i, int] = {}
	var queue: Array[Rect2i] = [origin]
	var max_sector: int = bot._get_max_allowed_sector(map)

	while not queue.is_empty():
		var curr: Rect2i = queue.pop_front()
		var d: int = known_hops[curr]
		var neighbors: Array = bot._room_graph.get(curr, [])
		for n_var: Variant in neighbors:
			if not (n_var is Rect2i):
				continue
			var n_room: Rect2i = n_var
			if bot._is_room_locked(map, n_room):
				continue
			if SectorGatePlanner.get_sector_for_depth(map.get_room_depth(n_room)) > max_sector:
				continue
			if not _is_edge_passable_human(bot, map, curr, n_room, allow_ignored_shortcuts):
				continue
			if is_room_known(game, map, bot._visited_rooms, n_room):
				if not known_hops.has(n_room):
					known_hops[n_room] = d + 1
					queue.append(n_room)
			else:
				var prev_d: int = frontier_hops.get(n_room, 999999)
				if d + 1 < prev_d:
					frontier_hops[n_room] = d + 1

	return {&"known_hops": known_hops, &"frontier_hops": frontier_hops}


func _pick_known_objective_room(
	bot: AutoplayBot,
	game: Game,
	map: Map,
	leader: Hero,
	known_hops: Dictionary[Rect2i, int],
	frontier_hops: Dictionary[Rect2i, int],
) -> Rect2i:
	var exit_room: Rect2i = map.plan.escape_exit_room
	if bot._is_exit_goal_ready(game, map) and exit_room != Rect2i():
		if known_hops.has(exit_room) or frontier_hops.has(exit_room):
			if is_room_known(game, map, bot._visited_rooms, exit_room) or is_cell_revealed(game, map.plan.escape_exit_door_cell):
				return exit_room

	var active_gate: SectorGatePlanner.SectorGate = bot._get_active_sector_gate(map)
	if active_gate != null and not game._collected_keys.has(active_gate.color):
		var key_room: Rect2i = active_gate.key_room
		var key_reachable: bool = known_hops.has(key_room) or frontier_hops.has(key_room)
		var key_seen: bool = is_room_known(game, map, bot._visited_rooms, key_room) or is_cell_revealed(game, active_gate.key_cell)
		if key_reachable and key_seen:
			return key_room

	if bot.strategy_profile == AutoplayBot.PROFILE_BOSS_HUNTER:
		var boss_room: Rect2i = _pick_known_boss_room(bot, game, map, leader, known_hops, frontier_hops)
		if boss_room != Rect2i():
			return boss_room

	if active_gate != null and game._collected_keys.has(active_gate.color):
		var gate_room: Rect2i = active_gate.gate_room
		var gate_reachable: bool = known_hops.has(gate_room) or frontier_hops.has(gate_room)
		var gate_seen: bool = is_room_known(game, map, bot._visited_rooms, gate_room) or is_cell_revealed(game, active_gate.door_cells[0])
		if gate_reachable and gate_seen:
			if bot.strategy_profile != AutoplayBot.PROFILE_COMPLETIONIST:
				return gate_room
			if not _has_local_completionist_work(bot, game, map, known_hops, frontier_hops):
				return gate_room

	return Rect2i()


func _has_local_completionist_work(
	bot: AutoplayBot,
	game: Game,
	map: Map,
	known_hops: Dictionary[Rect2i, int],
	frontier_hops: Dictionary[Rect2i, int],
) -> bool:
	for r: Rect2i in known_hops:
		if r != map.plan.escape_exit_room and not bot._is_room_done(game, r):
			if known_hops[r] <= 2:
				return true
	for r: Rect2i in frontier_hops:
		if r != map.plan.escape_exit_room and frontier_hops[r] <= 2:
			return true
	return false


func _pick_known_boss_room(
	bot: AutoplayBot,
	game: Game,
	map: Map,
	leader: Hero,
	known_hops: Dictionary[Rect2i, int],
	frontier_hops: Dictionary[Rect2i, int],
) -> Rect2i:
	if bot._has_remaining_escapees(game, map.hero_room):
		return map.hero_room
	var best_room: Rect2i = Rect2i()
	var best_hops: int = 999999
	var best_dist: float = INF
	for enc: BossEncounter in map.plan.boss_encounters.values():
		if enc.is_cleared or bot._is_room_locked(map, enc.room):
			continue
		if not is_room_known(game, map, bot._visited_rooms, enc.room):
			continue
		var h: int = known_hops.get(enc.room, frontier_hops.get(enc.room, 999999))
		if h >= 999999:
			continue
		var d: float = leader.global_position.distance_squared_to(map.map_to_local(enc.room.get_center()))
		if h < best_hops or (h == best_hops and d < best_dist):
			best_hops = h
			best_dist = d
			best_room = enc.room
	return best_room


func _pick_frontier_or_known_candidate(
	bot: AutoplayBot,
	game: Game,
	map: Map,
	leader: Hero,
	known_hops: Dictionary[Rect2i, int],
	frontier_hops: Dictionary[Rect2i, int],
) -> Rect2i:
	var candidates: Array[Dictionary] = []
	var min_frontier_hops: int = 999999
	for r: Rect2i in frontier_hops:
		var h: int = frontier_hops[r]
		min_frontier_hops = mini(min_frontier_hops, h)
		candidates.append({&"room": r, &"hops": h, &"is_frontier": true, &"score": _score_candidate(bot, map, leader, r, h, true)})

	if bot.strategy_profile == AutoplayBot.PROFILE_COMPLETIONIST:
		for r: Rect2i in known_hops:
			if bot._is_room_done(game, r):
				continue
			var h: int = known_hops[r]
			candidates.append({&"room": r, &"hops": h, &"is_frontier": false, &"score": _score_candidate(bot, map, leader, r, h, false)})

	if candidates.is_empty():
		return Rect2i()

	var best_idx: int = 0
	for i: int in range(1, candidates.size()):
		if candidates[i][&"score"] > candidates[best_idx][&"score"]:
			best_idx = i

	var wrong_turn_chance: float = _cfg[&"wrong_turn"]
	var frontier_count: int = frontier_hops.size()
	if frontier_count >= 2 and _rng.randf() < wrong_turn_chance:
		var alt_pool: Array[Rect2i] = []
		var local_pool: Array[Rect2i] = []
		var best_room: Rect2i = candidates[best_idx][&"room"]
		for c: Dictionary in candidates:
			if not c[&"is_frontier"] or c[&"room"] == best_room:
				continue
			alt_pool.append(c[&"room"])
			if int(c[&"hops"]) <= min_frontier_hops + 2:
				local_pool.append(c[&"room"])
		var pick_from: Array[Rect2i] = local_pool if not local_pool.is_empty() else alt_pool
		if not pick_from.is_empty():
			return pick_from[_rng.randi_range(0, pick_from.size() - 1)]

	return candidates[best_idx][&"room"]


func _score_candidate(bot: AutoplayBot, map: Map, leader: Hero, room: Rect2i, hops: int, is_frontier: bool) -> float:
	var dist: float = leader.global_position.distance_to(map.map_to_local(room.get_center()))
	var depth: int = map.get_room_depth(room)
	var score: float = -float(hops) * 100.0 - dist * 0.05
	if not is_frontier:
		score += 40.0
	if bot.strategy_profile != AutoplayBot.PROFILE_COMPLETIONIST:
		score += float(depth) * 18.0
	elif room == map.plan.escape_exit_room:
		score -= 250.0
	return score
