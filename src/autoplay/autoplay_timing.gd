# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Computes read-only run score snapshots and aggregates clear-time statistics per bot strategy profile.
class_name AutoplayTiming
extends RefCounted

const PROFILE_ORDER: Array[String] = ["minimal", "boss_hunter", "completionist"]


static func compute_run_score_snapshot(game: Game, escaped: bool) -> Dictionary:
	var stats: RunStats = game._run_tracker.stats
	var snap: RunStats = RunStats.new()
	snap.total_escapees = stats.total_escapees
	snap.escapees_rescued = stats.escapees_rescued
	snap.fallen_companions = stats.fallen_companions
	snap.elapsed_time = stats.elapsed_time
	snap.explored_percent = game._hud._map_overlay.get_explored_percent()
	snap.bosses_defeated = stats.bosses_defeated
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
	print(&"  %-15s  Wins     Min       Med       Avg       Max      Boss  Rescued  Expl%%  AvgScore" % "Profile")
	for p: Dictionary in profiles:
		var win_str: String = "%d/%d" % [p[&"wins"], p[&"runs"]]
		var min_str: String = _format_time_cell(p[&"min_sec"], p[&"wins"])
		var med_str: String = _format_time_cell(p[&"med_sec"], p[&"wins"])
		var avg_str: String = _format_time_cell(p[&"avg_sec"], p[&"wins"])
		var max_str: String = _format_time_cell(p[&"max_sec"], p[&"wins"])
		var resc_str: String = "%4.1f/%-2.0f" % [p[&"avg_rescued"], p[&"avg_total_escapees"]]
		print(
			(
				&"  %-15s  %-5s  %-8s  %-8s  %-8s  %-8s  %4.1f  %-7s  %4.0f%%  %8.0f"
				% [p[&"profile"], win_str, min_str, med_str, avg_str, max_str, p[&"avg_bosses"], resc_str, p[&"avg_explored_pct"], p[&"avg_score"]]
			)
		)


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
