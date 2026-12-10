# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name EventDirector
extends RefCounted

const EVENT_MUSIC_FADE_IN: float = 0.35
const EVENT_MUSIC_FADE_OUT: float = 0.65
const EVENT_SHAKE_STRENGTH: float = 4.0
const EVENT_SHAKE_DURATION: float = 0.25
const EVENT_WARNING_COLOR: Color = Color(1.0, 0.28, 0.28, 1.0)
const EVENT_WAVE_COLOR: Color = Color(0.82, 0.42, 1.0, 1.0)
const EVENT_CLEAR_COLOR: Color = Color(1.0, 0.85, 0.35, 1.0)
const CURSED_CHEST_SCENE: PackedScene = preload("res://cursed_chest/cursed_chest.tscn")
const CURSED_OBELISK_SCENE: PackedScene = preload("res://cursed_obelisk/cursed_obelisk.tscn")
const RUNE_PLATE_SCENE: PackedScene = preload("res://rune_plate/rune_plate.tscn")
const BOSS_WAKE_ROOM_INSET: int = 3

var _hud: Hud
var _fog: Fog
var _camera: Camera2D
var _run_tracker: RunTracker = null
var _active_event_room: Rect2i = Rect2i()
var _cursed_chests: Array[CursedChest] = []
var _chests_by_room: Dictionary[Rect2i, CursedChest] = {}
var _obelisks_by_room: Dictionary[Rect2i, Array] = {}
var _active_obelisk_rooms: Array[Rect2i] = []
var _runes_by_room: Dictionary[Rect2i, Array] = {}
var _active_rune_rooms: Array[Rect2i] = []
var _charging_plate_by_room: Dictionary[Rect2i, RunePlate] = {}
var _active_ambush: WaveAmbush = null
var _bosses_by_room: Dictionary[Rect2i, Boss] = {}
var _room_bosses: Dictionary[Rect2i, Array] = {}
var _boss_room_state: Dictionary[Rect2i, Dictionary] = {}
var _active_boss_room: Rect2i = Rect2i()
var _shake_timer: float = 0.0
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0


func setup(hud: Hud, fog: Fog, camera: Camera2D, run_tracker: RunTracker = null) -> void:
	_hud = hud
	_fog = fog
	_camera = camera
	_run_tracker = run_tracker


func on_event_armed(room: Rect2i, title: StringName = &"Blood Spike Arena", subtitle: StringName = &"Clear all enemies to disarm spikes") -> void:
	_active_event_room = room
	Audio.play_sfx(Audio.Sfx.EVENT_START)
	Audio.set_music_track(Audio.MusicTrack.EVENT, EVENT_MUSIC_FADE_IN)
	_fog.set_event_atmosphere(true)
	trigger_shake(EVENT_SHAKE_STRENGTH, EVENT_SHAKE_DURATION)
	_hud.show_event_banner(&"! WARNING !", title, subtitle, EVENT_WARNING_COLOR)


func _on_event_wave(wave_num: int, total_waves: int) -> void:
	Audio.play_sfx(Audio.Sfx.TELEGRAPH)
	trigger_shake(2.5, 0.18)
	if wave_num >= total_waves:
		_hud.show_event_banner(&"! FINAL WAVE !", &"Wave %d / %d" % [wave_num, total_waves], &"Necromancers have arrived!", EVENT_WAVE_COLOR)
	else:
		_hud.show_event_banner(&"! WAVE %d / %d !" % [wave_num, total_waves], &"Cursed Ambush", &"Reinforcements incoming!", EVENT_WAVE_COLOR)


func on_event_disarmed(room: Rect2i) -> void:
	if room != _active_event_room:
		return
	_active_event_room = Rect2i()
	Audio.set_music_track(Audio.MusicTrack.GAME, EVENT_MUSIC_FADE_OUT)
	_fog.set_event_atmosphere(false)


func on_event_cleared(
	room: Rect2i, title: StringName = &"Blood Spike Arena", subtitle: StringName = &"Bonus reward dropped!", event_codex_id: StringName = &""
) -> void:
	Audio.play_sfx(Audio.Sfx.EVENT_CLEAR)
	if room == _active_event_room:
		_active_event_room = Rect2i()
		Audio.set_music_track(Audio.MusicTrack.GAME, EVENT_MUSIC_FADE_OUT)
		_fog.set_event_atmosphere(false)
	if not event_codex_id.is_empty() and _run_tracker != null:
		_run_tracker.record_event_cleared(event_codex_id)
	_hud.show_event_banner(&"ARENA CLEARED", title, subtitle, EVENT_CLEAR_COLOR)


func get_room_entry_title(map: Map, room: Rect2i) -> String:
	var room_level: int = clampi(map.get_room_depth(room), 1, WorldPlan.MAX_DEPTH)
	var event_type: WorldPlan.RoomEventType = map.plan.room_event_types.get(room, WorldPlan.RoomEventType.NONE)
	var title: String = ""
	match event_type:
		WorldPlan.RoomEventType.CLOSING_SPIKES:
			title = &"Blood Spike Arena - Lv. %d" % room_level
		WorldPlan.RoomEventType.WAVE_AMBUSH:
			title = &"Cursed Ambush - Lv. %d" % room_level
		WorldPlan.RoomEventType.CURSED_OBELISKS:
			title = &"Cursed Obelisks - Lv. %d" % room_level
		WorldPlan.RoomEventType.RUNE_PLATES:
			title = &"Rune Plates - Lv. %d" % room_level
		WorldPlan.RoomEventType.BOSS_LAIR:
			var enc: BossEncounter = map.plan.boss_encounters.get(room, null)
			if enc != null and not enc.is_cleared:
				var data: BossData = BossData.get_boss(enc.boss_id)
				var boss_name: String = data.name if data != null else String(enc.boss_id)
				title = &"Boss Lair: %s - Lv. %d" % [boss_name, room_level]
			else:
				title = &"Cleared Boss Lair - Lv. %d" % room_level
		_:
			var arch: StringName = RoomLayout.get_archetype_title(map.plan.get_room_archetype(room))
			title = &"%s - Lv. %d" % [arch, room_level]
	return title


func handle_map_event_armed(room: Rect2i, game: Game) -> void:
	on_event_armed(room)
	if not CombatAction.is_valid_target(game._character):
		return
	for enemy: Enemy in game._enemies:
		if not enemy.is_dead and enemy.home_room == room:
			enemy.set_target_candidate(game._character, true)


func handle_event_room_enemies_cleared(game: Game, room: Rect2i) -> bool:
	var event_type: WorldPlan.RoomEventType = game._map.plan.room_event_types.get(room, WorldPlan.RoomEventType.NONE)
	if event_type == WorldPlan.RoomEventType.CLOSING_SPIKES:
		var hazard: ClosingSpikeHazard = game._map.plan.closing_spike_hazards.get(room, null)
		if hazard != null and not hazard.is_cleared:
			hazard.clear()
			if game._map.active_event_room == room:
				game._map.active_event_room = Rect2i()
			var chest: CursedChest = _chests_by_room.get(room, null)
			if chest != null:
				chest.unlock_reward()
			on_event_cleared(room, &"Blood Spike Arena", &"Open the chest to claim your reward!", &"closing_spikes")
		return true
	if event_type == WorldPlan.RoomEventType.CURSED_OBELISKS:
		_try_clear_obelisk_room(game, room)
		return true
	if event_type == WorldPlan.RoomEventType.RUNE_PLATES:
		return true
	return false


func get_active_obelisks_in_room(room: Rect2i) -> Array[CursedObelisk]:
	var alive: Array[CursedObelisk] = []
	if not _obelisks_by_room.has(room):
		return alive
	for ob_var: Variant in _obelisks_by_room[room]:
		var obelisk: CursedObelisk = ob_var
		if obelisk != null and not obelisk.is_dead and obelisk.obelisk_state == CursedObelisk.ObeliskState.ACTIVE:
			alive.append(obelisk)
	return alive


func get_active_rune_plates_in_room(room: Rect2i) -> Array[RunePlate]:
	var active_plates: Array[RunePlate] = []
	if not _runes_by_room.has(room):
		return active_plates
	for plate_var: Variant in _runes_by_room[room]:
		var plate: RunePlate = plate_var
		if plate != null and plate.state != RunePlate.PlateState.DORMANT and plate.state != RunePlate.PlateState.COMPLETED:
			active_plates.append(plate)
	return active_plates


func is_active_open_event_room(room: Rect2i) -> bool:
	return _active_obelisk_rooms.has(room) or _active_rune_rooms.has(room)


func get_unclaimed_chest_in_room(room: Rect2i) -> CursedChest:
	var chest: CursedChest = _chests_by_room.get(room, null)
	if chest != null and chest.state == CursedChest.ChestState.READY_TO_LOOT:
		return chest
	return null


func on_player_died() -> void:
	_active_event_room = Rect2i()
	_active_ambush = null
	_reset_boss_tracking()
	_active_obelisk_rooms.clear()
	_active_rune_rooms.clear()
	_charging_plate_by_room.clear()
	if _hud != null:
		_hud.set_boss_bar(false)


func spawn_event_chests(map: Map, parent: Node2D) -> void:
	_cursed_chests.clear()
	_chests_by_room.clear()
	_reset_boss_tracking()
	_obelisks_by_room.clear()
	_active_obelisk_rooms.clear()
	_runes_by_room.clear()
	_active_rune_rooms.clear()
	_charging_plate_by_room.clear()
	_active_ambush = null
	for hazard: ClosingSpikeHazard in map.plan.closing_spike_hazards.values():
		_spawn_chest_at(map, parent, hazard.room, hazard.bait_cell)
	for ambush: WaveAmbush in map.plan.wave_ambushes.values():
		_spawn_chest_at(map, parent, ambush.room, ambush.bait_cell)
	for encounter: ObeliskEncounter in map.plan.obelisk_encounters.values():
		_spawn_chest_at(map, parent, encounter.room, encounter.bait_cell)
		_spawn_obelisks_for_encounter(map, parent, encounter)
	for rune_enc: RunePlateEncounter in map.plan.rune_encounters.values():
		_spawn_chest_at(map, parent, rune_enc.room, rune_enc.bait_cell)
		_spawn_runes_for_encounter(map, parent, rune_enc)


func spawn_boss_lairs(game: Game) -> void:
	_reset_boss_tracking()
	for enc: BossEncounter in game._map.plan.boss_encounters.values():
		_spawn_boss_for_encounter(game, enc)


func _reset_boss_tracking() -> void:
	_bosses_by_room.clear()
	_room_bosses.clear()
	_boss_room_state.clear()
	_active_boss_room = Rect2i()


func _erase_room_boss_tracking(room: Rect2i) -> void:
	_bosses_by_room.erase(room)
	_room_bosses.erase(room)
	_boss_room_state.erase(room)


func replace_boss_in_room(game: Game, room: Rect2i, boss_id: StringName) -> bool:
	var enc: BossEncounter = game._map.plan.boss_encounters.get(room, null)
	if enc == null or enc.is_cleared or enc.is_triggered:
		return false
	if enc.boss_id == boss_id and _bosses_by_room.has(room) and is_instance_valid(_bosses_by_room[room]):
		return true
	var data: BossData = BossData.get_boss(boss_id)
	if data == null or data.scene == null:
		return false
	var existing: Boss = _bosses_by_room.get(room, null)
	if existing != null:
		game._enemies.erase(existing)
		if is_instance_valid(existing):
			existing.queue_free()
	_erase_room_boss_tracking(room)
	enc.boss_id = boss_id
	_spawn_boss_for_encounter(game, enc)
	return true


func _spawn_boss_for_encounter(game: Game, enc: BossEncounter) -> void:
	var data: BossData = BossData.get_boss(enc.boss_id)
	if data == null or data.scene == null:
		return
	var boss: Boss = data.scene.instantiate() as Boss
	_register_boss_node(game, boss, enc.room, game._map.map_to_local(enc.spawn_cell))
	boss.set_level(clampi(enc.depth, 1, WorldPlan.MAX_DEPTH))
	_bosses_by_room[enc.room] = boss
	_boss_room_state[enc.room] = {&"max_hp": boss.get_encounter_max_hp(), &"stacks": 0, &"enrage_timer": 0.0, &"pending_splits": 0}


func _register_boss_node(game: Game, boss: Boss, room: Rect2i, pos: Vector2) -> void:
	game._characters.add_child(boss)
	boss.home_room = room
	boss.position = pos
	boss.map = game._map
	boss.projectiles_container = game._projectiles
	boss.y_sort_enabled = true
	boss.projectile_spawn_requested.connect(game._on_projectile_spawn_requested)
	boss.minion_summon_requested.connect(game._on_enemy_minion_summon_requested)
	boss.attacked.connect(game._on_enemy_attacked)
	boss.died.connect(game._on_enemy_died.bind(boss))
	boss.death_completed.connect(game._on_enemy_death_completed.bind(boss))
	boss.boss_awakened.connect(_on_boss_awakened.bind(game))
	boss.boss_health_changed.connect(_on_boss_health_changed.bind(boss))
	boss.boss_action_announced.connect(_on_boss_action_announced.bind(boss))
	boss.boss_shake_requested.connect(_on_boss_shake_requested)
	boss.boss_enraged.connect(_on_boss_enraged.bind(boss))
	boss.boss_split_requested.connect(_on_boss_split_requested.bind(game))
	game._enemies.append(boss)
	var room_list: Array = _room_bosses.get(room, [])
	room_list.append(boss)
	_room_bosses[room] = room_list


func handle_boss_died(game: Game, boss: Boss) -> bool:
	var room: Rect2i = boss.home_room
	var enc: BossEncounter = game._map.plan.boss_encounters.get(room, null)
	if enc == null or enc.is_cleared:
		return false
	var room_list: Array = _room_bosses.get(room, [])
	room_list.erase(boss)
	var has_living_boss: bool = false
	for other_var: Variant in room_list:
		var other: Boss = other_var
		if is_instance_valid(other) and not other.is_dead:
			has_living_boss = true
			break
	var pending: int = _boss_room_state[room][&"pending_splits"] if _boss_room_state.has(room) else 0
	if has_living_boss or pending > 0:
		if _active_boss_room == room and pending == 0:
			var total_max: float = _boss_room_state[room][&"max_hp"] if _boss_room_state.has(room) else boss.get_encounter_max_hp()
			_hud.set_boss_bar(true, "", "", _get_room_boss_total_hp(room), total_max)
		return false
	enc.clear()
	_erase_room_boss_tracking(room)
	for enemy: Enemy in game._enemies.duplicate():
		if is_instance_valid(enemy) and not enemy.is_dead and enemy.is_minion and enemy.home_room == room:
			enemy.take_damage(999999.0, false)
	game._map.barriers.unlock_room(room, game._map._walkable_cells, game._map.nav_window)
	if game._map.active_event_room == room:
		game._map.active_event_room = Rect2i()
	if _active_boss_room == room:
		_active_boss_room = Rect2i()
	_hud.set_boss_bar(false)
	game._run_tracker.record_boss_defeated(boss.boss_id, _hud)

	_spawn_chest_at(game._map, game._characters, room, enc.spawn_cell)
	var chest: CursedChest = _chests_by_room.get(room, null)
	if chest != null:
		chest.unlock_reward()

	Audio.play_sfx(Audio.Sfx.EVENT_CLEAR)
	if room == _active_event_room:
		_active_event_room = Rect2i()
		Audio.set_music_track(Audio.MusicTrack.GAME, EVENT_MUSIC_FADE_OUT)
		_fog.set_event_atmosphere(false)
	var boss_name: String = boss.boss_data.name if boss.boss_data != null else String(boss.boss_id)
	_hud.show_event_banner(&"BOSS DEFEATED", boss_name, &"Open the chest to claim your spoils!", EVENT_CLEAR_COLOR)
	trigger_shake(6.0, 0.35)
	_hud.refresh_map_markers()
	return true


func _start_boss_fight(game: Game, room: Rect2i) -> void:
	var enc: BossEncounter = game._map.plan.boss_encounters.get(room, null)
	if enc == null or enc.is_triggered or enc.is_cleared:
		return
	var boss: Boss = _bosses_by_room.get(room, null)
	if boss == null or not is_instance_valid(boss) or boss.is_dead:
		return
	enc.is_triggered = true
	var interior: Rect2i = room.grow(-1)
	for i: int in range(1, game._squad.size()):
		var follower: Hero = game._squad[i]
		if not follower.is_dead and not interior.has_point(game._map.local_to_map(follower.global_position)):
			follower.squad_member.teleport_to_leader(follower, game._map)

	game._map.barriers.lock_room(room, game._map._walkable_cells, game._map.nav_window)
	game._map.active_event_room = room
	_active_boss_room = room
	_active_event_room = room
	Audio.play_sfx(Audio.Sfx.EVENT_START)
	Audio.set_music_track(Audio.MusicTrack.BOSS, EVENT_MUSIC_FADE_IN)
	_fog.set_event_atmosphere(true)
	trigger_shake(5.0, 0.30)

	var boss_name: String = boss.boss_data.name if boss.boss_data != null else String(boss.boss_id)
	var boss_role: String = boss.boss_data.role if boss.boss_data != null else ""
	var accent_color: Color = boss.boss_data.color if boss.boss_data != null else EVENT_WARNING_COLOR
	_hud.show_event_banner(&"! BOSS FIGHT !", "%s Lv.%d" % [boss_name, boss.level], boss_role, accent_color)
	var total_max: float = _boss_room_state[room][&"max_hp"] if _boss_room_state.has(room) else boss.get_encounter_max_hp()
	_hud.set_boss_bar(true, boss_name, boss_role, _get_room_boss_total_hp(room), total_max, accent_color, boss.level)
	if not boss.is_awakened:
		boss.awaken(game._character)


func _on_boss_awakened(boss: Boss, game: Game) -> void:
	_start_boss_fight(game, boss.home_room)


func _on_boss_health_changed(current_hp: float, _max_hp: float, boss: Boss) -> void:
	var room: Rect2i = boss.home_room
	if _active_boss_room != room or not _boss_room_state.has(room):
		return
	var state: Dictionary = _boss_room_state[room]
	var pending: int = state[&"pending_splits"]
	if pending > 0:
		return
	var total_cur: float = _get_room_boss_total_hp(room) if _room_bosses.has(room) else current_hp
	var total_max: float = state[&"max_hp"]
	_hud.set_boss_bar(true, "", "", total_cur, total_max)
	var cur_stacks: int = state[&"stacks"]
	if boss.uses_shared_enrage and cur_stacks == 0 and total_cur > 0.0 and total_cur <= total_max * BossData.shared.enrage_hp_threshold:
		_advance_shared_boss_enrage(room, boss)


func _on_boss_action_announced(message: String, color: Color, boss: Boss) -> void:
	if _active_boss_room == boss.home_room:
		_hud.show_event_toast(message, color)


func _on_boss_shake_requested(strength: float, duration: float) -> void:
	trigger_shake(strength, duration)


func _on_boss_enraged(stacks: int, boss: Boss) -> void:
	if _active_boss_room == boss.home_room:
		_hud.set_boss_bar(true, "", "", boss.health, boss.max_health, Color.WHITE, 0, stacks)


func _on_boss_split_requested(parent_boss: Boss, children_specs: Array[Dictionary], game: Game) -> void:
	var room: Rect2i = parent_boss.home_room
	if parent_boss.boss_data == null or parent_boss.boss_data.scene == null or not _boss_room_state.has(room):
		return
	var state: Dictionary = _boss_room_state[room]
	var cur_pending: int = state[&"pending_splits"]
	state[&"pending_splits"] = cur_pending + children_specs.size()
	Callable(self, &"_spawn_split_children_deferred").call_deferred(parent_boss.boss_data, parent_boss.level, room, children_specs, game)


func _spawn_split_children_deferred(boss_data: BossData, boss_level: int, room: Rect2i, children_specs: Array[Dictionary], game: Game) -> void:
	if not is_instance_valid(game) or not _boss_room_state.has(room):
		return
	var state: Dictionary = _boss_room_state[room]
	var cur_pending: int = state[&"pending_splits"]
	state[&"pending_splits"] = maxi(0, cur_pending - children_specs.size())
	if _active_boss_room != room:
		return
	var current_stacks: int = state[&"stacks"]
	for spec: Dictionary in children_specs:
		var child: Boss = boss_data.scene.instantiate() as Boss
		var spawn_pos: Vector2 = spec[&"pos"]
		_register_boss_node(game, child, room, spawn_pos)
		child.configure_split(boss_level, spec)
		child.awaken_split(game._character, current_stacks)
	var total_max: float = state[&"max_hp"]
	_hud.set_boss_bar(true, "", "", _get_room_boss_total_hp(room), total_max)


func _get_room_boss_total_hp(room: Rect2i) -> float:
	var total: float = 0.0
	for b_var: Variant in _room_bosses.get(room, []):
		var b: Boss = b_var
		if is_instance_valid(b) and not b.is_dead:
			total += b.get_boss_bar_current_hp()
	return total


func _advance_shared_boss_enrage(room: Rect2i, source_boss: Boss) -> void:
	if not _boss_room_state.has(room):
		return
	var state: Dictionary = _boss_room_state[room]
	var stacks: int = state[&"stacks"]
	stacks += 1
	state[&"stacks"] = stacks
	if stacks == 1:
		state[&"enrage_timer"] = 0.0
	var named_boss: Boss = source_boss
	for b_var: Variant in _room_bosses.get(room, []):
		var b: Boss = b_var
		if is_instance_valid(b) and not b.is_dead:
			if named_boss == null:
				named_boss = b
			b.sync_shared_enrage(stacks, true)
	var bname: String = "Boss"
	if named_boss != null:
		bname = named_boss.boss_data.name if named_boss.boss_data != null else String(named_boss.boss_id)
	trigger_shake(4.5 if stacks == 1 else 5.5, 0.28)
	var msg: String = "%s ENRAGES! Damage escalates over time!" % bname if stacks == 1 else "%s grows fiercer! (ENRAGED x%d)" % [bname, stacks]
	_hud.show_event_toast(msg, Boss.HIGH_ENRAGED_COLOR if stacks >= 3 else Boss.ENRAGED_COLOR)
	if _active_boss_room == room:
		var total_max: float = state[&"max_hp"]
		_hud.set_boss_bar(true, "", "", _get_room_boss_total_hp(room), total_max, Color.WHITE, 0, stacks)


func _spawn_runes_for_encounter(map: Map, parent: Node2D, encounter: RunePlateEncounter) -> void:
	var spawned: Array[RunePlate] = []
	for cell: Vector2i in encounter.plate_cells:
		var plate: RunePlate = RUNE_PLATE_SCENE.instantiate() as RunePlate
		parent.add_child(plate)
		plate.position = map.map_to_local(cell)
		plate.room = encounter.room
		spawned.append(plate)
	_runes_by_room[encounter.room] = spawned


func _spawn_obelisks_for_encounter(map: Map, parent: Node2D, encounter: ObeliskEncounter) -> void:
	var spawned: Array[CursedObelisk] = []
	for cell: Vector2i in encounter.obelisk_cells:
		var obelisk: CursedObelisk = CURSED_OBELISK_SCENE.instantiate() as CursedObelisk
		parent.add_child(obelisk)
		obelisk.position = map.map_to_local(cell)
		obelisk.home_room = encounter.room
		spawned.append(obelisk)
	_obelisks_by_room[encounter.room] = spawned


func _spawn_chest_at(map: Map, parent: Node2D, room: Rect2i, cell: Vector2i) -> void:
	var chest: CursedChest = CURSED_CHEST_SCENE.instantiate() as CursedChest
	parent.add_child(chest)
	chest.position = map.map_to_local(cell)
	chest.room = room
	_cursed_chests.append(chest)
	_chests_by_room[room] = chest


func update_events(game: Game, delta: float) -> void:
	for i: int in range(_cursed_chests.size() - 1, -1, -1):
		var chest: CursedChest = _cursed_chests[i]
		if chest.state == CursedChest.ChestState.WAITING:
			if PotionManager.is_hero_touching(game._character, chest.position, CursedChest.TRIGGER_DISTANCE):
				var ev_type: WorldPlan.RoomEventType = game._map.plan.room_event_types.get(chest.room, WorldPlan.RoomEventType.NONE)
				if ev_type == WorldPlan.RoomEventType.WAVE_AMBUSH:
					_start_wave_ambush(game, chest)
				elif ev_type == WorldPlan.RoomEventType.CLOSING_SPIKES:
					_start_closing_spikes(game, chest)
				elif ev_type == WorldPlan.RoomEventType.CURSED_OBELISKS:
					_start_obelisk_encounter(game, chest)
				elif ev_type == WorldPlan.RoomEventType.RUNE_PLATES:
					_start_rune_encounter(game, chest)
		elif chest.can_claim_reward() and PotionManager.is_hero_touching(game._character, chest.position, CursedChest.TRIGGER_DISTANCE):
			_claim_chest_reward(game, chest)

	if not _active_obelisk_rooms.is_empty():
		_update_obelisk_rooms(game)
	if not _active_rune_rooms.is_empty():
		_update_rune_rooms(game, delta)

	if _active_boss_room != Rect2i() and _boss_room_state.has(_active_boss_room):
		var room_state: Dictionary = _boss_room_state[_active_boss_room]
		var active_stacks: int = room_state[&"stacks"]
		if active_stacks > 0:
			var next_timer: float = room_state[&"enrage_timer"]
			next_timer += delta
			while next_timer >= BossData.shared.enrage_stack_interval:
				next_timer -= BossData.shared.enrage_stack_interval
				_advance_shared_boss_enrage(_active_boss_room, null)
			if _boss_room_state.has(_active_boss_room):
				room_state[&"enrage_timer"] = next_timer

	if game._current_room != Rect2i() and _bosses_by_room.has(game._current_room):
		var boss_enc: BossEncounter = game._map.plan.boss_encounters.get(game._current_room, null)
		if boss_enc != null and not boss_enc.is_triggered and not boss_enc.is_cleared:
			var dormant_boss: Boss = _bosses_by_room[game._current_room]
			if is_instance_valid(dormant_boss) and not dormant_boss.is_dead:
				var feet_cell: Vector2i = game._map.local_to_map(game._character.global_position + Vector2(0.0, 3.0))
				var interior: Rect2i = game._current_room.grow(-BOSS_WAKE_ROOM_INSET)
				if (
					interior.has_point(feet_cell)
					and game._map.plan.is_floor(feet_cell)
					and PotionManager.is_hero_touching(game._character, dormant_boss.global_position, BossData.shared.wake_trigger_radius)
				):
					_start_boss_fight(game, game._current_room)

	if _active_ambush == null:
		return

	var ev: Dictionary = _active_ambush.update(delta)
	if ev[&"ready_for_pentagrams"]:
		var roster: Array[StringName] = _active_ambush.build_wave_roster(_active_ambush.current_wave)
		var player_cell: Vector2i = game._map.local_to_map(game._character.global_position)
		var cells: Array[Vector2i] = _active_ambush.pick_spawn_cells(game._map.plan, roster.size(), player_cell)
		var spawns: Array[Dictionary] = []
		var count: int = mini(roster.size(), cells.size())
		for i: int in range(count):
			var pos: Vector2 = game._map.map_to_local(cells[i])
			spawns.append({&"pos": pos, &"id": roster[i]})
			var pentagram: Projectile = Projectile.acquire(Game.SUMMON_PENTAGRAM_SCENE)
			pentagram.global_position = pos
			game._on_projectile_spawn_requested(pentagram)
		Audio.play_sfx(Audio.Sfx.NECRO_SUMMON)
		if _active_ambush.current_wave >= 2:
			_on_event_wave(_active_ambush.current_wave, EncounterData.wave_ambush.total_waves)
		_active_ambush.begin_pentagrams(spawns)
	elif ev[&"ready_to_materialize"]:
		_materialize_ambush_wave(game, _active_ambush)
	elif _active_ambush.state == WaveAmbush.State.WAVE_ACTIVE and _active_ambush.wave_remaining <= 0:
		_check_ambush_wave_clear(game)


func handle_ambush_enemy_died(game: Game, enemy: Enemy, room: Rect2i) -> bool:
	if _active_ambush == null or room != _active_ambush.room:
		return false
	if not enemy.is_minion and not enemy.is_patrol_respawn:
		_active_ambush.wave_remaining = maxi(0, _active_ambush.wave_remaining - 1)
	_check_ambush_wave_clear(game)
	return true


func _start_closing_spikes(game: Game, chest: CursedChest) -> void:
	var room: Rect2i = chest.room
	var hazard: ClosingSpikeHazard = game._map.plan.closing_spike_hazards.get(room, null)
	if hazard == null or hazard.is_cleared or hazard.is_triggered:
		return
	chest.activate()
	hazard.arm()
	game._map.active_event_room = room
	on_event_armed(room, &"Blood Spike Arena", &"Clear all enemies to unlock the chest")

	var quota: int = game._map.get_room_enemy_quota(room)
	var room_center: Vector2 = game._map.map_to_local(room.get_center())
	var free_slots: int = Game.MAX_ENEMIES - game._enemies.size()
	if free_slots < quota:
		var needed_evict: int = quota - free_slots
		var dist_sq: float = game._character.global_position.distance_squared_to(room_center)
		game._reclaim_distant_enemies_for_room(room, dist_sq, needed_evict, game._character.global_position)

	var to_spawn: int = mini(quota, maxi(0, Game.MAX_ENEMIES - game._enemies.size()))
	var player_cell: Vector2i = game._map.local_to_map(game._character.global_position)
	var cells: Array[Vector2i] = WaveAmbush.pick_spawn_cells_in_room(game._map.plan, room, to_spawn, player_cell)
	var depth: int = clampi(game._map.get_room_depth(room), 1, WorldPlan.MAX_DEPTH)
	for cell: Vector2i in cells:
		var pos: Vector2 = game._map.map_to_local(cell)
		var pentagram: Projectile = Projectile.acquire(Game.SUMMON_PENTAGRAM_SCENE)
		pentagram.global_position = pos
		game._on_projectile_spawn_requested(pentagram)
		var enemy_scene: PackedScene = game._pick_enemy_scene_for_room(room, depth)
		game._spawn_enemy_at(pos, room, enemy_scene, depth, false, false)
		game._enemies[game._enemies.size() - 1].stay_in_home_room = true
	if not cells.is_empty():
		Audio.play_sfx(Audio.Sfx.NECRO_SUMMON)
	game._room_remaining_enemies[room] = cells.size()
	game._room_spawned_enemies[room] = cells.size()
	if cells.is_empty():
		handle_event_room_enemies_cleared(game, room)


func _start_obelisk_encounter(game: Game, chest: CursedChest) -> void:
	var room: Rect2i = chest.room
	var encounter: ObeliskEncounter = game._map.plan.obelisk_encounters.get(room, null)
	if encounter == null or encounter.is_cleared or encounter.is_triggered:
		return
	chest.activate()
	encounter.is_triggered = true
	game._map.active_event_room = room
	if not _active_obelisk_rooms.has(room):
		_active_obelisk_rooms.append(room)

	var depth: int = clampi(encounter.depth, 1, WorldPlan.MAX_DEPTH)
	var obelisks: Array = _obelisks_by_room.get(room, [])
	for ob_var: Variant in obelisks:
		var obelisk: CursedObelisk = ob_var
		if obelisk != null:
			obelisk.activate(depth, encounter.aura_radius)
			if not obelisk.died.is_connected(_on_obelisk_died):
				obelisk.died.connect(_on_obelisk_died.bind(game, room))

	on_event_armed(room, &"Cursed Obelisk Chamber", &"Shatter all 4 orbs and clear the guards")

	var used_cells: Dictionary[Vector2i, bool] = {encounter.bait_cell: true}
	for cell: Vector2i in encounter.obelisk_cells:
		used_cells[cell] = true

	var spawn_requests: Array[Dictionary] = []
	for i: int in range(encounter.obelisk_cells.size()):
		var roster: Array[StringName] = encounter.build_guard_roster_for_obelisk(i)
		var guard_cells: Array[Vector2i] = encounter.pick_guard_cells_around(game._map.plan, encounter.obelisk_cells[i], roster.size(), used_cells)
		var count: int = mini(roster.size(), guard_cells.size())
		for j: int in range(count):
			spawn_requests.append({&"pos": game._map.map_to_local(guard_cells[j]), &"id": roster[j]})

	var free_slots: int = Game.MAX_ENEMIES - game._enemies.size()
	if free_slots < spawn_requests.size():
		var room_center: Vector2 = game._map.map_to_local(room.get_center())
		var dist_sq: float = game._character.global_position.distance_squared_to(room_center)
		game._reclaim_distant_enemies_for_room(room, dist_sq, spawn_requests.size() - free_slots, game._character.global_position)

	var spawned_count: int = 0
	for req: Dictionary in spawn_requests:
		if game._enemies.size() >= Game.MAX_ENEMIES:
			break
		var pos: Vector2 = req[&"pos"]
		var enemy_id: StringName = req[&"id"]
		var pentagram: Projectile = Projectile.acquire(Game.SUMMON_PENTAGRAM_SCENE)
		pentagram.global_position = pos
		game._on_projectile_spawn_requested(pentagram)
		game._spawn_enemy_at(pos, room, _scene_for_enemy_id(enemy_id), depth, false, false)
		game._enemies[game._enemies.size() - 1].stay_in_home_room = true
		spawned_count += 1
	if spawned_count > 0:
		Audio.play_sfx(Audio.Sfx.NECRO_SUMMON)
	game._room_remaining_enemies[room] = spawned_count
	game._room_spawned_enemies[room] = spawned_count
	_refresh_obelisk_auras(game, room)


func _update_obelisk_rooms(game: Game) -> void:
	for room: Rect2i in _active_obelisk_rooms:
		_refresh_obelisk_auras(game, room)
		if game._current_room == room:
			if _active_event_room != room:
				_active_event_room = room
				Audio.set_music_track(Audio.MusicTrack.EVENT, EVENT_MUSIC_FADE_IN)
				_fog.set_event_atmosphere(true)
		elif _active_event_room == room:
			on_event_disarmed(room)


func _refresh_obelisk_auras(game: Game, room: Rect2i) -> void:
	var alive_obelisks: Array[CursedObelisk] = get_active_obelisks_in_room(room)
	var tethers_by_obelisk: Array[Array] = []
	for _i: int in range(alive_obelisks.size()):
		tethers_by_obelisk.append([])

	for enemy: Enemy in game._enemies:
		if enemy.is_dead or enemy.home_room != room:
			continue
		var shielded: bool = false
		for i: int in range(alive_obelisks.size()):
			var r_sq: float = alive_obelisks[i].aura_radius * alive_obelisks[i].aura_radius
			if enemy.global_position.distance_squared_to(alive_obelisks[i].global_position) <= r_sq:
				shielded = true
				tethers_by_obelisk[i].append(enemy.global_position)
		enemy.is_damage_immune = shielded

	for i: int in range(alive_obelisks.size()):
		var world_pts: Array[Vector2] = []
		for pos_var: Variant in tethers_by_obelisk[i]:
			world_pts.append(pos_var)
		alive_obelisks[i].set_tether_world_positions(world_pts)


func _on_obelisk_died(game: Game, room: Rect2i) -> void:
	trigger_shake(3.0, 0.20)
	_refresh_obelisk_auras(game, room)
	_try_clear_obelisk_room(game, room)


func _try_clear_obelisk_room(game: Game, room: Rect2i) -> void:
	var encounter: ObeliskEncounter = game._map.plan.obelisk_encounters.get(room, null)
	if encounter == null or encounter.is_cleared:
		return
	if not get_active_obelisks_in_room(room).is_empty():
		return
	for enemy: Enemy in game._enemies:
		if not enemy.is_dead and enemy.home_room == room:
			return
	encounter.clear()
	_active_obelisk_rooms.erase(room)
	if game._map.active_event_room == room:
		game._map.active_event_room = Rect2i()
	var chest: CursedChest = _chests_by_room.get(room, null)
	if chest != null:
		chest.unlock_reward()
	on_event_cleared(room, &"Cursed Obelisk Chamber", &"Open the chest to claim your reward!", &"cursed_obelisks")
	game._patrol_manager.schedule_respawn(room)


func _start_rune_encounter(game: Game, chest: CursedChest) -> void:
	var room: Rect2i = chest.room
	var encounter: RunePlateEncounter = game._map.plan.rune_encounters.get(room, null)
	if encounter == null or encounter.is_cleared or encounter.is_triggered:
		return
	chest.activate()
	encounter.is_triggered = true
	encounter.spawn_timer = encounter.get_trickle_interval()
	game._map.active_event_room = room
	if not _active_rune_rooms.has(room):
		_active_rune_rooms.append(room)

	for plate_var: Variant in _runes_by_room.get(room, []):
		var plate: RunePlate = plate_var
		if plate != null:
			plate.activate()
			if not plate.completed.is_connected(_on_rune_plate_completed):
				plate.completed.connect(_on_rune_plate_completed.bind(game, room))

	on_event_armed(room, &"Rune Plates Chamber", &"Hold 3 runes to purge - switching resets progress!")
	_spawn_rune_enemies(game, encounter, encounter.get_opening_spawn_count())


func _update_rune_rooms(game: Game, delta: float) -> void:
	for room: Rect2i in _active_rune_rooms.duplicate():
		var encounter: RunePlateEncounter = game._map.plan.rune_encounters.get(room, null)
		if encounter == null or encounter.is_cleared:
			_active_rune_rooms.erase(room)
			continue
		if game._current_room == room:
			if _active_event_room != room:
				_active_event_room = room
				Audio.set_music_track(Audio.MusicTrack.EVENT, EVENT_MUSIC_FADE_IN)
				_fog.set_event_atmosphere(true)
		elif _active_event_room == room:
			on_event_disarmed(room)

		var plates: Array[RunePlate] = get_active_rune_plates_in_room(room)
		var stepped_plate: RunePlate = null
		if game._current_room == room:
			for plate: RunePlate in plates:
				if plate.is_point_inside(game._character.global_position):
					stepped_plate = plate
					break

		if stepped_plate != null:
			var prev: RunePlate = _charging_plate_by_room.get(room, null)
			if prev != null and prev != stepped_plate and prev.state != RunePlate.PlateState.COMPLETED and prev.progress > 0.0:
				prev.reset_progress()
				trigger_shake(2.0, 0.12)
				Audio.play_sfx(Audio.Sfx.SPIKE_TRAP)
			_charging_plate_by_room[room] = stepped_plate

		for plate: RunePlate in plates:
			if plate.step_charge(delta, plate == stepped_plate):
				break

		if encounter.is_cleared:
			continue
		var tracked: RunePlate = _charging_plate_by_room.get(room, null)
		if tracked != null and tracked.progress <= 0.0:
			_charging_plate_by_room.erase(room)

		if game._current_room == room:
			encounter.spawn_timer -= delta
			if encounter.spawn_timer <= 0.0:
				encounter.spawn_timer = encounter.get_trickle_interval()
				_spawn_rune_enemies(game, encounter, encounter.get_trickle_spawn_count())


func _spawn_rune_enemies(game: Game, encounter: RunePlateEncounter, count: int) -> void:
	var room: Rect2i = encounter.room
	var alive_in_room: int = 0
	for enemy: Enemy in game._enemies:
		if not enemy.is_dead and enemy.home_room == room:
			alive_in_room += 1
	var capped_count: int = mini(count, encounter.get_max_alive() - alive_in_room)
	if capped_count <= 0:
		return
	var free_slots: int = Game.MAX_ENEMIES - game._enemies.size()
	if free_slots < capped_count:
		var room_center: Vector2 = game._map.map_to_local(room.get_center())
		var dist_sq: float = game._character.global_position.distance_squared_to(room_center)
		game._reclaim_distant_enemies_for_room(room, dist_sq, capped_count - free_slots, game._character.global_position)

	var roster: Array[StringName] = encounter.build_spawn_roster(capped_count)
	var player_cell: Vector2i = game._map.local_to_map(game._character.global_position)
	var cells: Array[Vector2i] = WaveAmbush.pick_spawn_cells_in_room(game._map.plan, room, roster.size(), player_cell)
	var depth: int = clampi(encounter.depth, 1, WorldPlan.MAX_DEPTH)
	var spawn_count: int = mini(roster.size(), cells.size())
	for i: int in range(spawn_count):
		if game._enemies.size() >= Game.MAX_ENEMIES:
			break
		var pos: Vector2 = game._map.map_to_local(cells[i])
		var pentagram: Projectile = Projectile.acquire(Game.SUMMON_PENTAGRAM_SCENE)
		pentagram.global_position = pos
		game._on_projectile_spawn_requested(pentagram)
		game._spawn_enemy_at(pos, room, _scene_for_enemy_id(roster[i]), depth, false, false)
		var spawned_enemy: Enemy = game._enemies[game._enemies.size() - 1]
		spawned_enemy.stay_in_home_room = true
		if encounter.total_spawned >= EncounterData.rune_plates.max_xp_grants:
			spawned_enemy.xp_value = 0.0
		encounter.total_spawned += 1
	if spawn_count > 0:
		Audio.play_sfx(Audio.Sfx.NECRO_SUMMON)


func _on_rune_plate_completed(plate: RunePlate, game: Game, room: Rect2i) -> void:
	if _charging_plate_by_room.get(room, null) == plate:
		_charging_plate_by_room.erase(room)

	var shock_sq: float = EncounterData.rune_plates.shockwave_radius * EncounterData.rune_plates.shockwave_radius
	for enemy: Enemy in game._enemies:
		if enemy.is_dead or enemy.home_room != room:
			continue
		var diff: Vector2 = enemy.global_position - plate.global_position
		if diff.length_squared() <= shock_sq:
			var push_dir: Vector2 = diff.normalized() if diff.length_squared() > 0.01 else Vector2.UP
			enemy.apply_knockback(push_dir * EncounterData.rune_plates.shockwave_knockback)
	trigger_shake(3.0, 0.22)

	var encounter: RunePlateEncounter = game._map.plan.rune_encounters.get(room, null)
	var remaining: int = get_active_rune_plates_in_room(room).size()
	if remaining > 0:
		_hud.show_event_toast(&"Rune %d / 3 Charged!" % (RunePlateEncounter.PLATE_COUNT - remaining), Color(0.45, 1.0, 0.72, 1.0))
		if encounter != null and not encounter.is_cleared:
			_spawn_rune_enemies(game, encounter, encounter.get_plate_surge_count())
		return

	if encounter == null or encounter.is_cleared:
		return
	encounter.clear()
	_active_rune_rooms.erase(room)
	_charging_plate_by_room.erase(room)
	if game._map.active_event_room == room:
		game._map.active_event_room = Rect2i()

	for enemy: Enemy in game._enemies.duplicate():
		if is_instance_valid(enemy) and not enemy.is_dead and enemy.home_room == room:
			enemy.xp_value = 0.0
			enemy.is_damage_immune = false
			enemy.take_damage(999999.0, false)

	trigger_shake(4.5, 0.30)
	var chest: CursedChest = _chests_by_room.get(room, null)
	if chest != null:
		chest.unlock_reward()
	on_event_cleared(room, &"Rune Plates Chamber", &"Ritual purged - Open the chest for loot!", &"rune_plates")
	game._patrol_manager.schedule_respawn(room)


func _start_wave_ambush(game: Game, chest: CursedChest) -> void:
	var room: Rect2i = chest.room
	var ambush: WaveAmbush = game._map.plan.wave_ambushes.get(room, null)
	if ambush == null or ambush.is_cleared or _active_ambush != null:
		return
	chest.activate()
	var interior: Rect2i = room.grow(-1)
	for i: int in range(1, game._squad.size()):
		var follower: Hero = game._squad[i]
		if not follower.is_dead and not interior.has_point(game._map.local_to_map(follower.global_position)):
			follower.squad_member.teleport_to_leader(follower, game._map)
	game._map.barriers.lock_room(room, game._map._walkable_cells, game._map.nav_window)
	game._map.active_event_room = room
	on_event_armed(room, &"Cursed Ambush", &"Survive 3 waves to break the seal")
	ambush.start()
	_active_ambush = ambush


func _materialize_ambush_wave(game: Game, ambush: WaveAmbush) -> void:
	var room: Rect2i = ambush.room
	var room_center: Vector2 = game._map.map_to_local(room.get_center())
	var free_slots: int = Game.MAX_ENEMIES - game._enemies.size()
	if free_slots < ambush.pending_spawns.size():
		var needed_evict: int = ambush.pending_spawns.size() - free_slots
		var dist_sq: float = game._character.global_position.distance_squared_to(room_center)
		game._reclaim_distant_enemies_for_room(room, dist_sq, needed_evict, game._character.global_position)

	var enemy_level: int = clampi(ambush.depth, 1, WorldPlan.MAX_DEPTH)
	var spawned_count: int = 0
	for entry: Dictionary in ambush.pending_spawns:
		if game._enemies.size() >= Game.MAX_ENEMIES:
			break
		var pos: Vector2 = entry[&"pos"]
		var enemy_id: StringName = entry[&"id"]
		game._spawn_enemy_at(pos, room, _scene_for_enemy_id(enemy_id), enemy_level, false, false)
		game._enemies[game._enemies.size() - 1].stay_in_home_room = true
		game._room_spawned_enemies[room] = game._room_spawned_enemies.get(room, 0) + 1
		spawned_count += 1
	ambush.activate_wave(spawned_count)


func _check_ambush_wave_clear(game: Game) -> void:
	if _active_ambush == null or _active_ambush.state != WaveAmbush.State.WAVE_ACTIVE:
		return
	var room: Rect2i = _active_ambush.room
	if _active_ambush.wave_remaining > 0:
		return
	if _active_ambush.current_wave >= EncounterData.wave_ambush.total_waves and game._room_summoned_enemies.get(room, 0) > 0:
		return
	if _active_ambush.advance_or_clear():
		_active_ambush = null
		game._map.barriers.unlock_room(room, game._map._walkable_cells, game._map.nav_window)
		game._map.active_event_room = Rect2i()
		var chest: CursedChest = _chests_by_room.get(room, null)
		if chest != null:
			chest.unlock_reward()
		on_event_cleared(room, &"Cursed Ambush", &"Exits unlocked - Open the chest for loot!", &"wave_ambush")
		game._patrol_manager.schedule_respawn(room)


func _claim_chest_reward(game: Game, chest: CursedChest) -> void:
	chest.claim_reward()
	_cursed_chests.erase(chest)
	_chests_by_room.erase(chest.room)
	Audio.play_sfx(Audio.Sfx.COIN_PICKUP)
	var facing: Vector2 = game._character.move_direction
	if facing.length_squared() < 0.01:
		facing = (chest.position - game._character.position).normalized()
	if facing.length_squared() < 0.01:
		facing = Vector2.DOWN
	var raw_anchor: Vector2 = chest.position + facing.normalized() * 34.0
	game._spawn_pickups_for_room(chest.room, true, raw_anchor)


static func get_codex_id(event_type: WorldPlan.RoomEventType) -> StringName:
	match event_type:
		WorldPlan.RoomEventType.CLOSING_SPIKES:
			return &"closing_spikes"
		WorldPlan.RoomEventType.WAVE_AMBUSH:
			return &"wave_ambush"
		WorldPlan.RoomEventType.CURSED_OBELISKS:
			return &"cursed_obelisks"
		WorldPlan.RoomEventType.RUNE_PLATES:
			return &"rune_plates"
		_:
			return &""


static func _scene_for_enemy_id(enemy_id: StringName) -> PackedScene:
	return Game.get_enemy_scene(enemy_id)


func trigger_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = maxf(_shake_duration, duration)
	_shake_timer = maxf(_shake_timer, duration)


func update(delta: float) -> void:
	if _shake_timer <= 0.0:
		_camera.offset = Vector2.ZERO
		return
	_shake_timer = maxf(0.0, _shake_timer - delta)
	var ratio: float = _shake_timer / _shake_duration if _shake_duration > 0.0 else 0.0
	var mag: float = _shake_strength * ratio
	_camera.offset = Vector2(randf_range(-mag, mag), randf_range(-mag, mag))
	if _shake_timer <= 0.0:
		_shake_strength = 0.0
		_shake_duration = 0.0
		_camera.offset = Vector2.ZERO
