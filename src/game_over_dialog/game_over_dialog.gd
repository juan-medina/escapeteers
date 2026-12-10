# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name GameOverDialog
extends UiPanel

signal codex_requested

const SCORE_ROW_SCENE: PackedScene = preload("res://game_over_dialog/score_card_row.tscn")
const CLASS_ROW_SCENE: PackedScene = preload("res://game_over_dialog/class_breakdown_row.tscn")
const GOLD_COLOR: Color = Color(1.0, 0.85, 0.40, 1.0)
const MUTED_COLOR: Color = Color(0.70, 0.75, 0.84, 1.0)
const DEFAULT_VALUE_COLOR: Color = Color(1.0, 1.0, 1.0, 1.0)
const COPIED_COLOR: Color = Color(0.45, 0.95, 0.58, 1.0)
const COPIED_FEEDBACK_SECONDS: float = 2.0
const WEB_COPY_TIMEOUT_MS: int = 2000
const SHARE_LABEL_DEFAULT: StringName = &"Share Run"
const SHARE_LABEL_COPIED: StringName = &"Copied!"

var _score_row_pool: Array[ScoreCardRow] = []
var _class_row_pool: Array[ClassBreakdownRow] = []
var _share_summary: String = ""
var _share_feedback_token: int = 0

@onready var _title_label: Label = $VBox/Header/Title
@onready var _body_label: Label = $VBox/Header/Body
@onready var _score_rows_container: VBoxContainer = $VBox/Content/ScoreColumn/ScoreRows
@onready var _total_value: Label = $VBox/Content/ScoreColumn/TotalRow/TotalValue
@onready var _rank_value: Label = $VBox/Content/ScoreColumn/RankRow/RankValue
@onready var _medal_par_label: Label = $VBox/Content/ScoreColumn/MedalRow/ParLabel
@onready var _medal_value: Label = $VBox/Content/ScoreColumn/MedalRow/MedalValue
@onready var _best_label: Label = $VBox/Content/ScoreColumn/BestRow/Label
@onready var _best_value: Label = $VBox/Content/ScoreColumn/BestRow/BestValue
@onready var _time_value: Label = $VBox/Content/ScoreColumn/TimeRow/Value
@onready var _rooms_value: Label = $VBox/Content/ScoreColumn/RoomsRow/Value
@onready var _escapees_value: Label = $VBox/Content/ScoreColumn/EscapeesRow/Value
@onready var _bosses_value: Label = $VBox/Content/ScoreColumn/BossesRow/Value
@onready var _trap_value: Label = $VBox/Content/ScoreColumn/TrapRow/Value
@onready var _mvp_value: Label = $VBox/Content/ScoreColumn/MvpRow/Value
@onready var _class_rows_container: VBoxContainer = $VBox/Content/BreakdownColumn/ClassRows
@onready var _leader_label: RichTextLabel = $VBox/Content/BreakdownColumn/LeaderLabel
@onready var _living_label: RichTextLabel = $VBox/Content/BreakdownColumn/LivingLabel
@onready var _fallen_label: RichTextLabel = $VBox/Content/BreakdownColumn/FallenLabel
@onready var _feats_separator: HSeparator = $VBox/Content/BreakdownColumn/FeatsSeparator
@onready var _bonuses_label: RichTextLabel = $VBox/Content/BreakdownColumn/BonusesLabel
@onready var _new_feats_label: RichTextLabel = $VBox/Content/BreakdownColumn/NewFeatsLabel
@onready var _retry_button: Button = $VBox/Buttons/Retry
@onready var _share_button: Button = $VBox/Buttons/Share
@onready var _codex_badge: Control = $VBox/Buttons/Codex/UnreadBadge


func _ready() -> void:
	super._ready()
	Codex.unread_changed.connect(_sync_codex_badge)
	_sync_codex_badge()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready():
		if is_visible_in_tree():
			_sync_codex_badge()
		else:
			_reset_share_button()


func populate(stats: RunStats, score: RunScore) -> void:
	var mode_tag: String = RunMode.get_display_name(stats.run_mode)
	if stats.escaped:
		_title_label.text = &"Escaped!"
		_title_label.add_theme_color_override(&"font_color", GOLD_COLOR)
		if stats.bosses_defeated >= stats.total_bosses:
			_body_label.text = &"%s - All %d bosses defeated! You conquered the dungeon!" % [mode_tag, stats.total_bosses]
		else:
			_body_label.text = &"%s - Your fellowship broke free from the dungeon!" % mode_tag
		_retry_button.text = &"Play Again"
	else:
		_title_label.text = &"Game Over"
		_title_label.remove_theme_color_override(&"font_color")
		_body_label.text = &"%s - Your leader has fallen." % mode_tag
		_retry_button.text = &"Retry"

	for i: int in range(score.lines.size()):
		var row: ScoreCardRow
		if i < _score_row_pool.size():
			row = _score_row_pool[i]
		else:
			row = SCORE_ROW_SCENE.instantiate() as ScoreCardRow
			_score_row_pool.append(row)
			_score_rows_container.add_child(row)
		row.visible = true
		row.setup(score.lines[i])

	for i: int in range(score.lines.size(), _score_row_pool.size()):
		_score_row_pool[i].visible = false

	_total_value.text = &"%d" % score.total_score
	_rank_value.text = score.arcade_rank
	_rank_value.add_theme_color_override(&"font_color", RunScore.get_rank_color(score.arcade_rank))
	_populate_speed_medal(stats, score)

	if stats.escaped:
		_best_label.text = &"BEST ESCAPE"
		_apply_record_value(_best_value, &"%d" % score.best_escape_score, score.is_new_best_escape, MUTED_COLOR)
	else:
		_best_label.text = &"BEST SCORE"
		_apply_record_value(_best_value, &"%d" % score.best_score, score.is_new_best, MUTED_COLOR)

	_apply_record_value(_time_value, RunStats.format_duration(stats.elapsed_time), score.is_new_fastest_escape, DEFAULT_VALUE_COLOR)
	_rooms_value.text = &"%d / %d (%d%%)" % [stats.rooms_discovered, stats.total_rooms, stats.explored_percent]

	var esc_text: String = &"%d / %d (%d%%)" % [stats.escapees_rescued, stats.total_escapees, stats.get_rescue_percent()]
	_apply_record_value(_escapees_value, esc_text, score.is_new_highest_rescue, DEFAULT_VALUE_COLOR)

	var bosses_text: String = &"%d / %d" % [stats.bosses_defeated, stats.total_bosses]
	_apply_record_value(_bosses_value, bosses_text, score.is_new_best_bosses, DEFAULT_VALUE_COLOR)

	_trap_value.text = DamageMeter.format_compact(stats.trap_damage_taken)

	var mvp_data: HeroData = HeroData.get_hero(stats.mvp_class_id) if not stats.mvp_class_id.is_empty() else null
	if mvp_data != null:
		_mvp_value.text = mvp_data.name
		_mvp_value.add_theme_color_override(&"font_color", mvp_data.color)
	else:
		_mvp_value.text = &"None"
		_mvp_value.add_theme_color_override(&"font_color", MUTED_COLOR)

	var max_damage: float = stats.class_breakdown[0].total_damage if not stats.class_breakdown.is_empty() else 1.0
	for i: int in range(stats.class_breakdown.size()):
		var c_row: ClassBreakdownRow
		if i < _class_row_pool.size():
			c_row = _class_row_pool[i]
		else:
			c_row = CLASS_ROW_SCENE.instantiate() as ClassBreakdownRow
			_class_row_pool.append(c_row)
			_class_rows_container.add_child(c_row)
		c_row.visible = true
		c_row.setup(stats.class_breakdown[i], max_damage)

	for i: int in range(stats.class_breakdown.size(), _class_row_pool.size()):
		_class_row_pool[i].visible = false

	_populate_roll_call(stats)
	_populate_feats_summary(stats, score)
	_share_summary = RunScore.format_share_summary(stats, score)
	_reset_share_button()


func _populate_speed_medal(stats: RunStats, score: RunScore) -> void:
	if stats.escaped and score.speed_tier != RunScore.SpeedTier.NONE:
		var cutoff: float = RunScore.get_speed_tier_cutoff(score.speed_tier, stats.run_mode)
		_medal_par_label.text = &"(< %s)" % RunStats.format_duration(cutoff)
		_medal_value.text = RunScore.get_speed_tier_name(score.speed_tier).to_upper()
		_medal_value.add_theme_color_override(&"font_color", RunScore.get_speed_tier_color(score.speed_tier))
	else:
		_medal_par_label.text = RunScore.format_speed_pars(stats.run_mode)
		_medal_value.text = &"NONE"
		_medal_value.add_theme_color_override(&"font_color", RunScore.COLOR_MUTED)


func _reset_share_button() -> void:
	_share_feedback_token += 1
	_share_button.text = SHARE_LABEL_DEFAULT
	_share_button.remove_theme_color_override(&"font_color")


static func _apply_record_value(label: Label, base_text: String, is_new: bool, default_color: Color) -> void:
	if is_new:
		label.text = &"%s  NEW!" % base_text
		label.add_theme_color_override(&"font_color", GOLD_COLOR)
	else:
		label.text = base_text
		label.add_theme_color_override(&"font_color", default_color)


func _populate_roll_call(stats: RunStats) -> void:
	var leader_data: HeroData = HeroData.get_hero(stats.leader_class_id)
	var leader_status: String = "[color=#7be39b](Escaped)[/color]" if stats.escaped else "[color=#e06c75](Fallen)[/color]"
	if leader_data != null:
		_leader_label.text = (
			"[color=#9aa4b6]Leader:[/color] [color=#%s]%s Lv.%d[/color] %s"
			% [
				leader_data.color.to_html(false),
				leader_data.name,
				stats.leader_level,
				leader_status,
			]
		)
	else:
		_leader_label.text = "[color=#9aa4b6]Leader:[/color] %s" % ("Escaped" if stats.escaped else "Fallen")

	var living_total: int = 0
	for count: int in stats.living_counts.values():
		living_total += count
	var living_prefix: String = "Survivors" if stats.escaped else "Living"
	_living_label.text = "[color=#9aa4b6]%s (%d):[/color] %s" % [living_prefix, living_total, _format_class_counts(stats.living_counts)]
	_fallen_label.text = (
		"[color=#9aa4b6]Fallen (%d):[/color] %s"
		% [
			stats.fallen_companions,
			_format_class_counts(stats.fallen_counts),
		]
	)


func _populate_feats_summary(stats: RunStats, score: RunScore) -> void:
	var has_bonuses: bool = not score.challenge_bonuses.is_empty()
	_bonuses_label.visible = has_bonuses
	if has_bonuses:
		var bonus_parts: Array[String] = []
		for bonus: FeatData in score.challenge_bonuses:
			bonus_parts.append("%s (+%d)" % [bonus.bonus_tag, bonus.bonus_points])
		_bonuses_label.text = "[color=#ffdc5c]Bonuses:[/color] [color=#e2e8f0]%s[/color]" % ", ".join(bonus_parts)

	var feat_names: Array[String] = []
	for fid: StringName in stats.newly_unlocked_feat_ids:
		var feat: FeatData = FeatData.get_feat(fid)
		feat_names.append(feat.name if feat != null else String(fid))
	var has_new_feats: bool = not feat_names.is_empty()
	_new_feats_label.visible = has_new_feats
	if has_new_feats:
		_new_feats_label.text = "[color=#7be39b]New Feats (%d):[/color] [color=#ffffff]%s[/color]" % [feat_names.size(), ", ".join(feat_names)]

	_feats_separator.visible = has_bonuses or has_new_feats


static func _format_class_counts(counts: Dictionary[StringName, int]) -> String:
	if counts.is_empty():
		return "[color=#7b8496]None[/color]"
	var parts: Array[String] = []
	for cid: StringName in counts:
		var count: int = counts[cid]
		if count <= 0:
			continue
		var data: HeroData = HeroData.get_hero(cid)
		if data != null:
			parts.append("[color=#%s]%sx%d[/color]" % [data.color.to_html(false), data.abbr, count])
		else:
			parts.append("%sx%d" % [String(cid).to_upper().substr(0, 4), count])
	if parts.is_empty():
		return "[color=#7b8496]None[/color]"
	return ", ".join(parts)


func _sync_codex_badge() -> void:
	_codex_badge.visible = Codex.has_any_unread()


func _on_retry_pressed() -> void:
	await Transition.go_to_menu(true)


func _on_share_pressed() -> void:
	if _share_summary.is_empty():
		return
	_share_feedback_token += 1
	var token: int = _share_feedback_token
	var result: StringName = await _copy_to_clipboard(_share_summary)
	if token != _share_feedback_token or not is_inside_tree():
		return
	if result == &"copied":
		_share_button.text = SHARE_LABEL_COPIED
		_share_button.add_theme_color_override(&"font_color", COPIED_COLOR)
		await get_tree().create_timer(COPIED_FEEDBACK_SECONDS, true).timeout
		if token == _share_feedback_token and is_inside_tree():
			_reset_share_button()


func _copy_to_clipboard(text: String) -> StringName:
	if OS.has_feature(&"web"):
		var js: String = "typeof window.escapeteersCopyText === 'function' ? window.escapeteersCopyText(%s) : 'missing'" % JSON.stringify(text)
		var status: String = str(JavaScriptBridge.eval(js))
		if status == "missing":
			DisplayServer.clipboard_set(text)
			return &"copied"
		var deadline_ms: int = Time.get_ticks_msec() + WEB_COPY_TIMEOUT_MS
		while status == "pending" and Time.get_ticks_msec() < deadline_ms and is_inside_tree():
			await get_tree().process_frame
			status = str(JavaScriptBridge.eval(&"window._escapeteersCopyStatus || ''"))
		return &"copied" if status == "copied" else &"fallback"
	DisplayServer.clipboard_set(text)
	return &"copied"


func _on_codex_pressed() -> void:
	codex_requested.emit()


func _on_back_to_menu_pressed() -> void:
	await Transition.go_to_menu()
