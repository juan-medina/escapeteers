# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Run mode selection panel letting players pick Quick / Daily (2-wing) or Standard (4-wing) runs.
class_name RunModePanel
extends MenuPanel

signal mode_selected(mode: RunMode.Id)

@onready var _quick_card: Button = $VBox/CardsMargin/CardsRow/QuickCard
@onready var _quick_time_label: Label = $VBox/CardsMargin/CardsRow/QuickCard/Margin/VBox/TimeLabel
@onready var _quick_summary_label: Label = $VBox/CardsMargin/CardsRow/QuickCard/Margin/VBox/SummaryLabel
@onready var _quick_rooms_label: Label = $VBox/CardsMargin/CardsRow/QuickCard/Margin/VBox/RoomsLabel
@onready var _quick_gold_label: Label = $VBox/CardsMargin/CardsRow/QuickCard/Margin/VBox/GoldLabel
@onready var _quick_silver_label: Label = $VBox/CardsMargin/CardsRow/QuickCard/Margin/VBox/SilverLabel
@onready var _quick_bronze_label: Label = $VBox/CardsMargin/CardsRow/QuickCard/Margin/VBox/BronzeLabel
@onready var _quick_record_label: Label = $VBox/CardsMargin/CardsRow/QuickCard/Margin/VBox/RecordLabel

@onready var _standard_card: Button = $VBox/CardsMargin/CardsRow/StandardCard
@onready var _standard_time_label: Label = $VBox/CardsMargin/CardsRow/StandardCard/Margin/VBox/TimeLabel
@onready var _standard_summary_label: Label = $VBox/CardsMargin/CardsRow/StandardCard/Margin/VBox/SummaryLabel
@onready var _standard_rooms_label: Label = $VBox/CardsMargin/CardsRow/StandardCard/Margin/VBox/RoomsLabel
@onready var _standard_gold_label: Label = $VBox/CardsMargin/CardsRow/StandardCard/Margin/VBox/GoldLabel
@onready var _standard_silver_label: Label = $VBox/CardsMargin/CardsRow/StandardCard/Margin/VBox/SilverLabel
@onready var _standard_bronze_label: Label = $VBox/CardsMargin/CardsRow/StandardCard/Margin/VBox/BronzeLabel
@onready var _standard_record_label: Label = $VBox/CardsMargin/CardsRow/StandardCard/Margin/VBox/RecordLabel


func _ready() -> void:
	super._ready()
	refresh()


func refresh() -> void:
	_populate_card(
		RunMode.Id.QUICK,
		_quick_time_label,
		_quick_summary_label,
		_quick_rooms_label,
		_quick_gold_label,
		_quick_silver_label,
		_quick_bronze_label,
		_quick_record_label,
	)
	_populate_card(
		RunMode.Id.STANDARD,
		_standard_time_label,
		_standard_summary_label,
		_standard_rooms_label,
		_standard_gold_label,
		_standard_silver_label,
		_standard_bronze_label,
		_standard_record_label,
	)
	var last_mode: RunMode.Id = RunScore.load_last_run_mode()
	first_focus = _quick_card if last_mode == RunMode.Id.QUICK else _standard_card


func _populate_card(
	mode: RunMode.Id,
	time_label: Label,
	summary_label: Label,
	rooms_label: Label,
	gold_label: Label,
	silver_label: Label,
	bronze_label: Label,
	record_label: Label,
) -> void:
	var wings: int = RunMode.get_wing_count(mode)
	var rooms: int = RunMode.get_target_rooms(mode)
	var escapees: int = RunMode.get_target_escapees(mode)
	time_label.text = RunMode.get_time_expectation(mode)
	summary_label.text = &"%d Wings - %d Keys - %d Bosses" % [wings, wings, wings]
	rooms_label.text = &"%d Rooms - %d Escapees" % [rooms, escapees]

	var gold_s: float = RunScore.get_speed_tier_cutoff(RunScore.SpeedTier.GOLD, mode)
	var silver_s: float = RunScore.get_speed_tier_cutoff(RunScore.SpeedTier.SILVER, mode)
	var bronze_s: float = RunScore.get_speed_tier_cutoff(RunScore.SpeedTier.BRONZE, mode)
	gold_label.text = &"Gold < %s" % RunStats.format_duration(gold_s)
	silver_label.text = &"Silver < %s" % RunStats.format_duration(silver_s)
	bronze_label.text = &"Bronze < %s" % RunStats.format_duration(bronze_s)

	var summary: Dictionary = RunScore.load_mode_summary(mode)
	var best_escape: int = summary[&"best_escape_score"]
	var best_score: int = summary[&"best_score"]
	var fastest_sec: float = summary[&"fastest_escape_time"]
	if best_escape > 0 and fastest_sec >= 0.0:
		record_label.text = &"Best: %d  |  Fast: %s" % [best_escape, RunStats.format_duration(fastest_sec)]
	elif best_score > 0:
		record_label.text = &"Best: %d  |  No Escape Yet" % best_score
	else:
		record_label.text = &"No Runs Yet"


func _on_quick_pressed() -> void:
	_select_mode(RunMode.Id.QUICK)


func _on_standard_pressed() -> void:
	_select_mode(RunMode.Id.STANDARD)


func _select_mode(mode: RunMode.Id) -> void:
	RunScore.save_last_run_mode(mode)
	mode_selected.emit(mode)
