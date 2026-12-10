# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Codex gallery displaying all 16 curated Feats, their unlock status, and bonus or progress details.
class_name CodexFeatsPanel
extends MenuPanel

const UNLOCKED_STATUS_COLOR: Color = Color(0.45, 0.95, 0.58, 1.0)
const LOCKED_STATUS_COLOR: Color = Color(0.62, 0.68, 0.78, 1.0)
const LOCKED_TITLE_COLOR: Color = Color(0.55, 0.58, 0.65, 1.0)

var _cards_by_id: Dictionary[StringName, CodexFeatCard] = {}

@onready var _title_label: Label = $VBox/Title
@onready var _grid: GridContainer = $VBox/Grid
@onready var _name_label: Label = $VBox/DetailPanel/Margin/VBox/HeaderRow/NameLabel
@onready var _category_label: Label = $VBox/DetailPanel/Margin/VBox/HeaderRow/CategoryLabel
@onready var _status_label: Label = $VBox/DetailPanel/Margin/VBox/HeaderRow/StatusLabel
@onready var _desc_label: Label = $VBox/DetailPanel/Margin/VBox/DescLabel
@onready var _bonus_label: Label = $VBox/DetailPanel/Margin/VBox/FooterRow/BonusLabel
@onready var _progress_label: Label = $VBox/DetailPanel/Margin/VBox/FooterRow/ProgressLabel


func _ready() -> void:
	for child: Node in _grid.get_children():
		var card: CodexFeatCard = child as CodexFeatCard
		_cards_by_id[card.feat_id] = card
	Codex.unread_changed.connect(_refresh_all_cards)
	super._ready()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready() and is_visible_in_tree():
		var start_card: CodexFeatCard = first_focus as CodexFeatCard
		back_button.focus_neighbor_top = start_card.get_path()
		_refresh_all_cards()
		_display_feat(start_card.feat_id)


func initialize() -> void:
	_refresh_all_cards()
	var start_card: CodexFeatCard = first_focus as CodexFeatCard
	_display_feat(start_card.feat_id)


func _refresh_all_cards() -> void:
	_title_label.text = &"Codex - Feats (%d / %d)" % [Codex.get_unlocked_feat_count(), FeatData.get_total_count()]
	var defeated_bosses: int = Codex.get_defeated_boss_count()
	var cleared_events: int = Codex.get_cleared_event_count()
	var escaped_leaders: int = Codex.get_escaped_hero_count()
	for feat_id: StringName in _cards_by_id:
		var card: CodexFeatCard = _cards_by_id[feat_id]
		var feat: FeatData = FeatData.get_feat(feat_id)
		var unlocked: bool = Codex.is_discovered(Codex.Category.FEATS, feat_id)
		var unread: bool = Codex.is_unread(Codex.Category.FEATS, feat_id)
		var progress_short: String = FeatData.get_progress_short(feat_id, defeated_bosses, cleared_events, escaped_leaders)
		card.refresh_state(feat, unlocked, unread, progress_short)


func _display_feat(feat_id: StringName) -> void:
	var feat: FeatData = FeatData.get_feat(feat_id)
	if feat == null:
		return
	var unlocked: bool = Codex.is_discovered(Codex.Category.FEATS, feat_id)
	if unlocked:
		_name_label.text = feat.name
		_name_label.add_theme_color_override(&"font_color", feat.color)
		_status_label.text = &"[UNLOCKED]"
		_status_label.add_theme_color_override(&"font_color", UNLOCKED_STATUS_COLOR)
		_desc_label.text = feat.description
	else:
		_name_label.text = "???" if feat.is_secret else feat.name
		_name_label.add_theme_color_override(&"font_color", LOCKED_TITLE_COLOR)
		_status_label.text = &"[LOCKED]"
		_status_label.add_theme_color_override(&"font_color", LOCKED_STATUS_COLOR)
		_desc_label.text = feat.secret_hint if feat.is_secret else feat.description

	_category_label.text = &"[%s]" % feat.category
	if feat.bonus_points > 0:
		_bonus_label.visible = true
		_bonus_label.text = &"Repeatable Escape Bonus: +%d pts" % feat.bonus_points
	else:
		_bonus_label.visible = false

	_progress_label.text = (
		FeatData
		. get_progress_detail(
			feat_id,
			Codex.get_defeated_boss_count(),
			Codex.get_cleared_event_count(),
			Codex.get_escaped_hero_count(),
		)
	)


func _on_card_inspected(feat_id: StringName) -> void:
	var card: CodexFeatCard = _cards_by_id[feat_id]
	back_button.focus_neighbor_top = card.get_path()
	if is_visible_in_tree() and Codex.is_discovered(Codex.Category.FEATS, feat_id) and Codex.is_unread(Codex.Category.FEATS, feat_id):
		Codex.mark_viewed(Codex.Category.FEATS, feat_id)
	_display_feat(feat_id)
