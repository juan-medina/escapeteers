# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Loads and scales boss definitions from bosses.json and exposes the active boss pool.
class_name BossData
extends EnemyData

const BOSSES_JSON_PATH: StringName = &"res://character/bosses/bosses.json"
const IMPLEMENTED_BOSS_IDS: Array[StringName] = [&"elozeny", &"esparraghorn", &"mardelock", &"sharnrisu", &"rightbigeye", &"adirban"]

static var _cached_bosses: Dictionary[StringName, BossData] = {}

var boss_scale: float = 2.5


static func initialize() -> void:
	if not _cached_bosses.is_empty():
		return

	var root: Dictionary = await CharacterData.load_json_file(BOSSES_JSON_PATH)
	for entry: Dictionary in root.values():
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
	return b


static func get_boss(boss_id: StringName) -> BossData:
	return _cached_bosses.get(boss_id, null)


static func get_pool_ids() -> Array[StringName]:
	return IMPLEMENTED_BOSS_IDS.duplicate()


func apply_to_boss(boss: Boss, boss_level: int = 1) -> void:
	apply_to_enemy(boss, boss_level)
	boss.boss_data = self
	boss.boss_scale = boss_scale
