# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Loads and scales boss definitions from bosses.json and exposes shared boss rules and the active boss pool.
class_name BossData
extends EnemyData


class BossSharedConfig:
	extends RefCounted
	var wake_trigger_radius: float = 68.0
	var knockback_resistance: float = 0.92
	var stun_duration_mult: float = 0.35
	var stun_immunity_cooldown: float = 4.5
	var min_slow_multiplier: float = 0.72
	var enrage_hp_threshold: float = 0.50
	var enrage_stack_interval: float = 8.0
	var enrage_damage_per_stack: float = 0.38
	var enrage_cooldown_reduction_per_stack: float = 0.12
	var enrage_min_cooldown_mult: float = 0.45
	var enrage_speed_per_stack: float = 0.08
	var enrage_max_speed_mult: float = 1.50
	var minion_cap_per_wing: int = 2
	var minion_hp_base: float = 0.55
	var minion_hp_per_wing: float = 0.18

	static func from_dict(dict: Dictionary) -> BossSharedConfig:
		var cfg: BossSharedConfig = BossSharedConfig.new()
		cfg.wake_trigger_radius = CharacterData.req_float(dict, &"wake_trigger_radius")
		cfg.knockback_resistance = CharacterData.req_float(dict, &"knockback_resistance")
		cfg.stun_duration_mult = CharacterData.req_float(dict, &"stun_duration_mult")
		cfg.stun_immunity_cooldown = CharacterData.req_float(dict, &"stun_immunity_cooldown")
		cfg.min_slow_multiplier = CharacterData.req_float(dict, &"min_slow_multiplier")
		cfg.enrage_hp_threshold = CharacterData.req_float(dict, &"enrage_hp_threshold")
		cfg.enrage_stack_interval = CharacterData.req_float(dict, &"enrage_stack_interval")
		cfg.enrage_damage_per_stack = CharacterData.req_float(dict, &"enrage_damage_per_stack")
		cfg.enrage_cooldown_reduction_per_stack = CharacterData.req_float(dict, &"enrage_cooldown_reduction_per_stack")
		cfg.enrage_min_cooldown_mult = CharacterData.req_float(dict, &"enrage_min_cooldown_mult")
		cfg.enrage_speed_per_stack = CharacterData.req_float(dict, &"enrage_speed_per_stack")
		cfg.enrage_max_speed_mult = CharacterData.req_float(dict, &"enrage_max_speed_mult")
		cfg.minion_cap_per_wing = CharacterData.req_int(dict, &"minion_cap_per_wing")
		cfg.minion_hp_base = CharacterData.req_float(dict, &"minion_hp_base")
		cfg.minion_hp_per_wing = CharacterData.req_float(dict, &"minion_hp_per_wing")
		return cfg

	func get_minion_room_cap(base_cap: int, wing_index: int) -> int:
		return base_cap + wing_index * minion_cap_per_wing

	func get_minion_hp_mult(wing_index: int) -> float:
		return minion_hp_base + float(maxi(0, wing_index - 1)) * minion_hp_per_wing


const BOSSES_JSON_PATH: StringName = &"res://character/bosses/bosses.json"
const IMPLEMENTED_BOSS_IDS: Array[StringName] = [
	&"elozeny",
	&"esparraghorn",
	&"mardelock",
	&"sharnrisu",
	&"rightbigeye",
	&"adirban",
	&"sunastall",
	&"starnatz",
]

static var shared: BossSharedConfig = null
static var _cached_bosses: Dictionary[StringName, BossData] = {}

var boss_scale: float = 2.5
var tuning: Dictionary = {}


static func initialize() -> void:
	if not _cached_bosses.is_empty():
		return

	var root: Dictionary = await CharacterData.load_json_file(BOSSES_JSON_PATH)
	if root.is_empty():
		return
	shared = BossSharedConfig.from_dict(CharacterData.req_dict(root, &"shared"))
	var bosses_dict: Dictionary = CharacterData.req_dict(root, &"bosses")
	for entry: Dictionary in bosses_dict.values():
		var data: BossData = BossData._from_dict(entry)
		_cached_bosses[data.id] = data


static func _from_dict(dict: Dictionary) -> BossData:
	var b: BossData = BossData.new()
	b.parse_base_fields(dict)
	b.role = _str_val(dict, &"role")
	b.color = Color.from_string(_str_val(dict, &"color"), Color.WHITE)
	b.behavior = _str_val(dict, &"behavior")
	b.sprite_frames = extract_sprite_frames(b.scene)
	b.detection_range_stat = _dict_val(dict, &"detection_range")
	b.xp_stat = _dict_val(dict, &"xp")
	b.boss_scale = _float_val(dict, &"scale", 2.5)
	b.tuning = CharacterData.req_dict(dict, &"tuning")
	return b


static func get_boss(boss_id: StringName) -> BossData:
	return _cached_bosses.get(boss_id, null)


static func get_pool_ids() -> Array[StringName]:
	return IMPLEMENTED_BOSS_IDS.duplicate()


func apply_to_boss(boss: Boss, boss_level: int = 1) -> void:
	apply_to_enemy(boss, boss_level)
	boss.boss_data = self
	boss.boss_scale = boss_scale
