# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

extends Node

signal unread_changed

enum Category {
	HEROES,
	ENEMIES,
	BOSSES,
	ITEMS,
	EVENTS,
	FEATS,
}

enum HeroMastery {
	NONE,
	QUICK,
	STANDARD,
	BOTH,
}

const SAVE_PATH: StringName = &"user://codex.cfg"
const SECTION_PROGRESS: StringName = &"progress"
const KEY_DEFEATED_BOSSES: StringName = &"defeated_bosses"
const KEY_CLEARED_EVENTS: StringName = &"cleared_events"
const KEY_ESCAPED_QUICK: StringName = &"escaped_heroes_quick"
const KEY_ESCAPED_STANDARD: StringName = &"escaped_heroes_standard"
const DISCOVERED_KEYS: Dictionary[Category, StringName] = {
	Category.HEROES: &"discovered_heroes",
	Category.ENEMIES: &"discovered_enemies",
	Category.BOSSES: &"discovered_bosses",
	Category.ITEMS: &"discovered_items",
	Category.EVENTS: &"discovered_events",
	Category.FEATS: &"discovered_feats",
}
const VIEWED_KEYS: Dictionary[Category, StringName] = {
	Category.HEROES: &"viewed_heroes",
	Category.ENEMIES: &"viewed_enemies",
	Category.BOSSES: &"viewed_bosses",
	Category.ITEMS: &"viewed_items",
	Category.EVENTS: &"viewed_events",
	Category.FEATS: &"viewed_feats",
}
const DEFAULT_HERO_IDS: Array[StringName] = [
	&"archer",
	&"armored_axeman",
	&"knight",
	&"knight_templar",
	&"lancer",
	&"priest",
	&"soldier",
	&"swordsman",
	&"wizard",
]

var _discovered: Dictionary[Category, Dictionary] = {}
var _viewed: Dictionary[Category, Dictionary] = {}
var _defeated_bosses: Dictionary = {}
var _cleared_events: Dictionary = {}
var _escaped_quick: Dictionary = {}
var _escaped_standard: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for category: Category in DISCOVERED_KEYS:
		_discovered[category] = {}
		_viewed[category] = {}
	_seed_default_heroes()
	_load()


func is_discovered(category: Category, entry_id: StringName) -> bool:
	var discovered_set: Dictionary = _discovered[category]
	return discovered_set.has(entry_id)


func is_unread(category: Category, entry_id: StringName) -> bool:
	var discovered_set: Dictionary = _discovered[category]
	var viewed_set: Dictionary = _viewed[category]
	return discovered_set.has(entry_id) and not viewed_set.has(entry_id)


func has_unread(category: Category) -> bool:
	var discovered_set: Dictionary = _discovered[category]
	var viewed_set: Dictionary = _viewed[category]
	for entry_id: Variant in discovered_set:
		if not viewed_set.has(entry_id):
			return true
	return false


func has_any_unread() -> bool:
	for category: Category in DISCOVERED_KEYS:
		if has_unread(category):
			return true
	return false


func discover(category: Category, entry_id: StringName) -> void:
	var discovered_set: Dictionary = _discovered[category]
	if entry_id.is_empty() or discovered_set.has(entry_id):
		return
	discovered_set[entry_id] = true
	_save()
	unread_changed.emit()


func mark_viewed(category: Category, entry_id: StringName) -> void:
	var discovered_set: Dictionary = _discovered[category]
	var viewed_set: Dictionary = _viewed[category]
	if not discovered_set.has(entry_id) or viewed_set.has(entry_id):
		return
	viewed_set[entry_id] = true
	_save()
	unread_changed.emit()


func unlock_feat(feat_id: StringName) -> bool:
	if feat_id.is_empty() or is_discovered(Category.FEATS, feat_id):
		return false
	discover(Category.FEATS, feat_id)
	return true


func record_boss_defeated(boss_id: StringName) -> Array[StringName]:
	var unlocked: Array[StringName] = []
	if boss_id.is_empty():
		return unlocked
	if not _defeated_bosses.has(boss_id):
		_defeated_bosses[boss_id] = true
		_save()
	if get_defeated_boss_count() >= BossData.IMPLEMENTED_BOSS_IDS.size():
		_try_unlock_feat(unlocked, &"all_bosses_slain")
	return unlocked


func record_event_cleared(event_id: StringName) -> Array[StringName]:
	var unlocked: Array[StringName] = []
	if event_id.is_empty():
		return unlocked
	if not _cleared_events.has(event_id):
		_cleared_events[event_id] = true
		_save()
	if get_cleared_event_count() >= FeatData.ALL_EVENT_IDS.size():
		_try_unlock_feat(unlocked, &"event_master")
	return unlocked


func record_hero_escaped(hero_id: StringName, mode: RunMode.Id) -> void:
	if hero_id.is_empty():
		return
	var target: Dictionary = _escaped_quick if mode == RunMode.Id.QUICK else _escaped_standard
	if not target.has(hero_id):
		target[hero_id] = true
		_save()


func get_hero_mastery(hero_id: StringName) -> HeroMastery:
	var has_quick: bool = _escaped_quick.has(hero_id)
	var has_standard: bool = _escaped_standard.has(hero_id)
	if has_quick and has_standard:
		return HeroMastery.BOTH
	if has_standard:
		return HeroMastery.STANDARD
	if has_quick:
		return HeroMastery.QUICK
	return HeroMastery.NONE


func get_escaped_hero_count() -> int:
	var seen: Dictionary = _escaped_quick.duplicate()
	for hero_id: Variant in _escaped_standard:
		seen[hero_id] = true
	return seen.size()


func get_defeated_boss_count() -> int:
	var count: int = 0
	for boss_id: StringName in BossData.IMPLEMENTED_BOSS_IDS:
		if _defeated_bosses.has(boss_id):
			count += 1
	return count


func get_cleared_event_count() -> int:
	var count: int = 0
	for event_id: StringName in FeatData.ALL_EVENT_IDS:
		if _cleared_events.has(event_id):
			count += 1
	return count


func get_unlocked_feat_count() -> int:
	return _discovered[Category.FEATS].size()


func evaluate_run_feats(stats: RunStats, score: RunScore) -> Array[StringName]:
	var unlocked: Array[StringName] = []
	if stats.escaped:
		record_hero_escaped(stats.leader_class_id, stats.run_mode)
		_try_unlock_feat(unlocked, &"first_escape")
		if stats.run_mode == RunMode.Id.STANDARD:
			_try_unlock_feat(unlocked, &"standard_escape")
		if score.speed_tier == RunScore.SpeedTier.GOLD:
			_try_unlock_feat(unlocked, &"gold_speed")
		if score.arcade_rank == "S+":
			_try_unlock_feat(unlocked, &"rank_s_plus")
		for bonus: FeatData in score.challenge_bonuses:
			_try_unlock_feat(unlocked, bonus.id)
		if get_escaped_hero_count() >= FeatData.TOTAL_LEADERS:
			_try_unlock_feat(unlocked, &"all_leaders")

	if get_defeated_boss_count() >= BossData.IMPLEMENTED_BOSS_IDS.size():
		_try_unlock_feat(unlocked, &"all_bosses_slain")
	if get_cleared_event_count() >= FeatData.ALL_EVENT_IDS.size():
		_try_unlock_feat(unlocked, &"event_master")
	if is_discovered(Category.HEROES, &"torchero"):
		_try_unlock_feat(unlocked, &"secret_flame")
	return unlocked


func _try_unlock_feat(unlocked: Array[StringName], feat_id: StringName) -> void:
	if unlock_feat(feat_id):
		unlocked.append(feat_id)


func _seed_default_heroes() -> void:
	var discovered_heroes: Dictionary = _discovered[Category.HEROES]
	var viewed_heroes: Dictionary = _viewed[Category.HEROES]
	for hero_id: StringName in DEFAULT_HERO_IDS:
		discovered_heroes[hero_id] = true
		viewed_heroes[hero_id] = true


func _load() -> void:
	var config: ConfigFile = ConfigFile.new()
	var err: Error = config.load(SAVE_PATH)
	if err != OK:
		if err != ERR_FILE_NOT_FOUND:
			printerr(&"Codex: Failed to load progress from %s. Error: %d !" % [SAVE_PATH, err])
		_seed_default_heroes()
		return

	for category: Category in DISCOVERED_KEYS:
		_read_id_set(config, DISCOVERED_KEYS[category], _discovered[category])
		_read_id_set(config, VIEWED_KEYS[category], _viewed[category])
	_read_id_set(config, KEY_DEFEATED_BOSSES, _defeated_bosses)
	_read_id_set(config, KEY_CLEARED_EVENTS, _cleared_events)
	_read_id_set(config, KEY_ESCAPED_QUICK, _escaped_quick)
	_read_id_set(config, KEY_ESCAPED_STANDARD, _escaped_standard)
	_seed_default_heroes()
	if is_discovered(Category.HEROES, &"torchero") and not is_discovered(Category.FEATS, &"secret_flame"):
		_discovered[Category.FEATS][&"secret_flame"] = true
		_viewed[Category.FEATS][&"secret_flame"] = true
		_save()


func _save() -> void:
	var config: ConfigFile = ConfigFile.new()
	for category: Category in DISCOVERED_KEYS:
		config.set_value(SECTION_PROGRESS, DISCOVERED_KEYS[category], _dict_to_packed_array(_discovered[category]))
		config.set_value(SECTION_PROGRESS, VIEWED_KEYS[category], _dict_to_packed_array(_viewed[category]))
	config.set_value(SECTION_PROGRESS, KEY_DEFEATED_BOSSES, _dict_to_packed_array(_defeated_bosses))
	config.set_value(SECTION_PROGRESS, KEY_CLEARED_EVENTS, _dict_to_packed_array(_cleared_events))
	config.set_value(SECTION_PROGRESS, KEY_ESCAPED_QUICK, _dict_to_packed_array(_escaped_quick))
	config.set_value(SECTION_PROGRESS, KEY_ESCAPED_STANDARD, _dict_to_packed_array(_escaped_standard))

	var err: Error = config.save(SAVE_PATH)
	if err != OK:
		printerr(&"Codex: Failed to save progress to %s. Error: %d !" % [SAVE_PATH, err])


func _read_id_set(config: ConfigFile, key: StringName, target: Dictionary) -> void:
	var raw: Variant = config.get_value(SECTION_PROGRESS, key, PackedStringArray())
	if raw is PackedStringArray:
		var packed: PackedStringArray = raw
		for item: String in packed:
			if not item.is_empty():
				target[StringName(item)] = true
	elif raw is Array:
		var arr: Array = raw
		for item: Variant in arr:
			if item is String or item is StringName:
				var item_str: String = str(item)
				if not item_str.is_empty():
					target[StringName(item_str)] = true


static func _dict_to_packed_array(dict: Dictionary) -> PackedStringArray:
	var arr: PackedStringArray = PackedStringArray()
	for id_var: Variant in dict:
		arr.append(str(id_var))
	return arr
