# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name HeroSelectPanel
extends MenuPanel

signal hero_selected(hero: HeroData)
signal codex_requested

const COLS_DEFAULT: int = 4
const COLS_EXPANDED: int = 5
const H_SEP_DEFAULT: int = 8
const H_SEP_EXPANDED: int = 5
const CARD_SIZE_DEFAULT: Vector2 = Vector2(140.0, 114.0)
const CARD_SIZE_EXPANDED: Vector2 = Vector2(114.0, 120.0)

var _initialized: bool = false

@onready var _title_label: Label = $VBox/Title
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
	var visible_cards: Array[HeroSelectCard] = []
	for child: Node in _grid.get_children():
		var card: HeroSelectCard = child as HeroSelectCard
		var hero: HeroData = HeroData.get_hero(card.hero_id)
		var unlocked: bool = hero != null and HeroData.is_hero_unlocked(hero)
		card.visible = unlocked
		if unlocked:
			visible_cards.append(card)

	var count: int = visible_cards.size()
	var is_expanded: bool = count > 8
	var cols: int = COLS_EXPANDED if is_expanded else COLS_DEFAULT
	var h_sep: int = H_SEP_EXPANDED if is_expanded else H_SEP_DEFAULT
	var card_size: Vector2 = CARD_SIZE_EXPANDED if is_expanded else CARD_SIZE_DEFAULT
	_grid.columns = cols
	_grid.add_theme_constant_override(&"h_separation", h_sep)

	for card: HeroSelectCard in visible_cards:
		card.custom_minimum_size = card_size

	if visible_cards.is_empty():
		return

	first_focus = visible_cards[0]
	var split_col: int = floori(float(cols) * 0.5)
	for i: int in range(count):
		var card: HeroSelectCard = visible_cards[i]
		var row: int = floori(float(i) / float(cols))
		var col: int = i % cols
		var row_start: int = row * cols
		var row_end: int = mini(count - 1, row_start + cols - 1)
		var left_idx: int = i - 1 if col > 0 else row_end
		var right_idx: int = i + 1 if i < row_end else row_start
		var up_idx: int = i - cols
		var down_idx: int = i + cols

		card.focus_neighbor_left = visible_cards[left_idx].get_path() if row_end > row_start else NodePath()
		card.focus_neighbor_right = visible_cards[right_idx].get_path() if row_end > row_start else NodePath()
		card.focus_neighbor_top = visible_cards[up_idx].get_path() if up_idx >= 0 else NodePath()
		if down_idx < count:
			card.focus_neighbor_bottom = visible_cards[down_idx].get_path()
		else:
			var bottom_btn: Button = _back_button if col < split_col else _codex_button
			card.focus_neighbor_bottom = bottom_btn.get_path()

	var last_row_start: int = floori(float(count - 1) / float(cols)) * cols
	var back_top_idx: int = mini(count - 1, last_row_start + 1)
	var codex_top_idx: int = mini(count - 1, last_row_start + maxi(2, cols - 2))
	_back_button.focus_neighbor_top = visible_cards[back_top_idx].get_path()
	_codex_button.focus_neighbor_top = visible_cards[codex_top_idx].get_path()


func set_run_mode(mode: RunMode.Id) -> void:
	_title_label.text = &"Choose Your Hero - %s" % RunMode.get_display_name(mode)


func _sync_codex_badge() -> void:
	_codex_badge.visible = Codex.has_any_unread()


func _on_card_chosen(hero: HeroData) -> void:
	hero_selected.emit(hero)


func _on_codex_pressed() -> void:
	codex_requested.emit()
