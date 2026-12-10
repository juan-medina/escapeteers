# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Computes read-only run score snapshots and aggregates clear-time statistics per bot strategy profile.
class_name AutoplayTiming
extends RefCounted

const PROFILE_ORDER: Array[String] = [
	"minimal",
	"boss_hunter",
	"completionist",
	"veteran+minimal",
	"experienced+boss_hunter",
	"experienced+completionist",
	"novice+completionist",
]


static func get_keys_mask(game: Game) -> String:
	var color_chars: Array[String] = ["B", "G", "Y", "R"]
	var keys_str: String = ""
	for i: int in range(color_chars.size()):
		var kc: WorldPlan.KeyColor = i as WorldPlan.KeyColor
		if game._collected_keys.has(kc):
			keys_str += color_chars[i]
	return keys_str if keys_str != "" else "-"


static func get_doors_mask(map: Map) -> String:
	var color_chars: Array[String] = ["B", "G", "Y", "R"]
	var doors_str: String = ""
	for i: int in range(color_chars.size()):
		var kc: WorldPlan.KeyColor = i as WorldPlan.KeyColor
		for gate: SectorGatePlanner.SectorGate in map.plan.sector_gates:
			if gate.color == kc and gate.door_unlocked:
				doors_str += color_chars[i]
				break
	return doors_str if doors_str != "" else "-"


static func get_gate_progress_tag(game: Game, map: Map, goal_room: Rect2i) -> String:
	var goal_d: int = map.get_room_depth(goal_room) if goal_room != Rect2i() else -1
	return "keys=%s doors=%s goalD=%d" % [get_keys_mask(game), get_doors_mask(map), goal_d]


static func get_profile_label(bot: AutoplayBot) -> String:
	return "%s+%s" % [bot.human.mode, bot.strategy_profile] if bot.human.is_enabled() else bot.strategy_profile


static func compute_est_session_sec(bot: AutoplayBot, elapsed_sec: float) -> float:
	if not bot.human.is_enabled():
		return elapsed_sec
	return elapsed_sec + bot.human.estimate_menu_seconds(bot.recruiter.recruit_panels_handled, bot.recruiter.level_up_panels_handled)


static func compute_run_score_snapshot(game: Game, escaped: bool) -> Dictionary:
	var stats: RunStats = game._run_tracker.stats
	var snap: RunStats = RunStats.new()
	snap.total_escapees = stats.total_escapees
	snap.escapees_rescued = stats.escapees_rescued
	snap.fallen_companions = stats.fallen_companions
	snap.trap_damage_taken = stats.trap_damage_taken
	snap.recruited_class_ids = stats.recruited_class_ids.duplicate()
	snap.elapsed_time = stats.elapsed_time
	snap.explored_percent = game._hud._map_overlay.get_explored_percent()
	snap.bosses_defeated = stats.bosses_defeated
	snap.total_bosses = stats.total_bosses
	snap.run_mode = stats.run_mode
	snap.escaped = escaped
	var score: RunScore = RunScore.calculate(snap)
	return {
		&"score": score.total_score,
		&"rank": score.arcade_rank,
		&"speed_tier": RunScore.get_speed_tier_name(score.speed_tier),
	}


static func aggregate_exploration(runs: Array[Dictionary]) -> Dictionary:
	var total: int = runs.size()
	var full_explore: int = 0
	var full_rooms: int = 0
	var full_rescues: int = 0
	for r: Dictionary in runs:
		var exp_pct: int = r.get(&"explored_pct", 0)
		var r_disc: int = r.get(&"rooms_discovered", 0)
		var r_tot: int = r.get(&"total_rooms", 0)
		var esc_res: int = r.get(&"escapees_rescued", 0)
		var esc_tot: int = r.get(&"total_escapees", 0)
		if exp_pct >= 100:
			full_explore += 1
		if r_tot > 0 and r_disc >= r_tot:
			full_rooms += 1
		if esc_tot > 0 and esc_res >= esc_tot:
			full_rescues += 1
	return {
		&"full_explore": full_explore,
		&"full_rooms": full_rooms,
		&"full_rescues": full_rescues,
		&"total": total,
	}


static func aggregate_by_profile(runs: Array[Dictionary]) -> Array[Dictionary]:
	var groups: Dictionary[String, Array] = {}
	for run: Dictionary in runs:
		var profile: String = run.get(&"profile", "completionist")
		if not groups.has(profile):
			groups[profile] = []
		groups[profile].append(run)

	var ordered_keys: Array[String] = []
	for p: String in PROFILE_ORDER:
		if groups.has(p):
			ordered_keys.append(p)
	for p: String in groups:
		if not ordered_keys.has(p):
			ordered_keys.append(p)

	var results: Array[Dictionary] = []
	for profile: String in ordered_keys:
		var list: Array = groups[profile]
		var total_runs: int = list.size()
		var win_times: Array[float] = []
		var sum_time: float = 0.0
		var sum_est: float = 0.0
		var gold_cnt: int = 0
		var silver_cnt: int = 0
		var bronze_cnt: int = 0
		var none_cnt: int = 0
		var sum_bosses: float = 0.0
		var sum_rescued: float = 0.0
		var sum_total_esc: float = 0.0
		var sum_expl: float = 0.0
		var sum_score: float = 0.0
		for r_var: Variant in list:
			var r: Dictionary = r_var
			if not r.get(&"won", false):
				continue
			var t: float = float(r.get(&"run_clock_sec", r.get(&"duration_sec", 0.0)))
			win_times.append(t)
			sum_time += t
			sum_est += float(r.get(&"est_session_sec", t))
			var tier: String = str(r.get(&"speed_tier", ""))
			if tier == "Gold":
				gold_cnt += 1
			elif tier == "Silver":
				silver_cnt += 1
			elif tier == "Bronze":
				bronze_cnt += 1
			else:
				none_cnt += 1
			sum_bosses += float(r.get(&"bosses_defeated", 0))
			sum_rescued += float(r.get(&"escapees_rescued", 0))
			sum_total_esc += float(r.get(&"total_escapees", 0))
			sum_expl += float(r.get(&"explored_pct", 0))
			sum_score += float(r.get(&"score", 0))

		win_times.sort()
		var wins: int = win_times.size()
		var min_sec: float = win_times[0] if wins > 0 else 0.0
		var max_sec: float = win_times[wins - 1] if wins > 0 else 0.0
		var med_sec: float = _compute_median(win_times)
		var avg_sec: float = (sum_time / float(wins)) if wins > 0 else 0.0
		var avg_est_sec: float = (sum_est / float(wins)) if wins > 0 else 0.0
		(
			results
			. append(
				{
					&"profile": profile,
					&"runs": total_runs,
					&"wins": wins,
					&"win_pct": float(wins) / float(maxi(1, total_runs)) * 100.0,
					&"min_sec": min_sec,
					&"med_sec": med_sec,
					&"avg_sec": avg_sec,
					&"max_sec": max_sec,
					&"avg_est_sec": avg_est_sec,
					&"gold": gold_cnt,
					&"silver": silver_cnt,
					&"bronze": bronze_cnt,
					&"none": none_cnt,
					&"avg_bosses": (sum_bosses / float(wins)) if wins > 0 else 0.0,
					&"avg_rescued": (sum_rescued / float(wins)) if wins > 0 else 0.0,
					&"avg_total_escapees": (sum_total_esc / float(wins)) if wins > 0 else 0.0,
					&"avg_explored_pct": (sum_expl / float(wins)) if wins > 0 else 0.0,
					&"avg_score": (sum_score / float(wins)) if wins > 0 else 0.0,
				}
			)
		)
	return results


static func print_profile_timing_table(profiles: Array[Dictionary]) -> void:
	if profiles.is_empty():
		return
	print(&"\nESCAPE CLEAR TIMES BY PROFILE:")
	print(&"  %-24s  Wins     Min       Med       Avg       Max       EstReal   G/S/B/-      Boss  Rescued  Expl%%  AvgScore" % "Profile")
	for p: Dictionary in profiles:
		var wins: int = p[&"wins"]
		var win_str: String = "%d/%d" % [wins, p[&"runs"]]
		var min_str: String = _format_time_cell(p[&"min_sec"], wins)
		var med_str: String = _format_time_cell(p[&"med_sec"], wins)
		var avg_str: String = _format_time_cell(p[&"avg_sec"], wins)
		var max_str: String = _format_time_cell(p[&"max_sec"], wins)
		var est_str: String = _format_time_cell(p[&"avg_est_sec"], wins)
		var med_cnt: String = ("%d/%d/%d/%d" % [p[&"gold"], p[&"silver"], p[&"bronze"], p[&"none"]]) if wins > 0 else "-"
		var resc_str: String = "%4.1f/%-2.0f" % [p[&"avg_rescued"], p[&"avg_total_escapees"]]
		var row_args: Array = [
			p[&"profile"],
			win_str,
			min_str,
			med_str,
			avg_str,
			max_str,
			est_str,
			med_cnt,
			p[&"avg_bosses"],
			resc_str,
			p[&"avg_explored_pct"],
			p[&"avg_score"],
		]
		print(&"  %-24s  %-5s  %-8s  %-8s  %-8s  %-8s  %-8s  %-11s  %4.1f  %-7s  %4.0f%%  %8.0f" % row_args)


static func _compute_median(sorted_vals: Array[float]) -> float:
	var n: int = sorted_vals.size()
	if n <= 0:
		return 0.0
	var mid: int = int(float(n) * 0.5)
	if (n % 2) == 1:
		return sorted_vals[mid]
	return (sorted_vals[mid - 1] + sorted_vals[mid]) * 0.5


static func _format_time_cell(seconds: float, wins: int) -> String:
	if wins <= 0:
		return "-"
	return "%s" % RunStats.format_duration(seconds)
