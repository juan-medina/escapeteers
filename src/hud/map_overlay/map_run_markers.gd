# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Manages map overlay escapee markers, fallen companion tombstones, and the run summary bar.
class_name MapRunMarkers
extends RefCounted


class EscapeeMarkerEntry:
	extends RefCounted
	var room: Rect2i
	var world_center: Vector2
	var label: Label
	var remaining: int = 0

	func _init(entry_room: Rect2i, entry_center: Vector2, entry_label: Label, entry_remaining: int) -> void:
		room = entry_room
		world_center = entry_center
		label = entry_label
		remaining = entry_remaining


class TombstoneMarkerEntry:
	extends RefCounted
	var world_pos: Vector2
	var node: Node2D

	func _init(entry_pos: Vector2, entry_node: Node2D) -> void:
		world_pos = entry_pos
		node = entry_node


const TILE_SIZE: float = 16.0
const CHUNK_SIZE_TILES: int = 2
const ROOM_AUTO_COMPLETE_RATIO: float = 0.78
const TOMBSTONE_MARKER_SCENE: PackedScene = preload("res://hud/map_overlay/map_tombstone_marker.tscn")
const ESCAPEE_MARKER_SCENE: PackedScene = preload("res://hud/map_overlay/map_escapee_marker.tscn")
const ESCAPEE_LABEL_OFFSET: Vector2 = Vector2(-10.0, -16.0)

var summary_run_mode: RunMode.Id = RunMode.Id.STANDARD

var _summary_label: Label = null
var _escapee_container: Node2D = null
var _tombstone_container: Node2D = null
var _exit_marker: Polygon2D = null
var _held_key_pill: PanelContainer = null
var _held_key_icon: TextureRect = null
var _held_key_label: Label = null
var _held_key_pill_style: StyleBoxFlat = null
var _held_key_textures: Array[Texture2D] = []
var _held_keys: Array[WorldPlan.KeyColor] = []
var _hud_exit_indicator: Node2D = null
var _hud_exit_arrow: Node2D = null
var _has_exit: bool = false
var _exit_cell: Vector2i = Vector2i.ZERO
var _exit_world_pos: Vector2 = Vector2.ZERO
var _room_escapee_counts: Dictionary[Rect2i, int] = {}
var _escapee_markers_by_room: Dictionary[Rect2i, EscapeeMarkerEntry] = {}
var _escapee_label_pool: Array[Label] = []
var _next_escapee_pool_idx: int = 0
var _tombstone_entries: Array[TombstoneMarkerEntry] = []
var _summary_rescued: int = 0
var _summary_total: int = 0
var _summary_fallen: int = 0
var _summary_bosses_defeated: int = 0
var _summary_bosses_total: int = BossEncounter.WING_COUNT
var _summary_explored_pct: int = 0
var _summary_elapsed_secs: float = 0.0
var _total_floor_chunks: int = 0
var _explored_floor_chunks: Dictionary[Vector2i, bool] = {}
var _room_chunks: Dictionary[Rect2i, Array] = {}
var _room_explored_counts: Dictionary[Rect2i, int] = {}
var _completed_rooms: Dictionary[Rect2i, bool] = {}
var _chunk_to_rooms: Dictionary[Vector2i, Array] = {}


func bind_ui(summary_label: Label, escapee_container: Node2D, tombstone_container: Node2D, exit_marker: Polygon2D = null) -> void:
	_summary_label = summary_label
	_escapee_container = escapee_container
	_tombstone_container = tombstone_container
	_exit_marker = exit_marker


func bind_held_key_ui(pill: PanelContainer, key_textures: Array[Texture2D]) -> void:
	_held_key_pill = pill
	_held_key_icon = pill.get_node("HBox/Icon") as TextureRect
	_held_key_label = pill.get_node("HBox/Label") as Label
	_held_key_textures = key_textures
	_held_key_pill_style = (_held_key_pill.get_theme_stylebox(&"panel") as StyleBoxFlat).duplicate() as StyleBoxFlat
	_held_key_pill.add_theme_stylebox_override(&"panel", _held_key_pill_style)
	_refresh_held_key_pill()


func set_hud_exit_indicator(indicator: Node2D, arrow: Node2D) -> void:
	_hud_exit_indicator = indicator
	_hud_exit_arrow = arrow


func reset() -> void:
	if _exit_marker != null:
		_exit_marker.visible = false
	_has_exit = false
	if _hud_exit_indicator != null:
		_hud_exit_indicator.visible = false
	_room_escapee_counts.clear()
	_escapee_markers_by_room.clear()
	_next_escapee_pool_idx = 0
	for label: Label in _escapee_label_pool:
		label.visible = false
	_tombstone_entries.clear()
	for child: Node in _tombstone_container.get_children():
		child.queue_free()
	_summary_rescued = 0
	_summary_total = 0
	_summary_fallen = 0
	_summary_bosses_defeated = 0
	_summary_bosses_total = BossEncounter.WING_COUNT
	_summary_explored_pct = 0
	_summary_elapsed_secs = 0.0
	_held_keys.clear()
	_refresh_held_key_pill()
	_total_floor_chunks = 0
	_explored_floor_chunks.clear()
	_room_chunks.clear()
	_room_explored_counts.clear()
	_completed_rooms.clear()
	_chunk_to_rooms.clear()
	_update_summary_label()


func setup_exploration(plan: WorldPlan, floor_chunks: Dictionary[Vector2i, PackedVector2Array]) -> void:
	_total_floor_chunks = floor_chunks.size()
	_explored_floor_chunks.clear()
	_room_chunks.clear()
	_room_explored_counts.clear()
	_completed_rooms.clear()
	_chunk_to_rooms.clear()
	_summary_explored_pct = 0

	var all_rooms: Array[Rect2i] = []
	if plan.hero_room.size != Vector2i.ZERO:
		all_rooms.append(plan.hero_room)
	all_rooms.append_array(plan.rooms)

	for room: Rect2i in all_rooms:
		var min_cx: int = floori(float(room.position.x) / float(CHUNK_SIZE_TILES))
		var max_cx: int = floori(float(room.end.x - 1) / float(CHUNK_SIZE_TILES))
		var min_cy: int = floori(float(room.position.y) / float(CHUNK_SIZE_TILES))
		var max_cy: int = floori(float(room.end.y - 1) / float(CHUNK_SIZE_TILES))
		var chunks: Array[Vector2i] = []
		for cy: int in range(min_cy, max_cy + 1):
			for cx: int in range(min_cx, max_cx + 1):
				var coord: Vector2i = Vector2i(cx, cy)
				if floor_chunks.has(coord):
					chunks.append(coord)
		if chunks.is_empty():
			continue
		_room_chunks[room] = chunks
		_room_explored_counts[room] = 0
		for coord: Vector2i in chunks:
			if not _chunk_to_rooms.has(coord):
				_chunk_to_rooms[coord] = []
			var room_list: Array = _chunk_to_rooms[coord]
			room_list.append(room)

	if plan.escape_exit_room.size != Vector2i.ZERO and _exit_marker != null:
		_has_exit = true
		_exit_cell = plan.escape_exit_cell
		_exit_world_pos = (Vector2(plan.escape_exit_cell) + Vector2(0.5, 0.5)) * TILE_SIZE
		_exit_marker.position = _exit_world_pos
		_exit_marker.scale = Vector2.ONE

	_update_summary_label()


func record_explored_chunk(coord: Vector2i, floor_chunks: Dictionary[Vector2i, PackedVector2Array]) -> Array[Vector2i]:
	var auto_completed: Array[Vector2i] = []
	if not floor_chunks.has(coord) or _explored_floor_chunks.has(coord):
		return auto_completed

	_explored_floor_chunks[coord] = true
	if _chunk_to_rooms.has(coord):
		var rooms_for_chunk: Array = _chunk_to_rooms[coord]
		for room_var: Variant in rooms_for_chunk:
			if room_var is Rect2i:
				var room: Rect2i = room_var
				var next_count: int = _room_explored_counts.get(room, 0) + 1
				_room_explored_counts[room] = next_count
				if not _completed_rooms.has(room):
					var room_chunk_arr: Array = _room_chunks[room]
					if not room_chunk_arr.is_empty() and float(next_count) / float(room_chunk_arr.size()) >= ROOM_AUTO_COMPLETE_RATIO:
						_completed_rooms[room] = true
						for c_var: Variant in room_chunk_arr:
							if c_var is Vector2i:
								var rc: Vector2i = c_var
								if not _explored_floor_chunks.has(rc):
									_explored_floor_chunks[rc] = true
									auto_completed.append(rc)

	_summary_explored_pct = get_explored_percent()
	_update_summary_label()
	return auto_completed


func complete_room(room: Rect2i) -> Array[Vector2i]:
	var completed: Array[Vector2i] = []
	if not _room_chunks.has(room) or _completed_rooms.has(room):
		return completed
	_completed_rooms[room] = true
	var room_chunk_arr: Array = _room_chunks[room]
	_room_explored_counts[room] = room_chunk_arr.size()
	for c_var: Variant in room_chunk_arr:
		if c_var is Vector2i:
			var rc: Vector2i = c_var
			if not _explored_floor_chunks.has(rc):
				_explored_floor_chunks[rc] = true
				completed.append(rc)
	_summary_explored_pct = get_explored_percent()
	_update_summary_label()
	return completed


func sync_explored_chunks(explored_chunks: Dictionary[Vector2i, bool], floor_chunks: Dictionary[Vector2i, PackedVector2Array]) -> void:
	for coord: Vector2i in explored_chunks:
		if floor_chunks.has(coord):
			_explored_floor_chunks[coord] = true
	_summary_explored_pct = get_explored_percent()
	_update_summary_label()


func get_explored_percent() -> int:
	if _total_floor_chunks <= 0 or _explored_floor_chunks.is_empty():
		return 0
	if _explored_floor_chunks.size() >= _total_floor_chunks:
		return 100
	return clampi(roundi((float(_explored_floor_chunks.size()) / float(_total_floor_chunks)) * 100.0), 1, 99)


func set_run_counts(
	rescued: int,
	total: int,
	fallen: int,
	bosses_defeated: int = 0,
	bosses_total: int = BossEncounter.WING_COUNT,
) -> void:
	_summary_rescued = rescued
	_summary_total = total
	_summary_fallen = fallen
	_summary_bosses_defeated = bosses_defeated
	_summary_bosses_total = bosses_total
	_update_summary_label()


func set_key_state(color: WorldPlan.KeyColor, collected: bool, used: bool) -> void:
	if collected and not used:
		if not _held_keys.has(color):
			_held_keys.append(color)
	else:
		_held_keys.erase(color)
	_refresh_held_key_pill()


func clear_held_key(color: WorldPlan.KeyColor) -> void:
	_held_keys.erase(color)
	_refresh_held_key_pill()


func _refresh_held_key_pill() -> void:
	if _held_key_pill == null:
		return
	var active_key: WorldPlan.KeyColor = _held_keys[0] if not _held_keys.is_empty() else WorldPlan.KeyColor.NONE
	if active_key == WorldPlan.KeyColor.NONE:
		_held_key_pill.visible = false
		return
	var idx: int = int(active_key)
	if idx >= 0 and idx < _held_key_textures.size():
		_held_key_icon.texture = _held_key_textures[idx]
	var display_color: Color = KeyPickup.get_display_color(active_key)
	_held_key_label.text = &"%s Key" % KeyPickup.get_color_name(active_key)
	_held_key_label.add_theme_color_override(&"font_color", display_color)
	_held_key_pill_style.border_color = display_color
	_held_key_pill.visible = true


func set_run_time(elapsed_seconds: float) -> void:
	_summary_elapsed_secs = elapsed_seconds
	_update_summary_label()


func on_room_discovered(room: Rect2i, world_center: Vector2) -> void:
	var unrescued: int = _room_escapee_counts.get(room, 0)
	if unrescued > 0:
		_ensure_escapee_marker(room, world_center, unrescued)


func set_room_escapee_counts(counts: Dictionary[Rect2i, int], discovered_labels: Array[MapOverlay.RoomLabelEntry]) -> void:
	_room_escapee_counts = counts.duplicate()
	for entry: MapOverlay.RoomLabelEntry in discovered_labels:
		var remaining: int = _room_escapee_counts.get(entry.room, 0)
		if remaining > 0 or _escapee_markers_by_room.has(entry.room):
			_ensure_escapee_marker(entry.room, entry.world_center, remaining)


func set_room_unrescued_escapees(room: Rect2i, remaining: int, is_discovered: bool) -> void:
	var clamped: int = maxi(0, remaining)
	_room_escapee_counts[room] = clamped
	if _escapee_markers_by_room.has(room):
		var marker: EscapeeMarkerEntry = _escapee_markers_by_room[room]
		marker.remaining = clamped
		marker.label.text = _format_escapee_marker(clamped)
		if clamped <= 0:
			marker.label.visible = false
	elif clamped > 0 and is_discovered:
		var world_center: Vector2 = (Vector2(room.position) + Vector2(room.size) * 0.5) * TILE_SIZE
		_ensure_escapee_marker(room, world_center, clamped)


func add_tombstone_marker(world_pos: Vector2, class_color: Color) -> void:
	var marker: Node2D = TOMBSTONE_MARKER_SCENE.instantiate() as Node2D
	var accent: Polygon2D = marker.get_node("Accent") as Polygon2D
	accent.color = class_color
	marker.visible = false
	_tombstone_container.add_child(marker)
	_tombstone_entries.append(TombstoneMarkerEntry.new(world_pos, marker))


func update_positions(viewport_center: Vector2, cam_scaled: Vector2, map_scale: float, vp_size: Vector2) -> void:
	for esc_entry: EscapeeMarkerEntry in _escapee_markers_by_room.values():
		if esc_entry.remaining <= 0:
			esc_entry.label.visible = false
			continue
		var esc_pos: Vector2 = viewport_center + (esc_entry.world_center * map_scale).round() - cam_scaled + ESCAPEE_LABEL_OFFSET
		var esc_on_vp: bool = esc_pos.x >= -24.0 and esc_pos.x <= vp_size.x and esc_pos.y >= -16.0 and esc_pos.y <= vp_size.y
		esc_entry.label.visible = esc_on_vp
		if esc_on_vp:
			esc_entry.label.position = esc_pos

	for tomb_entry: TombstoneMarkerEntry in _tombstone_entries:
		var tomb_pos: Vector2 = viewport_center + (tomb_entry.world_pos * map_scale).round() - cam_scaled
		var tomb_on_vp: bool = tomb_pos.x >= -12.0 and tomb_pos.x <= vp_size.x + 12.0 and tomb_pos.y >= -12.0 and tomb_pos.y <= vp_size.y + 12.0
		tomb_entry.node.visible = tomb_on_vp
		if tomb_on_vp:
			tomb_entry.node.position = tomb_pos


func _ensure_escapee_marker(room: Rect2i, world_center: Vector2, remaining: int) -> void:
	if _escapee_markers_by_room.has(room):
		var existing: EscapeeMarkerEntry = _escapee_markers_by_room[room]
		existing.remaining = remaining
		existing.label.text = _format_escapee_marker(remaining)
		if remaining <= 0:
			existing.label.visible = false
		return

	if remaining <= 0:
		return

	var marker_label: Label
	if _next_escapee_pool_idx < _escapee_label_pool.size():
		marker_label = _escapee_label_pool[_next_escapee_pool_idx]
	else:
		marker_label = ESCAPEE_MARKER_SCENE.instantiate() as Label
		_escapee_label_pool.append(marker_label)
		_escapee_container.add_child(marker_label)
	_next_escapee_pool_idx += 1

	marker_label.visible = false
	marker_label.text = _format_escapee_marker(remaining)
	_escapee_markers_by_room[room] = EscapeeMarkerEntry.new(room, world_center, marker_label, remaining)


func update_exit_state(
	revealed_chunks: Dictionary[Vector2i, bool],
	chunk_size_tiles: int,
	pulse: float,
	update_visibility: bool,
) -> void:
	if _exit_marker == null:
		return
	if update_visibility:
		var exit_chunk: Vector2i = Vector2i(
			floori(float(_exit_cell.x) / float(chunk_size_tiles)), floori(float(_exit_cell.y) / float(chunk_size_tiles))
		)
		_exit_marker.visible = _has_exit and revealed_chunks.has(exit_chunk)
	if _exit_marker.visible:
		_exit_marker.scale = Vector2.ONE * lerpf(0.92, 1.18, pulse)


static func update_hud_indicator(
	is_active: bool,
	world_pos: Vector2,
	indicator: Node2D,
	arrow: Node2D,
	target: Hero,
	map_visible: bool,
	vp_size: Vector2,
	on_screen_rect: Rect2,
	min_bound: Vector2,
	max_bound: Vector2,
) -> void:
	if map_visible or not is_active or not is_instance_valid(target):
		indicator.visible = false
		return
	var screen_pos: Vector2 = (vp_size * 0.5) + (world_pos - target.global_position)
	if on_screen_rect.has_point(screen_pos):
		indicator.visible = false
		return
	var clamped_pos: Vector2 = screen_pos.clamp(min_bound, max_bound)
	indicator.position = clamped_pos.round()
	indicator.visible = true
	arrow.rotation = (screen_pos - clamped_pos).angle()


func update_hud_exit_indicator(
	target: Hero,
	map_visible: bool,
	vp_size: Vector2,
	on_screen_rect: Rect2,
	min_bound: Vector2,
	max_bound: Vector2,
	pulse: float,
) -> void:
	if _hud_exit_indicator == null or _hud_exit_arrow == null or _exit_marker == null:
		return
	update_hud_indicator(
		_exit_marker.visible,
		_exit_world_pos,
		_hud_exit_indicator,
		_hud_exit_arrow,
		target,
		map_visible,
		vp_size,
		on_screen_rect,
		min_bound,
		max_bound
	)
	_hud_exit_indicator.scale = (Vector2.ONE * lerpf(1.0, 1.15, pulse)) if _hud_exit_indicator.visible else Vector2.ONE


static func _format_escapee_marker(remaining: int) -> String:
	return "?" if remaining <= 1 else ("?x%d" % remaining)


static func is_active_event_room(plan: WorldPlan, room: Rect2i) -> bool:
	var active: bool = false
	if plan != null and plan.is_event_room(room):
		match plan.room_event_types.get(room, WorldPlan.RoomEventType.NONE):
			WorldPlan.RoomEventType.CLOSING_SPIKES:
				var hazard: ClosingSpikeHazard = plan.closing_spike_hazards.get(room, null)
				active = hazard != null and not hazard.is_cleared
			WorldPlan.RoomEventType.WAVE_AMBUSH:
				var ambush: WaveAmbush = plan.wave_ambushes.get(room, null)
				active = ambush != null and not ambush.is_cleared
			WorldPlan.RoomEventType.CURSED_OBELISKS:
				var enc: ObeliskEncounter = plan.obelisk_encounters.get(room, null)
				active = enc != null and not enc.is_cleared
			WorldPlan.RoomEventType.RUNE_PLATES:
				var rune_enc: RunePlateEncounter = plan.rune_encounters.get(room, null)
				active = rune_enc != null and not rune_enc.is_cleared
			WorldPlan.RoomEventType.BOSS_LAIR:
				var boss_enc: BossEncounter = plan.boss_encounters.get(room, null)
				active = boss_enc != null and not boss_enc.is_cleared
	return active


static func format_room_label(depth: int, active_event: bool, is_boss: bool, is_exit: bool = false) -> String:
	if depth <= 0:
		return "Start"
	if is_exit:
		return "EXIT"
	if is_boss and active_event:
		return "BOSS Lv.%d" % depth
	if active_event:
		return "! Lv.%d" % depth
	return "Lv.%d" % depth


func _update_summary_label() -> void:
	var tier: RunScore.SpeedTier = RunScore.get_speed_tier(_summary_elapsed_secs, summary_run_mode)
	var tier_suffix: String = ""
	if tier != RunScore.SpeedTier.NONE:
		var tier_name: String = RunScore.get_speed_tier_name(tier)
		var cutoff: String = RunStats.format_duration(RunScore.get_speed_tier_cutoff(tier, summary_run_mode))
		tier_suffix = " [%s < %s]" % [tier_name, cutoff]
	_summary_label.text = (
		&"Escapees: %d/%d | Fallen: %d | Bosses: %d/%d | Explored: %d%% | %s%s"
		% [
			_summary_rescued,
			_summary_total,
			_summary_fallen,
			_summary_bosses_defeated,
			_summary_bosses_total,
			_summary_explored_pct,
			RunStats.format_duration(_summary_elapsed_secs),
			tier_suffix,
		]
	)
