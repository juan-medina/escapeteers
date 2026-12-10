# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name HeroSelectPanel
extends MenuPanel

signal hero_selected(hero: HeroData)
signal codex_requested

const GRID_COLS: int = 5
const GRID_H_SEP: int = 5
const CARD_SIZE: Vector2 = Vector2(114.0, 120.0)

var _initialized: bool = false

@onready var _title_label: Label = $VBox/Title
@onready var _progress_label: Label = $VBox/ProgressLabel
@onready var _grid: GridContainer = $VBox/GridMargin/Grid
@onready var _back_button: Button = $VBox/Buttons/Back
@onready var _codex_button: Button = $VBox/Buttons/Codex
@onready var _codex_badge: Control = $VBox/Buttons/Codex/UnreadBadge


func _ready() -> void:
	super._ready()
	Codex.unread_changed.connect(_sync_codex_badge)
	_sync_codex_badge()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready() and is_visible_in_tree():
		_sync_codex_badge()
		if _initialized:
			_refresh_cards()


func initialize() -> void:
	for child: Node in _grid.get_children():
		(child as HeroSelectCard).initialize()
	_initialized = true
	_refresh_cards()


func _refresh_cards() -> void:
	var cards: Array[HeroSelectCard] = []
	for child: Node in _grid.get_children():
		var card: HeroSelectCard = child as HeroSelectCard
		var hero: HeroData = HeroData.get_hero(card.hero_id)
		var unlocked: bool = hero != null and HeroData.is_hero_unlocked(hero)
		card.visible = true
		card.custom_minimum_size = CARD_SIZE
		card.set_locked(not unlocked)
		card.set_mastery(Codex.get_hero_mastery(card.hero_id))
		cards.append(card)
	_progress_label.text = (
		&"Leaders Escaped: %d / %d   |   Feats: %d / %d"
		% [Codex.get_escaped_hero_count(), FeatData.TOTAL_LEADERS, Codex.get_unlocked_feat_count(), FeatData.get_total_count()]
	)

	_grid.columns = GRID_COLS
	_grid.add_theme_constant_override(&"h_separation", GRID_H_SEP)

	var count: int = cards.size()
	if count == 0:
		return

	first_focus = null
	for card: HeroSelectCard in cards:
		if not card.is_locked():
			first_focus = card
			break

	var split_col: int = floori(float(GRID_COLS) * 0.5)
	for i: int in range(count):
		var card: HeroSelectCard = cards[i]
		if card.is_locked():
			card.focus_neighbor_left = NodePath()
			card.focus_neighbor_right = NodePath()
			card.focus_neighbor_top = NodePath()
			card.focus_neighbor_bottom = NodePath()
			continue

		var row: int = floori(float(i) / float(GRID_COLS))
		var col: int = i % GRID_COLS
		card.focus_neighbor_left = _find_row_neighbor(cards, row, col, -1)
		card.focus_neighbor_right = _find_row_neighbor(cards, row, col, 1)

		var up_idx: int = i - GRID_COLS
		card.focus_neighbor_top = _find_vertical_neighbor(cards, up_idx)

		var down_idx: int = i + GRID_COLS
		if down_idx < count and not cards[down_idx].is_locked():
			card.focus_neighbor_bottom = cards[down_idx].get_path()
		else:
			var bottom_btn: Button = _back_button if col < split_col else _codex_button
			card.focus_neighbor_bottom = bottom_btn.get_path()

	var last_row: int = floori(float(count - 1) / float(GRID_COLS))
	_back_button.focus_neighbor_top = _find_nearest_unlocked_in_row(cards, last_row, 1)
	_codex_button.focus_neighbor_top = _find_nearest_unlocked_in_row(cards, last_row, maxi(2, GRID_COLS - 2))


static func _find_row_neighbor(cards: Array[HeroSelectCard], row: int, start_col: int, step: int) -> NodePath:
	var row_start: int = row * GRID_COLS
	var row_len: int = mini(GRID_COLS, cards.size() - row_start)
	for offset: int in range(1, row_len):
		var c: int = posmod(start_col + step * offset, row_len)
		var candidate: HeroSelectCard = cards[row_start + c]
		if not candidate.is_locked():
			return candidate.get_path()
	return NodePath()


static func _find_vertical_neighbor(cards: Array[HeroSelectCard], idx: int) -> NodePath:
	if idx < 0 or idx >= cards.size():
		return NodePath()
	if not cards[idx].is_locked():
		return cards[idx].get_path()
	var row: int = floori(float(idx) / float(GRID_COLS))
	var col: int = idx % GRID_COLS
	return _find_nearest_unlocked_in_row(cards, row, col)


static func _find_nearest_unlocked_in_row(cards: Array[HeroSelectCard], row: int, target_col: int) -> NodePath:
	var row_start: int = row * GRID_COLS
	var row_len: int = mini(GRID_COLS, cards.size() - row_start)
	for dist: int in range(row_len):
		for sign_dir: int in [-1, 1]:
			var c: int = target_col + sign_dir * dist
			if c >= 0 and c < row_len and not cards[row_start + c].is_locked():
				return cards[row_start + c].get_path()
	return NodePath()


func set_run_mode(mode: RunMode.Id) -> void:
	_title_label.text = &"Choose Your Hero - %s" % RunMode.get_display_name(mode)


func _sync_codex_badge() -> void:
	_codex_badge.visible = Codex.has_any_unread()


func _on_card_chosen(hero: HeroData) -> void:
	hero_selected.emit(hero)


func _on_codex_pressed() -> void:
	codex_requested.emit()
