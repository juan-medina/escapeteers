# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import threading
import time

MATRIX_HEROES = [
    "archer",
    "armored_axeman",
    "knight",
    "knight_templar",
    "priest",
    "soldier",
    "swordsman",
    "wizard",
]


def build_tasks(args: argparse.Namespace) -> list[dict]:
    if args.mode == "matrix" and args.matrix_set == "human":
        human_presets = (
            ("minimal", "veteran"),
            ("boss_hunter", "experienced"),
            ("completionist", "experienced"),
            ("completionist", "novice"),
        )
        tasks: list[dict] = []
        for prof, hum in human_presets:
            for idx in range(args.seeds):
                s = args.seed + idx
                tasks.append(
                    {
                        "label": f"{hum}+{prof} (seed {s})",
                        "leader": "knight",
                        "build": "healer_heavy",
                        "profile": prof,
                        "human": hum,
                        "seed": s,
                        "seeds": 1,
                    }
                )
        return tasks

    if args.mode == "matrix" and args.matrix_set == "profiles":
        tasks: list[dict] = []
        for prof in ("minimal", "boss_hunter", "completionist"):
            for idx in range(args.seeds):
                s = args.seed + idx
                tasks.append(
                    {
                        "label": f"{prof} (seed {s})",
                        "leader": "knight",
                        "build": "healer_heavy",
                        "profile": prof,
                        "seed": s,
                        "seeds": 1,
                    }
                )
        return tasks

    if args.mode == "matrix":
        configs: list[tuple[str, str]] = []
        if args.matrix_set in ("all", "balanced"):
            for hero_id in MATRIX_HEROES:
                configs.append((hero_id, "balanced"))
        if args.matrix_set in ("all", "comps"):
            configs.append(("knight", "melee_stack"))
            configs.append(("archer", "ranged_kite"))
            configs.append(("knight", "healer_heavy"))
            configs.append(("knight", "healer_lean"))
            configs.append(("knight", "random"))
        if args.matrix_set in ("all", "mono"):
            for hero_id in MATRIX_HEROES:
                configs.append((hero_id, f"mono:{hero_id}"))
        return [
            {
                "label": f"{leader} | {build}",
                "leader": leader,
                "build": build,
                "seed": args.seed,
                "seeds": args.seeds,
            }
            for leader, build in configs
        ]

    # Split seeds evenly across jobs for parallel balance mode.
    workers = min(args.jobs, args.seeds)
    base_count, rem = divmod(args.seeds, workers)
    tasks: list[dict] = []
    cur_seed = args.seed
    for idx in range(workers):
        count = base_count + (1 if idx < rem else 0)
        if count <= 0:
            continue
        tasks.append(
            {
                "label": f"{args.leader} | {args.build} (seed {cur_seed}..{cur_seed + count - 1})",
                "leader": args.leader,
                "build": args.build,
                "seed": cur_seed,
                "seeds": count,
            }
        )
        cur_seed += count
    return tasks


def run_worker(
    idx: int,
    task: dict,
    slot_queue: list[int],
    slot_lock: threading.Lock,
    repo_root: Path,
    tmp_dir: Path,
    args: argparse.Namespace,
) -> dict:
    with slot_lock:
        slot = slot_queue.pop(0)
    try:
        worker_cache = repo_root / ".venv" / "cache" / "workers" / f"w{slot}"
        appdata = worker_cache / "appdata"
        localappdata = worker_cache / "localappdata"
        appdata.mkdir(parents=True, exist_ok=True)
        localappdata.mkdir(parents=True, exist_ok=True)

        env = os.environ.copy()
        env["APPDATA"] = str(appdata)
        env["LOCALAPPDATA"] = str(localappdata)

        out_json = tmp_dir / f"worker_{idx}.json"
        cmd = [
            args.godot_bin,
            "--headless",
            "--audio-driver",
            "Dummy",
            "--fixed-fps",
            "60",
            "--path",
            "src",
            "res://autoplay/autoplay_runner.tscn",
            "--",
            "--mode=balance",
            f"--leader={task['leader']}",
            f"--build={task['build']}",
            f"--profile={task.get('profile', args.profile)}",
            f"--human={task.get('human', args.human)}",
            f"--seeds={task['seeds']}",
            f"--seed={task['seed']}",
            f"--max_depth={args.max_depth}",
        ]
        if args.max_frames >= 0:
            cmd.append(f"--max_frames={args.max_frames}")
        if args.speed > 0.0:
            cmd.append(f"--speed={args.speed}")
        if args.immortal:
            cmd.append(f"--immortal={args.immortal}")
        if args.boss:
            cmd.append(f"--boss={args.boss}")
        cmd.append(f"--out={out_json}")

        t0 = time.monotonic()
        proc = subprocess.run(
            cmd,
            cwd=str(repo_root),
            env=env,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        elapsed = time.monotonic() - t0
        if proc.returncode != 0 or not out_json.exists():
            return {
                "ok": False,
                "task": task,
                "elapsed": elapsed,
                "returncode": proc.returncode,
                "stdout": proc.stdout,
                "stderr": proc.stderr,
                "runs": [],
            }

        with out_json.open("r", encoding="utf-8") as fh:
            payload = json.load(fh)
        runs = payload.get("balance", {}).get("runs", [])
        return {
            "ok": True,
            "task": task,
            "elapsed": elapsed,
            "runs": runs,
        }
    finally:
        with slot_lock:
            slot_queue.append(slot)


def aggregate_by_build(runs: list[dict]) -> list[dict]:
    groups: dict[str, list[dict]] = {}
    for r in runs:
        prof = str(r.get("profile", "completionist"))
        key = f"{r['leader']} | {r['build']}"
        if prof != "completionist":
            key = f"{key} ({prof})"
        groups.setdefault(key, []).append(r)

    results: list[dict] = []
    for key, arr in groups.items():
        n = len(arr)
        wins = sum(1 for r in arr if r.get("won"))
        sum_depth = sum(float(r.get("max_depth", 0)) for r in arr)
        sum_doors = sum(float(r.get("doors_unlocked", 0)) for r in arr)
        sum_cleared = sum(float(r.get("rooms_cleared", 0)) for r in arr)
        sum_explored_pct = sum(float(r.get("explored_pct", 0)) for r in arr)
        sum_rescued = sum(float(r.get("escapees_rescued", 0)) for r in arr)
        sum_total_escapees = sum(float(r.get("total_escapees", 0)) for r in arr)
        sum_time = sum(float(r.get("duration_sec", 0.0)) for r in arr)
        sum_squad = sum(float(r.get("final_squad_size", 0)) for r in arr)
        frame_limits = sum(1 for r in arr if r.get("reason") == "frame_limit")
        sum_dmg = 0.0
        sum_combat_sec = 0.0
        sum_deaths = 0
        for r in arr:
            for st in r.get("classes", {}).values():
                sum_dmg += float(st.get("damage", 0.0))
                sum_combat_sec += float(st.get("combat_unit_sec", 0.0))
                sum_deaths += int(st.get("deaths", 0))

        denom = max(1, n)
        results.append(
            {
                "key": key,
                "runs": n,
                "win_pct": float(wins) / float(denom) * 100.0,
                "avg_depth": sum_depth / float(denom),
                "avg_doors": sum_doors / float(denom),
                "avg_cleared": sum_cleared / float(denom),
                "avg_explored_pct": sum_explored_pct / float(denom),
                "avg_rescued": sum_rescued / float(denom),
                "avg_total_escapees": sum_total_escapees / float(denom),
                "avg_time": sum_time / float(denom),
                "avg_squad": sum_squad / float(denom),
                "avg_unit_dps": sum_dmg / max(1.0, sum_combat_sec),
                "avg_deaths": float(sum_deaths) / float(denom),
                "frame_limits": frame_limits,
            }
        )

    results.sort(key=lambda b: (-round(b["win_pct"], 2), -b["avg_depth"]))
    return results


def aggregate_classes(runs: list[dict]) -> list[dict]:
    totals: dict[str, dict] = {}
    for r in runs:
        for cid, st in r.get("classes", {}).items():
            acc = totals.setdefault(
                cid,
                {
                    "id": cid,
                    "picks": 0,
                    "sum_max_lv": 0,
                    "runs_present": 0,
                    "damage": 0.0,
                    "healing": 0.0,
                    "damage_taken": 0.0,
                    "deaths": 0,
                    "combat_sec": 0.0,
                    "alive_sec": 0.0,
                },
            )
            acc["picks"] += int(st.get("picks", 0))
            acc["sum_max_lv"] += int(st.get("max_level", 1))
            acc["runs_present"] += 1
            acc["damage"] += float(st.get("damage", 0.0))
            acc["healing"] += float(st.get("healing", 0.0))
            acc["damage_taken"] += float(st.get("damage_taken", 0.0))
            acc["deaths"] += int(st.get("deaths", 0))
            acc["combat_sec"] += float(st.get("combat_unit_sec", 0.0))
            acc["alive_sec"] += float(st.get("alive_unit_sec", 0.0))

    out: list[dict] = []
    for cid, acc in totals.items():
        picks = acc["picks"]
        rp = max(1, acc["runs_present"])
        out.append(
            {
                "id": cid,
                "picks": picks,
                "avg_max_lv": float(acc["sum_max_lv"]) / float(rp),
                "combat_dps": acc["damage"] / max(1.0, acc["combat_sec"]),
                "hps": acc["healing"] / max(1.0, acc["alive_sec"]),
                "dmg_taken_per_pick": acc["damage_taken"] / float(max(1, picks)),
                "deaths": acc["deaths"],
                "death_rate": float(acc["deaths"]) / float(max(1, picks)) * 100.0,
            }
        )
    out.sort(key=lambda c: -c["combat_dps"])
    return out


def finalize_room_buckets(buckets: dict[str, list[dict]], sort_by_key: bool) -> list[dict]:
    keys = sorted(buckets.keys()) if sort_by_key else list(buckets.keys())
    out: list[dict] = []
    for k in keys:
        lst = buckets[k]
        entered = len(lst)
        cleared = sum(1 for rec in lst if rec.get("cleared"))
        sum_time = sum(float(rec.get("clear_time", 0.0)) for rec in lst if rec.get("cleared"))
        sum_hp_lost = sum(float(rec.get("hp_lost_pct", 0.0)) for rec in lst)
        deaths = sum(int(rec.get("deaths", 0)) for rec in lst)
        wipes = sum(int(rec.get("wipes", 0)) for rec in lst)
        out.append(
            {
                "key": k,
                "entered": entered,
                "cleared": cleared,
                "avg_clear_sec": sum_time / float(max(1, cleared)),
                "avg_hp_lost_pct": sum_hp_lost / float(max(1, entered)),
                "deaths": deaths,
                "wipes": wipes,
            }
        )
    return out


def aggregate_archetypes(runs: list[dict]) -> list[dict]:
    buckets: dict[str, list[dict]] = {}
    for r in runs:
        for rec in r.get("rooms", []):
            buckets.setdefault(str(rec.get("archetype", "SLIME_PIT")), []).append(rec)
    return finalize_room_buckets(buckets, False)


def aggregate_depths(runs: list[dict]) -> list[dict]:
    buckets: dict[str, list[dict]] = {}
    for r in runs:
        for rec in r.get("rooms", []):
            buckets.setdefault(f"{int(rec.get('depth', 0)):02d}", []).append(rec)
    return finalize_room_buckets(buckets, True)


def _summarize_boss_bucket(lst: list[dict], wing: int, boss_id: str = "") -> dict:
    entered = len(lst)
    cleared = 0
    min_depth = 999999
    max_depth = 0
    sum_fight = 0.0
    sum_clear = 0.0
    sum_hp_lost = 0.0
    sum_squad = 0.0
    sum_lv = 0.0
    deaths = 0
    wipes = 0
    fight_times: list[float] = []

    for rec in lst:
        d = int(rec.get("depth", 0))
        min_depth = min(min_depth, d)
        max_depth = max(max_depth, d)
        if rec.get("cleared"):
            cleared += 1
            ctime = float(rec.get("clear_time", 0.0))
            ftime = float(rec.get("fight_time", ctime))
            sum_fight += ftime
            sum_clear += ctime
            fight_times.append(ftime)
        sum_hp_lost += float(rec.get("hp_lost_pct", 0.0))
        sum_squad += float(rec.get("squad_size", 0))
        sum_lv += float(rec.get("squad_level", 1))
        deaths += int(rec.get("deaths", 0))
        wipes += int(rec.get("wipes", 0))

    fight_times.sort()
    ft_count = len(fight_times)
    min_fight = fight_times[0] if ft_count > 0 else 0.0
    max_fight = fight_times[-1] if ft_count > 0 else 0.0
    med_fight = 0.0
    if ft_count > 0:
        mid = ft_count // 2
        med_fight = fight_times[mid] if ft_count % 2 == 1 else (fight_times[mid - 1] + fight_times[mid]) * 0.5

    entry = {
        "wing": wing,
        "min_depth": min_depth if entered > 0 else 0,
        "max_depth": max_depth,
        "entered": entered,
        "cleared": cleared,
        "avg_fight_sec": sum_fight / float(max(1, cleared)),
        "med_fight_sec": med_fight,
        "min_fight_sec": min_fight,
        "max_fight_sec": max_fight,
        "avg_clear_sec": sum_clear / float(max(1, cleared)),
        "avg_hp_lost_pct": sum_hp_lost / float(max(1, entered)),
        "avg_squad": sum_squad / float(max(1, entered)),
        "avg_squad_lv": sum_lv / float(max(1, entered)),
        "deaths": deaths,
        "wipes": wipes,
    }
    if boss_id:
        entry["boss_id"] = boss_id
    return entry


def aggregate_bosses(runs: list[dict]) -> list[dict]:
    buckets: dict[int, list[dict]] = {}
    for r in runs:
        for rec in r.get("rooms", []):
            if str(rec.get("archetype", "")) != "BOSS_LAIR":
                continue
            wing = int(rec.get("wing", 0))
            buckets.setdefault(wing, []).append(rec)

    return [_summarize_boss_bucket(buckets[wing], wing) for wing in sorted(buckets.keys())]


def aggregate_bosses_by_id(runs: list[dict]) -> list[dict]:
    buckets: dict[tuple[str, int], list[dict]] = {}
    for r in runs:
        for rec in r.get("rooms", []):
            if str(rec.get("archetype", "")) != "BOSS_LAIR":
                continue
            boss_id = str(rec.get("boss_id", "unknown"))
            wing = int(rec.get("wing", 0))
            buckets.setdefault((boss_id, wing), []).append(rec)

    return [_summarize_boss_bucket(buckets[key], key[1], key[0]) for key in sorted(buckets.keys())]


def aggregate_reasons(runs: list[dict]) -> dict[str, int]:
    counts: dict[str, int] = {}
    for r in runs:
        reason = r.get("reason") or ("won" if r.get("won") else "leader_dead")
        counts[reason] = counts.get(reason, 0) + 1
    return counts


def aggregate_death_causes(runs: list[dict]) -> list[dict]:
    counts: dict[str, int] = {}
    for r in runs:
        if not r.get("leader_dead"):
            continue
        cause = str(r.get("death_cause", "none"))
        counts[cause] = counts.get(cause, 0) + 1
    out = [{"cause": k, "count": v} for k, v in counts.items()]
    out.sort(key=lambda item: -item["count"])
    return out


def aggregate_exploration(runs: list[dict]) -> dict:
    full_explore = 0
    full_rooms = 0
    full_rescues = 0
    for r in runs:
        exp_pct = int(r.get("explored_pct", 0))
        r_disc = int(r.get("rooms_discovered", 0))
        r_tot = int(r.get("total_rooms", 0))
        esc_res = int(r.get("escapees_rescued", 0))
        esc_tot = int(r.get("total_escapees", 0))
        if exp_pct >= 100:
            full_explore += 1
        if r_tot > 0 and r_disc >= r_tot:
            full_rooms += 1
        if esc_tot > 0 and esc_res >= esc_tot:
            full_rescues += 1
    return {
        "full_explore": full_explore,
        "full_rooms": full_rooms,
        "full_rescues": full_rescues,
        "total": len(runs),
    }


def aggregate_door_funnel(runs: list[dict]) -> dict[str, int]:
    funnel = {"B": 0, "G": 0, "Y": 0, "R": 0, "Win": 0}
    for r in runs:
        mask = str(r.get("doors_mask", "-"))
        for key in ("B", "G", "Y", "R"):
            if key in mask:
                funnel[key] += 1
        if r.get("won"):
            funnel["Win"] += 1
    return funnel


def aggregate_oob(runs: list[dict]) -> dict:
    runs_with_oob = 0
    total_events = 0
    total_frames = 0
    by_kind: dict[str, int] = {}
    samples: list[dict] = []

    for r in runs:
        ev_count = int(r.get("oob_events", 0))
        fr_count = int(r.get("oob_frames", 0))
        if ev_count > 0:
            runs_with_oob += 1
        total_events += ev_count
        total_frames += fr_count
        for s in r.get("oob_samples", []):
            k = str(s.get("kind", "unknown"))
            by_kind[k] = by_kind.get(k, 0) + 1
            if len(samples) < 20:
                samples.append(s)

    return {
        "runs_with_oob": runs_with_oob,
        "total_events": total_events,
        "total_frames": total_frames,
        "by_kind": by_kind,
        "samples": samples,
    }


def print_class_table(classes: list[dict], title: str) -> None:
    if not classes:
        return
    avg_dps = sum(c["combat_dps"] for c in classes) / float(max(1, len(classes)))
    print(f"\n{title} (Combat Unit DPS avg={avg_dps:.1f}):")
    print(f"  {'Class':<16s}  Picks  AvgLv  UnitDPS   Heal/s  DmgTaken/u  Death%   Flag")
    for c in classes:
        dps = c["combat_dps"]
        hps = c["hps"]
        death_rate = c["death_rate"]
        flag = ""
        if dps >= avg_dps * 1.35:
            flag = "HIGH_DPS"
        elif hps < 0.5 and dps <= avg_dps * 0.65:
            flag = "LOW_DPS"
        if death_rate >= 35.0:
            flag = f"{flag}+FRAGILE" if flag else "FRAGILE"
        print(
            f"  {c['id']:<16s}  {c['picks']:5d}   {c['avg_max_lv']:4.1f}   {dps:6.1f}   {hps:6.2f}"
            f"      {c['dmg_taken_per_pick']:6.1f}   {death_rate:5.1f}%  {flag}"
        )


def _fmt_mmss(seconds: float) -> str:
    total = max(0, int(seconds))
    return f"{total // 60:02d}:{total % 60:02d}"


def aggregate_by_profile(runs: list[dict]) -> list[dict]:
    groups: dict[str, list[dict]] = {}
    for r in runs:
        prof = str(r.get("profile", "completionist"))
        groups.setdefault(prof, []).append(r)

    order = [
        p
        for p in (
            "minimal",
            "boss_hunter",
            "completionist",
            "veteran+minimal",
            "experienced+boss_hunter",
            "experienced+completionist",
            "novice+completionist",
        )
        if p in groups
    ]
    for p in groups:
        if p not in order:
            order.append(p)

    results: list[dict] = []
    for prof in order:
        arr = groups[prof]
        win_runs = [r for r in arr if r.get("won")]
        times = sorted(float(r.get("run_clock_sec", r.get("duration_sec", 0.0))) for r in win_runs)
        wins = len(times)
        med = 0.0
        if wins > 0:
            mid = wins // 2
            med = times[mid] if wins % 2 == 1 else (times[mid - 1] + times[mid]) * 0.5
        sum_est = sum(float(r.get("est_session_sec", r.get("run_clock_sec", r.get("duration_sec", 0.0)))) for r in win_runs)
        gold_cnt = sum(1 for r in win_runs if r.get("speed_tier") == "Gold")
        silver_cnt = sum(1 for r in win_runs if r.get("speed_tier") == "Silver")
        bronze_cnt = sum(1 for r in win_runs if r.get("speed_tier") == "Bronze")
        none_cnt = wins - gold_cnt - silver_cnt - bronze_cnt
        results.append(
            {
                "profile": prof,
                "runs": len(arr),
                "wins": wins,
                "min_sec": times[0] if wins > 0 else 0.0,
                "med_sec": med,
                "avg_sec": (sum(times) / float(wins)) if wins > 0 else 0.0,
                "max_sec": times[-1] if wins > 0 else 0.0,
                "avg_est_sec": (sum_est / float(wins)) if wins > 0 else 0.0,
                "gold": gold_cnt,
                "silver": silver_cnt,
                "bronze": bronze_cnt,
                "none": none_cnt,
                "avg_bosses": (sum(float(r.get("bosses_defeated", 0)) for r in win_runs) / float(wins)) if wins > 0 else 0.0,
                "avg_rescued": (sum(float(r.get("escapees_rescued", 0)) for r in win_runs) / float(wins)) if wins > 0 else 0.0,
                "avg_total_escapees": (sum(float(r.get("total_escapees", 0)) for r in win_runs) / float(wins)) if wins > 0 else 0.0,
                "avg_explored_pct": (sum(float(r.get("explored_pct", 0)) for r in win_runs) / float(wins)) if wins > 0 else 0.0,
                "avg_score": (sum(float(r.get("score", 0)) for r in win_runs) / float(wins)) if wins > 0 else 0.0,
            }
        )
    return results


def print_report(report: dict, title: str) -> None:
    print(f"\n================ {title} ================")
    print(f"Runs Completed: {report['run_count']}")
    reasons_str = ", ".join(f"{k}={v}" for k, v in report["reasons"].items())
    print(f"End Reasons: {reasons_str}")
    if report["death_causes"]:
        causes_str = ", ".join(f"{item['cause']}={item['count']}" for item in report["death_causes"])
        print(f"Death Causes: {causes_str}")
    df = report["door_funnel"]
    print(f"Sector Door Funnel: B={df['B']}  G={df['G']}  Y={df['Y']}  R={df['R']}  Win={df['Win']}")
    ex = report["exploration"]
    print(
        f"Exploration: 100% Explored={ex['full_explore']}/{ex['total']}"
        f"  All Rooms={ex['full_rooms']}/{ex['total']}  All Rescued={ex['full_rescues']}/{ex['total']}"
    )
    oob = report.get("oob", {})
    by_kind = oob.get("by_kind", {})
    kinds_str = ", ".join(f"{k}={v}" for k, v in by_kind.items()) if by_kind else "none"
    print(
        f"Out-Of-Bounds Check (Leader & Locked Events): runs={oob.get('runs_with_oob', 0)}"
        f" events={oob.get('total_events', 0)}"
        f" frames={oob.get('total_frames', 0)} kinds={kinds_str}"
    )
    for s in oob.get("samples", [])[:10]:
        cell = s.get("cell", [0, 0])
        print(
            f"  [OOB Sample] seed={s.get('seed', 0)} t={float(s.get('time', 0.0)):.2f}s"
            f" leader({s.get('hero', '')}) kind={s.get('kind', '')}"
            f" cell=({cell[0]},{cell[1]}) ctx={s.get('room_type', '')}"
            f" boss={s.get('boss_id', '')} shape={s.get('room_shape', '')}"
        )

    if report.get("profiles"):
        print("\nESCAPE CLEAR TIMES BY PROFILE:")
        print(f"  {'Profile':<24s}  Wins     Min       Med       Avg       Max       EstReal   G/S/B/-      Boss  Rescued  Expl%  AvgScore")
        for p in report["profiles"]:
            wins = p["wins"]
            win_str = f"{wins}/{p['runs']}"
            min_s = _fmt_mmss(p["min_sec"]) if wins > 0 else "-"
            med_s = _fmt_mmss(p["med_sec"]) if wins > 0 else "-"
            avg_s = _fmt_mmss(p["avg_sec"]) if wins > 0 else "-"
            max_s = _fmt_mmss(p["max_sec"]) if wins > 0 else "-"
            est_s = _fmt_mmss(p.get("avg_est_sec", p["avg_sec"])) if wins > 0 else "-"
            med_cnt = f"{p.get('gold', 0)}/{p.get('silver', 0)}/{p.get('bronze', 0)}/{p.get('none', 0)}" if wins > 0 else "-"
            resc = f"{p['avg_rescued']:4.1f}/{p['avg_total_escapees']:<2.0f}"
            print(
                f"  {p['profile']:<24s}  {win_str:<5s}  {min_s:<8s}  {med_s:<8s}  {avg_s:<8s}  {max_s:<8s}"
                f"  {est_s:<8s}  {med_cnt:<11s}  {p['avg_bosses']:4.1f}  {resc:<7s}  {p['avg_explored_pct']:4.0f}%  {p['avg_score']:8.0f}"
            )

    print("\nBUILD LEADERBOARD:")
    print(f"  {'Leader | Build':<30s}  Runs   Win%  AvgDepth  Doors  Cleared  Expl%  Rescued  AvgTime  Squad  UnitDPS  Deaths  FLim")
    for b in report["builds"]:
        print(
            f"  {b['key']:<30s}  {b['runs']:4d}  {b['win_pct']:5.1f}     {b['avg_depth']:5.1f}   {b['avg_doors']:4.1f}"
            f"    {b['avg_cleared']:5.1f}  {b['avg_explored_pct']:4.0f}%  {b['avg_rescued']:4.1f}/{b['avg_total_escapees']:<2.0f}"
            f"  {b['avg_time']:6.1f}s   {b['avg_squad']:4.1f}   {b['avg_unit_dps']:6.1f}"
            f"   {b['avg_deaths']:5.1f}  {b['frame_limits']:4d}"
        )

    if report["classes_balanced"] and report["classes_mono"]:
        print_class_table(report["classes_balanced"], "CLASS BALANCE BREAKDOWN (BALANCED RUNS)")
        print_class_table(report["classes_mono"], "CLASS BALANCE BREAKDOWN (MONO RUNS)")
    else:
        print_class_table(report["classes"], "CLASS BALANCE BREAKDOWN")

    if report["archetypes"]:
        print("\nROOM ARCHETYPE DIFFICULTY:")
        print(f"  {'Archetype':<16s}  Entered  Cleared  AvgClear  AvgHPLost  Deaths  Wipes")
        for a in report["archetypes"]:
            print(
                f"  {a['key']:<16s}  {a['entered']:7d}  {a['cleared']:7d}    {a['avg_clear_sec']:5.1f}s"
                f"     {a['avg_hp_lost_pct']:5.1f}%  {a['deaths']:6d}  {a['wipes']:5d}"
            )

    if report.get("bosses"):
        print("\nBOSS KILL TIMES BY WING:")
        print("  Wing  Depths  Entered  Cleared  AvgFight  MedFight   Min..Max   AvgClear  AvgHPLost  AvgSq  AvgLv  Deaths  Wipes")
        for b in report["bosses"]:
            depth_range = f"D{b['min_depth']}" if b["min_depth"] == b["max_depth"] else f"D{b['min_depth']}-{b['max_depth']}"
            min_max = f"{b['min_fight_sec']:.1f}-{b['max_fight_sec']:.1f}s"
            print(
                f"  W{b['wing']:<3d}  {depth_range:<6s}  {b['entered']:7d}  {b['cleared']:7d}    {b['avg_fight_sec']:5.1f}s"
                f"    {b['med_fight_sec']:5.1f}s  {min_max:<10s}   {b['avg_clear_sec']:5.1f}s"
                f"     {b['avg_hp_lost_pct']:5.1f}%   {b['avg_squad']:4.1f}   {b['avg_squad_lv']:4.1f}"
                f"  {b['deaths']:6d}  {b['wipes']:5d}"
            )

    if report.get("bosses_by_id"):
        print("\nBOSS KILL TIMES BY BOSS & WING:")
        print(f"  {'Boss':<14s}  Wing  Depths  Entered  Cleared  AvgFight  MedFight   Min..Max   AvgClear  AvgHPLost  AvgSq  AvgLv  Deaths  Wipes")
        for b in report["bosses_by_id"]:
            depth_range = f"D{b['min_depth']}" if b["min_depth"] == b["max_depth"] else f"D{b['min_depth']}-{b['max_depth']}"
            min_max = f"{b['min_fight_sec']:.1f}-{b['max_fight_sec']:.1f}s"
            print(
                f"  {b['boss_id']:<14s}  W{b['wing']:<3d}  {depth_range:<6s}  {b['entered']:7d}  {b['cleared']:7d}    {b['avg_fight_sec']:5.1f}s"
                f"    {b['med_fight_sec']:5.1f}s  {min_max:<10s}   {b['avg_clear_sec']:5.1f}s"
                f"     {b['avg_hp_lost_pct']:5.1f}%   {b['avg_squad']:4.1f}   {b['avg_squad_lv']:4.1f}"
                f"  {b['deaths']:6d}  {b['wipes']:5d}"
            )

    if report["depths"]:
        print("\nDEPTH PROGRESSION CURVE:")
        print("  Depth  Entered  Cleared  AvgClear  AvgHPLost  Deaths  Wipes")
        for d in report["depths"]:
            print(
                f"  D{d['key']:<4s}  {d['entered']:7d}  {d['cleared']:7d}    {d['avg_clear_sec']:5.1f}s"
                f"     {d['avg_hp_lost_pct']:5.1f}%  {d['deaths']:6d}  {d['wipes']:5d}"
            )
    print("===========================================================\n")


def main() -> int:
    parser = argparse.ArgumentParser(description="Parallel headless Autoplay runner")
    parser.add_argument("--mode", choices=["balance", "matrix"], required=True)
    parser.add_argument("--matrix-set", choices=["all", "balanced", "mono", "comps", "profiles", "human"], default="all")
    parser.add_argument("--leader", default="knight")
    parser.add_argument("--build", default="balanced")
    parser.add_argument("--profile", default="completionist")
    parser.add_argument("--human", choices=["none", "novice", "experienced", "veteran"], default="none")
    parser.add_argument("--seeds", type=int, default=5)
    parser.add_argument("--seed", type=int, default=12345)
    parser.add_argument("--max-depth", type=int, default=15)
    parser.add_argument("--max-frames", type=int, default=-1)
    parser.add_argument("--speed", type=float, default=0.0)
    parser.add_argument("--immortal", default="")
    parser.add_argument("--boss", default="")
    parser.add_argument("--jobs", type=int, default=8)
    parser.add_argument("--godot-bin", default="")
    parser.add_argument("--out", default="")
    args = parser.parse_args()
    if not args.godot_bin:
        args.godot_bin = shutil.which("godot") or "godot"

    repo_root = Path(__file__).resolve().parent.parent
    tasks = build_tasks(args)
    if not tasks:
        print("No autoplay tasks to run.", file=sys.stderr)
        return 1

    workers = max(1, min(args.jobs, len(tasks)))
    slot_queue = list(range(workers))
    slot_lock = threading.Lock()
    results_by_idx: dict[int, dict] = {}
    failures: list[dict] = []

    print(
        f"[Autoplay Parallel] mode={args.mode} tasks={len(tasks)} workers={workers} "
        f"seeds={args.seeds} seed={args.seed} max_depth={args.max_depth} max_frames={args.max_frames}",
        flush=True,
    )
    t_all = time.monotonic()

    with tempfile.TemporaryDirectory(prefix="escapeteers_autoplay_") as tmp:
        tmp_dir = Path(tmp)
        with ThreadPoolExecutor(max_workers=workers) as pool:
            futures = {
                pool.submit(run_worker, idx, task, slot_queue, slot_lock, repo_root, tmp_dir, args): idx
                for idx, task in enumerate(tasks)
            }
            done_count = 0
            for fut in as_completed(futures):
                idx = futures[fut]
                res = fut.result()
                done_count += 1
                results_by_idx[idx] = res
                task = res["task"]
                if not res["ok"]:
                    failures.append(res)
                    print(
                        f"  [{done_count}/{len(tasks)}] FAIL {task['label']} (rc={res['returncode']}, {res['elapsed']:.1f}s)",
                        file=sys.stderr,
                        flush=True,
                    )
                else:
                    runs = res["runs"]
                    wins = sum(1 for r in runs if r.get("won"))
                    avg_d = sum(float(r.get("max_depth", 0)) for r in runs) / float(max(1, len(runs)))
                    avg_doors = sum(float(r.get("doors_unlocked", 0)) for r in runs) / float(max(1, len(runs)))
                    total_oob = sum(int(r.get("oob_events", 0)) for r in runs)
                    oob_tag = f" OOB={total_oob}" if total_oob > 0 else ""
                    print(
                        f"  [{done_count}/{len(tasks)}] {task['label']:<28s} wins={wins}/{len(runs)} "
                        f"avgD={avg_d:.1f} doors={avg_doors:.1f}{oob_tag} ({res['elapsed']:.1f}s)",
                        flush=True,
                    )

    if failures:
        first = failures[0]
        print(f"\nWorker failed ({len(failures)} total): {first['task']['label']}", file=sys.stderr)
        if first.get("stderr"):
            print(first["stderr"][-2000:], file=sys.stderr)
        if first.get("stdout"):
            print(first["stdout"][-2000:], file=sys.stderr)
        return 1

    all_runs: list[dict] = []
    for idx in range(len(tasks)):
        all_runs.extend(results_by_idx[idx]["runs"])

    balance_report = {
        "run_count": len(all_runs),
        "runs": all_runs,
        "builds": aggregate_by_build(all_runs),
        "profiles": aggregate_by_profile(all_runs),
        "reasons": aggregate_reasons(all_runs),
        "death_causes": aggregate_death_causes(all_runs),
        "door_funnel": aggregate_door_funnel(all_runs),
        "exploration": aggregate_exploration(all_runs),
        "oob": aggregate_oob(all_runs),
        "classes": aggregate_classes(all_runs),
        "classes_balanced": aggregate_classes([r for r in all_runs if r.get("build") == "balanced"]),
        "classes_mono": aggregate_classes([r for r in all_runs if str(r.get("build", "")).startswith("mono:")]),
        "depths": aggregate_depths(all_runs),
        "archetypes": aggregate_archetypes(all_runs),
        "bosses": aggregate_bosses(all_runs),
        "bosses_by_id": aggregate_bosses_by_id(all_runs),
    }
    print_report(balance_report, f"AUTOPLAY {args.mode.upper()} REPORT")
    print(f"[Autoplay Parallel] Completed {len(all_runs)} runs in {time.monotonic() - t_all:.1f}s.")

    if args.out:
        out_path = Path(args.out)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        payload = {"mode": args.mode, "runs": len(all_runs), "balance": balance_report}
        with out_path.open("w", encoding="utf-8") as fh:
            json.dump(payload, fh, indent="\t")
        print(f"[Autoplay] JSON report saved to: {out_path}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
