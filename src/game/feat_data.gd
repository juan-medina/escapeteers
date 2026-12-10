# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Defines curated player Feats and evaluates repeatable Escape Challenge Bonuses.
class_name FeatData
extends RefCounted

const FEATS_JSON_PATH: StringName = &"res://codex_panel/feats.json"
const DEFAULT_TOTAL_FEATS: int = 16
const SMALL_BAND_MAX_RESCUES: int = 3
const TOTAL_LEADERS: int = 10
const ALL_EVENT_IDS: Array[StringName] = [
	&"closing_spikes",
	&"wave_ambush",
	&"cursed_obelisks",
	&"rune_plates",
]
const CHALLENGE_BONUS_IDS: Array[StringName] = [
	&"iron_will",
	&"flawless",
	&"cartographer",
	&"dungeon_conqueror",
	&"steel_vanguard",
	&"arrow_and_ice",
	&"small_band",
	&"full_rescue",
]

static var _feats: Dictionary[StringName, FeatData] = {}
static var _ordered: Array[FeatData] = []

var id: StringName = &""
var name: String = ""
var category: String = ""
var color: Color = Color.WHITE
var description: String = ""
var bonus_points: int = 0
var bonus_tag: String = ""
var is_secret: bool = false
var secret_hint: String = ""


static func initialize() -> void:
	if not _feats.is_empty():
		return

	var root: Dictionary = await CharacterData.load_json_file(FEATS_JSON_PATH)
	if root.is_empty():
		return

	for key_var: Variant in root:
		var entry_var: Variant = root[key_var]
		if entry_var is Dictionary:
			var entry_dict: Dictionary = entry_var
			var feat: FeatData = _from_dict(entry_dict, StringName(str(key_var)))
			_feats[feat.id] = feat
			_ordered.append(feat)


static func _from_dict(dict: Dictionary, fallback_id: StringName) -> FeatData:
	var feat: FeatData = FeatData.new()
	var id_str: String = CharacterData._str_val(dict, &"id")
	feat.id = StringName(id_str) if not id_str.is_empty() else fallback_id
	feat.name = CharacterData._str_val(dict, &"name")
	feat.category = CharacterData._str_val(dict, &"category")
	feat.color = Color.from_string(CharacterData._str_val(dict, &"color"), Color.WHITE)
	feat.description = CharacterData._str_val(dict, &"description")
	feat.bonus_points = int(CharacterData._float_val(dict, &"bonus_points", 0.0))
	feat.bonus_tag = CharacterData._str_val(dict, &"bonus_tag")
	feat.is_secret = dict.get(&"secret", false) == true
	feat.secret_hint = CharacterData._str_val(dict, &"secret_hint")
	return feat


static func get_feat(feat_id: StringName) -> FeatData:
	return _feats.get(feat_id, null)


static func get_all_feats() -> Array[FeatData]:
	return _ordered.duplicate()


static func get_total_count() -> int:
	return _ordered.size() if not _ordered.is_empty() else DEFAULT_TOTAL_FEATS


static func evaluate_challenge_bonuses(stats: RunStats) -> Array[FeatData]:
	var earned: Array[FeatData] = []
	if not stats.escaped:
		return earned

	for bonus_id: StringName in CHALLENGE_BONUS_IDS:
		if not _is_challenge_earned(bonus_id, stats):
			continue
		var feat: FeatData = get_feat(bonus_id)
		if feat != null:
			earned.append(feat)
	return earned


static func _is_challenge_earned(bonus_id: StringName, stats: RunStats) -> bool:
	match bonus_id:
		&"iron_will":
			return _has_no_role(stats.recruited_class_ids, HeroData.Role.HEALER)
		&"flawless":
			return stats.fallen_companions == 0
		&"cartographer":
			return stats.explored_percent >= 100
		&"dungeon_conqueror":
			return stats.total_bosses > 0 and stats.bosses_defeated >= stats.total_bosses
		&"steel_vanguard":
			return _all_fighters_have_role(stats.recruited_class_ids, HeroData.Role.MELEE)
		&"arrow_and_ice":
			return _all_fighters_have_role(stats.recruited_class_ids, HeroData.Role.RANGED)
		&"small_band":
			return stats.escapees_rescued <= SMALL_BAND_MAX_RESCUES
		&"full_rescue":
			return stats.total_escapees > 0 and stats.escapees_rescued >= stats.total_escapees
		_:
			return false


static func _has_no_role(class_ids: Array[StringName], forbidden_role: HeroData.Role) -> bool:
	if class_ids.is_empty():
		return false
	for cid: StringName in class_ids:
		var hero: HeroData = HeroData.get_hero(cid)
		if hero == null or hero.role == forbidden_role:
			return false
	return true


static func _all_fighters_have_role(class_ids: Array[StringName], required_role: HeroData.Role) -> bool:
	if class_ids.is_empty():
		return false
	var has_required: bool = false
	for cid: StringName in class_ids:
		var hero: HeroData = HeroData.get_hero(cid)
		if hero == null:
			return false
		if hero.role == HeroData.Role.HEALER:
			continue
		if hero.role != required_role:
			return false
		has_required = true
	return has_required


static func get_progress_short(feat_id: StringName, defeated_bosses: int, cleared_events: int, escaped_leaders: int) -> String:
	match feat_id:
		&"all_bosses_slain":
			return &"%d / %d" % [defeated_bosses, BossData.IMPLEMENTED_BOSS_IDS.size()]
		&"event_master":
			return &"%d / %d" % [cleared_events, ALL_EVENT_IDS.size()]
		&"all_leaders":
			return &"%d / %d" % [escaped_leaders, TOTAL_LEADERS]
		_:
			return &""


static func get_progress_detail(feat_id: StringName, defeated_bosses: int, cleared_events: int, escaped_leaders: int) -> String:
	match feat_id:
		&"all_bosses_slain":
			return &"Bosses Slain: %d / %d" % [defeated_bosses, BossData.IMPLEMENTED_BOSS_IDS.size()]
		&"event_master":
			return &"Events Cleared: %d / %d" % [cleared_events, ALL_EVENT_IDS.size()]
		&"all_leaders":
			return &"Leaders Escaped: %d / %d" % [escaped_leaders, TOTAL_LEADERS]
		&"standard_escape":
			return &"Mode: Standard"
		_:
			return &"Mode: Quick / Daily or Standard"
