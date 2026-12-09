# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Defines selectable dungeon run modes (Quick / Daily vs. Standard) and their scaling/medal rules.
class_name RunMode
extends RefCounted

enum Id {
	STANDARD,
	QUICK,
}

const STANDARD_SPEED_CUTOFFS: Array[float] = [1200.0, 1800.0, 2400.0]
const QUICK_SPEED_CUTOFFS: Array[float] = [600.0, 900.0, 1200.0]

const STANDARD_RANK_CUTOFFS: Array[int] = [12500, 10000, 7500, 4500]
const QUICK_RANK_CUTOFFS: Array[int] = [8500, 7000, 5000, 3000]


static func get_key(mode: Id) -> String:
	return "quick" if mode == Id.QUICK else "standard"


static func from_key(key: String) -> Id:
	return Id.QUICK if key.to_lower() == "quick" else Id.STANDARD


static func get_display_name(mode: Id) -> String:
	return "Quick / Daily" if mode == Id.QUICK else "Standard"


static func get_short_name(mode: Id) -> String:
	return "Quick" if mode == Id.QUICK else "Standard"


static func get_time_expectation(mode: Id) -> String:
	return "~15-20 min" if mode == Id.QUICK else "~30-40 min"


static func get_max_depth(mode: Id) -> int:
	return WorldPlan.QUICK_MAX_DEPTH if mode == Id.QUICK else WorldPlan.MAX_DEPTH


static func get_wing_count(mode: Id) -> int:
	return 2 if mode == Id.QUICK else BossEncounter.WING_COUNT


static func get_target_rooms(mode: Id) -> int:
	return WorldPlan.QUICK_TARGET_ROOMS if mode == Id.QUICK else WorldPlan.TARGET_TOTAL_ROOMS


static func get_target_escapees(mode: Id) -> int:
	return WorldPlan.QUICK_TARGET_ESCAPEES if mode == Id.QUICK else WorldPlan.TARGET_TOTAL_ESCAPEES


static func get_records_section(mode: Id) -> StringName:
	return &"records_quick" if mode == Id.QUICK else &"records"


static func infer_from_gate_count(gate_count: int) -> Id:
	return Id.QUICK if gate_count > 0 and gate_count <= 2 else Id.STANDARD


static func get_speed_cutoffs(mode: Id) -> Array[float]:
	return QUICK_SPEED_CUTOFFS if mode == Id.QUICK else STANDARD_SPEED_CUTOFFS


static func get_rank_cutoffs(mode: Id) -> Array[int]:
	return QUICK_RANK_CUTOFFS if mode == Id.QUICK else STANDARD_RANK_CUTOFFS
