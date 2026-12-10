# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name CodexPanel
extends MenuPanel

signal heroes_requested
signal enemies_requested
signal bosses_requested
signal items_requested
signal events_requested
signal mechanics_requested
signal feats_requested

@onready var _heroes_button: Button = $VBox/ButtonsVBox/Heroes
@onready var _heroes_badge: Control = $VBox/ButtonsVBox/Heroes/UnreadBadge
@onready var _enemies_button: Button = $VBox/ButtonsVBox/Enemies
@onready var _enemies_badge: Control = $VBox/ButtonsVBox/Enemies/UnreadBadge
@onready var _bosses_button: Button = $VBox/ButtonsVBox/Bosses
@onready var _bosses_badge: Control = $VBox/ButtonsVBox/Bosses/UnreadBadge
@onready var _items_button: Button = $VBox/ButtonsVBox/Items
@onready var _items_badge: Control = $VBox/ButtonsVBox/Items/UnreadBadge
@onready var _events_button: Button = $VBox/ButtonsVBox/Events
@onready var _events_badge: Control = $VBox/ButtonsVBox/Events/UnreadBadge
@onready var _mechanics_button: Button = $VBox/ButtonsVBox/Mechanics
@onready var _feats_button: Button = $VBox/ButtonsVBox/Feats
@onready var _feats_badge: Control = $VBox/ButtonsVBox/Feats/UnreadBadge


func _ready() -> void:
	super._ready()
	Codex.unread_changed.connect(_sync_badges)
	_sync_badges()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready() and is_visible_in_tree():
		_sync_badges()


func reset_focus_target() -> void:
	first_focus = _heroes_button


func _sync_badges() -> void:
	_heroes_badge.visible = Codex.has_unread(Codex.Category.HEROES)
	_enemies_badge.visible = Codex.has_unread(Codex.Category.ENEMIES)
	_bosses_badge.visible = Codex.has_unread(Codex.Category.BOSSES)
	_items_badge.visible = Codex.has_unread(Codex.Category.ITEMS)
	_events_badge.visible = Codex.has_unread(Codex.Category.EVENTS)
	_feats_badge.visible = Codex.has_unread(Codex.Category.FEATS)


func _on_heroes_pressed() -> void:
	first_focus = _heroes_button
	heroes_requested.emit()


func _on_enemies_pressed() -> void:
	first_focus = _enemies_button
	enemies_requested.emit()


func _on_bosses_pressed() -> void:
	first_focus = _bosses_button
	bosses_requested.emit()


func _on_items_pressed() -> void:
	first_focus = _items_button
	items_requested.emit()


func _on_events_pressed() -> void:
	first_focus = _events_button
	events_requested.emit()


func _on_mechanics_pressed() -> void:
	first_focus = _mechanics_button
	mechanics_requested.emit()


func _on_feats_pressed() -> void:
	first_focus = _feats_button
	feats_requested.emit()
