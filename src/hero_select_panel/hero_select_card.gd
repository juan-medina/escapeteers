# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name HeroSelectCard
extends Button

signal chosen(hero: HeroData)

const ROLE_NAMES: Dictionary[HeroData.Role, String] = {
	HeroData.Role.MELEE: "Melee",
	HeroData.Role.RANGED: "Ranged",
	HeroData.Role.HEALER: "Healer",
	HeroData.Role.HYBRID: "Hybrid",
}
const ROLE_COLORS: Dictionary[HeroData.Role, Color] = {
	HeroData.Role.MELEE: Color(1.0, 0.45, 0.35),
	HeroData.Role.RANGED: Color(0.40, 0.80, 1.0),
	HeroData.Role.HEALER: Color(0.40, 0.95, 0.55),
	HeroData.Role.HYBRID: Color(1.0, 0.80, 0.30),
}
const LOCKED_SILHOUETTE_COLOR: Color = Color(0.06, 0.06, 0.09, 1.0)
const LOCKED_TEXT_COLOR: Color = Color(0.50, 0.54, 0.62, 1.0)
const HP_VALUE_COLOR: Color = Color(0.40, 0.95, 0.45, 1.0)
const SUMMARY_TEXT_COLOR: Color = Color(0.78, 0.82, 0.88, 1.0)
const MASTERY_QUICK_COLOR: Color = Color(0.55, 0.88, 1.0, 1.0)
const MASTERY_GOLD_COLOR: Color = Color(1.0, 0.86, 0.36, 1.0)
const LOCKED_SUMMARY: String = "Find the unlit flames..."

@export var hero_id: StringName = &""
@export var mastery_quick_style: StyleBox = null
@export var mastery_standard_style: StyleBox = null

var _hero_data: HeroData = null
var _locked: bool = false

@onready var _preview_sprite: AnimatedSprite2D = $Margin/VBox/PreviewContainer/PreviewSprite
@onready var _name_label: Label = $Margin/VBox/NameLabel
@onready var _role_label: Label = $Margin/VBox/RoleLabel
@onready var _hp_value_label: Label = $Margin/VBox/HPRow/HPValue
@onready var _summary_label: Label = $Margin/VBox/SummaryLabel
@onready var _mastery_badge: PanelContainer = $MasteryBadge
@onready var _mastery_label: Label = $MasteryBadge/Label


func initialize() -> void:
	_hero_data = HeroData.get_hero(hero_id)
	_preview_sprite.sprite_frames = _hero_data.sprite_frames
	set_locked(false)


func set_locked(locked: bool) -> void:
	_locked = locked
	disabled = locked
	focus_mode = Control.FOCUS_NONE if locked else Control.FOCUS_ALL
	if locked:
		_mastery_badge.visible = false
		_preview_sprite.modulate = LOCKED_SILHOUETTE_COLOR
		_name_label.text = &"???"
		_name_label.add_theme_color_override(&"font_color", LOCKED_TEXT_COLOR)
		_role_label.text = &"Secret"
		_role_label.add_theme_color_override(&"font_color", LOCKED_TEXT_COLOR)
		_hp_value_label.text = &"???"
		_hp_value_label.add_theme_color_override(&"font_color", LOCKED_TEXT_COLOR)
		_summary_label.text = LOCKED_SUMMARY
		_summary_label.add_theme_color_override(&"font_color", LOCKED_TEXT_COLOR)
	elif _hero_data != null:
		_preview_sprite.modulate = Color.WHITE
		_name_label.text = _hero_data.name
		_name_label.add_theme_color_override(&"font_color", _hero_data.color)
		_role_label.text = ROLE_NAMES[_hero_data.role]
		_role_label.add_theme_color_override(&"font_color", ROLE_COLORS[_hero_data.role])
		_hp_value_label.text = &"%d" % int(_hero_data.get_health(1))
		_hp_value_label.add_theme_color_override(&"font_color", HP_VALUE_COLOR)
		_summary_label.text = _hero_data.summary
		_summary_label.add_theme_color_override(&"font_color", SUMMARY_TEXT_COLOR)
	_sync_sprite_playback()


func set_mastery(mastery: Codex.HeroMastery) -> void:
	if _locked or mastery == Codex.HeroMastery.NONE:
		_mastery_badge.visible = false
		return
	_mastery_badge.visible = true
	match mastery:
		Codex.HeroMastery.QUICK:
			_mastery_label.text = &"QK"
			_mastery_label.add_theme_color_override(&"font_color", MASTERY_QUICK_COLOR)
			_mastery_badge.add_theme_stylebox_override(&"panel", mastery_quick_style)
		Codex.HeroMastery.STANDARD:
			_mastery_label.text = &"STD"
			_mastery_label.add_theme_color_override(&"font_color", MASTERY_GOLD_COLOR)
			_mastery_badge.add_theme_stylebox_override(&"panel", mastery_standard_style)
		Codex.HeroMastery.BOTH:
			_mastery_label.text = &"Q+S"
			_mastery_label.add_theme_color_override(&"font_color", MASTERY_GOLD_COLOR)
			_mastery_badge.add_theme_stylebox_override(&"panel", mastery_standard_style)


func is_locked() -> bool:
	return _locked


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		_sync_sprite_playback()


func _sync_sprite_playback() -> void:
	if _hero_data == null:
		return
	if is_visible_in_tree() and not _locked:
		_preview_sprite.play(Character.ANIM_IDLE)
	else:
		_preview_sprite.animation = Character.ANIM_IDLE
		_preview_sprite.frame = 0
		_preview_sprite.pause()


func _on_pressed() -> void:
	if _locked:
		return
	chosen.emit(_hero_data)
