# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name AutoplayBot
extends RefCounted

const ACTION_DEADZONE: float = 0.3
const RECRUIT_SEARCH_RADIUS_SQ: float = 280.0 * 280.0
const COMBAT_SEARCH_RADIUS_SQ: float = 340.0 * 340.0
const NECRO_PRIORITY_RADIUS_SQ: float = 260.0 * 260.0
const WAYPOINT_REACHED_DIST_SQ: float = 12.0 * 12.0
const ROOM_ARRIVE_DIST_SQ: float = 40.0 * 40.0
const STUCK_DIST_SQ: float = 10.0 * 10.0
const STUCK_SIDESTEP_TIME: float = 1.2
const STUCK_UNSTICK_TIME: float = 2.2
const ROOM_STALL_TIMEOUT: float = 45.0
const SPIKE_AVOID_RADIUS_CELLS: int = 1
const EARLY_RECRUIT_TARGET_SQUAD: int = 6
const MAP_OPEN_DURATION: float = 4.0
const MAP_CLOSED_DURATION: float = 6.0
const PROFILE_COMPLETIONIST: String = "completionist"
const PROFILE_BOSS_HUNTER: String = "boss_hunter"
const PROFILE_MINIMAL: String = "minimal"
const MINIMAL_SQUAD_TARGET: int = 18
const EXIT_AVOID_RADIUS_SQ: float = 42.0 * 42.0

var build_policy: String = "balanced"
var strategy_profile: String = PROFILE_COMPLETIONIST
var target_max_depth: int = WorldPlan.MAX_DEPTH
var rush_deep: bool = false
var max_depth_reached: int = 0
var rooms_cleared_count: int = 0
var has_won: bool = false
var tactics: AutoplayTactics = AutoplayTactics.new()
var recruiter: AutoplayRecruiter = AutoplayRecruiter.new()
var human: AutoplayHuman = AutoplayHuman.new()

var _room_graph: Dictionary[Rect2i, Array] = {}
var _last_known_room: Rect2i = Rect2i()
var _goal_room: Rect2i = Rect2i()
var _room_path: Array[Rect2i] = []
var _room_stall_timer: float = 0.0
var _stall_room: Rect2i = Rect2i()
var _min_room_remaining: int = 999999
var _skipped_rooms: Dictionary[Rect2i, bool] = {}
var _visited_rooms: Dictionary[Rect2i, bool] = {}
var _anchor_pos: Vector2 = Vector2.ZERO
var _stuck_timer: float = 0.0
var _sidestep_timer: float = 0.0
var _sidestep_sign: float = 1.0
var _cached_path: PackedVector2Array = PackedVector2Array()
var _cached_path_dest: Vector2 = Vector2.ZERO
var _repath_timer: float = 0.0
var _strafe_sign: float = 1.0
var _strafe_timer: float = 0.0
var _map_toggle_timer: float = MAP_CLOSED_DURATION
var _active_game: Game = null
var _prev_room_enemies: int = -1
var _sim_elapsed: float = 0.0


func setup(
	map: Map,
	policy: String,
	max_depth: int,
	rush_deep_mode: bool = false,
	profile: String = PROFILE_COMPLETIONIST,
	human_mode: String = AutoplayHuman.MODE_NONE,
	run_seed: int = 0,
) -> void:
	build_policy = policy
	strategy_profile = profile
	recruiter.build_policy = policy
	recruiter.strategy_profile = profile
	target_max_depth = max_depth
	rush_deep = rush_deep_mode
	max_depth_reached = 0
	rooms_cleared_count = 0
	has_won = false
	_last_known_room = map.hero_room
	_goal_room = Rect2i()
	_room_path.clear()
	_room_stall_timer = 0.0
	_stall_room = Rect2i()
	_min_room_remaining = 999999
	_skipped_rooms.clear()
	_visited_rooms.clear()
	_anchor_pos = Vector2.ZERO
	_stuck_timer = 0.0
	_sidestep_timer = 0.0
	_cached_path = PackedVector2Array()
	_cached_path_dest = Vector2.ZERO
	_repath_timer = 0.0
	_map_toggle_timer = MAP_CLOSED_DURATION
	_active_game = null
	_prev_room_enemies = -1
	_sim_elapsed = 0.0
	tactics.reset()
	recruiter.reset_counts()
	human.setup(human_mode, map, run_seed)
	_room_graph = AutoplayPlan.build_room_graph(map)
	release_movement()


func release_movement() -> void:
	Input.action_release(&"left")
	Input.action_release(&"right")
	Input.action_release(&"up")
	Input.action_release(&"down")


func update_map_toggle(game: Game, delta: float) -> bool:
	_map_toggle_timer -= delta
	if _map_toggle_timer <= 0.0:
		game._hud._map_overlay.toggle()
		_map_toggle_timer = MAP_CLOSED_DURATION
		return true
	return false


func update(game: Game, map: Map, delta: float) -> void:
	_active_game = game
	if game.get_tree().paused:
		release_movement()
		recruiter.handle_paused_panels(game)
		return

	var leader: Hero = game._character
	if leader == null or not is_instance_valid(leader) or leader.is_dead:
		release_movement()
		return

	_sim_elapsed += delta
	tactics.update(game, leader, delta)
	_update_room_progress(game, map, leader, delta)
	var skip_cursed: bool = _should_skip_cursed_events()
	var locked_in: bool = map.barriers.get_locked_room() != Rect2i()
	var in_special_room: bool = (
		(not _is_fast_pass_through(map) or locked_in) and AutoplaySpecialRooms.is_in_active_special_room(map, leader, skip_cursed)
	)
	var in_closing_spikes: bool = in_special_room and AutoplaySpecialRooms.is_in_closing_spikes_room(map, leader)
	var in_hazard_or_boss: bool = in_special_room or _is_in_live_boss_room(map) or AutoplayTactics.has_threat_within(game, leader, 110.0)
	var move_dir: Vector2 = (
		AutoplaySpecialRooms.decide_move(self, game, map, leader, delta) if in_special_room else _decide_move_direction(game, map, leader, delta)
	)
	human.tick(delta, in_hazard_or_boss, move_dir.length_squared() >= 0.01)
	if human.is_paused() and not in_hazard_or_boss:
		move_dir = Vector2.ZERO
	elif not in_special_room and game._room_remaining_enemies.get(_last_known_room, 0) <= 0:
		move_dir = human.apply_steering_imperfection(move_dir, _sim_elapsed, in_hazard_or_boss)
	if not _is_exit_goal_ready(game, map) and _last_known_room == map.plan.escape_exit_room and map.plan.escape_exit_room != Rect2i():
		var exit_pos: Vector2 = _get_exit_approach_pos(map)
		if leader.global_position.distance_squared_to(exit_pos) <= EXIT_AVOID_RADIUS_SQ:
			move_dir = (move_dir + Vector2.DOWN * 1.5).normalized()
	if in_closing_spikes:
		_stuck_timer = 0.0
		_sidestep_timer = 0.0
		_anchor_pos = leader.global_position
	else:
		move_dir = _apply_spike_avoidance(map, leader.global_position, move_dir)
		_update_stuck_recovery(map, leader, move_dir, delta)
		if _sidestep_timer > 0.0:
			var perp: Vector2 = Vector2(-move_dir.y, move_dir.x) * _sidestep_sign
			move_dir = (move_dir * 0.35 + perp).normalized() if move_dir.length_squared() > 0.01 else perp
	_apply_movement(move_dir)


func _update_room_progress(game: Game, map: Map, leader: Hero, delta: float) -> void:
	var leader_cell: Vector2i = map.local_to_map(leader.global_position)
	var current_room: Rect2i = map.plan.get_room_at(leader_cell)
	if current_room != Rect2i():
		var room_changed: bool = current_room != _last_known_room
		var was_visited: bool = _visited_rooms.has(current_room)
		_last_known_room = current_room
		_visited_rooms[current_room] = true
		var depth: int = map.get_room_depth(current_room)
		if depth > max_depth_reached:
			max_depth_reached = depth
		if room_changed:
			_prev_room_enemies = game._room_remaining_enemies.get(current_room, 0)
			human.on_room_entered(was_visited, _is_in_live_boss_room(map))

	var cur_rem: int = game._room_remaining_enemies.get(_last_known_room, 0)
	if _prev_room_enemies > 0 and cur_rem <= 0:
		human.on_room_cleared(_is_in_live_boss_room(map))
	_prev_room_enemies = cur_rem

	var stats: RunStats = game._run_tracker.stats
	if map.plan.escape_exit_room == Rect2i():
		if stats.total_escapees > 0 and stats.escapees_rescued >= stats.total_escapees and _are_all_bosses_cleared(map):
			has_won = true
			return

	var cleared_now: int = 0
	for room: Rect2i in game._room_remaining_enemies:
		if game._room_remaining_enemies[room] <= 0:
			cleared_now += 1
	rooms_cleared_count = cleared_now

	if _is_exit_goal_ready(game, map) and human.is_exit_known(self, game, map):
		if _goal_room != map.plan.escape_exit_room:
			_goal_room = map.plan.escape_exit_room
			_room_path = _find_room_chain(map, _last_known_room, _goal_room)
			_room_stall_timer = 0.0
			_stall_room = _last_known_room
			_min_room_remaining = 999999
		return

	if not _is_fast_pass_through(map) and not _is_room_done(game, _last_known_room) and _goal_room != _last_known_room:
		_goal_room = _last_known_room
		_room_path = [_goal_room]
		_room_stall_timer = 0.0
		_stall_room = _last_known_room
		_min_room_remaining = 999999
		return

	if _goal_room == Rect2i() or _is_room_done(game, _goal_room):
		_assign_next_goal(game, map, leader)
		return

	if AutoplaySpecialRooms.is_in_active_special_room(map, leader):
		_room_stall_timer = 0.0
		return

	var rem_goal: int = game._room_remaining_enemies.get(_goal_room, -1)
	if _last_known_room != _stall_room:
		_stall_room = _last_known_room
		_room_stall_timer = 0.0
		_min_room_remaining = rem_goal if rem_goal >= 0 else 999999
	elif rem_goal >= 0 and rem_goal < _min_room_remaining:
		_min_room_remaining = rem_goal
		_room_stall_timer = 0.0
	else:
		_room_stall_timer += 0.0 if (tactics.is_regrouping() or human.is_paused()) else delta

	if _room_stall_timer >= ROOM_STALL_TIMEOUT:
		_handle_room_stall(game, map, leader)
		_assign_next_goal(game, map, leader)


## A full clear means every escapee rescued and every boss lair beaten.
static func _are_all_bosses_cleared(map: Map) -> bool:
	for enc: BossEncounter in map.plan.boss_encounters.values():
		if not enc.is_cleared:
			return false
	return true


func _handle_room_stall(game: Game, map: Map, leader: Hero) -> void:
	_cached_path = PackedVector2Array()
	_room_stall_timer = 0.0
	var has_escapees: bool = _has_remaining_escapees(game, _goal_room)
	var is_prog: bool = _is_progression_room(game, _goal_room)
	var has_boss: bool = map.plan.boss_encounters.has(_goal_room) and not map.plan.boss_encounters[_goal_room].is_cleared
	if _last_known_room != _goal_room and not _room_path.is_empty():
		var hop: Rect2i = _room_path[0]
		var hop_rem: int = game._room_remaining_enemies.get(hop, 1)
		if hop == map.hero_room or hop_rem <= 0:
			leader.global_position = map.clamp_to_walkable(map.map_to_local(hop.get_center()))
			return
	if _is_exit_goal_ready(game, map) and _last_known_room == map.plan.escape_exit_room:
		leader.global_position = map.clamp_to_walkable(_get_exit_approach_pos(map))
		return
	if is_prog or has_escapees or has_boss:
		if _last_known_room == _goal_room:
			var obj_pos: Vector2 = _get_gate_objective_pos(game, map)
			if obj_pos == Vector2.ZERO and has_escapees:
				var rec: Unknown = _find_nearest_recruit(game, map, leader)
				if rec != null:
					obj_pos = rec.global_position
			if obj_pos != Vector2.ZERO:
				leader.global_position = map.clamp_to_walkable(obj_pos)
	else:
		_skipped_rooms[_goal_room] = true


func _assign_next_goal(game: Game, map: Map, leader: Hero) -> void:
	var prev_goal: Rect2i = _goal_room
	var dest_room: Rect2i = human.pick_goal_room(self, game, map, leader) if human.is_enabled() else _pick_next_goal_room(game, map, leader)
	var chain: Array[Rect2i] = _find_room_chain(map, _last_known_room, dest_room)
	var next_target: Rect2i = dest_room
	var target_idx: int = chain.size() - 1
	if not _is_fast_pass_through(map) and not _is_exit_goal_ready(game, map):
		for i: int in range(chain.size()):
			if not _is_room_done(game, chain[i]):
				next_target = chain[i]
				target_idx = i
				break
	_goal_room = next_target
	_room_path = chain.slice(0, target_idx + 1) if not chain.is_empty() else [next_target]
	_room_stall_timer = 0.0
	_stall_room = _last_known_room
	_min_room_remaining = 999999
	if _goal_room != prev_goal:
		human.on_goal_assigned(_room_path.size(), _room_graph.get(_last_known_room, []).size(), _is_in_live_boss_room(map))


func _has_remaining_escapees(game: Game, room: Rect2i) -> bool:
	return game._run_tracker._room_remaining_escapees.get(room, 0) > 0 or _has_recruit_in_room(game, room)


func _is_progression_room(game: Game, room: Rect2i) -> bool:
	for gate: SectorGatePlanner.SectorGate in game._map.plan.sector_gates:
		var needs_key: bool = gate.has_key and room == gate.key_room and not game._collected_keys.has(gate.color)
		var needs_door: bool = room == gate.gate_room and game._collected_keys.has(gate.color) and not gate.door_unlocked
		if needs_key or needs_door:
			return true
	for shortcut: ShortcutTunnelPlanner.LocalShortcut in game._map.plan.local_shortcuts:
		if (
			not shortcut.opened
			and human.should_open_shortcut(game._map, shortcut)
			and room == shortcut.room_far
			and _last_known_room == shortcut.room_far
		):
			return true
	return false


func _is_room_done(game: Game, room: Rect2i) -> bool:
	if room == Rect2i() or _skipped_rooms.has(room):
		return true
	if human.is_enabled() and not _visited_rooms.has(room):
		return false
	if (room == game._map.plan.escape_exit_room and _is_exit_goal_ready(game, game._map)) or _is_progression_room(game, room):
		return false
	if strategy_profile == PROFILE_MINIMAL:
		return true
	var skip_cursed: bool = _should_skip_cursed_events()
	var has_event: bool = AutoplaySpecialRooms.is_active_special_room(game._map, room, skip_cursed)
	if not skip_cursed:
		has_event = has_event or game._event_director.get_unclaimed_chest_in_room(room) != null
	if has_event or (not _is_fast_pass_through(game._map) and _has_remaining_escapees(game, room)):
		return false
	var cleared: bool = room == game._map.hero_room or (game._room_remaining_enemies.has(room) and game._room_remaining_enemies[room] <= 0)
	return _is_fast_pass_through(game._map) or cleared


static func _get_exit_approach_pos(map: Map) -> Vector2:
	return map.map_to_local(map.plan.escape_exit_door_cell) + Vector2(8.0, 12.0)


func _should_skip_cursed_events() -> bool:
	return strategy_profile == PROFILE_MINIMAL or strategy_profile == PROFILE_BOSS_HUNTER


func _is_fast_pass_through(map: Map) -> bool:
	return _is_rushing_gates(map) or strategy_profile == PROFILE_MINIMAL


func _is_exit_goal_ready(game: Game, map: Map) -> bool:
	if map.plan.escape_exit_room == Rect2i() or _get_active_sector_gate(map) != null:
		return false
	if strategy_profile == PROFILE_MINIMAL:
		return true
	if strategy_profile == PROFILE_BOSS_HUNTER:
		return _are_all_bosses_cleared(map)
	var stats: RunStats = game._run_tracker.stats
	return stats.total_escapees > 0 and stats.escapees_rescued >= stats.total_escapees and _are_all_bosses_cleared(map)


func _get_active_sector_gate(map: Map) -> SectorGatePlanner.SectorGate:
	for gate: SectorGatePlanner.SectorGate in map.plan.sector_gates:
		if not gate.door_unlocked:
			return gate
	return null


func _is_edge_passable(map: Map, room_a: Rect2i, room_b: Rect2i) -> bool:
	for gate: SectorGatePlanner.SectorGate in map.plan.sector_gates:
		if not gate.door_unlocked:
			if (room_a == gate.gate_room and room_b == gate.next_room) or (room_b == gate.gate_room and room_a == gate.next_room):
				return false
	for shortcut: ShortcutTunnelPlanner.LocalShortcut in map.plan.local_shortcuts:
		if not shortcut.opened or not human.can_use_shortcut(map, shortcut):
			if (room_a == shortcut.room_near and room_b == shortcut.room_far) or (room_b == shortcut.room_near and room_a == shortcut.room_far):
				return false
	return true


func _is_rushing_gates(map: Map) -> bool:
	return rush_deep and _get_active_sector_gate(map) != null


func _get_max_allowed_sector(map: Map) -> int:
	var active_gate: SectorGatePlanner.SectorGate = _get_active_sector_gate(map)
	return active_gate.key_sector if active_gate != null else 4


func _is_room_in_unlocked_sector(map: Map, room: Rect2i) -> bool:
	if room == Rect2i():
		return true
	if _is_room_locked(map, room):
		return false
	return SectorGatePlanner.get_sector_for_depth(map.get_room_depth(room)) <= _get_max_allowed_sector(map)


func _is_room_locked(map: Map, room: Rect2i) -> bool:
	for gate: SectorGatePlanner.SectorGate in map.plan.sector_gates:
		if not gate.door_unlocked and gate.next_room == room:
			return true
	return false


func _has_recruit_in_room(game: Game, room: Rect2i) -> bool:
	for candidate: Unknown in game._unrecruited_characters:
		if not is_instance_valid(candidate):
			continue
		var cell: Vector2i = game._map.local_to_map(candidate.global_position)
		if room.has_point(cell):
			return true
	return false


func _pick_next_goal_room(game: Game, map: Map, leader: Hero) -> Rect2i:
	if _is_exit_goal_ready(game, map):
		return map.plan.escape_exit_room
	if strategy_profile == PROFILE_MINIMAL:
		return _pick_minimal_goal_room(game, map)
	if strategy_profile == PROFILE_BOSS_HUNTER:
		return _pick_boss_hunter_goal_room(game, map, leader)
	if _last_known_room != Rect2i() and not _is_room_done(game, _last_known_room):
		if not _is_rushing_gates(map) or _is_progression_room(game, _last_known_room):
			return _last_known_room

	var active_gate: SectorGatePlanner.SectorGate = _get_active_sector_gate(map)
	var max_allowed_sector: int = _get_max_allowed_sector(map)
	var all_rooms: Array[Rect2i] = [map.hero_room]
	all_rooms.append_array(map.plan.rooms)
	var best_room: Rect2i = Rect2i()
	var best_score: float = -INF

	for room: Rect2i in all_rooms:
		var depth: int = map.get_room_depth(room)
		if SectorGatePlanner.get_sector_for_depth(depth) > max_allowed_sector:
			continue
		if _is_room_locked(map, room) or _is_room_done(game, room):
			continue
		var dist: float = leader.global_position.distance_to(map.map_to_local(room.get_center()))
		var score: float = 0.0
		if rush_deep:
			if active_gate != null and game._collected_keys.has(active_gate.color) and room == active_gate.gate_room:
				score = 18000.0 - dist * 0.20
			elif active_gate != null and not game._collected_keys.has(active_gate.color) and room == active_gate.key_room:
				score = 15000.0 - dist * 0.20
			else:
				score = float(depth) * 200.0 - dist * 0.25
		else:
			if room == map.hero_room:
				score = 22000.0 - dist * 0.20
			elif active_gate != null and game._collected_keys.has(active_gate.color) and room == active_gate.gate_room:
				score = 10000.0 - dist * 0.20
			else:
				score = 16000.0 - float(depth) * 180.0 - dist * 0.20
			if room == map.plan.escape_exit_room:
				score -= 5000.0

		if score > best_score:
			best_score = score
			best_room = room

	if best_room != Rect2i():
		return best_room
	return _pick_fallback_room(map, leader, _last_known_room)


func _pick_minimal_goal_room(game: Game, map: Map) -> Rect2i:
	var active_gate: SectorGatePlanner.SectorGate = _get_active_sector_gate(map)
	if active_gate != null:
		return active_gate.gate_room if game._collected_keys.has(active_gate.color) else active_gate.key_room
	return map.plan.escape_exit_room if map.plan.escape_exit_room != Rect2i() else map.hero_room


func _pick_boss_hunter_goal_room(game: Game, map: Map, leader: Hero) -> Rect2i:
	if _has_remaining_escapees(game, map.hero_room):
		return map.hero_room
	var active_gate: SectorGatePlanner.SectorGate = _get_active_sector_gate(map)
	if active_gate != null and not game._collected_keys.has(active_gate.color):
		return active_gate.key_room

	var max_sector: int = _get_max_allowed_sector(map)
	var best_boss_room: Rect2i = Rect2i()
	var best_boss_dist: float = INF
	for enc: BossEncounter in map.plan.boss_encounters.values():
		if enc.is_cleared or enc.wing_index > max_sector or _is_room_locked(map, enc.room):
			continue
		var d: float = leader.global_position.distance_squared_to(map.map_to_local(enc.room.get_center()))
		if d < best_boss_dist:
			best_boss_dist = d
			best_boss_room = enc.room
	if best_boss_room != Rect2i():
		return best_boss_room
	if active_gate != null:
		return active_gate.gate_room
	return map.plan.escape_exit_room if map.plan.escape_exit_room != Rect2i() else map.hero_room


func _pick_fallback_room(map: Map, leader: Hero, current_room: Rect2i) -> Rect2i:
	var best_room: Rect2i = Rect2i()
	var best_dist: float = INF
	for room: Rect2i in map.plan.rooms:
		if room == current_room:
			continue
		var d: float = leader.global_position.distance_squared_to(map.map_to_local(room.get_center()))
		if d < best_dist:
			best_dist = d
			best_room = room
	return best_room


func _find_room_chain(map: Map, start_room: Rect2i, target_room: Rect2i) -> Array[Rect2i]:
	if human.is_enabled() and _active_game != null:
		return human.find_room_chain(self, _active_game, map, start_room, target_room)
	if target_room == Rect2i():
		return []
	var origin: Rect2i = start_room if start_room != Rect2i() else map.hero_room
	if origin == target_room:
		return [target_room]

	var queue: Array[Rect2i] = [origin]
	var parents: Dictionary[Rect2i, Rect2i] = {}
	var seen: Dictionary[Rect2i, bool] = {origin: true}
	var found: bool = false

	while not queue.is_empty():
		var curr: Rect2i = queue.pop_front()
		if curr == target_room:
			found = true
			break
		var neighbors: Array = _room_graph.get(curr, [])
		for n_var: Variant in neighbors:
			if n_var is Rect2i:
				var n_room: Rect2i = n_var
				if not seen.has(n_room) and _is_edge_passable(map, curr, n_room):
					seen[n_room] = true
					parents[n_room] = curr
					queue.append(n_room)

	if not found:
		return [target_room]

	var chain: Array[Rect2i] = []
	var cursor: Rect2i = target_room
	while cursor != origin:
		chain.append(cursor)
		cursor = parents[cursor]
	chain.reverse()
	return chain


func _decide_move_direction(game: Game, map: Map, leader: Hero, delta: float) -> Vector2:
	var steer_dest: Vector2 = Vector2.ZERO
	if _is_exit_goal_ready(game, map) and human.is_exit_known(self, game, map):
		steer_dest = _get_exit_approach_pos(map) if _last_known_room == map.plan.escape_exit_room else _get_exploration_destination(map, leader)

	var fast_pass: bool = _is_fast_pass_through(map)
	# Heal-up waits only happen once the fight is over; retreating from fast packs just prolongs it.
	var safe_to_wait: bool = not AutoplayTactics.has_threat_within(game, leader, AutoplayTactics.REGROUP_SAFE_DIST)
	if steer_dest == Vector2.ZERO and not fast_pass and tactics.is_regrouping() and safe_to_wait:
		return tactics.compute_regroup_move(self, game, map, leader, Rect2i(), delta)
	var recruit_cap: int = MINIMAL_SQUAD_TARGET if strategy_profile == PROFILE_MINIMAL else 15
	var nearby_recruit: Unknown = (
		_find_nearest_recruit(game, map, leader) if (steer_dest == Vector2.ZERO and (not fast_pass or game._squad.size() < recruit_cap)) else null
	)
	if steer_dest != Vector2.ZERO:
		pass
	elif (
		nearby_recruit != null
		and (strategy_profile != PROFILE_MINIMAL or _last_known_room.has_point(map.local_to_map(nearby_recruit.global_position)))
	):
		steer_dest = nearby_recruit.global_position
	else:
		var nearby_key: KeyPickup = _find_nearest_key(game, map, leader)
		if nearby_key != null:
			steer_dest = nearby_key.global_position
		else:
			steer_dest = _find_nearest_potion(game, map, leader, true)
			if steer_dest == Vector2.ZERO and not _should_skip_cursed_events():
				steer_dest = AutoplaySpecialRooms.find_ready_chest_in_room(game, _last_known_room)

	if steer_dest != Vector2.ZERO:
		return _steer_toward(map, leader, steer_dest, delta)

	if not fast_pass:
		var combat_target: Enemy = _find_priority_enemy(game, map, leader)
		if combat_target != null:
			return tactics.compute_room_combat_move(self, game, map, leader, combat_target, delta)

	steer_dest = _find_nearest_coin_or_potion(game, map, leader)
	if steer_dest == Vector2.ZERO:
		steer_dest = _get_gate_objective_pos(game, map)
	if steer_dest == Vector2.ZERO:
		steer_dest = _get_exploration_destination(map, leader)
	if steer_dest != Vector2.ZERO:
		return _steer_toward(map, leader, steer_dest, delta)

	if fast_pass:
		var fallback_target: Enemy = _find_priority_enemy(game, map, leader)
		if fallback_target != null:
			return _compute_combat_move(game, map, leader, fallback_target, delta)
	return Vector2.ZERO


func _is_pickup_reachable(map: Map, leader: Hero, pos: Vector2) -> bool:
	var cell: Vector2i = map.local_to_map(pos)
	if not map.is_cell_walkable(cell):
		return false
	var room: Rect2i = map.plan.get_room_at(cell)
	if not _is_room_in_unlocked_sector(map, room):
		return false
	if room != _last_known_room and (room != _goal_room or _room_path.size() > 1) and not SquadNavigator.has_line_of_sight(leader, pos):
		return false
	return true


func _get_squad_hp_ratio(game: Game) -> float:
	var hp_sum: float = 0.0
	var max_sum: float = 0.0
	for member: Hero in game._squad:
		if is_instance_valid(member) and not member.is_dead:
			hp_sum += member.health
			max_sum += member.max_health
	return hp_sum / maxf(1.0, max_sum)


func _find_nearest_potion(game: Game, map: Map, leader: Hero, combat_priority: bool) -> Vector2:
	var leader_hp_ratio: float = leader.health / maxf(1.0, leader.max_health)
	var squad_hp_ratio: float = _get_squad_hp_ratio(game)
	var best_pos: Vector2 = Vector2.ZERO
	var best_dist_sq: float = RECRUIT_SEARCH_RADIUS_SQ
	for potion: PotionPickup in game._potion_manager._potions:
		if not is_instance_valid(potion):
			continue
		if potion.potion_type == PotionPickup.PotionType.HEALTH:
			if combat_priority and leader_hp_ratio >= 0.80 and squad_hp_ratio >= 0.85:
				continue
			if not combat_priority and squad_hp_ratio >= 0.96:
				continue
		var d_sq: float = leader.global_position.distance_squared_to(potion.global_position)
		if d_sq < best_dist_sq and _is_pickup_reachable(map, leader, potion.global_position):
			best_dist_sq = d_sq
			best_pos = potion.global_position
	return best_pos


func _find_nearest_coin(game: Game, map: Map, leader: Hero) -> Vector2:
	var best_pos: Vector2 = Vector2.ZERO
	var best_dist_sq: float = RECRUIT_SEARCH_RADIUS_SQ
	for coin: Coin in game._coins:
		if not is_instance_valid(coin):
			continue
		var d_sq: float = leader.global_position.distance_squared_to(coin.global_position)
		if d_sq < best_dist_sq and _is_pickup_reachable(map, leader, coin.global_position):
			best_dist_sq = d_sq
			best_pos = coin.global_position
	return best_pos


func _find_nearest_coin_or_potion(game: Game, map: Map, leader: Hero) -> Vector2:
	var pot_pos: Vector2 = _find_nearest_potion(game, map, leader, false)
	if pot_pos != Vector2.ZERO:
		return pot_pos
	return _find_nearest_coin(game, map, leader)


func _find_nearest_key(game: Game, map: Map, leader: Hero) -> KeyPickup:
	var best: KeyPickup = null
	var best_dist_sq: float = INF
	for candidate: KeyPickup in game._keys:
		if not is_instance_valid(candidate):
			continue
		var key_cell: Vector2i = map.local_to_map(candidate.global_position)
		if not map.is_cell_walkable(key_cell):
			continue
		var key_room: Rect2i = map.plan.get_room_at(key_cell)
		if not _is_room_in_unlocked_sector(map, key_room):
			continue
		var d_sq: float = leader.global_position.distance_squared_to(candidate.global_position)
		var in_cur_room: bool = _last_known_room != Rect2i() and _last_known_room.has_point(key_cell)
		var can_reach: bool = in_cur_room
		if not can_reach and d_sq < RECRUIT_SEARCH_RADIUS_SQ:
			can_reach = ((key_room == _goal_room and _room_path.size() <= 1) or SquadNavigator.has_line_of_sight(leader, candidate.global_position))
		if can_reach and d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best = candidate
	return best


func _get_gate_objective_pos(game: Game, map: Map) -> Vector2:
	var active_gate: SectorGatePlanner.SectorGate = _get_active_sector_gate(map)
	if active_gate != null:
		if active_gate.has_key and not game._collected_keys.has(active_gate.color) and _last_known_room == active_gate.key_room:
			return map.map_to_local(active_gate.key_cell)
		if game._collected_keys.has(active_gate.color) and _last_known_room == active_gate.gate_room:
			return _get_door_approach_pos(map, active_gate)
	for shortcut: ShortcutTunnelPlanner.LocalShortcut in map.plan.local_shortcuts:
		if not shortcut.opened and human.should_open_shortcut(map, shortcut) and _last_known_room == shortcut.room_far:
			return map.map_to_local(shortcut.lever_cell)
	for gate: SectorGatePlanner.SectorGate in map.plan.sector_gates:
		if gate.has_key and not game._collected_keys.has(gate.color) and _last_known_room == gate.key_room:
			return map.map_to_local(gate.key_cell)
		if not gate.door_unlocked and _last_known_room == gate.gate_room and game._collected_keys.has(gate.color):
			return _get_door_approach_pos(map, gate)
	return Vector2.ZERO


static func _get_door_approach_pos(map: Map, gate: SectorGatePlanner.SectorGate) -> Vector2:
	var door_mid: Vector2 = (map.map_to_local(gate.door_cells[0]) + map.map_to_local(gate.door_cells[1])) * 0.5
	var room_center: Vector2 = map.map_to_local(gate.gate_room.get_center())
	var inward: Vector2 = (room_center - door_mid).normalized()
	return door_mid + inward * 12.0


func _find_nearest_recruit(game: Game, map: Map, leader: Hero) -> Unknown:
	var best: Unknown = null
	var best_dist_sq: float = INF
	for candidate: Unknown in game._unrecruited_characters:
		if not is_instance_valid(candidate):
			continue
		var d_sq: float = leader.global_position.distance_squared_to(candidate.global_position)
		if d_sq >= best_dist_sq:
			continue
		var rec_cell: Vector2i = map.local_to_map(candidate.global_position)
		if not map.is_cell_walkable(rec_cell):
			continue
		var rec_room: Rect2i = map.plan.get_room_at(rec_cell)
		if rec_room != _last_known_room and d_sq >= RECRUIT_SEARCH_RADIUS_SQ:
			continue
		if not _is_room_in_unlocked_sector(map, rec_room):
			continue
		if (
			rec_room != _last_known_room
			and (rec_room != _goal_room or _room_path.size() > 1)
			and not SquadNavigator.has_line_of_sight(leader, candidate.global_position)
		):
			continue
		best_dist_sq = d_sq
		best = candidate
	return best


func _find_priority_enemy(game: Game, map: Map, leader: Hero) -> Enemy:
	var best_necro: Enemy = null
	var best_necro_dist_sq: float = INF
	var best: Enemy = null
	var best_score: float = INF
	var best_room_enemy: Enemy = null
	var best_room_dist_sq: float = INF
	var best_immune: Enemy = null
	var best_immune_dist_sq: float = INF
	for enemy: Enemy in game._enemies:
		if not is_instance_valid(enemy) or enemy.is_dead or not enemy.visible or not _is_room_in_unlocked_sector(map, enemy.home_room):
			continue
		var in_cur_room: bool = enemy.home_room == _last_known_room
		var d_sq: float = leader.global_position.distance_squared_to(enemy.global_position)
		var in_range: bool = d_sq <= COMBAT_SEARCH_RADIUS_SQ
		if in_range:
			var enemy_room: Rect2i = map.plan.get_room_at(map.local_to_map(enemy.global_position))
			if not _is_room_in_unlocked_sector(map, enemy_room):
				in_range = false
			elif not in_cur_room and enemy_room != _last_known_room and not SquadNavigator.has_line_of_sight(leader, enemy.global_position):
				in_range = false
		if not in_range and not in_cur_room:
			continue
		if enemy.is_damage_immune:
			if d_sq < best_immune_dist_sq:
				best_immune_dist_sq = d_sq
				best_immune = enemy
		elif enemy is Necromancer:
			if d_sq < best_necro_dist_sq:
				best_necro_dist_sq = d_sq
				best_necro = enemy
		else:
			if in_range and d_sq < best_score:
				best_score = d_sq
				best = enemy
			if in_cur_room and d_sq < best_room_dist_sq:
				best_room_dist_sq = d_sq
				best_room_enemy = enemy
	return best_necro if best_necro != null else (best if best != null else (best_room_enemy if best_room_enemy != null else best_immune))


func _compute_combat_move(game: Game, map: Map, leader: Hero, target: Enemy, delta: float) -> Vector2:
	var desired_range: float = _get_desired_combat_range(game, leader, target)
	var to_enemy: Vector2 = target.global_position - leader.global_position
	var dist: float = to_enemy.length()
	if dist <= 0.001:
		return Vector2.UP

	var has_los: bool = SquadNavigator.has_line_of_sight(leader, target.global_position)
	if not has_los or dist > desired_range + 16.0:
		return _steer_toward(map, leader, target.global_position, delta)

	if dist < desired_range - 14.0:
		_cached_path = PackedVector2Array()
		return _pick_safe_kite_direction(map, leader.global_position, -to_enemy / dist)

	_cached_path = PackedVector2Array()
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = 1.4
		_strafe_sign = -_strafe_sign
	var dir_to_enemy: Vector2 = to_enemy / dist
	var strafe_dir: Vector2 = Vector2(-dir_to_enemy.y, dir_to_enemy.x) * _strafe_sign
	if _is_step_walkable(map, leader.global_position + strafe_dir * 20.0):
		return strafe_dir
	return Vector2.ZERO


func _get_desired_combat_range(game: Game, leader: Hero, target: Enemy) -> float:
	var hp_ratio: float = leader.health / maxf(1.0, leader.max_health)
	if hp_ratio < 0.30:
		return 95.0
	if not leader.can_melee or leader.can_ranged:
		return 85.0
	if target is Boss and game._squad.size() >= 4:
		return 82.0
	if target is Necromancer or game._squad.size() <= 2:
		return 16.0
	return 34.0


func _pick_safe_kite_direction(map: Map, pos: Vector2, away_dir: Vector2) -> Vector2:
	var offsets: Array[float] = [0.0, 0.55, -0.55, 1.15, -1.15, 1.85, -1.85]
	for angle_off: float in offsets:
		var cand: Vector2 = away_dir.rotated(angle_off)
		if _is_step_walkable(map, pos + cand * 12.0) and _is_step_walkable(map, pos + cand * 22.0):
			return cand
	var locked: Rect2i = map.barriers.get_locked_room()
	if locked != Rect2i():
		var to_center: Vector2 = map.map_to_local(locked.get_center()) - pos
		if to_center.length_squared() > 16.0:
			return to_center.normalized()
	return Vector2.ZERO


func _get_exploration_destination(map: Map, leader: Hero) -> Vector2:
	while not _room_path.is_empty():
		var hop_center: Vector2 = map.clamp_to_walkable(map.map_to_local(_room_path[0].get_center()))
		var arrived_hop: bool = _last_known_room == _room_path[0] or leader.global_position.distance_squared_to(hop_center) <= ROOM_ARRIVE_DIST_SQ
		if arrived_hop and _room_path.size() > 1:
			_room_path.remove_at(0)
		else:
			return hop_center

	if _goal_room != Rect2i():
		return map.clamp_to_walkable(map.map_to_local(_goal_room.get_center()))
	return Vector2.ZERO


func _is_in_live_boss_room(map: Map) -> bool:
	var boss_enc: BossEncounter = map.plan.boss_encounters.get(_last_known_room, null)
	return boss_enc != null and not boss_enc.is_cleared


func _steer_toward(map: Map, leader: Hero, world_dest: Vector2, delta: float) -> Vector2:
	var dest: Vector2 = world_dest
	if not map.is_in_nav_bounds(dest):
		var dir_to_dest: Vector2 = (world_dest - leader.global_position).normalized()
		dest = map.clamp_to_walkable(leader.global_position + dir_to_dest * 480.0)

	_repath_timer -= delta
	if _cached_path.is_empty() or _repath_timer <= 0.0 or dest.distance_squared_to(_cached_path_dest) > 1024.0:
		_repath_timer = 0.25
		_cached_path_dest = dest
		_cached_path = map.get_navigation_path(leader.global_position, dest)

	while _cached_path.size() > 1 and leader.global_position.distance_squared_to(_cached_path[0]) <= WAYPOINT_REACHED_DIST_SQ:
		_cached_path.remove_at(0)

	var next_pt: Vector2 = _cached_path[0] if not _cached_path.is_empty() else dest
	var to_next: Vector2 = next_pt - leader.global_position
	if to_next.length_squared() <= 4.0:
		return Vector2.ZERO
	return to_next.normalized()


func _apply_spike_avoidance(map: Map, world_pos: Vector2, move_dir: Vector2) -> Vector2:
	var base_cell: Vector2i = map.local_to_map(world_pos)
	var avoid: Vector2 = Vector2.ZERO
	for dy: int in range(-SPIKE_AVOID_RADIUS_CELLS, SPIKE_AVOID_RADIUS_CELLS + 1):
		for dx: int in range(-SPIKE_AVOID_RADIUS_CELLS, SPIKE_AVOID_RADIUS_CELLS + 1):
			var check_cell: Vector2i = base_cell + Vector2i(dx, dy)
			if AutoplaySpecialRooms.is_dangerous_spike_cell(map, check_cell):
				var spike_world: Vector2 = map.map_to_local(check_cell)
				var away: Vector2 = world_pos - spike_world
				var d_sq: float = maxf(16.0, away.length_squared())
				avoid += away.normalized() * (640.0 / d_sq)

	if avoid.length_squared() <= 0.01:
		return move_dir
	if move_dir.length_squared() <= 0.01:
		return avoid.normalized()
	return (move_dir + avoid * 0.75).normalized()


func _update_stuck_recovery(map: Map, leader: Hero, move_dir: Vector2, delta: float) -> void:
	if _sidestep_timer > 0.0:
		_sidestep_timer = maxf(0.0, _sidestep_timer - delta)

	if move_dir.length_squared() < 0.01:
		_stuck_timer = 0.0
		_anchor_pos = leader.global_position
		return

	var anchor_dist_sq: float = (48.0 * 48.0) if rush_deep else STUCK_DIST_SQ
	if _anchor_pos == Vector2.ZERO or leader.global_position.distance_squared_to(_anchor_pos) > anchor_dist_sq:
		_anchor_pos = leader.global_position
		_stuck_timer = 0.0
		return

	_stuck_timer += delta
	if _stuck_timer >= STUCK_SIDESTEP_TIME and _sidestep_timer <= 0.0:
		_sidestep_timer = 0.65
		_sidestep_sign = -_sidestep_sign

	if _stuck_timer >= STUCK_UNSTICK_TIME:
		_stuck_timer = 0.0
		var unstick_pos: Vector2
		if not _cached_path.is_empty():
			var step_idx: int = mini(8 if rush_deep else 2, _cached_path.size() - 1)
			unstick_pos = map.clamp_to_walkable(_cached_path[step_idx])
			_cached_path = PackedVector2Array()
		else:
			unstick_pos = map.clamp_to_walkable(leader.global_position + move_dir * 24.0)
		var unstick_cell: Vector2i = map.local_to_map(unstick_pos + Hero.FEET_COLLISION_OFFSET)
		if not map.plan.is_floor(unstick_cell) or not map.is_cell_walkable(unstick_cell):
			unstick_pos = map.map_to_local(map.nav_window.find_closest_walkable_cell(unstick_cell)) - Hero.FEET_COLLISION_OFFSET
		var locked: Rect2i = map.barriers.get_locked_room()
		if locked != Rect2i() and not locked.has_point(map.local_to_map(unstick_pos + Hero.FEET_COLLISION_OFFSET)):
			unstick_pos = map.map_to_local(map.nav_window.find_closest_walkable_cell(locked.get_center())) - Hero.FEET_COLLISION_OFFSET
		leader.global_position = unstick_pos
		_anchor_pos = leader.global_position


func _is_step_walkable(map: Map, world_pos: Vector2) -> bool:
	var cell: Vector2i = map.local_to_map(world_pos)
	if not map.is_cell_walkable(cell):
		return false
	var locked: Rect2i = map.barriers.get_locked_room()
	if locked != Rect2i() and not locked.has_point(cell):
		return false
	return true


func _apply_movement(dir: Vector2) -> void:
	if dir.length_squared() < 0.01:
		release_movement()
		return
	var norm: Vector2 = dir.normalized()
	_set_axis_actions(norm.x, &"left", &"right")
	_set_axis_actions(norm.y, &"up", &"down")


func _set_axis_actions(value: float, neg_action: StringName, pos_action: StringName) -> void:
	if value < -0.08:
		var strength: float = ACTION_DEADZONE + (1.0 - ACTION_DEADZONE) * clampf(-value, 0.0, 1.0)
		Input.action_press(neg_action, strength)
		Input.action_release(pos_action)
	elif value > 0.08:
		var strength: float = ACTION_DEADZONE + (1.0 - ACTION_DEADZONE) * clampf(value, 0.0, 1.0)
		Input.action_press(pos_action, strength)
		Input.action_release(neg_action)
	else:
		Input.action_release(neg_action)
		Input.action_release(pos_action)
