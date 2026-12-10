# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name RunScore
extends RefCounted


class ScoreLine:
	extends RefCounted
	var id: StringName = &""
	var label: String = ""
	var detail: String = ""
	var detail_color: Color = Color(0.62, 0.68, 0.78, 1.0)
	var points: int = 0
	var is_penalty: bool = false

	func _init(
		line_id: StringName,
		line_label: String,
		line_detail: String,
		line_points: int,
		line_penalty: bool = false,
		line_detail_color: Color = Color(0.62, 0.68, 0.78, 1.0),
	) -> void:
		id = line_id
		label = line_label
		detail = line_detail
		detail_color = line_detail_color
		points = line_points
		is_penalty = line_penalty


enum SpeedTier {
	NONE,
	BRONZE,
	SILVER,
	GOLD,
}

const RECORDS_PATH: StringName = &"user://records.cfg"
const SECTION_RECORDS: StringName = &"records"
const SECTION_PREFS: StringName = &"preferences"
const KEY_LAST_RUN_MODE: StringName = &"last_run_mode"
const KEY_BEST_SCORE: StringName = &"best_score"
const KEY_BEST_ESCAPE_SCORE: StringName = &"best_escape_score"
const KEY_FASTEST_ESCAPE_TIME: StringName = &"fastest_escape_time"
const KEY_HIGHEST_RESCUE_PCT: StringName = &"highest_rescue_pct"
const KEY_BEST_BOSSES_IN_RUN: StringName = &"best_bosses_in_run"
const KEY_TOTAL_BOSSES_DEFEATED: StringName = &"total_bosses_defeated"
const KEY_TOTAL_ESCAPES: StringName = &"total_escapes"

const POINTS_PER_RESCUED: int = 100
const POINTS_PER_EXPLORED_PCT: int = 10
const POINTS_PER_BOSS: int = 1000
const PENALTY_PER_FALLEN: int = -50
const ESCAPE_BONUS_POINTS: int = 2000

const SPEED_GOLD_MAX_SECONDS: float = 1200.0
const SPEED_SILVER_MAX_SECONDS: float = 1800.0
const SPEED_BRONZE_MAX_SECONDS: float = 2400.0
const SPEED_GOLD_BONUS: int = 2500
const SPEED_SILVER_BONUS: int = 1500
const SPEED_BRONZE_BONUS: int = 750

const RANK_S_PLUS_MIN: int = 12500
const RANK_S_MIN: int = 10000
const RANK_A_MIN: int = 7500
const RANK_B_MIN: int = 4500

const COLOR_GOLD: Color = Color(1.0, 0.86, 0.36, 1.0)
const COLOR_SILVER: Color = Color(0.80, 0.86, 0.94, 1.0)
const COLOR_BRONZE: Color = Color(0.88, 0.62, 0.40, 1.0)
const COLOR_MUTED: Color = Color(0.70, 0.75, 0.84, 1.0)
const COLOR_RANK_S_PLUS: Color = Color(1.0, 0.92, 0.42, 1.0)
const COLOR_RANK_S: Color = Color(1.0, 0.78, 0.28, 1.0)
const COLOR_RANK_A: Color = Color(0.45, 0.95, 0.72, 1.0)
const COLOR_RANK_B: Color = Color(0.48, 0.82, 1.0, 1.0)

var lines: Array[ScoreLine] = []
var run_mode: RunMode.Id = RunMode.Id.STANDARD
var total_score: int = 0
var best_score: int = 0
var is_new_best: bool = false
var escaped: bool = false
var speed_tier: SpeedTier = SpeedTier.NONE
var speed_bonus: int = 0
var challenge_bonuses: Array[FeatData] = []
var challenge_bonus_points: int = 0
var arcade_rank: String = "C"
var best_escape_score: int = 0
var fastest_escape_time: float = -1.0
var highest_rescue_pct: int = 0
var best_bosses_in_run: int = 0
var total_bosses_defeated: int = 0
var total_escapes: int = 0
var is_new_best_escape: bool = false
var is_new_fastest_escape: bool = false
var is_new_highest_rescue: bool = false
var is_new_best_bosses: bool = false


static func calculate(stats: RunStats) -> RunScore:
	var score: RunScore = RunScore.new()
	score.run_mode = stats.run_mode
	score.escaped = stats.escaped

	if stats.escaped:
		score.lines.append(ScoreLine.new(&"dungeon_escaped", "Dungeon Escaped", "Escaped!", ESCAPE_BONUS_POINTS, false))
		score.speed_tier = get_speed_tier(stats.elapsed_time, stats.run_mode)
		score.speed_bonus = get_speed_bonus_for_tier(score.speed_tier)
		var bronze_cutoff: float = get_speed_tier_cutoff(SpeedTier.BRONZE, stats.run_mode)
		var speed_detail: String = "None (> %s)" % RunStats.format_duration(bronze_cutoff)
		if score.speed_tier != SpeedTier.NONE:
			speed_detail = (
				"%s (< %s)"
				% [
					get_speed_tier_name(score.speed_tier).to_upper(),
					RunStats.format_duration(get_speed_tier_cutoff(score.speed_tier, stats.run_mode)),
				]
			)
		score.lines.append(
			ScoreLine.new(&"speed_bonus", "Speed Bonus", speed_detail, score.speed_bonus, false, get_speed_tier_color(score.speed_tier))
		)

	var rescue_pts: int = stats.escapees_rescued * POINTS_PER_RESCUED
	var rescue_detail: String = "%d x +%d" % [stats.escapees_rescued, POINTS_PER_RESCUED]
	score.lines.append(ScoreLine.new(&"escapees_rescued", "Escapees Rescued", rescue_detail, rescue_pts, false))

	var explored_pts: int = stats.explored_percent * POINTS_PER_EXPLORED_PCT
	var explored_detail: String = "%d%% x +%d" % [stats.explored_percent, POINTS_PER_EXPLORED_PCT]
	score.lines.append(ScoreLine.new(&"dungeon_explored", "Dungeon Explored", explored_detail, explored_pts, false))

	var boss_pts: int = stats.bosses_defeated * POINTS_PER_BOSS
	var boss_detail: String = "%d x +%d" % [stats.bosses_defeated, POINTS_PER_BOSS]
	score.lines.append(ScoreLine.new(&"bosses_defeated", "Bosses Defeated", boss_detail, boss_pts, false))

	var fallen_pts: int = stats.fallen_companions * PENALTY_PER_FALLEN
	var fallen_detail: String = "%d x -%d" % [stats.fallen_companions, absi(PENALTY_PER_FALLEN)]
	score.lines.append(ScoreLine.new(&"fallen_companions", "Fallen Companions", fallen_detail, fallen_pts, true))

	if stats.escaped:
		score.challenge_bonuses = FeatData.evaluate_challenge_bonuses(stats)
		var bonus_total: int = 0
		for bonus: FeatData in score.challenge_bonuses:
			bonus_total += bonus.bonus_points
		score.challenge_bonus_points = bonus_total
		if not score.challenge_bonuses.is_empty():
			var bonus_detail: String = (
				score.challenge_bonuses[0].bonus_tag if score.challenge_bonuses.size() == 1 else "%d active" % score.challenge_bonuses.size()
			)
			score.lines.append(ScoreLine.new(&"challenge_bonuses", "Challenge Bonuses", bonus_detail, bonus_total, false, COLOR_GOLD))

	var raw_total: int = 0
	for line: ScoreLine in score.lines:
		raw_total += line.points
	score.total_score = maxi(0, raw_total)
	score.arcade_rank = compute_arcade_rank(score.total_score, stats.escaped, stats.run_mode)
	return score


static func compute_arcade_rank(score_total: int, did_escape: bool, mode: RunMode.Id = RunMode.Id.STANDARD) -> String:
	var ranks: Array[int] = RunMode.get_rank_cutoffs(mode)
	if did_escape and score_total >= ranks[0]:
		return "S+"
	if did_escape and score_total >= ranks[1]:
		return "S"
	if score_total >= ranks[2]:
		return "A"
	if score_total >= ranks[3]:
		return "B"
	return "C"


static func get_speed_tier(elapsed_seconds: float, mode: RunMode.Id = RunMode.Id.STANDARD) -> SpeedTier:
	var cutoffs: Array[float] = RunMode.get_speed_cutoffs(mode)
	if elapsed_seconds < cutoffs[0]:
		return SpeedTier.GOLD
	if elapsed_seconds < cutoffs[1]:
		return SpeedTier.SILVER
	if elapsed_seconds < cutoffs[2]:
		return SpeedTier.BRONZE
	return SpeedTier.NONE


static func get_speed_bonus_for_tier(tier: SpeedTier) -> int:
	match tier:
		SpeedTier.GOLD:
			return SPEED_GOLD_BONUS
		SpeedTier.SILVER:
			return SPEED_SILVER_BONUS
		SpeedTier.BRONZE:
			return SPEED_BRONZE_BONUS
		_:
			return 0


static func get_speed_tier_name(tier: SpeedTier) -> String:
	match tier:
		SpeedTier.GOLD:
			return "Gold"
		SpeedTier.SILVER:
			return "Silver"
		SpeedTier.BRONZE:
			return "Bronze"
		_:
			return ""


static func get_speed_tier_cutoff(tier: SpeedTier, mode: RunMode.Id = RunMode.Id.STANDARD) -> float:
	var cutoffs: Array[float] = RunMode.get_speed_cutoffs(mode)
	match tier:
		SpeedTier.GOLD:
			return cutoffs[0]
		SpeedTier.SILVER:
			return cutoffs[1]
		SpeedTier.BRONZE:
			return cutoffs[2]
		_:
			return 0.0


static func get_speed_tier_color(tier: SpeedTier) -> Color:
	match tier:
		SpeedTier.GOLD:
			return COLOR_GOLD
		SpeedTier.SILVER:
			return COLOR_SILVER
		SpeedTier.BRONZE:
			return COLOR_BRONZE
		_:
			return COLOR_MUTED


static func get_speed_tier_emoji(tier: SpeedTier) -> String:
	match tier:
		SpeedTier.GOLD:
			return "🥇"
		SpeedTier.SILVER:
			return "🥈"
		SpeedTier.BRONZE:
			return "🥉"
		_:
			return ""


static func format_speed_pars(mode: RunMode.Id = RunMode.Id.STANDARD) -> String:
	var gold_s: float = get_speed_tier_cutoff(SpeedTier.GOLD, mode)
	var silver_s: float = get_speed_tier_cutoff(SpeedTier.SILVER, mode)
	var bronze_s: float = get_speed_tier_cutoff(SpeedTier.BRONZE, mode)
	return (
		"G<%s S<%s B<%s"
		% [
			RunStats.format_duration(gold_s),
			RunStats.format_duration(silver_s),
			RunStats.format_duration(bronze_s),
		]
	)


static func format_share_summary(stats: RunStats, score: RunScore) -> String:
	var header_icon: String = "🏰" if stats.escaped else "💀"
	var outcome_label: String = "Escaped!" if stats.escaped else "Fallen"
	var mode_name: String = RunMode.get_display_name(stats.run_mode)
	var duration: String = RunStats.format_duration(stats.elapsed_time)

	var time_part: String = "⏱️ %s" % duration
	if stats.escaped:
		if score.speed_tier != SpeedTier.NONE:
			time_part = "⏱️ %s (%s %s)" % [duration, get_speed_tier_emoji(score.speed_tier), get_speed_tier_name(score.speed_tier)]
		else:
			time_part = "⏱️ %s (No Medal)" % duration

	var lines_out: Array[String] = [
		"%s Escapeteers (%s) - %s" % [header_icon, mode_name, outcome_label],
		"🏆 Rank %s | %s pts" % [score.arcade_rank, _format_thousands(score.total_score)],
		"%s | 👹 %d/%d Bosses" % [time_part, stats.bosses_defeated, stats.total_bosses],
		(
			"🧭 %d/%d Rescued (%d%%) | 🗺️ %d%% Explored"
			% [
				stats.escapees_rescued,
				stats.total_escapees,
				stats.get_rescue_percent(),
				stats.explored_percent,
			]
		),
	]

	var squad_parts: Array[String] = []
	var leader_data: HeroData = HeroData.get_hero(stats.leader_class_id)
	if leader_data != null:
		squad_parts.append("Leader: %s Lv.%d" % [leader_data.name, stats.leader_level])
	var mvp_data: HeroData = HeroData.get_hero(stats.mvp_class_id) if not stats.mvp_class_id.is_empty() else null
	if mvp_data != null:
		squad_parts.append("MVP: %s" % mvp_data.name)
	if not squad_parts.is_empty():
		lines_out.append("⚔️ %s" % " | ".join(squad_parts))
	if not score.challenge_bonuses.is_empty():
		var bonus_tags: Array[String] = []
		for bonus: FeatData in score.challenge_bonuses:
			bonus_tags.append(bonus.bonus_tag)
		lines_out.append("🏅 Bonuses: %s (+%s pts)" % [", ".join(bonus_tags), _format_thousands(score.challenge_bonus_points)])

	return "\n".join(lines_out)


static func _format_thousands(value: int) -> String:
	var sign_prefix: String = "-" if value < 0 else ""
	var digits: String = str(absi(value))
	var length: int = digits.length()
	if length <= 3:
		return sign_prefix + digits
	var parts: Array[String] = []
	var idx: int = length
	while idx > 0:
		var start: int = maxi(0, idx - 3)
		parts.push_front(digits.substr(start, idx - start))
		idx = start
	return sign_prefix + ",".join(parts)


static func get_rank_color(rank: String) -> Color:
	match rank:
		"S+":
			return COLOR_RANK_S_PLUS
		"S":
			return COLOR_RANK_S
		"A":
			return COLOR_RANK_A
		"B":
			return COLOR_RANK_B
		_:
			return COLOR_MUTED


static func load_best_score(mode: RunMode.Id = RunMode.Id.STANDARD) -> int:
	var config: ConfigFile = _load_records_config()
	var section: StringName = RunMode.get_records_section(mode)
	return _read_int(config, section, KEY_BEST_SCORE, 0)


static func load_mode_summary(mode: RunMode.Id) -> Dictionary:
	var config: ConfigFile = _load_records_config()
	var section: StringName = RunMode.get_records_section(mode)
	return {
		&"best_score": _read_int(config, section, KEY_BEST_SCORE, 0),
		&"best_escape_score": _read_int(config, section, KEY_BEST_ESCAPE_SCORE, 0),
		&"fastest_escape_time": _read_float(config, section, KEY_FASTEST_ESCAPE_TIME, -1.0),
		&"total_escapes": _read_int(config, section, KEY_TOTAL_ESCAPES, 0),
	}


static func load_last_run_mode() -> RunMode.Id:
	var config: ConfigFile = _load_records_config()
	var key: Variant = config.get_value(SECTION_PREFS, KEY_LAST_RUN_MODE, "standard")
	return RunMode.from_key(str(key))


static func save_last_run_mode(mode: RunMode.Id) -> void:
	var config: ConfigFile = _load_records_config()
	config.set_value(SECTION_PREFS, KEY_LAST_RUN_MODE, RunMode.get_key(mode))
	var err: Error = config.save(RECORDS_PATH)
	if err != OK:
		printerr(&"RunScore: Failed to save mode preference to %s. Error: %d !" % [RECORDS_PATH, err])


func commit_records(stats: RunStats) -> void:
	var config: ConfigFile = _load_records_config()
	var section: StringName = RunMode.get_records_section(stats.run_mode)
	var prev_best: int = _read_int(config, section, KEY_BEST_SCORE, 0)
	var prev_best_escape: int = _read_int(config, section, KEY_BEST_ESCAPE_SCORE, 0)
	var prev_fastest_time: float = _read_float(config, section, KEY_FASTEST_ESCAPE_TIME, -1.0)
	var prev_highest_rescue: int = _read_int(config, section, KEY_HIGHEST_RESCUE_PCT, 0)
	var prev_best_bosses: int = _read_int(config, section, KEY_BEST_BOSSES_IN_RUN, 0)
	var prev_total_bosses: int = _read_int(config, section, KEY_TOTAL_BOSSES_DEFEATED, 0)
	var prev_total_escapes: int = _read_int(config, section, KEY_TOTAL_ESCAPES, 0)

	var dirty: bool = false
	if total_score > prev_best:
		is_new_best = true
		best_score = total_score
		config.set_value(section, KEY_BEST_SCORE, best_score)
		dirty = true
	else:
		is_new_best = false
		best_score = prev_best

	var rescue_pct: int = stats.get_rescue_percent()
	if rescue_pct > prev_highest_rescue:
		is_new_highest_rescue = true
		highest_rescue_pct = rescue_pct
		config.set_value(section, KEY_HIGHEST_RESCUE_PCT, highest_rescue_pct)
		dirty = true
	else:
		is_new_highest_rescue = false
		highest_rescue_pct = prev_highest_rescue

	if stats.bosses_defeated > prev_best_bosses:
		is_new_best_bosses = true
		best_bosses_in_run = stats.bosses_defeated
		config.set_value(section, KEY_BEST_BOSSES_IN_RUN, best_bosses_in_run)
		dirty = true
	else:
		is_new_best_bosses = false
		best_bosses_in_run = prev_best_bosses

	if stats.bosses_defeated > 0:
		total_bosses_defeated = prev_total_bosses + stats.bosses_defeated
		config.set_value(section, KEY_TOTAL_BOSSES_DEFEATED, total_bosses_defeated)
		dirty = true
	else:
		total_bosses_defeated = prev_total_bosses

	if stats.escaped:
		total_escapes = prev_total_escapes + 1
		config.set_value(section, KEY_TOTAL_ESCAPES, total_escapes)
		dirty = true
		if total_score > prev_best_escape:
			is_new_best_escape = true
			best_escape_score = total_score
			config.set_value(section, KEY_BEST_ESCAPE_SCORE, best_escape_score)
		else:
			is_new_best_escape = false
			best_escape_score = prev_best_escape

		if prev_fastest_time < 0.0 or stats.elapsed_time < prev_fastest_time:
			is_new_fastest_escape = true
			fastest_escape_time = stats.elapsed_time
			config.set_value(section, KEY_FASTEST_ESCAPE_TIME, fastest_escape_time)
		else:
			is_new_fastest_escape = false
			fastest_escape_time = prev_fastest_time
	else:
		total_escapes = prev_total_escapes
		best_escape_score = prev_best_escape
		fastest_escape_time = prev_fastest_time
		is_new_best_escape = false
		is_new_fastest_escape = false

	if dirty:
		var err: Error = config.save(RECORDS_PATH)
		if err != OK:
			printerr(&"RunScore: Failed to save records to %s. Error: %d !" % [RECORDS_PATH, err])


static func _load_records_config() -> ConfigFile:
	var config: ConfigFile = ConfigFile.new()
	var err: Error = config.load(RECORDS_PATH)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		printerr(&"RunScore: Failed to load records from %s. Error: %d !" % [RECORDS_PATH, err])
	return config


static func _read_int(config: ConfigFile, section: StringName, key: StringName, fallback: int) -> int:
	var val: Variant = config.get_value(section, key, fallback)
	if val is int:
		var int_val: int = val
		return maxi(0, int_val)
	return fallback


static func _read_float(config: ConfigFile, section: StringName, key: StringName, fallback: float) -> float:
	var val: Variant = config.get_value(section, key, fallback)
	if val is float:
		var f_val: float = val
		return f_val
	if val is int:
		var i_val: int = val
		return float(i_val)
	return fallback
