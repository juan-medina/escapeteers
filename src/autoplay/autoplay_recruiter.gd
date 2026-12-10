# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Autoplay squad-building policy: answers recruit/level-up panels and keeps a player-like healer ratio.
class_name AutoplayRecruiter
extends RefCounted

enum RecruitNeed {
	NONE,
	PREFER,
	URGENT,
}

const MELEE_IDS: Array[StringName] = [&"knight", &"armored_axeman", &"swordsman", &"knight_templar", &"torchero"]
const RANGED_IDS: Array[StringName] = [&"archer", &"wizard", &"soldier", &"lancer", &"priest"]
const HEALER_ID: StringName = &"priest"
const MAX_REROLLS_PER_PANEL: int = 2
const LEVEL_UP_REROLL_SCORE_GAP: float = 28.0
## One Priest per N units: 6 is a typical player, 4 a conservative one, 8 a greedy one.
const HEALER_RATIO_BY_POLICY: Dictionary[String, int] = {
	"balanced": 6,
	"healer_heavy": 4,
	"healer_lean": 8,
	"melee_stack": 6,
	"ranged_kite": 6,
}

var build_policy: String = "balanced"
var strategy_profile: String = AutoplayBot.PROFILE_COMPLETIONIST
var recruit_panels_handled: int = 0
var level_up_panels_handled: int = 0


func reset_counts() -> void:
	recruit_panels_handled = 0
	level_up_panels_handled = 0


func handle_paused_panels(game: Game) -> void:
	var guard: int = 0
	var recruit_rerolls: int = 0
	var level_up_rerolls: int = 0
	while game.get_tree().paused and guard < 8:
		guard += 1
		if game._recruit_panel.visible:
			if _try_spend_recruit_coins(game, recruit_rerolls < MAX_REROLLS_PER_PANEL):
				recruit_rerolls += 1
				continue
			var chosen_id: StringName = _pick_visible_card(game._recruit_panel._cards_by_id, game, false)
			if chosen_id == &"":
				break
			game._recruit_panel._on_card_chosen(HeroData.get_hero(chosen_id))
			recruit_panels_handled += 1
		elif game._level_up_panel.visible:
			if _try_spend_level_up_coins(game, level_up_rerolls < MAX_REROLLS_PER_PANEL):
				level_up_rerolls += 1
				continue
			var chosen_id: StringName = _pick_visible_card(game._level_up_panel._cards_by_id, game, true)
			if chosen_id == &"":
				break
			game._level_up_panel._on_card_chosen(HeroData.get_hero(chosen_id))
			level_up_panels_handled += 1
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


func _try_spend_recruit_coins(game: Game, can_reroll: bool) -> bool:
	var need: RecruitNeed = _get_recruit_need(game._recruit_panel._cards_by_id, game)
	if need == RecruitNeed.NONE:
		return false
	if game._reroll_coins >= Coin.CHOOSE_COST and not game._recruit_panel._choose_button.disabled:
		game._recruit_panel._on_choose_pressed()
		return false
	if can_reroll and game._reroll_coins >= Coin.REROLL_COST and not game._recruit_panel._reroll_button.disabled:
		if strategy_profile == AutoplayBot.PROFILE_MINIMAL and need != RecruitNeed.URGENT and game._reroll_coins >= Coin.CHOOSE_COST - 2:
			return false
		game._on_recruit_reroll_requested()
		return true
	return false


func _get_recruit_need(cards_by_id: Dictionary[StringName, UnitCard], game: Game) -> RecruitNeed:
	if build_policy == "random":
		return RecruitNeed.NONE
	if build_policy.begins_with("mono:"):
		var mono_id: StringName = StringName(build_policy.substr(5))
		return RecruitNeed.URGENT if not _is_card_visible(cards_by_id, mono_id) else RecruitNeed.NONE
	var counts: Dictionary[StringName, int] = game._get_squad_unit_counts()
	if game._squad.size() >= 2 and needs_healer(counts) and not _is_card_visible(cards_by_id, HEALER_ID):
		return RecruitNeed.URGENT
	var need: RecruitNeed = RecruitNeed.NONE
	if build_policy == "melee_stack" and not _has_any_visible_card(cards_by_id, MELEE_IDS):
		need = RecruitNeed.PREFER
	elif build_policy == "ranged_kite" and not _has_any_visible_card(cards_by_id, RANGED_IDS):
		need = RecruitNeed.PREFER
	elif build_policy == "balanced" and game._squad.size() >= 4:
		var melee_cnt: int = _count_group(counts, MELEE_IDS)
		var ranged_cnt: int = _count_group(counts, RANGED_IDS)
		if melee_cnt + 2 <= ranged_cnt and not _has_any_visible_card(cards_by_id, MELEE_IDS):
			need = RecruitNeed.PREFER
		elif ranged_cnt + 2 <= melee_cnt and not _has_any_visible_card(cards_by_id, RANGED_IDS):
			need = RecruitNeed.PREFER
	return need


func _try_spend_level_up_coins(game: Game, can_reroll: bool) -> bool:
	if build_policy == "random":
		return false
	var counts: Dictionary[StringName, int] = game._get_squad_unit_counts()
	if counts.size() <= LevelUpPanel.MAX_CHOICES:
		return false
	if not _wants_better_level_up(game._level_up_panel._cards_by_id, counts, game._class_levels):
		return false
	var reserve: int = _get_level_up_coin_reserve()
	if game._reroll_coins >= Coin.CHOOSE_COST + reserve and not game._level_up_panel._choose_button.disabled:
		game._level_up_panel._on_choose_pressed()
		return false
	if can_reroll and game._reroll_coins >= Coin.REROLL_COST + reserve and not game._level_up_panel._reroll_button.disabled:
		game._on_level_up_reroll_requested()
		return true
	return false


func _wants_better_level_up(
	cards_by_id: Dictionary[StringName, UnitCard],
	counts: Dictionary[StringName, int],
	levels: Dictionary[StringName, int],
) -> bool:
	var visible_ids: Array[StringName] = _collect_visible_ids(cards_by_id)
	var best_visible_score: float = -INF
	for hero_id: StringName in visible_ids:
		best_visible_score = maxf(best_visible_score, _get_level_up_score(hero_id, counts, levels))

	var best_overall_id: StringName = &""
	var best_overall_score: float = -INF
	var total_level: int = 0
	var active_classes: int = 0
	for hero_id: StringName in counts:
		if counts[hero_id] <= 0:
			continue
		active_classes += 1
		total_level += maxi(1, levels.get(hero_id, 1))
		var score: float = _get_level_up_score(hero_id, counts, levels)
		if score > best_overall_score:
			best_overall_score = score
			best_overall_id = hero_id

	if build_policy == "healer_heavy" and counts.get(HEALER_ID, 0) > 0 and not visible_ids.has(HEALER_ID) and active_classes > 0:
		var avg_lvl: float = float(total_level) / float(active_classes)
		if float(levels.get(HEALER_ID, 1)) < avg_lvl:
			return true
	return best_overall_id != &"" and not visible_ids.has(best_overall_id) and (best_overall_score - best_visible_score) >= LEVEL_UP_REROLL_SCORE_GAP


func _get_level_up_coin_reserve() -> int:
	if strategy_profile == AutoplayBot.PROFILE_MINIMAL:
		return 6
	if strategy_profile == AutoplayBot.PROFILE_BOSS_HUNTER:
		return 4
	return 2


static func _is_card_visible(cards_by_id: Dictionary[StringName, UnitCard], hero_id: StringName) -> bool:
	return cards_by_id.has(hero_id) and cards_by_id[hero_id].visible


static func _has_any_visible_card(cards_by_id: Dictionary[StringName, UnitCard], group_ids: Array[StringName]) -> bool:
	for hero_id: StringName in group_ids:
		if _is_card_visible(cards_by_id, hero_id):
			return true
	return false


static func _collect_visible_ids(cards_by_id: Dictionary[StringName, UnitCard]) -> Array[StringName]:
	var visible_ids: Array[StringName] = []
	for hero_id: StringName in cards_by_id:
		if cards_by_id[hero_id].visible:
			visible_ids.append(hero_id)
	return visible_ids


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


func _get_level_up_score(hero_id: StringName, counts: Dictionary[StringName, int], levels: Dictionary[StringName, int]) -> float:
	var raw_count: int = counts.get(hero_id, 0)
	var raw_lvl: int = levels.get(hero_id, 1)
	var count: int = maxi(1, raw_count)
	var lvl: int = maxi(1, raw_lvl)
	var score: float = float(count) * 12.0 - float(lvl) * 3.0
	if build_policy == "melee_stack" and MELEE_IDS.has(hero_id):
		score += 50.0
	elif build_policy == "ranged_kite" and RANGED_IDS.has(hero_id):
		score += 50.0
	return score


func _score_level_up_choice(choices: Array[StringName], counts: Dictionary[StringName, int], levels: Dictionary[StringName, int]) -> StringName:
	var best_id: StringName = choices[0]
	var best_score: float = -INF

	for hero_id: StringName in choices:
		var score: float = _get_level_up_score(hero_id, counts, levels)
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
