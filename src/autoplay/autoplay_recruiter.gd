# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Autoplay squad-building policy: answers recruit/level-up panels and keeps a player-like healer ratio.
class_name AutoplayRecruiter
extends RefCounted

const MELEE_IDS: Array[StringName] = [&"knight", &"armored_axeman", &"swordsman", &"knight_templar", &"torchero"]
const RANGED_IDS: Array[StringName] = [&"archer", &"wizard", &"soldier", &"priest"]
const HEALER_ID: StringName = &"priest"
## One Priest per N units: 6 is a typical player, 4 a conservative one, 8 a greedy one.
const HEALER_RATIO_BY_POLICY: Dictionary[String, int] = {
	"balanced": 6,
	"healer_heavy": 4,
	"healer_lean": 8,
	"melee_stack": 6,
	"ranged_kite": 6,
}

var build_policy: String = "balanced"


func handle_paused_panels(game: Game) -> void:
	var guard: int = 0
	while game.get_tree().paused and guard < 8:
		guard += 1
		if game._recruit_panel.visible:
			if game._reroll_coins > 0 and not game._recruit_panel._reroll_button.disabled:
				if _should_reroll_recruit(game._recruit_panel._cards_by_id, game):
					game._on_recruit_reroll_requested()
					continue
			var chosen_id: StringName = _pick_visible_card(game._recruit_panel._cards_by_id, game, false)
			if chosen_id == &"":
				break
			game._recruit_panel._on_card_chosen(HeroData.get_hero(chosen_id))
		elif game._level_up_panel.visible:
			var chosen_id: StringName = _pick_visible_card(game._level_up_panel._cards_by_id, game, true)
			if chosen_id == &"":
				break
			game._level_up_panel._on_card_chosen(HeroData.get_hero(chosen_id))
		elif game._hud._map_overlay.visible:
			game._hud._map_overlay.set_map_visible(false)
		else:
			break


func needs_healer(counts: Dictionary[StringName, int]) -> bool:
	var ratio: int = HEALER_RATIO_BY_POLICY.get(build_policy, 0)
	if ratio <= 0:
		return false
	var desired: int = maxi(1, int(float(_sum_counts(counts) + 1) / float(ratio)))
	return counts.get(HEALER_ID, 0) < desired


func _should_reroll_recruit(cards_by_id: Dictionary[StringName, UnitCard], game: Game) -> bool:
	if build_policy.begins_with("mono:"):
		var mono_id: StringName = StringName(build_policy.substr(5))
		return not cards_by_id.has(mono_id) or not cards_by_id[mono_id].visible
	if game._squad.size() >= 2 and needs_healer(game._get_squad_unit_counts()):
		return not cards_by_id.has(HEALER_ID) or not cards_by_id[HEALER_ID].visible
	return false


func _pick_visible_card(cards_by_id: Dictionary[StringName, UnitCard], game: Game, is_level_up: bool) -> StringName:
	var visible_ids: Array[StringName] = []
	for hero_id: StringName in cards_by_id:
		var card: UnitCard = cards_by_id[hero_id]
		if card.visible:
			visible_ids.append(hero_id)

	if visible_ids.is_empty():
		return &""
	if visible_ids.size() == 1:
		return visible_ids[0]

	var counts: Dictionary[StringName, int] = game._get_squad_unit_counts()
	var levels: Dictionary[StringName, int] = game._class_levels

	if build_policy == "random":
		return visible_ids[randi_range(0, visible_ids.size() - 1)]

	if build_policy.begins_with("mono:"):
		var mono_id: StringName = StringName(build_policy.substr(5))
		if visible_ids.has(mono_id):
			return mono_id

	if is_level_up:
		return _score_level_up_choice(visible_ids, counts, levels)
	return _score_recruit_choice(visible_ids, counts)


func _score_recruit_choice(choices: Array[StringName], counts: Dictionary[StringName, int]) -> StringName:
	var best_id: StringName = choices[0]
	var best_score: float = -INF
	var wants_healer: bool = needs_healer(counts)

	for hero_id: StringName in choices:
		var count: int = counts.get(hero_id, 0)
		var score: float = 0.0
		if hero_id == HEALER_ID:
			score = 200.0 if wants_healer else 5.0
		elif build_policy == "melee_stack":
			score = (100.0 if MELEE_IDS.has(hero_id) else 10.0) - float(count) * 4.0
		elif build_policy == "ranged_kite":
			score = (100.0 if RANGED_IDS.has(hero_id) else 10.0) - float(count) * 4.0
		else:
			var want_melee: bool = _count_group(counts, MELEE_IDS) <= _count_group(counts, RANGED_IDS)
			score = (80.0 if MELEE_IDS.has(hero_id) == want_melee else 45.0) - float(count) * 6.0
		if score > best_score:
			best_score = score
			best_id = hero_id
	return best_id


func _score_level_up_choice(choices: Array[StringName], counts: Dictionary[StringName, int], levels: Dictionary[StringName, int]) -> StringName:
	var best_id: StringName = choices[0]
	var best_score: float = -INF

	for hero_id: StringName in choices:
		var raw_count: int = counts.get(hero_id, 0)
		var raw_lvl: int = levels.get(hero_id, 1)
		var count: int = maxi(1, raw_count)
		var lvl: int = maxi(1, raw_lvl)
		var score: float = float(count) * 12.0 - float(lvl) * 3.0
		if build_policy == "melee_stack" and MELEE_IDS.has(hero_id):
			score += 50.0
		elif build_policy == "ranged_kite" and RANGED_IDS.has(hero_id):
			score += 50.0
		if score > best_score:
			best_score = score
			best_id = hero_id
	return best_id


static func _sum_counts(counts: Dictionary[StringName, int]) -> int:
	var total: int = 0
	for v: int in counts.values():
		total += v
	return total


static func _count_group(counts: Dictionary[StringName, int], group_ids: Array[StringName]) -> int:
	var total: int = 0
	for id: StringName in group_ids:
		total += counts.get(id, 0)
	return total
