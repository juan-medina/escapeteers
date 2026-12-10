# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Tracks active run telemetry, escapee progress, companion tombstones, and Game Over score calculation.
class_name RunTracker
extends RefCounted

const TOMBSTONE_SCENE: PackedScene = preload("res://tombstone/tombstone.tscn")
const ESCAPE_EXIT_SCENE: PackedScene = preload("res://escape_exit/escape_exit.tscn")
const TOMBSTONE_STACK_OFFSET: float = 4.5
const PART_WAYS_TOAST_COLOR: Color = Color(0.76, 0.82, 0.90, 1.0)

var stats: RunStats = RunStats.new()
var has_escaped: bool = false

var _room_remaining_escapees: Dictionary[Rect2i, int] = {}
var _pending_recruit_room: Rect2i = Rect2i()
var _pending_recruit_candidate: Unknown = null
var _tombstone_cell_counts: Dictionary[Vector2i, int] = {}
var _last_reported_run_second: int = -1
var _escape_exit: EscapeExit = null
var _total_bosses: int = BossEncounter.WING_COUNT


func start_run(map: Map, hud: Hud, leader_id: StringName) -> void:
	has_escaped = false
	_escape_exit = null
	_room_remaining_escapees = _build_room_escapee_counts(map)
	_pending_recruit_room = Rect2i()
	_pending_recruit_candidate = null
	_tombstone_cell_counts.clear()
	_last_reported_run_second = -1
	_total_bosses = map.plan.boss_encounters.size()

	var total_escapees: int = 0
	for escapee_count: int in _room_remaining_escapees.values():
		total_escapees += escapee_count

	var active_mode: RunMode.Id = RunMode.infer_from_gate_count(map.plan.sector_gates.size())
	stats.reset(total_escapees, map.plan.rooms.size() + 1, leader_id, active_mode, _total_bosses)
	hud.setup_run_tracker(total_escapees, _room_remaining_escapees, _total_bosses, active_mode)
	hud.update_run_time(0.0)


func advance_time(delta: float, hud: Hud) -> void:
	stats.elapsed_time += delta
	var run_second: int = int(floorf(stats.elapsed_time))
	if run_second != _last_reported_run_second:
		_last_reported_run_second = run_second
		hud.update_run_time(stats.elapsed_time)


func begin_recruit(candidate: Unknown) -> void:
	_pending_recruit_room = candidate.home_room
	_pending_recruit_candidate = candidate


func complete_rescue(hud: Hud) -> void:
	if is_instance_valid(_pending_recruit_candidate):
		_pending_recruit_candidate.queue_free()
	_pending_recruit_candidate = null
	stats.record_rescue()
	_decrement_room_escapee(hud)
	hud.update_run_progress(stats.escapees_rescued, stats.total_escapees, stats.fallen_companions, stats.bosses_defeated, _total_bosses, true)


func part_ways(hud: Hud) -> void:
	if is_instance_valid(_pending_recruit_candidate):
		_pending_recruit_candidate.part_ways()
	_pending_recruit_candidate = null
	_decrement_room_escapee(hud)
	hud.show_event_toast(&"Wanderer went their own way", PART_WAYS_TOAST_COLOR)


func _decrement_room_escapee(hud: Hud) -> void:
	var prev_remaining: int = _room_remaining_escapees.get(_pending_recruit_room, 0)
	var remaining: int = maxi(0, prev_remaining - 1)
	_room_remaining_escapees[_pending_recruit_room] = remaining
	hud.set_room_unrescued_escapees(_pending_recruit_room, remaining)


func record_companion_death(hero: Hero, map: Map, characters_container: Node2D, hud: Hud) -> void:
	var death_cell: Vector2i = map.local_to_map(hero.global_position)
	var tile_pos: Vector2 = map.map_to_local(death_cell)
	var stack_idx: int = _tombstone_cell_counts.get(death_cell, 0)
	_tombstone_cell_counts[death_cell] = stack_idx + 1
	var spawn_pos: Vector2 = tile_pos
	if stack_idx > 0:
		var angle: float = float(stack_idx - 1) * 2.1
		spawn_pos += Vector2.from_angle(angle) * TOMBSTONE_STACK_OFFSET

	var tombstone: Tombstone = TOMBSTONE_SCENE.instantiate() as Tombstone
	characters_container.add_child(tombstone)
	tombstone.position = spawn_pos
	tombstone.setup(hero.hero_data)

	stats.record_companion_death(hero.hero_data.id)
	hud.add_fallen_marker(tile_pos, hero.hero_data.color)
	hud.update_run_progress(stats.escapees_rescued, stats.total_escapees, stats.fallen_companions, stats.bosses_defeated, _total_bosses, false, true)


func record_trap_damage(amount: float) -> void:
	stats.record_trap_damage(amount)


func record_boss_defeated(boss_id: StringName, hud: Hud) -> void:
	stats.record_boss_defeated(boss_id)
	var unlocked: Array[StringName] = Codex.record_boss_defeated(boss_id)
	_notify_live_feats(unlocked)
	hud.update_run_progress(
		stats.escapees_rescued, stats.total_escapees, stats.fallen_companions, stats.bosses_defeated, _total_bosses, false, false, true
	)


func record_class_recruited(hero_id: StringName) -> void:
	stats.record_class_recruited(hero_id)


func record_event_cleared(event_id: StringName) -> void:
	stats.record_event_cleared(event_id)
	var unlocked: Array[StringName] = Codex.record_event_cleared(event_id)
	_notify_live_feats(unlocked)


func record_feat_unlocked(feat_id: StringName) -> void:
	stats.record_feat_unlocked(feat_id)


func unlock_feat_live(feat_id: StringName) -> void:
	if Codex.unlock_feat(feat_id):
		_notify_live_feats([feat_id])


func _notify_live_feats(feat_ids: Array[StringName]) -> void:
	for fid: StringName in feat_ids:
		stats.record_feat_unlocked(fid)
		var feat: FeatData = FeatData.get_feat(fid)
		if feat != null:
			Alerts.feat_unlocked(feat.name)


func get_room_entry_title(map: Map, event_director: EventDirector, room: Rect2i) -> String:
	if room == map.hero_room:
		return &"Starting Chamber"
	return event_director.get_room_entry_title(map, room)


func spawn_escape_exit(map: Map, characters_container: Node2D) -> void:
	if map.plan.escape_exit_room.size == Vector2i.ZERO:
		return
	_escape_exit = ESCAPE_EXIT_SCENE.instantiate() as EscapeExit
	characters_container.add_child(_escape_exit)
	var door_left_world: Vector2 = map.map_to_local(map.plan.escape_exit_door_cell)
	_escape_exit.position = door_left_world + Vector2(8.0, 0.0)
	_escape_exit.room = map.plan.escape_exit_room


func is_entering_exit(leader: Hero) -> bool:
	if _escape_exit == null or has_escaped or leader.is_dead:
		return false
	return _escape_exit.is_leader_entering(leader.global_position)


func start_escape_sequence(game: Game) -> void:
	if _escape_exit == null or has_escaped:
		return
	has_escaped = true
	game._fog.set_event_atmosphere(false)
	game._hud.set_boss_bar(false)
	for enemy: Enemy in game._enemies:
		if is_instance_valid(enemy):
			enemy.set_physics_process(false)
			enemy.set_process(false)
	for child: Node in game._projectiles.get_children():
		child.set_process(false)
		child.set_physics_process(false)
		if child is CanvasItem:
			(child as CanvasItem).visible = false

	Audio.play_sfx(Audio.Sfx.DOOR_UNLOCK)
	Audio.set_music_track(Audio.MusicTrack.VICTORY, 0.35)

	var entry_pos: Vector2 = _escape_exit.get_entry_world_position()
	var living: Array[Hero] = []
	for member: Hero in game._squad:
		if is_instance_valid(member) and not member.is_dead:
			living.append(member)
	living.sort_custom(_compare_hero_dist_asc.bind(entry_pos))

	var seq: Tween = _escape_exit.create_tween()
	seq.set_parallel(true)
	seq.tween_property(game._camera, ^"position", _escape_exit.global_position + Vector2(0.0, 20.0), 0.45).set_trans(Tween.TRANS_SINE).set_ease(
		Tween.EASE_OUT
	)

	for i: int in range(living.size()):
		var hero: Hero = living[i]
		hero.set_physics_process(false)
		hero.set_process(false)
		hero.velocity = Vector2.ZERO
		hero._collision_shape.set_deferred(&"disabled", true)
		hero._health_bar.visible = false
		hero._ground_indicator.visible = false
		hero.flip_h = entry_pos.x < hero.position.x
		hero.play(Character.ANIM_RUN)

		var dist: float = hero.position.distance_to(entry_pos)
		if dist > 200.0:
			hero.position = entry_pos + (hero.position - entry_pos).normalized() * 160.0
			dist = 160.0
		var delay: float = 0.0 if hero.is_player else minf(float(i) * 0.035, 0.35)
		var move_dur: float = 0.28 if hero.is_player else clampf(dist / 175.0, 0.28, 0.95)
		var fade_dur: float = 0.18
		var fade_delay: float = delay + maxf(0.0, move_dur - fade_dur)
		seq.tween_property(hero, ^"position", entry_pos, move_dur).set_delay(delay).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		seq.tween_property(hero, ^"modulate", Color(2.0, 1.95, 1.65, 0.0), fade_dur).set_delay(fade_delay)
		seq.tween_property(hero, ^"scale", Vector2(0.8, 0.8), fade_dur).set_delay(fade_delay)
		seq.tween_callback(hero.hide).set_delay(delay + move_dur)

	seq.chain().tween_interval(0.22)
	seq.chain().tween_callback(_finish_escape_victory.bind(game))


func _finish_escape_victory(game: Game) -> void:
	var score: RunScore = build_run_score(game._squad, game._class_levels, game._hud, true)
	game._pause_overlay.open_victory(stats, score)


static func _compare_hero_dist_asc(a: Hero, b: Hero, entry_pos: Vector2) -> bool:
	if a.is_player != b.is_player:
		return a.is_player
	return a.position.distance_squared_to(entry_pos) < b.position.distance_squared_to(entry_pos)


func build_game_over_score(squad: Array[Hero], class_levels: Dictionary[StringName, int], hud: Hud) -> RunScore:
	return build_run_score(squad, class_levels, hud, false)


func build_run_score(
	squad: Array[Hero],
	class_levels: Dictionary[StringName, int],
	hud: Hud,
	did_escape: bool = false,
) -> RunScore:
	stats.escaped = did_escape
	hud.finalize_run_stats(stats, squad, class_levels)
	var score: RunScore = RunScore.calculate(stats)
	score.commit_records(stats)
	var unlocked_feats: Array[StringName] = Codex.evaluate_run_feats(stats, score)
	for fid: StringName in unlocked_feats:
		stats.record_feat_unlocked(fid)
	return score


static func _build_room_escapee_counts(map: Map) -> Dictionary[Rect2i, int]:
	var counts: Dictionary[Rect2i, int] = {}
	counts[map.hero_room] = map.get_starter_companion_spawn_positions().size()
	for room: Rect2i in map.plan.rooms:
		if map.plan.is_event_room(room):
			continue
		var count: int = map.plan.get_companion_spawns_for_room(room).size()
		if count > 0:
			counts[room] = count
	return counts
