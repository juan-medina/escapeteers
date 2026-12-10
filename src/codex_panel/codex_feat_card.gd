# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Card widget displaying one curated Feat's unlock state, title, and bonus or progress tag.
class_name CodexFeatCard
extends Button

signal inspected(feat_id: StringName)

const UNLOCKED_BADGE_TEXT: StringName = &"OK"
const LOCKED_BADGE_TEXT: StringName = &"--"
const UNLOCKED_BADGE_COLOR: Color = Color(1.0, 0.86, 0.36, 1.0)
const LOCKED_BADGE_COLOR: Color = Color(0.55, 0.60, 0.68, 1.0)
const LOCKED_TITLE_COLOR: Color = Color(0.55, 0.59, 0.68, 1.0)
const BONUS_META_COLOR: Color = Color(1.0, 0.84, 0.42, 1.0)
const DEFAULT_META_COLOR: Color = Color(0.62, 0.68, 0.78, 1.0)
const SECRET_LOCKED_TITLE: StringName = &"???"

@export var feat_id: StringName = &""
@export var unlocked_badge_style: StyleBox = null
@export var locked_badge_style: StyleBox = null

@onready var _status_badge: PanelContainer = $Margin/HBox/StatusBadge
@onready var _status_label: Label = $Margin/HBox/StatusBadge/Label
@onready var _title_label: Label = $Margin/HBox/TextVBox/TitleLabel
@onready var _meta_label: Label = $Margin/HBox/TextVBox/MetaLabel
@onready var _unread_badge: Control = $UnreadBadge


func refresh_state(feat: FeatData, unlocked: bool, unread: bool, progress_short: String) -> void:
	if feat == null:
		return
	if unlocked:
		_status_badge.add_theme_stylebox_override(&"panel", unlocked_badge_style)
		_status_label.text = UNLOCKED_BADGE_TEXT
		_status_label.add_theme_color_override(&"font_color", UNLOCKED_BADGE_COLOR)
		_title_label.text = feat.name
		_title_label.add_theme_color_override(&"font_color", feat.color)
		_unread_badge.visible = unread
	else:
		_status_badge.add_theme_stylebox_override(&"panel", locked_badge_style)
		_status_label.text = LOCKED_BADGE_TEXT
		_status_label.add_theme_color_override(&"font_color", LOCKED_BADGE_COLOR)
		_title_label.text = String(SECRET_LOCKED_TITLE) if feat.is_secret else feat.name
		_title_label.add_theme_color_override(&"font_color", LOCKED_TITLE_COLOR)
		_unread_badge.visible = false

	if feat.bonus_points > 0:
		_meta_label.text = &"+%d Bonus" % feat.bonus_points
		_meta_label.add_theme_color_override(&"font_color", BONUS_META_COLOR if unlocked else DEFAULT_META_COLOR)
	elif not progress_short.is_empty():
		_meta_label.text = progress_short
		_meta_label.add_theme_color_override(&"font_color", DEFAULT_META_COLOR)
	elif feat.is_secret and not unlocked:
		_meta_label.text = &"Secret"
		_meta_label.add_theme_color_override(&"font_color", DEFAULT_META_COLOR)
	else:
		_meta_label.text = feat.category
		_meta_label.add_theme_color_override(&"font_color", DEFAULT_META_COLOR)


func emit_inspected() -> void:
	inspected.emit(feat_id)


func _on_focus_entered() -> void:
	emit_inspected()


func _on_mouse_entered() -> void:
	emit_inspected()


func _on_pressed() -> void:
	emit_inspected()
