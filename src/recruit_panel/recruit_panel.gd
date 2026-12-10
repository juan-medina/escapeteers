# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name RecruitPanel
extends UiPanel

signal hero_selected(hero: HeroData, coin_cost: int)
signal reroll_requested
signal part_ways_requested

const MAX_CHOICES: int = 3
const REROLL_GUARANTEED_NEW: int = 2
const NORMAL_CARD_SIZE: Vector2 = Vector2(176.0, 98.0)
const CHOOSE_CARD_SIZE_4COL: Vector2 = Vector2(138.0, 98.0)
const CHOOSE_CARD_SIZE_5COL: Vector2 = Vector2(114.0, 98.0)
const NORMAL_TITLE: StringName = &"Choose a Companion"
const CHOOSE_TITLE: StringName = &"Choose Any Companion (6 Coins)"

var _recruit_roll_count: int = 0
var _healer_offered_early: bool = false
var _cards_by_id: Dictionary[StringName, UnitCard] = {}
var _current_choice_ids: Array[StringName] = []
var _visible_cards: Array[UnitCard] = []
var _last_inspected_card: UnitCard = null
var _last_class_levels: Dictionary[StringName, int] = {}
var _last_unit_counts: Dictionary[StringName, int] = {}
var _last_coins: int = 0
var _can_spend_coins: bool = false
var _is_choose_mode: bool = false
var _rolled_choices: Array[HeroData] = []

@onready var _title_label: Label = $Center/Panel/VBox/Title
@onready var _cards_container: GridContainer = $Center/Panel/VBox/CardsContainer
@onready var _details_panel: UnitDetailsPanel = $Center/Panel/VBox/UnitDetailsPanel
@onready var _coin_count_label: Label = $Center/Panel/VBox/RerollRow/CoinCountLabel
@onready var _reroll_button: Button = $Center/Panel/VBox/RerollRow/RerollButton
@onready var _choose_button: Button = $Center/Panel/VBox/RerollRow/ChooseButton
@onready var _part_ways_button: Button = $Center/Panel/VBox/RerollRow/PartWaysButton
@onready var _cancel_button: Button = $Center/Panel/VBox/RerollRow/CancelButton


func _ready() -> void:
	for child: Node in _cards_container.get_children():
		var card: UnitCard = child as UnitCard
		_cards_by_id[card.hero_id] = card
	super._ready()


func initialize() -> void:
	for card: UnitCard in _cards_by_id.values():
		card.initialize()


func setup_choices(
	class_levels: Dictionary[StringName, int], unit_counts: Dictionary[StringName, int], forced_hero_id: StringName = &"", reroll_coins: int = 0
) -> void:
	_is_choose_mode = false
	_last_class_levels = class_levels
	_last_unit_counts = unit_counts
	_last_coins = reroll_coins
	_can_spend_coins = forced_hero_id == &""
	_rolled_choices = _roll_choices(unit_counts, forced_hero_id)
	_apply_choices(_rolled_choices, class_levels, unit_counts, false)
	_update_reroll_ui(reroll_coins, _can_spend_coins)
	grab_first_focus()


func reroll_choices(class_levels: Dictionary[StringName, int], unit_counts: Dictionary[StringName, int], reroll_coins: int) -> void:
	_is_choose_mode = false
	_last_class_levels = class_levels
	_last_unit_counts = unit_counts
	_last_coins = reroll_coins
	_can_spend_coins = true
	_rolled_choices = HeroData.get_reroll_choices(MAX_CHOICES, REROLL_GUARANTEED_NEW, unit_counts, _current_choice_ids)
	if _rolled_choices.has(HeroData.get_hero(&"priest")):
		_healer_offered_early = true
	_apply_choices(_rolled_choices, class_levels, unit_counts, false)
	_update_reroll_ui(reroll_coins, true)
	if _reroll_button.disabled:
		grab_first_focus()


func _apply_choices(
	choices: Array[HeroData], class_levels: Dictionary[StringName, int], unit_counts: Dictionary[StringName, int], is_choose: bool
) -> void:
	for card: UnitCard in _cards_by_id.values():
		card.visible = false
	if not is_choose:
		_current_choice_ids.clear()
	_visible_cards.clear()
	_last_inspected_card = null

	_details_panel.visible = not is_choose
	_title_label.text = CHOOSE_TITLE if is_choose else NORMAL_TITLE

	var use_five_cols: bool = is_choose and choices.size() > 8
	var cols: int = (5 if use_five_cols else 4) if is_choose else MAX_CHOICES
	var h_sep: int = (5 if use_five_cols else 8) if is_choose else 12
	var card_size: Vector2 = (CHOOSE_CARD_SIZE_5COL if use_five_cols else CHOOSE_CARD_SIZE_4COL) if is_choose else NORMAL_CARD_SIZE
	_cards_container.columns = cols
	_cards_container.add_theme_constant_override(&"h_separation", h_sep)

	var choice_count: int = choices.size() if is_choose else mini(choices.size(), MAX_CHOICES)
	for i: int in range(choice_count):
		var data: HeroData = choices[i]
		if not is_choose:
			_current_choice_ids.append(data.id)
		var card: UnitCard = _cards_by_id[data.id]
		var lvl: int = class_levels.get(data.id, 1)
		var count: int = unit_counts.get(data.id, 0)
		_cards_container.move_child(card, i)
		card.custom_minimum_size = card_size
		card.update_stats(lvl, count)
		card.visible = true
		_visible_cards.append(card)
		if i == 0:
			first_focus = card

	if not _visible_cards.is_empty():
		_last_inspected_card = _visible_cards[0]
		_visible_cards[0].emit_inspected()


func _update_reroll_ui(reroll_coins: int, can_reroll: bool) -> void:
	_coin_count_label.text = &"Coins: %d" % reroll_coins
	_reroll_button.visible = not _is_choose_mode
	_choose_button.visible = not _is_choose_mode
	_part_ways_button.visible = not _is_choose_mode and can_reroll
	_cancel_button.visible = _is_choose_mode

	_reroll_button.disabled = not (can_reroll and reroll_coins >= Coin.REROLL_COST)
	_choose_button.disabled = not (can_reroll and reroll_coins >= Coin.CHOOSE_COST)
	_reroll_button.focus_mode = Control.FOCUS_NONE if (_reroll_button.disabled or not _reroll_button.visible) else Control.FOCUS_ALL
	_choose_button.focus_mode = Control.FOCUS_NONE if (_choose_button.disabled or not _choose_button.visible) else Control.FOCUS_ALL
	_part_ways_button.focus_mode = Control.FOCUS_ALL if _part_ways_button.visible else Control.FOCUS_NONE
	_cancel_button.focus_mode = Control.FOCUS_ALL if _cancel_button.visible else Control.FOCUS_NONE
	_update_focus_neighbors()


func _update_focus_neighbors() -> void:
	var count: int = _visible_cards.size()
	var cols: int = maxi(1, _cards_container.columns)
	var bottom_actions: Array[Button] = _get_enabled_action_buttons()
	var bottom_path: NodePath = bottom_actions[0].get_path() if not bottom_actions.is_empty() else NodePath()

	for i: int in range(count):
		var card: UnitCard = _visible_cards[i]
		var row: int = floori(float(i) / float(cols))
		var col: int = i % cols
		var row_start: int = row * cols
		var row_end: int = mini(count - 1, row_start + cols - 1)
		var left_idx: int = i - 1 if col > 0 else row_end
		var right_idx: int = i + 1 if i < row_end else row_start
		var up_idx: int = i - cols
		var down_idx: int = i + cols

		card.focus_neighbor_left = _visible_cards[left_idx].get_path() if row_end > row_start else NodePath()
		card.focus_neighbor_right = _visible_cards[right_idx].get_path() if row_end > row_start else NodePath()
		card.focus_neighbor_top = _visible_cards[up_idx].get_path() if up_idx >= 0 else NodePath()
		card.focus_neighbor_bottom = _visible_cards[down_idx].get_path() if down_idx < count else bottom_path

	for idx: int in range(bottom_actions.size()):
		var btn: Button = bottom_actions[idx]
		btn.focus_neighbor_left = bottom_actions[idx - 1].get_path() if idx > 0 else NodePath()
		btn.focus_neighbor_right = bottom_actions[idx + 1].get_path() if idx + 1 < bottom_actions.size() else NodePath()

	_update_reroll_top_neighbor()


func _get_enabled_action_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	if _is_choose_mode:
		buttons.append(_cancel_button)
		return buttons
	if not _reroll_button.disabled:
		buttons.append(_reroll_button)
	if not _choose_button.disabled:
		buttons.append(_choose_button)
	if _part_ways_button.visible:
		buttons.append(_part_ways_button)
	return buttons


func _update_reroll_top_neighbor() -> void:
	var target_path: NodePath = NodePath()
	if not _visible_cards.is_empty():
		var target: UnitCard = _last_inspected_card if (_last_inspected_card != null and _last_inspected_card.visible) else _visible_cards[0]
		target_path = target.get_path()
	for btn: Button in [_reroll_button, _choose_button, _part_ways_button, _cancel_button]:
		btn.focus_neighbor_top = target_path if btn.focus_mode != Control.FOCUS_NONE else NodePath()


func _roll_choices(unit_counts: Dictionary[StringName, int], forced_hero_id: StringName) -> Array[HeroData]:
	if forced_hero_id != &"":
		return [HeroData.get_hero(forced_hero_id)]

	_recruit_roll_count += 1
	var choices: Array[HeroData] = HeroData.get_random_choices(MAX_CHOICES, unit_counts)
	var priest_data: HeroData = HeroData.get_hero(&"priest")
	if choices.has(priest_data):
		_healer_offered_early = true
	elif _recruit_roll_count <= 2 and not _healer_offered_early and unit_counts.get(&"priest", 0) == 0:
		if _recruit_roll_count == 2 or randf() < 0.5:
			var replace_idx: int = randi_range(0, choices.size() - 1)
			choices[replace_idx] = priest_data
			_healer_offered_early = true
	return choices


func _on_card_chosen(hero_data: HeroData) -> void:
	var coin_cost: int = Coin.CHOOSE_COST if (_is_choose_mode and not _current_choice_ids.has(hero_data.id)) else 0
	_is_choose_mode = false
	visible = false
	hero_selected.emit(hero_data, coin_cost)


func _on_card_inspected(hero_data: HeroData, target_level: int, prev_level: int) -> void:
	_details_panel.show_hero(hero_data, target_level, prev_level)
	_last_inspected_card = _cards_by_id[hero_data.id]
	_update_reroll_top_neighbor()


func _on_reroll_pressed() -> void:
	reroll_requested.emit()


func _on_choose_pressed() -> void:
	if not _can_spend_coins or _last_coins < Coin.CHOOSE_COST:
		return
	_is_choose_mode = true
	var all_heroes: Array[HeroData] = HeroData.get_unlocked_heroes()
	_apply_choices(all_heroes, _last_class_levels, _last_unit_counts, true)
	_update_reroll_ui(_last_coins, _can_spend_coins)
	grab_first_focus()


func _on_cancel_pressed() -> void:
	_is_choose_mode = false
	_apply_choices(_rolled_choices, _last_class_levels, _last_unit_counts, false)
	_update_reroll_ui(_last_coins, _can_spend_coins)
	grab_first_focus()


func _on_part_ways_pressed() -> void:
	if not _can_spend_coins or _is_choose_mode:
		return
	visible = false
	part_ways_requested.emit()
