# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Run mode selection panel letting players pick Quick / Daily (2-wing) or Standard (4-wing) runs.
class_name RunModePanel
extends MenuPanel

signal mode_selected(mode: RunMode.Id)

const QUICK_HERO_IDS: Array[StringName] = [&"knight", &"archer"]
const STANDARD_HERO_IDS: Array[StringName] = [&"knight", &"swordsman", &"priest", &"wizard"]

var _initialized: bool = false

@onready var _quick_card: Button = $VBox/CardsMargin/CardsRow/QuickCard
@onready var _quick_time_label: Label = $VBox/CardsMargin/CardsRow/QuickCard/Margin/VBox/HeaderRow/TimeLabel
@onready var _quick_summary_label: Label = $VBox/CardsMargin/CardsRow/QuickCard/Margin/VBox/SummaryLabel
@onready var _quick_gold_label: Label = $VBox/CardsMargin/CardsRow/QuickCard/Margin/VBox/MedalsRow/GoldLabel
@onready var _quick_silver_label: Label = $VBox/CardsMargin/CardsRow/QuickCard/Margin/VBox/MedalsRow/SilverLabel
@onready var _quick_bronze_label: Label = $VBox/CardsMargin/CardsRow/QuickCard/Margin/VBox/MedalsRow/BronzeLabel
@onready var _quick_record_label: Label = $VBox/CardsMargin/CardsRow/QuickCard/Margin/VBox/RecordLabel
@onready var _quick_heroes: Array[AnimatedSprite2D] = [
	$VBox/CardsMargin/CardsRow/QuickCard/Margin/VBox/Stage/Canvas/Hero1,
	$VBox/CardsMargin/CardsRow/QuickCard/Margin/VBox/Stage/Canvas/Hero2,
]

@onready var _standard_card: Button = $VBox/CardsMargin/CardsRow/StandardCard
@onready var _standard_time_label: Label = $VBox/CardsMargin/CardsRow/StandardCard/Margin/VBox/HeaderRow/TimeLabel
@onready var _standard_summary_label: Label = $VBox/CardsMargin/CardsRow/StandardCard/Margin/VBox/SummaryLabel
@onready var _standard_gold_label: Label = $VBox/CardsMargin/CardsRow/StandardCard/Margin/VBox/MedalsRow/GoldLabel
@onready var _standard_silver_label: Label = $VBox/CardsMargin/CardsRow/StandardCard/Margin/VBox/MedalsRow/SilverLabel
@onready var _standard_bronze_label: Label = $VBox/CardsMargin/CardsRow/StandardCard/Margin/VBox/MedalsRow/BronzeLabel
@onready var _standard_record_label: Label = $VBox/CardsMargin/CardsRow/StandardCard/Margin/VBox/RecordLabel
@onready var _standard_heroes: Array[AnimatedSprite2D] = [
	$VBox/CardsMargin/CardsRow/StandardCard/Margin/VBox/Stage/Canvas/Hero1,
	$VBox/CardsMargin/CardsRow/StandardCard/Margin/VBox/Stage/Canvas/Hero2,
	$VBox/CardsMargin/CardsRow/StandardCard/Margin/VBox/Stage/Canvas/Hero3,
	$VBox/CardsMargin/CardsRow/StandardCard/Margin/VBox/Stage/Canvas/Hero4,
]
@onready var _progress_label: Label = $VBox/ProgressLabel


func _ready() -> void:
	super._ready()
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready():
		_sync_sprite_playback()


func initialize() -> void:
	for i: int in range(QUICK_HERO_IDS.size()):
		_quick_heroes[i].sprite_frames = HeroData.get_hero(QUICK_HERO_IDS[i]).sprite_frames
	for i: int in range(STANDARD_HERO_IDS.size()):
		_standard_heroes[i].sprite_frames = HeroData.get_hero(STANDARD_HERO_IDS[i]).sprite_frames
	_initialized = true
	_sync_sprite_playback()


func refresh() -> void:
	_populate_card(
		RunMode.Id.QUICK,
		_quick_time_label,
		_quick_summary_label,
		_quick_gold_label,
		_quick_silver_label,
		_quick_bronze_label,
		_quick_record_label,
	)
	_populate_card(
		RunMode.Id.STANDARD,
		_standard_time_label,
		_standard_summary_label,
		_standard_gold_label,
		_standard_silver_label,
		_standard_bronze_label,
		_standard_record_label,
	)
	var last_mode: RunMode.Id = RunScore.load_last_run_mode()
	first_focus = _quick_card if last_mode == RunMode.Id.QUICK else _standard_card
	_progress_label.text = (
		&"Leaders Escaped: %d / %d   |   Feats: %d / %d"
		% [Codex.get_escaped_hero_count(), FeatData.TOTAL_LEADERS, Codex.get_unlocked_feat_count(), FeatData.get_total_count()]
	)


func _sync_sprite_playback() -> void:
	if not _initialized:
		return
	var playing: bool = is_visible_in_tree()
	for sprite: AnimatedSprite2D in _quick_heroes:
		if playing:
			sprite.play(Character.ANIM_RUN)
		else:
			sprite.pause()
	for sprite: AnimatedSprite2D in _standard_heroes:
		if playing:
			sprite.play(Character.ANIM_IDLE)
		else:
			sprite.pause()


func _populate_card(
	mode: RunMode.Id,
	time_label: Label,
	summary_label: Label,
	gold_label: Label,
	silver_label: Label,
	bronze_label: Label,
	record_label: Label,
) -> void:
	var wings: int = RunMode.get_wing_count(mode)
	var rooms: int = RunMode.get_target_rooms(mode)
	time_label.text = RunMode.get_time_expectation(mode)
	summary_label.text = &"%d Wings - %d Rooms - %d Bosses" % [wings, rooms, wings]

	var gold_s: float = RunScore.get_speed_tier_cutoff(RunScore.SpeedTier.GOLD, mode)
	var silver_s: float = RunScore.get_speed_tier_cutoff(RunScore.SpeedTier.SILVER, mode)
	var bronze_s: float = RunScore.get_speed_tier_cutoff(RunScore.SpeedTier.BRONZE, mode)
	gold_label.text = &"G <%s" % RunStats.format_duration(gold_s)
	silver_label.text = &"S <%s" % RunStats.format_duration(silver_s)
	bronze_label.text = &"B <%s" % RunStats.format_duration(bronze_s)

	var summary: Dictionary = RunScore.load_mode_summary(mode)
	var best_escape: int = summary[&"best_escape_score"]
	var best_score: int = summary[&"best_score"]
	var fastest_sec: float = summary[&"fastest_escape_time"]
	if best_escape > 0 and fastest_sec >= 0.0:
		record_label.text = &"Best %d  |  Fast %s" % [best_escape, RunStats.format_duration(fastest_sec)]
	elif best_score > 0:
		record_label.text = &"Best %d  |  No Escape Yet" % best_score
	else:
		record_label.text = &"No Runs Yet"


func _on_quick_pressed() -> void:
	_select_mode(RunMode.Id.QUICK)


func _on_standard_pressed() -> void:
	_select_mode(RunMode.Id.STANDARD)


func _select_mode(mode: RunMode.Id) -> void:
	RunScore.save_last_run_mode(mode)
	mode_selected.emit(mode)
