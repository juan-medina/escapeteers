# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

import argparse
import json
import math
import os
import subprocess
import sys
import textwrap
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ACCENT_PALETTE = {
    "gold": (244, 197, 66),
    "amber": (255, 159, 28),
    "emerald": (76, 217, 100),
    "sky": (92, 200, 255),
    "crimson": (255, 69, 69),
}

PLACEHOLDER_TINTS = {
    "gold": (30, 26, 16),
    "amber": (32, 22, 14),
    "emerald": (14, 28, 20),
    "sky": (14, 24, 34),
    "crimson": (34, 14, 18),
}


def resolve_path(repo_root: Path, value: str) -> Path:
    path = Path(value)
    return path if path.is_absolute() else (repo_root / path)


def run_cmd(cmd: list[str], label: str) -> subprocess.CompletedProcess[str]:
    result = subprocess.run(cmd, capture_output=True, text=True)
    if result.returncode != 0:
        print(f"Error during {label} (exit {result.returncode}):")
        if result.stderr:
            print(result.stderr.strip())
        elif result.stdout:
            print(result.stdout.strip())
        sys.exit(result.returncode)
    return result


def probe_clip(path: Path) -> tuple[float, bool]:
    cmd = [
        "ffprobe",
        "-v",
        "error",
        "-show_entries",
        "format=duration",
        "-show_entries",
        "stream=codec_type",
        "-of",
        "json",
        str(path),
    ]
    result = run_cmd(cmd, f"ffprobe {path.name}")
    data = json.loads(result.stdout)
    duration = float(data.get("format", {}).get("duration", 0.0) or 0.0)
    has_audio = any(s.get("codec_type") == "audio" for s in data.get("streams", []))
    return duration, has_audio


def load_font(path: Path, size: int) -> ImageFont.FreeTypeFont:
    if not path.is_file():
        print(f"Error: font file not found: {path}")
        sys.exit(1)
    return ImageFont.truetype(str(path), size)


def draw_shadowed_text(
    draw: ImageDraw.ImageDraw,
    pos: tuple[int, int],
    text: str,
    font: ImageFont.FreeTypeFont,
    fill: tuple[int, ...],
    shadow_fill: tuple[int, ...] = (6, 7, 12, 255),
    shadow_offset: tuple[int, int] = (3, 3),
    anchor: str = "lt",
) -> None:
    x, y = pos
    sx, sy = shadow_offset
    draw.text((x + sx, y + sy), text, font=font, fill=shadow_fill, anchor=anchor)
    draw.text((x, y), text, font=font, fill=fill, anchor=anchor)


def render_banner_overlay(
    out_path: Path,
    width: int,
    height: int,
    title: str,
    subtitle: str,
    accent_name: str,
    title_font: ImageFont.FreeTypeFont,
    subtitle_font: ImageFont.FreeTypeFont,
) -> None:
    img = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    accent = ACCENT_PALETTE.get(accent_name, ACCENT_PALETTE["gold"])

    title_box = draw.textbbox((0, 0), title, font=title_font)
    sub_box = draw.textbbox((0, 0), subtitle, font=subtitle_font) if subtitle else (0, 0, 0, 0)
    title_w = title_box[2] - title_box[0]
    sub_w = sub_box[2] - sub_box[0]

    bar_w = 12
    pad_left = 26
    pad_right = 34
    pad_top = 18
    pad_bottom = 22
    gap_y = 10 if subtitle else 0

    title_h = 46
    sub_h = 24 if subtitle else 0
    box_w = max(520, min(width - 144, bar_w + pad_left + max(title_w, sub_w) + pad_right))
    box_h = pad_top + title_h + gap_y + sub_h + pad_bottom

    x0 = 72
    y0 = height - 96 - box_h
    x1 = x0 + box_w
    y1 = y0 + box_h

    # Drop shadow behind the card
    draw.rectangle((x0 + 6, y0 + 6, x1 + 6, y1 + 6), fill=(0, 0, 0, 145))
    # Outer dark pixel border + card background
    draw.rectangle((x0 - 4, y0 - 4, x1 + 4, y1 + 4), fill=(6, 7, 12, 255))
    draw.rectangle((x0, y0, x1, y1), fill=(14, 16, 28, 224))
    # Subtle inner highlight trim
    draw.rectangle((x0, y0, x1, y1), outline=(58, 64, 92, 210), width=2)
    # Left accent bar
    draw.rectangle((x0, y0, x0 + bar_w, y1), fill=(*accent, 255))

    text_x = x0 + bar_w + pad_left
    title_y = y0 + pad_top - title_box[1]
    draw_shadowed_text(draw, (text_x, title_y), title, title_font, (255, 255, 255, 255), shadow_offset=(3, 3))

    if subtitle:
        sub_y = y0 + pad_top + title_h + gap_y - sub_box[1]
        draw_shadowed_text(draw, (text_x, sub_y), subtitle, subtitle_font, (216, 222, 236, 255), shadow_offset=(2, 2))

    out_path.parent.mkdir(parents=True, exist_ok=True)
    img.save(out_path)


def render_end_card(
    out_path: Path,
    width: int,
    height: int,
    logo_path: Path,
    headline: str,
    cta: str,
    footer: str,
    accent_name: str,
    title_font: ImageFont.FreeTypeFont,
    subtitle_font: ImageFont.FreeTypeFont,
) -> None:
    # Radial dark dungeon gradient
    bg = Image.new("RGB", (width, height), (8, 9, 16))
    cx, cy = width / 2.0, height * 0.42
    max_d = math.hypot(width * 0.6, height * 0.6)
    pixels = bg.load()
    for y in range(height):
        dy = y - cy
        for x in range(width):
            d = math.hypot(x - cx, dy)
            t = max(0.0, 1.0 - min(1.0, d / max_d))
            glow = t * t
            r = int(7 + 22 * glow)
            g = int(8 + 22 * glow)
            b = int(14 + 38 * glow)
            pixels[x, y] = (r, g, b)

    draw = ImageDraw.Draw(bg)
    accent = ACCENT_PALETTE.get(accent_name, ACCENT_PALETTE["gold"])

    # Outer arcade frame lines
    draw.rectangle((40, 40, width - 40, height - 40), outline=(44, 48, 72), width=3)
    draw.rectangle((50, 50, width - 50, height - 50), outline=(26, 29, 44), width=2)

    if not logo_path.is_file():
        print(f"Error: logo file not found: {logo_path}")
        sys.exit(1)
    logo = Image.open(logo_path).convert("RGBA")
    logo_x = (width - logo.width) // 2
    logo_y = 175
    bg.paste(logo, (logo_x, logo_y), logo)

    center_x = width // 2
    headline_y = logo_y + logo.height + 70
    draw_shadowed_text(
        draw,
        (center_x, headline_y),
        headline,
        title_font,
        (*accent,),
        shadow_fill=(4, 4, 8),
        shadow_offset=(4, 4),
        anchor="mm",
    )

    rule_y = headline_y + 52
    draw.rectangle((center_x - 260, rule_y, center_x + 260, rule_y + 4), fill=accent)

    # Framed CTA pill
    cta_box = draw.textbbox((0, 0), cta, font=title_font)
    cta_w = cta_box[2] - cta_box[0]
    cta_h = cta_box[3] - cta_box[1]
    pill_w = cta_w + 96
    pill_h = cta_h + 52
    pill_y = rule_y + 56
    px0 = center_x - pill_w // 2
    py0 = pill_y
    px1 = center_x + pill_w // 2
    py1 = pill_y + pill_h
    draw.rectangle((px0 + 5, py0 + 5, px1 + 5, py1 + 5), fill=(3, 4, 8))
    draw.rectangle((px0, py0, px1, py1), fill=(22, 26, 44), outline=accent, width=4)
    draw_shadowed_text(
        draw,
        (center_x, (py0 + py1) // 2 - 2),
        cta,
        title_font,
        (255, 255, 255),
        shadow_fill=(4, 4, 8),
        shadow_offset=(3, 3),
        anchor="mm",
    )

    footer_y = py1 + 66
    draw_shadowed_text(
        draw,
        (center_x, footer_y),
        footer,
        subtitle_font,
        (188, 198, 222),
        shadow_fill=(4, 4, 8),
        shadow_offset=(2, 2),
        anchor="mm",
    )

    out_path.parent.mkdir(parents=True, exist_ok=True)
    bg.save(out_path)


def render_placeholder_frame(
    out_path: Path,
    width: int,
    height: int,
    shot_index: int,
    total_shots: int,
    shot: dict,
    title_font: ImageFont.FreeTypeFont,
    subtitle_font: ImageFont.FreeTypeFont,
) -> None:
    accent_name = shot.get("accent", "gold")
    accent = ACCENT_PALETTE.get(accent_name, ACCENT_PALETTE["gold"])
    tint = PLACEHOLDER_TINTS.get(accent_name, PLACEHOLDER_TINTS["gold"])

    img = Image.new("RGB", (width, height), tint)
    draw = ImageDraw.Draw(img)

    # Subtle 48px storyboard grid
    grid_color = tuple(min(255, c + 10) for c in tint)
    for gx in range(0, width, 48):
        draw.line([(gx, 0), (gx, height)], fill=grid_color, width=1)
    for gy in range(0, height, 48):
        draw.line([(0, gy), (width, gy)], fill=grid_color, width=1)

    draw.rectangle((32, 32, width - 32, height - 32), outline=accent, width=3)

    crt_flag = "CRT: ON (Curvature + Scanlines + Border)" if shot.get("crt", False) else "CRT: OFF (Clean 1080p)"
    header = f"STORYBOARD SHOT {shot_index + 1}/{total_shots}  -  {shot['clip']}  ({shot['duration']:.1f}s)"
    draw_shadowed_text(draw, (width // 2, 180), header, title_font, accent, shadow_fill=(4, 4, 8), anchor="mm")
    draw_shadowed_text(draw, (width // 2, 255), crt_flag, subtitle_font, (220, 228, 244), shadow_fill=(4, 4, 8), anchor="mm")

    note = f"CAPTURE NOTE: {shot.get('capture_note', '')}"
    wrapped = textwrap.wrap(note, width=54)
    y = 390
    for line in wrapped:
        draw_shadowed_text(draw, (width // 2, y), line, subtitle_font, (240, 240, 240), shadow_fill=(4, 4, 8), anchor="mm")
        y += 46

    out_path.parent.mkdir(parents=True, exist_ok=True)
    img.save(out_path)


def build_atempo_chain(speed: float) -> str:
    filters: list[str] = []
    remaining = speed
    while remaining > 2.0:
        filters.append("atempo=2.0")
        remaining /= 2.0
    while remaining < 0.5:
        filters.append("atempo=0.5")
        remaining /= 0.5
    if not math.isclose(remaining, 1.0, rel_tol=1e-4):
        filters.append(f"atempo={remaining:.6f}")
    return ",".join(filters)


def build_shot_intermediate(
    shot_idx: int,
    total_shots: int,
    shot: dict,
    config: dict,
    repo_root: Path,
    build_dir: Path,
    clips_dir: Path,
    title_font: ImageFont.FreeTypeFont,
    subtitle_font: ImageFont.FreeTypeFont,
    allow_placeholders: bool,
) -> Path:
    video_cfg = config["video"]
    width = int(video_cfg["width"])
    height = int(video_cfg["height"])
    fps = int(video_cfg["fps"])
    dur = float(shot["duration"])

    shots_dir = build_dir / "shots"
    overlays_dir = build_dir / "overlays"
    placeholders_dir = build_dir / "placeholders"
    shots_dir.mkdir(parents=True, exist_ok=True)
    overlays_dir.mkdir(parents=True, exist_ok=True)
    placeholders_dir.mkdir(parents=True, exist_ok=True)

    shot_out = shots_dir / f"{shot['id']}.mkv"

    if shot.get("type") == "end_card":
        end_card_png = overlays_dir / f"{shot['id']}_end_card.png"
        logo_path = resolve_path(repo_root, config["assets"]["logo"])
        render_end_card(
            end_card_png,
            width,
            height,
            logo_path,
            shot.get("headline", "v1.0.0 OUT NOW"),
            shot.get("cta", "PLAY FREE ON ITCH.IO"),
            shot.get("footer", "DESKTOP & WEB  ·  FREE & OPEN SOURCE"),
            shot.get("accent", "gold"),
            title_font,
            subtitle_font,
        )
        fade_out_st = max(0.0, dur - 1.0)
        cmd = [
            "ffmpeg",
            "-y",
            "-v",
            "warning",
            "-loop",
            "1",
            "-t",
            f"{dur:.3f}",
            "-framerate",
            str(fps),
            "-i",
            str(end_card_png),
            "-f",
            "lavfi",
            "-t",
            f"{dur:.3f}",
            "-i",
            "anullsrc=r=48000:cl=stereo",
            "-vf",
            f"fps={fps},scale={width}:{height},setsar=1,format=rgb24,fade=t=out:st={fade_out_st:.3f}:d=1.000",
            "-af",
            "aformat=channel_layouts=stereo:sample_fmts=fltp",
            "-t",
            f"{dur:.3f}",
            "-c:v",
            "libx264rgb",
            "-crf",
            "0",
            "-preset",
            "ultrafast",
            "-pix_fmt",
            "rgb24",
            "-c:a",
            "pcm_s16le",
            "-ar",
            "48000",
            "-ac",
            "2",
            str(shot_out),
        ]
        run_cmd(cmd, f"encode end card {shot['id']}")
        return shot_out

    clip_path = clips_dir / shot["clip"]
    using_placeholder = False
    if not clip_path.is_file():
        if not allow_placeholders:
            print(f"Error: missing gameplay clip '{clip_path}'. Capture it or run with --mockup / --allow-placeholders.")
            sys.exit(1)
        using_placeholder = True

    has_overlay = bool(shot.get("title") or shot.get("subtitle"))
    banner_png = overlays_dir / f"{shot['id']}_banner.png"
    if has_overlay:
        render_banner_overlay(
            banner_png,
            width,
            height,
            shot.get("title", ""),
            shot.get("subtitle", ""),
            shot.get("accent", "gold"),
            title_font,
            subtitle_font,
        )

    fade_out_st = max(0.50, dur - 0.45)
    y_expr = "if(lt(t,0.15),24,if(lt(t,0.37),24*pow(1-(t-0.15)/0.22,2),0))"

    if using_placeholder:
        placeholder_png = placeholders_dir / f"{shot['id']}_placeholder.png"
        render_placeholder_frame(
            placeholder_png,
            width,
            height,
            shot_idx,
            total_shots,
            shot,
            title_font,
            subtitle_font,
        )
        cmd = [
            "ffmpeg",
            "-y",
            "-v",
            "warning",
            "-loop",
            "1",
            "-t",
            f"{dur:.3f}",
            "-framerate",
            str(fps),
            "-i",
            str(placeholder_png),
        ]
        if has_overlay:
            cmd.extend(["-loop", "1", "-t", f"{dur:.3f}", "-framerate", str(fps), "-i", str(banner_png)])
        anull_idx = 2 if has_overlay else 1
        cmd.extend(["-f", "lavfi", "-t", f"{dur:.3f}", "-i", "anullsrc=r=48000:cl=stereo"])

        if has_overlay:
            filter_complex = (
                f"[0:v]fps={fps},scale={width}:{height},setsar=1,format=rgb24[base];"
                f"[1:v]format=rgba,fade=t=in:st=0.15:d=0.18:alpha=1,fade=t=out:st={fade_out_st:.3f}:d=0.25:alpha=1[ov];"
                f"[base][ov]overlay=x=0:y='{y_expr}':shortest=1:format=auto,format=rgb24[vout];"
                f"[{anull_idx}:a]aformat=channel_layouts=stereo:sample_fmts=fltp[aout]"
            )
        else:
            filter_complex = (
                f"[0:v]fps={fps},scale={width}:{height},setsar=1,format=rgb24[vout];"
                f"[{anull_idx}:a]aformat=channel_layouts=stereo:sample_fmts=fltp[aout]"
            )

        cmd.extend(
            [
                "-filter_complex",
                filter_complex,
                "-map",
                "[vout]",
                "-map",
                "[aout]",
                "-t",
                f"{dur:.3f}",
                "-c:v",
                "libx264rgb",
                "-crf",
                "0",
                "-preset",
                "ultrafast",
                "-pix_fmt",
                "rgb24",
                "-c:a",
                "pcm_s16le",
                "-ar",
                "48000",
                "-ac",
                "2",
                str(shot_out),
            ]
        )
        run_cmd(cmd, f"encode placeholder shot {shot['id']}")
        return shot_out

    start = float(shot.get("start", 0.0))
    speed = float(shot.get("speed", 1.0))
    src_dur = dur * speed
    clip_dur, has_audio = probe_clip(clip_path)
    if clip_dur > 0.0 and clip_dur - start < src_dur - 0.05:
        print(
            f"Warning: {clip_path.name} is {clip_dur:.2f}s long, shorter than start+dur*speed ({start + src_dur:.2f}s)."
        )

    cmd = ["ffmpeg", "-y", "-v", "warning"]
    if start > 0.0:
        cmd.extend(["-ss", f"{start:.3f}"])
    cmd.extend(["-i", str(clip_path)])
    if has_overlay:
        cmd.extend(["-loop", "1", "-t", f"{dur:.3f}", "-framerate", str(fps), "-i", str(banner_png)])

    if has_audio:
        atempo = build_atempo_chain(speed)
        atempo_part = f",{atempo}" if atempo else ""
        a_fade_out = max(0.03, dur - 0.03)
        audio_filter = (
            f"[0:a]atrim=duration={src_dur:.3f},asetpts=PTS-STARTPTS{atempo_part},"
            f"aresample=48000,aformat=channel_layouts=stereo:sample_fmts=fltp,"
            f"afade=t=in:st=0:d=0.03,afade=t=out:st={a_fade_out:.3f}:d=0.03[aout]"
        )
    else:
        anull_idx = 2 if has_overlay else 1
        cmd.extend(["-f", "lavfi", "-t", f"{dur:.3f}", "-i", "anullsrc=r=48000:cl=stereo"])
        audio_filter = f"[{anull_idx}:a]aformat=channel_layouts=stereo:sample_fmts=fltp[aout]"

    base_filter = (
        f"[0:v]trim=duration={src_dur:.3f},setpts=(PTS-STARTPTS)/{speed:.6f},"
        f"fps={fps},scale={width}:{height}:flags=neighbor:force_original_aspect_ratio=decrease,"
        f"pad={width}:{height}:(ow-iw)/2:(oh-ih)/2:black,setsar=1,format=rgb24"
    )
    if has_overlay:
        video_filter = (
            f"{base_filter}[base];"
            f"[1:v]format=rgba,fade=t=in:st=0.15:d=0.18:alpha=1,fade=t=out:st={fade_out_st:.3f}:d=0.25:alpha=1[ov];"
            f"[base][ov]overlay=x=0:y='{y_expr}':shortest=1:format=auto,format=rgb24[vout];"
        )
    else:
        video_filter = f"{base_filter}[vout];"

    filter_complex = f"{video_filter}{audio_filter}"

    cmd.extend(
        [
            "-filter_complex",
            filter_complex,
            "-map",
            "[vout]",
            "-map",
            "[aout]",
            "-t",
            f"{dur:.3f}",
            "-c:v",
            "libx264rgb",
            "-crf",
            "0",
            "-preset",
            "ultrafast",
            "-pix_fmt",
            "rgb24",
            "-c:a",
            "pcm_s16le",
            "-ar",
            "48000",
            "-ac",
            "2",
            str(shot_out),
        ]
    )
    run_cmd(cmd, f"encode shot {shot['id']}")
    return shot_out


def stitch_shots(
    shot_files: list[Path],
    shots: list[dict],
    fps: int,
    build_dir: Path,
) -> tuple[Path, float, list[dict]]:
    lines: list[str] = []
    for idx in range(len(shot_files)):
        lines.append(f"[{idx}:v]fps={fps},settb=1/60000,format=rgb24[vs_{idx}];")
        lines.append(f"[{idx}:a]aresample=48000,aformat=channel_layouts=stereo:sample_fmts=fltp[as_{idx}];")

    running_dur = float(shots[0]["duration"])
    music_cues: list[dict] = []
    if shots[0].get("music_cue"):
        music_cues.append({"cue": shots[0]["music_cue"], "start": 0.0})

    lines.append("[vs_0]settb=1/60000[vcur_0];")
    lines.append("[as_0]anull[acur_0];")

    for idx in range(1, len(shots)):
        shot = shots[idx]
        dur_i = float(shot["duration"])
        trans = shot.get("transition", "cut")
        tdur = float(shot.get("transition_duration", 0.4))

        if trans == "cut" or tdur <= 0.0:
            shot_start = running_dur
            lines.append(f"[vcur_{idx - 1}][vs_{idx}]concat=n=2:v=1:a=0[vcat_{idx}];")
            lines.append(f"[vcat_{idx}]settb=1/60000[vcur_{idx}];")
            lines.append(f"[acur_{idx - 1}][as_{idx}]concat=n=2:v=0:a=1[acur_{idx}];")
            running_dur += dur_i
        else:
            offset = max(0.0, running_dur - tdur)
            shot_start = offset
            lines.append(
                f"[vcur_{idx - 1}][vs_{idx}]xfade=transition={trans}:duration={tdur:.3f}:offset={offset:.6f}[vx_{idx}];"
            )
            lines.append(f"[vx_{idx}]settb=1/60000[vcur_{idx}];")
            lines.append(f"[acur_{idx - 1}][as_{idx}]acrossfade=d={tdur:.3f}:c1=tri:c2=tri[acur_{idx}];")
            running_dur = offset + dur_i

        if shot.get("music_cue"):
            music_cues.append({"cue": shot["music_cue"], "start": shot_start})

    last_idx = len(shots) - 1
    lines.append(f"[vcur_{last_idx}]format=rgb24[vout];")
    lines.append(f"[acur_{last_idx}]anull[aout]")

    filter_script = build_dir / "stitch.filter"
    filter_script.write_text("\n".join(lines), encoding="utf-8")

    stitched_out = build_dir / "stitched.mkv"
    cmd = ["ffmpeg", "-y", "-v", "warning"]
    for sf in shot_files:
        cmd.extend(["-i", str(sf)])
    cmd.extend(
        [
            "-filter_complex_script",
            str(filter_script),
            "-map",
            "[vout]",
            "-map",
            "[aout]",
            "-c:v",
            "libx264rgb",
            "-crf",
            "0",
            "-preset",
            "ultrafast",
            "-pix_fmt",
            "rgb24",
            "-c:a",
            "pcm_s16le",
            "-ar",
            "48000",
            "-ac",
            "2",
            str(stitched_out),
        ]
    )
    run_cmd(cmd, "stitch shots")
    return stitched_out, running_dur, music_cues


def mix_music_and_encode(
    stitched_path: Path,
    total_dur: float,
    music_cues: list[dict],
    config: dict,
    repo_root: Path,
    build_dir: Path,
    output_path: Path,
) -> None:
    video_cfg = config["video"]
    audio_cfg = config["audio"]
    tracks_cfg = audio_cfg["tracks"]
    sfx_vol = float(audio_cfg.get("sfx_volume", 0.85))
    music_vol = float(audio_cfg.get("music_volume", 0.52))
    fade_in = float(audio_cfg.get("music_fade_in", 0.4))
    fade_out = float(audio_cfg.get("music_fade_out", 2.2))
    xfade_d = float(audio_cfg.get("music_crossfade", 0.6))

    output_path.parent.mkdir(parents=True, exist_ok=True)
    cmd = ["ffmpeg", "-y", "-v", "warning", "-i", str(stitched_path)]

    filter_lines: list[str] = [
        "[0:v]scale=out_color_matrix=bt709:out_range=tv,format=yuv420p[vout];",
    ]
    if not music_cues:
        filter_lines.append(f"[0:a]volume={sfx_vol:.3f},alimiter=limit=0.95[aout]")
    else:
        for i, cue_entry in enumerate(music_cues):
            cue_name = cue_entry["cue"]
            if cue_name not in tracks_cfg:
                print(f"Error: unknown music_cue '{cue_name}' in shots.")
                sys.exit(1)
            track = tracks_cfg[cue_name]
            track_path = resolve_path(repo_root, track["path"])
            if not track_path.is_file():
                print(f"Error: music track not found: {track_path}")
                sys.exit(1)

            start_t = float(cue_entry["start"])
            if i < len(music_cues) - 1:
                seg_dur = max(xfade_d + 0.1, float(music_cues[i + 1]["start"]) - start_t + xfade_d)
            else:
                seg_dur = max(0.5, total_dur - start_t)

            offset = float(track.get("offset", 0.0))
            cmd.extend(["-stream_loop", "-1"])
            if offset > 0.0:
                cmd.extend(["-ss", f"{offset:.3f}"])
            cmd.extend(["-t", f"{seg_dur:.3f}", "-i", str(track_path)])

            in_idx = i + 1
            filter_lines.append(
                f"[{in_idx}:a]atrim=duration={seg_dur:.3f},asetpts=PTS-STARTPTS,"
                f"aresample=48000,aformat=channel_layouts=stereo:sample_fmts=fltp[m_{i}];"
            )

        if len(music_cues) == 1:
            last_m = "m_0"
        else:
            filter_lines.append("[m_0]anull[mcur_0];")
            for i in range(1, len(music_cues)):
                filter_lines.append(f"[mcur_{i - 1}][m_{i}]acrossfade=d={xfade_d:.3f}:c1=tri:c2=tri[mcur_{i}];")
            last_m = f"mcur_{len(music_cues) - 1}"

        fade_out_st = max(0.0, total_dur - fade_out)
        filter_lines.append(
            f"[{last_m}]atrim=duration={total_dur:.3f},asetpts=PTS-STARTPTS,"
            f"afade=t=in:st=0:d={fade_in:.3f},afade=t=out:st={fade_out_st:.3f}:d={fade_out:.3f},"
            f"volume={music_vol:.3f}[music];"
        )
        filter_lines.append(f"[0:a]volume={sfx_vol:.3f}[sfx];")
        filter_lines.append("[sfx][music]amix=inputs=2:duration=first:dropout_transition=0:normalize=0,alimiter=limit=0.95[aout]")

    mix_script = build_dir / "mix.filter"
    mix_script.write_text("\n".join(filter_lines), encoding="utf-8")

    cmd.extend(
        [
            "-filter_complex_script",
            str(mix_script),
            "-map",
            "[vout]",
            "-map",
            "[aout]",
            "-c:v",
            "libx264",
            "-preset",
            str(video_cfg.get("preset", "slow")),
            "-crf",
            str(video_cfg.get("crf", 15)),
            "-pix_fmt",
            "yuv420p",
            "-colorspace",
            "bt709",
            "-color_primaries",
            "bt709",
            "-color_trc",
            "bt709",
            "-color_range",
            "tv",
            "-movflags",
            "+faststart",
            "-c:a",
            "aac",
            "-b:a",
            str(video_cfg.get("audio_bitrate", "192k")),
            str(output_path),
        ]
    )
    run_cmd(cmd, "mix audio and encode final MP4")


def print_status(config: dict, repo_root: Path) -> None:
    clips_dir = resolve_path(repo_root, config["assets"]["clips_dir"])
    shots = config["shots"]
    ready_count = 0
    clip_total = 0
    total_timeline = 0.0

    print("=== ESCAPETEERS v1.0.0 TRAILER CAPTURE CHECKLIST ===")
    print("OBS / Capture Settings: 1920x1080 (or 1280x720) | 60 FPS | Music Volume 0% | SFX Volume 75%")
    print(f"Clips Folder: {clips_dir}")
    print("")

    for idx, shot in enumerate(shots):
        dur = float(shot["duration"])
        trans = shot.get("transition", "cut")
        tdur = float(shot.get("transition_duration", 0.4)) if trans != "cut" else 0.0
        total_timeline += dur if idx == 0 or trans == "cut" else (dur - tdur)

        if shot.get("type") == "end_card":
            print(f"[{idx + 1:02d}] AUTO   | {dur:4.1f}s | END CARD ({shot.get('headline', '')} / {shot.get('cta', '')})")
            continue

        clip_total += 1
        clip_path = clips_dir / shot["clip"]
        exists = clip_path.is_file()
        if exists:
            ready_count += 1
        state = "READY  " if exists else "MISSING"
        crt_tag = "CRT:ON " if shot.get("crt", False) else "CRT:OFF"
        cue = f" | MUSIC:{shot['music_cue']}" if shot.get("music_cue") else ""
        print(f"[{idx + 1:02d}] {state} | {dur:4.1f}s | {crt_tag} | {shot['clip']:<24}{cue}")
        print(f"     Note: {shot.get('capture_note', '')}")

    print("")
    print(f"Clips Ready: {ready_count}/{clip_total} | Estimated Trailer Runtime: {total_timeline:.2f}s")


def preview_overlays(config: dict, repo_root: Path) -> None:
    video_cfg = config["video"]
    width = int(video_cfg["width"])
    height = int(video_cfg["height"])
    build_dir = resolve_path(repo_root, config["assets"]["build_dir"])
    overlays_dir = build_dir / "overlays"
    title_font = load_font(resolve_path(repo_root, config["assets"]["title_font"]), 66)
    subtitle_font = load_font(resolve_path(repo_root, config["assets"]["subtitle_font"]), 38)
    logo_path = resolve_path(repo_root, config["assets"]["logo"])

    for shot in config["shots"]:
        if shot.get("type") == "end_card":
            out_png = overlays_dir / f"{shot['id']}_end_card.png"
            render_end_card(
                out_png,
                width,
                height,
                logo_path,
                shot.get("headline", "v1.0.0 OUT NOW"),
                shot.get("cta", "PLAY FREE ON ITCH.IO"),
                shot.get("footer", "DESKTOP & WEB  ·  FREE & OPEN SOURCE"),
                shot.get("accent", "gold"),
                title_font,
                subtitle_font,
            )
        elif shot.get("title") or shot.get("subtitle"):
            out_png = overlays_dir / f"{shot['id']}_banner.png"
            render_banner_overlay(
                out_png,
                width,
                height,
                shot.get("title", ""),
                shot.get("subtitle", ""),
                shot.get("accent", "gold"),
                title_font,
                subtitle_font,
            )
    print(f"Rendered {len(config['shots'])} overlay assets to {overlays_dir}")


def main() -> None:
    parser = argparse.ArgumentParser(description="Build the Escapeteers v1.0.0 launch trailer.")
    parser.add_argument("--config", default="scripts/config/trailer.json", help="Path to trailer JSON config.")
    parser.add_argument("--status", action="store_true", help="Print clip capture checklist and exit.")
    parser.add_argument("--preview-overlays", action="store_true", help="Render overlay PNGs and end card only.")
    parser.add_argument("--mockup", action="store_true", help="Render storyboard mockup using placeholders for missing clips.")
    parser.add_argument(
        "--allow-placeholders",
        action="store_true",
        help="Render final output path while substituting placeholders for any missing clips.",
    )
    args = parser.parse_args()

    repo_root = Path(__file__).resolve().parent.parent
    config_path = resolve_path(repo_root, args.config)
    if not config_path.is_file():
        print(f"Error: config file not found: {config_path}")
        sys.exit(1)

    config = json.loads(config_path.read_text(encoding="utf-8"))

    if args.status:
        print_status(config, repo_root)
        return

    if args.preview_overlays:
        preview_overlays(config, repo_root)
        return

    allow_placeholders = args.mockup or args.allow_placeholders
    build_dir = resolve_path(repo_root, config["assets"]["build_dir"])
    clips_dir = resolve_path(repo_root, config["assets"]["clips_dir"])
    title_font = load_font(resolve_path(repo_root, config["assets"]["title_font"]), 66)
    subtitle_font = load_font(resolve_path(repo_root, config["assets"]["subtitle_font"]), 38)

    shots = config["shots"]
    if not shots:
        print("Error: config contains no shots.")
        sys.exit(1)

    out_key = "mockup_output" if args.mockup else "output"
    output_path = resolve_path(repo_root, config["video"][out_key])

    print(f"Step 1/3: Building {len(shots)} shot intermediates...")
    shot_files: list[Path] = []
    for idx, shot in enumerate(shots):
        shot_out = build_shot_intermediate(
            idx,
            len(shots),
            shot,
            config,
            repo_root,
            build_dir,
            clips_dir,
            title_font,
            subtitle_font,
            allow_placeholders,
        )
        shot_files.append(shot_out)

    print("Step 2/3: Stitching timeline and transitions...")
    fps = int(config["video"]["fps"])
    stitched_path, total_dur, music_cues = stitch_shots(shot_files, shots, fps, build_dir)

    print("Step 3/3: Mixing multi-track music and encoding final MP4...")
    mix_music_and_encode(stitched_path, total_dur, music_cues, config, repo_root, build_dir, output_path)
    print(f"Done: {output_path} ({total_dur:.2f}s)")


if __name__ == "__main__":
    main()
