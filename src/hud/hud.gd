# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name Hud
extends CanvasLayer

const FILL_SPEED: float = 60.0
const BOSS_HP_CHASE_RATE: float = 8.0
const BOSS_HP_MIN_SPEED_RATIO: float = 0.08
const HINT_AUTO_DISMISS_DELAY: float = 8.0
const HINT_FADE_DURATION: float = 0.8
const ROOM_TOAST_FADE_IN: float = 0.18
const ROOM_TOAST_HOLD: float = 2.0
const ROOM_TOAST_FADE_OUT: float = 0.45
const EVENT_BANNER_FADE_IN: float = 0.14
const EVENT_BANNER_FLASH_STEP: float = 0.12
const EVENT_BANNER_HOLD: float = 1.6
const EVENT_BANNER_FADE_OUT: float = 0.4
const KEY_FLASH_MODULATE: Color = Color(1.45, 1.45, 1.45, 1.0)
const BOSS_FLASH_MODULATE: Color = Color(1.65, 1.25, 0.55, 1.0)
const BOSS_PILL_DEFAULT_BORDER_COLOR: Color = Color(0.2, 0.22, 0.3, 0.6)
const BOSS_ICON_COLOR: Color = Color(1.0, 0.48, 0.42, 1.0)
const BOSS_COUNT_TEXT_COLOR: Color = Color(1.0, 0.84, 0.82, 1.0)
const BOSS_ALL_CLEARED_COLOR: Color = Color(1.0, 0.86, 0.36, 1.0)
const BOSS_ALL_CLEARED_BORDER_COLOR: Color = Color(1.0, 0.86, 0.36, 0.85)
const RESCUE_FLASH_MODULATE: Color = Color(0.55, 1.60, 0.85, 1.0)
const FALLEN_FLASH_MODULATE: Color = Color(1.70, 0.45, 0.45, 1.0)
const PILL_POP_SCALE: Vector2 = Vector2(1.30, 1.30)
const PILL_POP_SCALE_DURATION: float = 0.36
const PILL_FLASH_HOLD: float = 0.28
const PILL_FLASH_FADE: float = 0.65

@export var blue_key_texture: Texture2D
@export var green_key_texture: Texture2D
@export var yellow_key_texture: Texture2D
@export var red_key_texture: Texture2D

var _current_level: int = 1
var _target_xp: float = 0.0
var _display_xp: float = 0.0
var _display_max_xp: float = 50.0
var _movement_hint_dismissed: bool = false
var _toast_tweens: Array[Tween] = [null, null, null]
var _toast_order: Array[int] = []
var _event_banner_tween: Tween = null
var _event_banner_style: StyleBoxFlat = null
var _rescue_pop_tween: Tween = null
var _fallen_pop_tween: Tween = null
var _last_haste_secs: int = -1
var _last_fury_secs: int = -1
var _boss_bar_style: StyleBoxFlat = null
var _boss_target_hp: float = 0.0
var _boss_display_hp: float = 0.0
var _boss_display_max_hp: float = 1.0
var _boss_base_title: String = ""
var _key_pill_style: StyleBoxFlat = null
var _key_pop_tween: Tween = null
var _held_keys: Array[WorldPlan.KeyColor] = []
var _boss_pill_style: StyleBoxFlat = null
var _boss_pop_tween: Tween = null
var _run_mode: RunMode.Id = RunMode.Id.STANDARD

@onready var _damage_meter: DamageMeter = $DamageMeter
@onready var _squad_grid: SquadGrid = $SquadGrid
@onready var _map_overlay: MapOverlay = $MapOverlay
@onready var _level_badge: Label = $Margin/HBox/LevelBadge
@onready var _xp_bar: ProgressBar = $Margin/HBox/XPBar
@onready var _xp_text: Label = $Margin/HBox/XPText
@onready var _heal_badge: HBoxContainer = $Margin/HBox/BuffBar/HealBadge
@onready var _haste_badge: HBoxContainer = $Margin/HBox/BuffBar/HasteBadge
@onready var _haste_label: Label = $Margin/HBox/BuffBar/HasteBadge/TimerLabel
@onready var _fury_badge: HBoxContainer = $Margin/HBox/BuffBar/FuryBadge
@onready var _fury_label: Label = $Margin/HBox/BuffBar/FuryBadge/TimerLabel
@onready var _xp_badge: HBoxContainer = $Margin/HBox/BuffBar/XpBadge
@onready var _key_pill: PanelContainer = $BottomLeftStack/KeyPill
@onready var _key_icon: TextureRect = $BottomLeftStack/KeyPill/HBox/Icon
@onready var _key_label: Label = $BottomLeftStack/KeyPill/HBox/Label
@onready var _map_hint: Label = $BottomLeftStack/MapHint
@onready var _movement_hint: Label = $MovementHint
@onready var _boss_pill: PanelContainer = $BottomRightStack/BossPill
@onready var _boss_icon: TextureRect = $BottomRightStack/BossPill/HBox/Icon
@onready var _boss_count_label: Label = $BottomRightStack/BossPill/HBox/Label
@onready var _rescue_box: HBoxContainer = $BottomRightStack/EscapeePill/HBox/RescueBox
@onready var _rescue_label: Label = $BottomRightStack/EscapeePill/HBox/RescueBox/Label
@onready var _escapee_divider: ColorRect = $BottomRightStack/EscapeePill/HBox/Divider
@onready var _fallen_box: HBoxContainer = $BottomRightStack/EscapeePill/HBox/FallenBox
@onready var _fallen_label: Label = $BottomRightStack/EscapeePill/HBox/FallenBox/Label
@onready var _time_label: Label = $BottomRightStack/EscapeePill/HBox/TimeBox/TimeLabel
@onready var _tier_label: Label = $BottomRightStack/EscapeePill/HBox/TimeBox/TierLabel
@onready var _notification_stack: VBoxContainer = $NotificationStack
@onready var _event_banner: PanelContainer = $NotificationStack/EventBanner
@onready var _event_tag_label: Label = $NotificationStack/EventBanner/VBox/TagLabel
@onready var _event_title_label: Label = $NotificationStack/EventBanner/VBox/TitleLabel
@onready var _event_subtitle_label: Label = $NotificationStack/EventBanner/VBox/SubtitleLabel
@onready var _toast_slots: Array[PanelContainer] = [
	$NotificationStack/Toast0,
	$NotificationStack/Toast1,
	$NotificationStack/Toast2,
]
@onready var _toast_labels: Array[Label] = [
	$NotificationStack/Toast0/Label,
	$NotificationStack/Toast1/Label,
	$NotificationStack/Toast2/Label,
]
@onready var _door_edge_indicators: Array[Node2D] = [
	$EdgeIndicators/BlueDoorIndicator,
	$EdgeIndicators/GreenDoorIndicator,
	$EdgeIndicators/YellowDoorIndicator,
	$EdgeIndicators/RedDoorIndicator,
]
@onready var _door_edge_arrows: Array[Node2D] = [
	$EdgeIndicators/BlueDoorIndicator/Arrow,
	$EdgeIndicators/GreenDoorIndicator/Arrow,
	$EdgeIndicators/YellowDoorIndicator/Arrow,
	$EdgeIndicators/RedDoorIndicator/Arrow,
]
@onready var _key_edge_indicators: Array[Node2D] = [
	$EdgeIndicators/BlueKeyIndicator,
	$EdgeIndicators/GreenKeyIndicator,
	$EdgeIndicators/YellowKeyIndicator,
	$EdgeIndicators/RedKeyIndicator,
]
@onready var _key_edge_arrows: Array[Node2D] = [
	$EdgeIndicators/BlueKeyIndicator/Arrow,
	$EdgeIndicators/GreenKeyIndicator/Arrow,
	$EdgeIndicators/YellowKeyIndicator/Arrow,
	$EdgeIndicators/RedKeyIndicator/Arrow,
]
@onready var _exit_edge_indicator: Node2D = $EdgeIndicators/ExitIndicator
@onready var _exit_edge_arrow: Node2D = $EdgeIndicators/ExitIndicator/Arrow
@onready var _boss_bar: PanelContainer = $BossBar
@onready var _boss_name_label: Label = $BossBar/VBox/HeaderRow/BossNameLabel
@onready var _boss_hp_label: Label = $BossBar/VBox/HeaderRow/BossHpLabel
@onready var _boss_hp_bar: ProgressBar = $BossBar/VBox/BossHpBar


func _ready() -> void:
	set_process(false)
	_event_banner_style = (_event_banner.get_theme_stylebox(&"panel") as StyleBoxFlat).duplicate() as StyleBoxFlat
	_event_banner.add_theme_stylebox_override(&"panel", _event_banner_style)
	_boss_bar_style = (_boss_bar.get_theme_stylebox(&"panel") as StyleBoxFlat).duplicate() as StyleBoxFlat
	_boss_bar.add_theme_stylebox_override(&"panel", _boss_bar_style)
	_key_pill_style = (_key_pill.get_theme_stylebox(&"panel") as StyleBoxFlat).duplicate() as StyleBoxFlat
	_key_pill.add_theme_stylebox_override(&"panel", _key_pill_style)
	_boss_pill_style = (_boss_pill.get_theme_stylebox(&"panel") as StyleBoxFlat).duplicate() as StyleBoxFlat
	_boss_pill.add_theme_stylebox_override(&"panel", _boss_pill_style)
	_map_overlay.set_hud_edge_indicators(_door_edge_indicators, _door_edge_arrows, _key_edge_indicators, _key_edge_arrows)
	_map_overlay.set_hud_exit_indicator(_exit_edge_indicator, _exit_edge_arrow)
	InputManager.input_mode_changed.connect(_on_input_mode_changed)
	_update_map_prompt(InputManager.current_mode)
	var hint_timer: SceneTreeTimer = get_tree().create_timer(HINT_AUTO_DISMISS_DELAY)
	hint_timer.timeout.connect(dismiss_movement_hint)


func _process(delta: float) -> void:
	var xp_busy: bool = _step_xp_bar(delta)
	var boss_busy: bool = _step_boss_bar(delta)
	if not xp_busy and not boss_busy:
		set_process(false)


func _step_xp_bar(delta: float) -> bool:
	if _display_xp == _target_xp and _xp_bar.max_value == _display_max_xp:
		return false

	if _xp_bar.max_value != _display_max_xp:
		_xp_bar.max_value = _display_max_xp

	var diff: float = _target_xp - _display_xp
	var busy: bool = true
	if absf(diff) < 0.2:
		_display_xp = _target_xp
		busy = false
	else:
		var step: float = maxf(FILL_SPEED * delta, absf(diff) * 8.0 * delta)
		if diff > 0.0:
			_display_xp = minf(_target_xp, _display_xp + step)
		else:
			_display_xp = maxf(_target_xp, _display_xp - step)

	_xp_bar.value = _display_xp
	_xp_text.text = &"%d / %d" % [int(_display_xp), int(_display_max_xp)]
	return busy


func _step_boss_bar(delta: float) -> bool:
	if not _boss_bar.visible:
		return false
	if _boss_hp_bar.max_value != _boss_display_max_hp:
		_boss_hp_bar.max_value = _boss_display_max_hp

	var diff: float = _boss_target_hp - _boss_display_hp
	var snap_eps: float = maxf(0.5, _boss_display_max_hp * 0.0005)
	if absf(diff) <= snap_eps:
		if _boss_display_hp != _boss_target_hp:
			_boss_display_hp = _boss_target_hp
			_boss_hp_bar.value = _boss_display_hp
			_boss_hp_label.text = &"%d / %d" % [ceili(_boss_display_hp), roundi(_boss_display_max_hp)]
		return false

	var step: float = maxf(_boss_display_max_hp * BOSS_HP_MIN_SPEED_RATIO * delta, absf(diff) * BOSS_HP_CHASE_RATE * delta)
	if diff > 0.0:
		_boss_display_hp = minf(_boss_target_hp, _boss_display_hp + step)
	else:
		_boss_display_hp = maxf(_boss_target_hp, _boss_display_hp - step)

	_boss_hp_bar.value = _boss_display_hp
	_boss_hp_label.text = &"%d / %d" % [ceili(_boss_display_hp), roundi(_boss_display_max_hp)]
	return true


func update_xp(current_xp: float, xp_required: float, squad_level: int) -> void:
	_level_badge.text = &"Lv. %d" % squad_level
	_map_overlay.set_squad_level(squad_level)

	if squad_level > _current_level:
		_current_level = squad_level
		_display_xp = 0.0
		_display_max_xp = xp_required
		_target_xp = current_xp
		_xp_bar.max_value = _display_max_xp
		_xp_bar.value = 0.0
	else:
		_target_xp = current_xp
		_display_max_xp = xp_required

	set_process(true)


func update_squad(squad: Array[Hero]) -> void:
	_damage_meter.update_squad(squad)
	_squad_grid.update_squad(squad)


func record_damage(class_id: StringName, amount: float) -> void:
	_damage_meter.record_damage(class_id, amount)


func setup_map(plan: WorldPlan, target: Hero) -> void:
	_reset_keys()
	update_potion_buffs(0.0, 0.0)
	_map_overlay.setup(plan, target)


func setup_run_tracker(
	total_escapees: int,
	room_escapees: Dictionary[Rect2i, int],
	total_bosses: int = BossEncounter.WING_COUNT,
	run_mode: RunMode.Id = RunMode.Id.STANDARD,
) -> void:
	_run_mode = run_mode
	_map_overlay.set_room_escapee_counts(room_escapees)
	update_run_progress(0, total_escapees, 0, 0, total_bosses)


func update_run_progress(
	rescued: int,
	total_escapees: int,
	fallen: int,
	bosses_defeated: int,
	total_bosses: int,
	pop_rescue: bool = false,
	pop_fallen: bool = false,
	pop_boss: bool = false,
) -> void:
	_rescue_label.text = &"%d/%d" % [rescued, total_escapees]
	var show_fallen: bool = fallen > 0
	_escapee_divider.visible = show_fallen
	_fallen_box.visible = show_fallen
	_fallen_label.text = &"%d" % fallen
	_map_overlay.set_run_counts(rescued, total_escapees, fallen, bosses_defeated, total_bosses)

	if pop_rescue:
		_rescue_pop_tween = _play_pill_pop(_rescue_pop_tween, _rescue_box, RESCUE_FLASH_MODULATE)
	if pop_fallen and show_fallen:
		_fallen_pop_tween = _play_pill_pop(_fallen_pop_tween, _fallen_box, FALLEN_FLASH_MODULATE)

	_update_boss_progress(bosses_defeated, total_bosses, pop_boss)


func _update_boss_progress(defeated: int, total: int, pop: bool) -> void:
	_boss_pill.visible = total > 0
	_boss_count_label.text = &"%d/%d" % [defeated, total]
	var all_cleared: bool = total > 0 and defeated >= total
	_boss_icon.modulate = BOSS_ALL_CLEARED_COLOR if all_cleared else BOSS_ICON_COLOR
	_boss_count_label.add_theme_color_override(&"font_color", BOSS_ALL_CLEARED_COLOR if all_cleared else BOSS_COUNT_TEXT_COLOR)
	_boss_pill_style.border_color = BOSS_ALL_CLEARED_BORDER_COLOR if all_cleared else BOSS_PILL_DEFAULT_BORDER_COLOR

	if pop and total > 0:
		_boss_pop_tween = _play_pill_pop(_boss_pop_tween, _boss_pill, BOSS_FLASH_MODULATE)


func update_run_time(elapsed_seconds: float) -> void:
	_time_label.text = RunStats.format_duration(elapsed_seconds)
	var tier: RunScore.SpeedTier = RunScore.get_speed_tier(elapsed_seconds, _run_mode)
	if tier == RunScore.SpeedTier.NONE:
		_tier_label.visible = false
	else:
		_tier_label.visible = true
		_tier_label.text = RunScore.get_speed_tier_name(tier).to_upper()
		var tier_col: Color = RunScore.get_speed_tier_color(tier)
		tier_col.a = 0.85
		_tier_label.add_theme_color_override(&"font_color", tier_col)
	_map_overlay.set_run_time(elapsed_seconds)


func set_room_unrescued_escapees(room: Rect2i, remaining: int) -> void:
	_map_overlay.set_room_unrescued_escapees(room, remaining)


func add_fallen_marker(world_pos: Vector2, class_color: Color) -> void:
	_map_overlay.add_tombstone_marker(world_pos, class_color)


func finalize_run_stats(stats: RunStats, squad: Array[Hero], class_levels: Dictionary[StringName, int]) -> void:
	stats.record_room_discovered(_map_overlay.get_discovered_room_count())
	stats.record_exploration(_map_overlay.get_explored_percent())
	stats.finalize_snapshot(squad, class_levels, _damage_meter.get_run_class_damages(), _damage_meter.get_run_combat_duration())


func _play_pill_pop(
	active_tween: Tween,
	box: Control,
	flash_modulate: Color,
) -> Tween:
	if active_tween != null and active_tween.is_valid():
		active_tween.kill()
	var ref_size: Vector2 = box.size if box.size != Vector2.ZERO else box.get_combined_minimum_size()
	box.pivot_offset = ref_size * 0.5
	box.scale = PILL_POP_SCALE
	box.modulate = flash_modulate
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(box, ^"scale", Vector2.ONE, PILL_POP_SCALE_DURATION).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(box, ^"modulate", Color.WHITE, PILL_FLASH_FADE).set_delay(PILL_FLASH_HOLD)
	return tween


func update_potion_buffs(haste_remaining: float, fury_remaining: float, heal_active: bool = false, xp_active: bool = false) -> void:
	_heal_badge.visible = heal_active
	_xp_badge.visible = xp_active
	var haste_secs: int = ceili(haste_remaining) if haste_remaining > 0.0 else 0
	if haste_secs != _last_haste_secs:
		_last_haste_secs = haste_secs
		_haste_badge.visible = haste_secs > 0
		if haste_secs > 0:
			_haste_label.text = &"%ds" % haste_secs

	var fury_secs: int = ceili(fury_remaining) if fury_remaining > 0.0 else 0
	if fury_secs != _last_fury_secs:
		_last_fury_secs = fury_secs
		_fury_badge.visible = fury_secs > 0
		if fury_secs > 0:
			_fury_label.text = &"%ds" % fury_secs


func set_key_state(color: WorldPlan.KeyColor, collected: bool, used: bool) -> void:
	if collected and not used:
		if not _held_keys.has(color):
			_held_keys.append(color)
		_refresh_held_key_display(true)
	else:
		_held_keys.erase(color)
		_refresh_held_key_display(false)
	_map_overlay.set_key_state(color, collected, used)


func notify_door_unlocked(gate: SectorGatePlanner.SectorGate, all_color_doors_unlocked: bool) -> void:
	if all_color_doors_unlocked:
		_held_keys.erase(gate.color)
		_refresh_held_key_display(false)
	_map_overlay.notify_door_unlocked(gate)


func notify_shortcut_opened(shortcut: ShortcutTunnelPlanner.LocalShortcut) -> void:
	_map_overlay.notify_shortcut_opened(shortcut)
	show_event_toast(&"Shortcut Opened!", Color(0.95, 0.90, 0.45, 1.0))


func show_event_toast(title: String, color: Color) -> void:
	_show_toast(title, color)


func set_boss_bar(
	active: bool,
	boss_name: String = "",
	boss_role: String = "",
	current_hp: float = 0.0,
	max_hp: float = 1.0,
	accent_color: Color = Color.WHITE,
	boss_level: int = 0,
	enrage_stacks: int = 0,
) -> void:
	if not active:
		_boss_bar.visible = false
		_boss_target_hp = 0.0
		_boss_display_hp = 0.0
		_boss_base_title = ""
		return

	if enrage_stacks > 0 and _boss_bar.visible:
		var tag: String = "[ENRAGED]" if enrage_stacks == 1 else "[ENRAGED x%d]" % enrage_stacks
		var color: Color = Boss.HIGH_ENRAGED_COLOR if enrage_stacks >= 3 else Boss.ENRAGED_COLOR
		_boss_name_label.text = "%s %s" % [_boss_base_title, tag]
		_boss_name_label.add_theme_color_override(&"font_color", color)
		_boss_bar_style.border_color = color
		return

	var safe_max: float = maxf(1.0, max_hp)
	var clamped_hp: float = clampf(current_hp, 0.0, safe_max)
	_boss_display_max_hp = safe_max
	_boss_target_hp = clamped_hp

	if not boss_name.is_empty():
		var title: String = "%s Lv.%d" % [boss_name, boss_level] if boss_level > 0 else boss_name
		_boss_base_title = "%s - %s" % [title, boss_role] if not boss_role.is_empty() else title
		_boss_name_label.text = _boss_base_title
		_boss_name_label.add_theme_color_override(&"font_color", accent_color)
		_boss_bar_style.border_color = accent_color
		_boss_bar.visible = true
		_boss_display_hp = clamped_hp
		_boss_hp_bar.max_value = safe_max
		_boss_hp_bar.value = clamped_hp
		_boss_hp_label.text = &"%d / %d" % [ceili(clamped_hp), roundi(safe_max)]
		return

	set_process(true)


func refresh_map_markers() -> void:
	_map_overlay.refresh_event_labels()


func show_event_banner(tag: String, title: String, subtitle: String, accent_color: Color) -> void:
	_event_tag_label.text = tag
	_event_tag_label.add_theme_color_override(&"font_color", accent_color)
	_event_title_label.text = title
	_event_subtitle_label.text = subtitle
	_event_subtitle_label.visible = not subtitle.is_empty()
	_event_banner_style.border_color = accent_color

	if _event_banner_tween != null and _event_banner_tween.is_valid():
		_event_banner_tween.kill()

	_event_banner.modulate.a = 0.0
	_event_tag_label.modulate.a = 1.0
	_event_banner.visible = true
	_event_banner.pivot_offset = _event_banner.size * 0.5
	_event_banner.scale = Vector2(0.88, 1.0)

	_event_banner_tween = create_tween()
	_event_banner_tween.tween_property(_event_banner, ^"modulate:a", 1.0, EVENT_BANNER_FADE_IN)
	_event_banner_tween.parallel().tween_property(_event_banner, ^"scale:x", 1.0, EVENT_BANNER_FADE_IN)
	_event_banner_tween.tween_property(_event_tag_label, ^"modulate:a", 0.3, EVENT_BANNER_FLASH_STEP)
	_event_banner_tween.tween_property(_event_tag_label, ^"modulate:a", 1.0, EVENT_BANNER_FLASH_STEP)
	_event_banner_tween.tween_property(_event_tag_label, ^"modulate:a", 0.3, EVENT_BANNER_FLASH_STEP)
	_event_banner_tween.tween_property(_event_tag_label, ^"modulate:a", 1.0, EVENT_BANNER_FLASH_STEP)
	_event_banner_tween.tween_interval(EVENT_BANNER_HOLD)
	_event_banner_tween.tween_property(_event_banner, ^"modulate:a", 0.0, EVENT_BANNER_FADE_OUT)
	_event_banner_tween.tween_callback(_event_banner.hide)


func notify_room_entered(room: Rect2i, title: String) -> void:
	_map_overlay.mark_room_discovered(room)

	var color: Color = _map_overlay.get_room_color(room)
	color.a = 1.0
	_show_toast(title, color)


func _reset_keys() -> void:
	_held_keys.clear()
	_refresh_held_key_display(false)


func _refresh_held_key_display(pop: bool) -> void:
	var active_key: WorldPlan.KeyColor = _held_keys[0] if not _held_keys.is_empty() else WorldPlan.KeyColor.NONE
	if active_key == WorldPlan.KeyColor.NONE:
		_key_pill.visible = false
	else:
		var color: Color = KeyPickup.get_display_color(active_key)
		_key_icon.texture = _get_key_texture(active_key)
		_key_label.text = &"%s Key" % KeyPickup.get_color_name(active_key)
		_key_label.add_theme_color_override(&"font_color", color)
		_key_pill_style.border_color = color
		_key_pill.visible = true
		if pop:
			_key_pop_tween = _play_pill_pop(_key_pop_tween, _key_pill, KEY_FLASH_MODULATE)


func _get_key_texture(color: WorldPlan.KeyColor) -> Texture2D:
	match color:
		WorldPlan.KeyColor.GREEN:
			return green_key_texture
		WorldPlan.KeyColor.YELLOW:
			return yellow_key_texture
		WorldPlan.KeyColor.RED:
			return red_key_texture
		_:
			return blue_key_texture


func _show_toast(title: String, color: Color) -> void:
	var slot_idx: int = -1
	for i: int in range(_toast_slots.size()):
		if not _toast_slots[i].visible:
			slot_idx = i
			break
	if slot_idx == -1:
		slot_idx = _toast_order.pop_front()
		if _toast_tweens[slot_idx] != null and _toast_tweens[slot_idx].is_valid():
			_toast_tweens[slot_idx].kill()
		_toast_tweens[slot_idx] = null

	_toast_order.erase(slot_idx)
	_toast_order.append(slot_idx)

	var slot: PanelContainer = _toast_slots[slot_idx]
	var label: Label = _toast_labels[slot_idx]
	_notification_stack.move_child(slot, _notification_stack.get_child_count() - 1)
	label.text = title
	label.add_theme_color_override(&"font_color", color)
	slot.modulate.a = 0.0
	slot.visible = true

	var tween: Tween = create_tween()
	tween.tween_property(slot, ^"modulate:a", 1.0, ROOM_TOAST_FADE_IN)
	tween.tween_interval(ROOM_TOAST_HOLD)
	tween.tween_property(slot, ^"modulate:a", 0.0, ROOM_TOAST_FADE_OUT)
	tween.tween_callback(_hide_toast_slot.bind(slot_idx))
	_toast_tweens[slot_idx] = tween


func _hide_toast_slot(slot_idx: int) -> void:
	_toast_slots[slot_idx].hide()
	_toast_order.erase(slot_idx)
	_toast_tweens[slot_idx] = null


func dismiss_movement_hint() -> void:
	if _movement_hint_dismissed:
		return
	_movement_hint_dismissed = true
	var tween: Tween = create_tween()
	tween.tween_property(_movement_hint, ^"modulate:a", 0.0, HINT_FADE_DURATION)
	tween.tween_callback(_movement_hint.hide)


func _on_input_mode_changed(mode: InputManager.InputMode) -> void:
	_update_map_prompt(mode)


func _update_map_prompt(mode: InputManager.InputMode) -> void:
	match mode:
		InputManager.InputMode.XBOX:
			_map_hint.text = &"Press VIEW / BACK for map"
		InputManager.InputMode.PLAYSTATION:
			_map_hint.text = &"Press SHARE / SELECT for map"
		InputManager.InputMode.GENERIC_GAMEPAD:
			_map_hint.text = &"Press SELECT / BACK for map"
		_:
			_map_hint.text = &"Press TAB / M for map"
