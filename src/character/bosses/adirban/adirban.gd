# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Boss 6 (Adirban): Splitter boss fracturing 1 -> 2 -> 4 on defeat to surround the squad.
class_name Adirban
extends Boss

enum AttackState {
	NONE,
	LEAP_WINDUP,
	LEAP_DASH,
	SLAM,
	CLAW,
}

const LEAP_RAY_STEP: float = 8.0
const LEAP_WALL_MARGIN_PAD: float = 4.0
const COLLISION_FEET_OFFSET: Vector2 = Vector2(0.0, 8.0)
const LEAP_BRACE_FRAME: int = 3
const LEAP_RELEASE_FRAME: int = 5

const SLAM_BRACE_FRAME: int = 3
const SLAM_RELEASE_FRAME: int = 4
const SLAM_MAX_DURATION: float = 1.60

const CLAW_HIT_FRAME: int = 4
const CLAW_FALLBACK_HIT_TIME: float = 0.44
const CLAW_MAX_DURATION: float = 0.95

const SPAWN_POP_DURATION: float = 0.40
const SPLIT_POP_ARC_HEIGHT: float = 22.0
const NORMAL_COLLISION_MASK: int = 1 | 2 | 4
const DASH_COLLISION_MASK: int = 1
const ANNOUNCE_COLOR: Color = Color(0.95, 0.22, 0.38, 1.0)
const SPLIT_ANNOUNCE_COLOR: Color = Color(1.0, 0.32, 0.48, 1.0)

static var _active_instances: Array[Adirban] = []
static var _room_next_leap_msec: Dictionary[Rect2i, int] = {}

var split_tier: int = 0
var flank_index: int = 0
var encounter_max_health: float = 3400.0

var _max_split_tier: int = 2
var _tier_scales: Array[float] = [3.0, 2.0, 1.35]
var _tier_hp_shares: Array[float] = [0.34, 0.18, 0.075]
var _tier_unborn_shares: Array[float] = [0.66, 0.15, 0.0]
var _tier_damage_mults: Array[float] = [1.0, 0.55, 0.34]
var _tier_cooldown_mults: Array[float] = [1.0, 1.35, 1.85]
var _tier_speed_mults: Array[float] = [1.0, 1.18, 1.38]
var _tier_hurtbox_radii: Array[float] = [24.0, 17.0, 12.0]
var _tier_collision_radii: Array[float] = [16.0, 12.0, 9.0]
var _tier_leap_radii: Array[float] = [68.0, 52.0, 40.0]
var _tier_slam_radii: Array[float] = [76.0, 58.0, 44.0]
var _tier_claw_radii: Array[float] = [56.0, 44.0, 36.0]
var _tier_seal_scales: Array[float] = [2.6, 1.8, 1.2]
var _tier_leap_arc_heights: Array[float] = [44.0, 34.0, 24.0]
var _split_offset_dist: float = 64.0
var _min_room_leap_gap_msec: int = 2000
var _sibling_separation_radius: float = 84.0
var _sibling_separation_weight: float = 0.85
var _flank_offset_dist: float = 56.0

var _leap_trigger_radius: float = 320.0
var _leap_min_dist: float = 48.0
var _leap_max_dist: float = 260.0
var _leap_windup_time: float = 1.05
var _enraged_leap_windup_time: float = 0.88
var _leap_speed: float = 290.0
var _enraged_leap_speed: float = 330.0
var _leap_knockback: float = 190.0
var _leap_initial_delay: float = 1.5

var _slam_trigger_radius: float = 96.0
var _slam_windup_time: float = 1.00
var _enraged_slam_windup_time: float = 0.85
var _slam_knockback: float = 210.0
var _slam_initial_delay: float = 2.8

var _claw_trigger_radius: float = 54.0
var _claw_knockback: float = 120.0
var _claw_initial_delay: float = 1.2

var _attack_state: AttackState = AttackState.NONE
var _action_triggered: bool = false
var _attack_elapsed: float = 0.0
var _leap_windup_remaining: float = 0.0
var _leap_start_pos: Vector2 = Vector2.ZERO
var _leap_target_pos: Vector2 = Vector2.ZERO
var _leap_duration: float = 0.45
var _slam_windup_remaining: float = 0.0
var _slam_impacted: bool = false

var _leap_timer: float = 1.5
var _slam_timer: float = 2.8
var _claw_timer: float = 1.2
var _spawn_pop_timer: float = 0.0
var _spawn_origin_pos: Vector2 = Vector2.ZERO
var _spawn_target_pos: Vector2 = Vector2.ZERO
var _flank_phase: float = 0.0
var _has_split: bool = false

var _base_speed: float = 42.0
var _base_xp_value: float = 180.0
var _leap_damage: float = 14.5
var _leap_cooldown: float = 5.2
var _slam_damage: float = 15.5
var _slam_cooldown: float = 5.0
var _claw_damage: float = 10.5
var _claw_cooldown: float = 2.3

@onready var _slam_telegraph: TelegraphCircle = $SlamTelegraph
@onready var _leap_telegraph: TelegraphCircle = $LeapTelegraph
@onready var _boss_seal: GroundIndicator = $BossSeal


func _ready() -> void:
	boss_id = &"adirban"
	uses_shared_enrage = true
	boss_hurtbox_offset = Vector2(0.0, 2.0)
	super._ready()
	_apply_tuning()
	if not _active_instances.has(self):
		_active_instances.append(self)
	_base_speed = speed
	_base_xp_value = xp_value
	encounter_max_health = max_health
	_refresh_skill_stats()
	_apply_tier_profile()
	_animated_sprite.frame_changed.connect(_on_sprite_frame_changed)


func _apply_tuning() -> void:
	if boss_data == null:
		return
	var sp: Dictionary = CharacterData.req_dict(boss_data.tuning, &"split")
	_max_split_tier = CharacterData.req_int(sp, &"max_tier")
	_tier_scales = CharacterData.req_float_array(sp, &"tier_scales")
	_tier_hp_shares = CharacterData.req_float_array(sp, &"tier_hp_shares")
	_tier_unborn_shares = CharacterData.req_float_array(sp, &"tier_unborn_shares")
	_tier_damage_mults = CharacterData.req_float_array(sp, &"tier_damage_mults")
	_tier_cooldown_mults = CharacterData.req_float_array(sp, &"tier_cooldown_mults")
	_tier_speed_mults = CharacterData.req_float_array(sp, &"tier_speed_mults")
	_tier_hurtbox_radii = CharacterData.req_float_array(sp, &"tier_hurtbox_radii")
	_tier_collision_radii = CharacterData.req_float_array(sp, &"tier_collision_radii")
	_tier_leap_radii = CharacterData.req_float_array(sp, &"tier_leap_radii")
	_tier_slam_radii = CharacterData.req_float_array(sp, &"tier_slam_radii")
	_tier_claw_radii = CharacterData.req_float_array(sp, &"tier_claw_radii")
	_tier_seal_scales = CharacterData.req_float_array(sp, &"tier_seal_scales")
	_tier_leap_arc_heights = CharacterData.req_float_array(sp, &"tier_leap_arc_heights")
	_split_offset_dist = CharacterData.req_float(sp, &"offset_dist")
	_min_room_leap_gap_msec = CharacterData.req_int(sp, &"min_room_leap_gap_msec")
	_sibling_separation_radius = CharacterData.req_float(sp, &"sibling_separation_radius")
	_sibling_separation_weight = CharacterData.req_float(sp, &"sibling_separation_weight")
	_flank_offset_dist = CharacterData.req_float(sp, &"flank_offset_dist")

	var lp: Dictionary = CharacterData.req_dict(boss_data.tuning, &"leap")
	_leap_trigger_radius = CharacterData.req_float(lp, &"trigger_radius")
	_leap_min_dist = CharacterData.req_float(lp, &"min_dist")
	_leap_max_dist = CharacterData.req_float(lp, &"max_dist")
	_leap_windup_time = CharacterData.req_float(lp, &"windup_time")
	_enraged_leap_windup_time = CharacterData.req_float(lp, &"enraged_windup_time")
	_leap_speed = CharacterData.req_float(lp, &"speed")
	_enraged_leap_speed = CharacterData.req_float(lp, &"enraged_speed")
	_leap_knockback = CharacterData.req_float(lp, &"knockback")
	_leap_initial_delay = CharacterData.req_float(lp, &"initial_delay")

	var sl: Dictionary = CharacterData.req_dict(boss_data.tuning, &"slam")
	_slam_trigger_radius = CharacterData.req_float(sl, &"trigger_radius")
	_slam_windup_time = CharacterData.req_float(sl, &"windup_time")
	_enraged_slam_windup_time = CharacterData.req_float(sl, &"enraged_windup_time")
	_slam_knockback = CharacterData.req_float(sl, &"knockback")
	_slam_initial_delay = CharacterData.req_float(sl, &"initial_delay")

	var cl: Dictionary = CharacterData.req_dict(boss_data.tuning, &"claw")
	_claw_trigger_radius = CharacterData.req_float(cl, &"trigger_radius")
	_claw_knockback = CharacterData.req_float(cl, &"knockback")
	_claw_initial_delay = CharacterData.req_float(cl, &"initial_delay")
	_leap_timer = _leap_initial_delay
	_slam_timer = _slam_initial_delay
	_claw_timer = _claw_initial_delay


func _exit_tree() -> void:
	_unregister_active_instance()
	super._exit_tree()


func set_level(new_level: int, _is_patrol: bool = false) -> void:
	super.set_level(new_level, _is_patrol)
	_base_speed = speed
	_base_xp_value = xp_value
	encounter_max_health = max_health
	_refresh_skill_stats()
	_apply_tier_profile()


func configure_split(boss_level: int, spec: Dictionary) -> void:
	var raw_tier: int = spec[&"tier"]
	var raw_flank: int = spec[&"flank_index"]
	var raw_max_hp: float = spec[&"encounter_max_hp"]
	var origin_pos: Vector2 = spec[&"origin_pos"]
	var target_pos: Vector2 = spec[&"pos"]
	split_tier = clampi(raw_tier, 0, _max_split_tier)
	flank_index = raw_flank
	show_individual_health_bar = split_tier > 0
	set_level(boss_level)
	encounter_max_health = maxf(1.0, raw_max_hp)
	_apply_tier_profile()
	_health_bar.visible = show_individual_health_bar
	if show_individual_health_bar:
		_health_bar.update_health(health, max_health)
	_spawn_origin_pos = origin_pos
	_spawn_target_pos = target_pos
	global_position = _spawn_origin_pos
	_spawn_pop_timer = SPAWN_POP_DURATION
	collision_mask = DASH_COLLISION_MASK
	var target_scale: Vector2 = Vector2(boss_scale, boss_scale)
	_animated_sprite.scale = target_scale * 0.45
	var tween: Tween = create_tween()
	tween.tween_property(_animated_sprite, ^"scale", target_scale, SPAWN_POP_DURATION)


func awaken_split(initial_target: Hero, current_enrage_stacks: int) -> void:
	is_awakened = true
	_set_sleeping(false)
	target = initial_target if CombatAction.is_valid_target(initial_target) else _find_nearest_active_hero()
	current_state = State.CHASE
	_boss_seal.custom_ring_color = Color(0.88, 0.16, 0.34, 0.42)
	var leap_stagger: float = float(flank_index % 2) * 2.2 if split_tier == 1 else float(flank_index % 4) * 1.6
	_leap_timer = 1.2 + leap_stagger
	_slam_timer = 2.0 + float(flank_index % 4) * 1.4
	_claw_timer = 0.8 + float(flank_index % 2) * 0.45
	_flank_phase = randf() * TAU
	if current_enrage_stacks > 0:
		sync_shared_enrage(current_enrage_stacks, false)


func get_encounter_max_hp() -> float:
	return encounter_max_health


func get_unborn_hp() -> float:
	if _has_split or is_dead:
		return 0.0
	return encounter_max_health * _tier_unborn_shares[split_tier]


func take_damage(amount: float, flash_hurt: bool = true) -> void:
	if is_dead or not visible or not is_awakened:
		return
	if health - amount <= 0.0 and split_tier < _max_split_tier and not _has_split:
		_trigger_split()
	super.take_damage(amount, flash_hurt)


func _refresh_skill_stats() -> void:
	if boss_data == null or boss_data.skills.size() < 3:
		return
	var s_leap: Dictionary = CharacterData.eval_skill(boss_data.skills[0], level)
	_leap_damage = s_leap[&"amount"]
	_leap_cooldown = s_leap[&"cooldown"]

	var s_slam: Dictionary = CharacterData.eval_skill(boss_data.skills[1], level)
	_slam_damage = s_slam[&"amount"]
	_slam_cooldown = s_slam[&"cooldown"]

	var s_claw: Dictionary = CharacterData.eval_skill(boss_data.skills[2], level)
	_claw_damage = s_claw[&"amount"]
	_claw_cooldown = s_claw[&"cooldown"]


func _apply_tier_profile() -> void:
	var scale_val: float = _tier_scales[split_tier]
	boss_scale = scale_val
	boss_hurtbox_radius = _tier_hurtbox_radii[split_tier]
	var hp_share: float = _tier_hp_shares[split_tier]
	max_health = maxf(1.0, encounter_max_health * hp_share)
	health = max_health
	xp_value = maxf(1.0, _base_xp_value * hp_share)
	speed = _base_speed * _tier_speed_mults[split_tier]

	if not is_node_ready():
		return
	_animated_sprite.scale = Vector2(scale_val, scale_val)
	hurtbox.setup(self, boss_hurtbox_radius, boss_hurtbox_offset, 128)
	_boss_seal.scale = Vector2(_tier_seal_scales[split_tier], _tier_seal_scales[split_tier])
	var circle: CircleShape2D = _collision_shape.shape as CircleShape2D
	if circle != null:
		var unique_shape: CircleShape2D = circle.duplicate() as CircleShape2D
		unique_shape.radius = _tier_collision_radii[split_tier]
		_collision_shape.shape = unique_shape
	var scale_ratio: float = scale_val / 2.5
	_status_vfx.head_y = -24.0 * scale_ratio
	_status_vfx.feet_y = 12.0 * scale_ratio
	_health_bar.position = Vector2(0.0, -24.0 * scale_ratio - 8.0)


func _on_boss_awakened() -> void:
	_room_next_leap_msec.erase(home_room)
	_boss_seal.custom_ring_color = Color(0.88, 0.16, 0.34, 0.42)
	_leap_timer = _leap_initial_delay
	_slam_timer = _slam_initial_delay
	_claw_timer = _claw_initial_delay
	_flank_phase = randf() * TAU


func _on_boss_enraged() -> void:
	var enrage_stagger: float = 0.0 if split_tier == 0 else (float(flank_index % 2) * 2.0 if split_tier == 1 else float(flank_index % 4) * 1.5)
	_leap_timer = minf(_leap_timer, 0.65 + enrage_stagger)


func _is_uninterruptible() -> bool:
	return _attack_state == AttackState.LEAP_WINDUP or _attack_state == AttackState.LEAP_DASH or _attack_state == AttackState.SLAM


func _on_boss_stunned() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_slam_impacted = false
	_attack_elapsed = 0.0
	_animated_sprite.position.y = 0.0
	collision_mask = NORMAL_COLLISION_MASK
	_leap_telegraph.cancel()
	_slam_telegraph.cancel()
	combat_state = CombatState.COOLDOWN


func _process_boss_ai(delta: float) -> void:
	if _spawn_pop_timer > 0.0:
		var prev_t: float = 1.0 - (_spawn_pop_timer / maxf(0.01, SPAWN_POP_DURATION))
		_spawn_pop_timer = maxf(0.0, _spawn_pop_timer - delta)
		var t: float = 1.0 - (_spawn_pop_timer / maxf(0.01, SPAWN_POP_DURATION))
		var prev_eased: float = 1.0 - (1.0 - prev_t) * (1.0 - prev_t)
		var eased: float = 1.0 - (1.0 - t) * (1.0 - t)
		var step_delta: Vector2 = (_spawn_target_pos - _spawn_origin_pos) * (eased - prev_eased)
		velocity = step_delta / maxf(delta, 0.0001)
		move_and_slide()
		_enforce_home_room_bounds()
		if _spawn_pop_timer <= 0.0:
			collision_mask = NORMAL_COLLISION_MASK
			_animated_sprite.position.y = 0.0
			velocity = Vector2.ZERO
		else:
			_animated_sprite.position.y = -4.0 * SPLIT_POP_ARC_HEIGHT * t * (1.0 - t)
		update_visuals(Vector2.ZERO)
		return

	var cd_scale: float = enrage_cooldown_mult
	_leap_timer = maxf(0.0, _leap_timer - delta)
	_slam_timer = maxf(0.0, _slam_timer - delta)
	_claw_timer = maxf(0.0, _claw_timer - delta)

	_refresh_boss_target()

	if _attack_state != AttackState.NONE:
		_process_active_attack(delta)
		return

	if _leap_timer <= 0.0 and _can_start_room_leap():
		var leap_target: Hero = _pick_leap_target()
		if leap_target != null and _start_leap(leap_target, cd_scale):
			return

	if _slam_timer <= 0.0 and _has_hero_within(_slam_trigger_radius):
		_start_slam(cd_scale)
		return

	if _claw_timer <= 0.0:
		var close_hero: Hero = _find_closest_hero_within(_claw_trigger_radius)
		if close_hero != null:
			_start_claw(close_hero, cd_scale)
			return

	if not CombatAction.is_valid_target(target):
		velocity = Vector2.ZERO
		update_visuals(Vector2.ZERO)
		return

	CombatAction.face_target(self, target, 2.0)
	var chase_goal: Vector2 = _get_flank_chase_goal(delta)
	var waypoint: Vector2 = _navigator.get_next_waypoint(self, chase_goal, map, delta)
	var move_vec: Vector2 = (waypoint - global_position).normalized()
	var sep_vec: Vector2 = _get_sibling_separation_vector()
	if sep_vec.length_squared() > 0.001:
		move_vec = (move_vec + sep_vec * _sibling_separation_weight).normalized()
	velocity = (move_vec * get_enraged_speed()) + _knockback_velocity
	move_and_slide()
	_enforce_home_room_bounds()
	update_visuals(velocity * delta)


func _get_flank_chase_goal(delta: float) -> Vector2:
	var base_goal: Vector2 = _get_chase_goal(delta)
	if split_tier == 0 or not CombatAction.is_valid_target(target) or map == null:
		return base_goal
	if global_position.distance_squared_to(target.global_position) <= 36.0 * 36.0:
		return base_goal
	var sector_angle: float = TAU / 2.0 if split_tier == 1 else TAU / 4.0
	var flank_angle: float = float(flank_index) * sector_angle + _flank_phase
	var offset_goal: Vector2 = target.global_position + Vector2.from_angle(flank_angle) * _flank_offset_dist
	return _clamp_point_in_room(offset_goal)


func _can_start_room_leap() -> bool:
	var next_allowed: int = _room_next_leap_msec.get(home_room, 0)
	return Time.get_ticks_msec() >= next_allowed


func _get_sibling_separation_vector() -> Vector2:
	if split_tier == 0:
		return Vector2.ZERO
	var push: Vector2 = Vector2.ZERO
	var rad_sq: float = _sibling_separation_radius * _sibling_separation_radius
	for sibling: Adirban in _active_instances:
		if sibling == self or not is_instance_valid(sibling) or sibling.is_dead or sibling.home_room != home_room:
			continue
		var diff: Vector2 = global_position - sibling.global_position
		var d_sq: float = diff.length_squared()
		if d_sq >= rad_sq:
			continue
		if d_sq < 1.0:
			var fallback_angle: float = float(flank_index % 4) * (TAU / 4.0)
			push += Vector2.from_angle(fallback_angle)
		else:
			var dist: float = sqrt(d_sq)
			push += (diff / dist) * (1.0 - dist / _sibling_separation_radius)
	return push.limit_length(1.0)


func _unregister_active_instance() -> void:
	_active_instances.erase(self)
	if home_room == Rect2i():
		return
	for inst: Adirban in _active_instances:
		if is_instance_valid(inst) and not inst.is_dead and inst.home_room == home_room:
			return
	_room_next_leap_msec.erase(home_room)


func _process_active_attack(delta: float) -> void:
	_attack_elapsed += delta
	match _attack_state:
		AttackState.LEAP_WINDUP:
			velocity = _knockback_velocity * 0.25
			if velocity.length_squared() > 1.0:
				move_and_slide()
				_enforce_home_room_bounds()
			_process_leap_windup(delta)
		AttackState.LEAP_DASH:
			_process_leap_dash(delta)
		AttackState.SLAM:
			velocity = _knockback_velocity * 0.35
			if velocity.length_squared() > 1.0:
				move_and_slide()
				_enforce_home_room_bounds()
			_process_slam(delta)
		AttackState.CLAW:
			velocity = _knockback_velocity * 0.35
			if velocity.length_squared() > 1.0:
				move_and_slide()
				_enforce_home_room_bounds()
			_process_claw()


func _process_leap_windup(delta: float) -> void:
	if animation == ANIM_ATTACK_MELEE2 and frame >= LEAP_BRACE_FRAME and _animated_sprite.is_playing():
		_animated_sprite.pause()
		frame = LEAP_BRACE_FRAME
	_leap_windup_remaining -= delta
	if _leap_windup_remaining <= 0.0:
		_begin_leap_dash()


func _process_leap_dash(delta: float) -> void:
	var prev_t: float = clampf((_attack_elapsed - delta) / maxf(0.05, _leap_duration), 0.0, 1.0)
	var t: float = clampf(_attack_elapsed / maxf(0.05, _leap_duration), 0.0, 1.0)
	var step_delta: Vector2 = (_leap_target_pos - _leap_start_pos) * (t - prev_t)
	velocity = step_delta / maxf(delta, 0.0001)
	move_and_slide()
	_enforce_home_room_bounds()
	_animated_sprite.position.y = -4.0 * _tier_leap_arc_heights[split_tier] * t * (1.0 - t)
	if t >= 1.0:
		_animated_sprite.position.y = 0.0
		velocity = Vector2.ZERO
		_execute_leap_impact()


func _process_slam(delta: float) -> void:
	if not _slam_impacted:
		if animation == ANIM_ATTACK_MELEE1 and frame >= SLAM_BRACE_FRAME and _animated_sprite.is_playing():
			_animated_sprite.pause()
			frame = SLAM_BRACE_FRAME
		_slam_windup_remaining -= delta
		if _slam_windup_remaining <= 0.0:
			_slam_impacted = true
			_execute_slam_impact()
	if _slam_impacted and (not _animated_sprite.is_playing() or animation != ANIM_ATTACK_MELEE1 or _attack_elapsed >= SLAM_MAX_DURATION):
		_finish_attack_state()


func _process_claw() -> void:
	if not _action_triggered and (_attack_elapsed >= CLAW_FALLBACK_HIT_TIME or (animation == ANIM_ATTACK_MELEE1 and frame >= CLAW_HIT_FRAME)):
		_action_triggered = true
		_execute_claw_hit()
	if not _animated_sprite.is_playing() or animation != ANIM_ATTACK_MELEE1 or _attack_elapsed >= CLAW_MAX_DURATION:
		if not _action_triggered:
			_action_triggered = true
			_execute_claw_hit()
		_finish_attack_state()


func _pick_leap_target() -> Hero:
	var best_unclaimed: Hero = null
	var best_unclaimed_sq: float = -1.0
	var best_fallback: Hero = null
	var best_fallback_sq: float = -1.0
	var max_sq: float = _leap_trigger_radius * _leap_trigger_radius
	var claim_sq: float = 56.0 * 56.0
	for hero: Hero in Hero.active_heroes:
		if not CombatAction.is_valid_target(hero):
			continue
		var d_sq: float = global_position.distance_squared_to(hero.global_position)
		if d_sq > max_sq:
			continue
		if d_sq > best_fallback_sq:
			best_fallback_sq = d_sq
			best_fallback = hero
		if split_tier > 0:
			var claimed_by_sibling: bool = false
			for sibling: Adirban in _active_instances:
				if sibling == self or not is_instance_valid(sibling) or sibling.is_dead or sibling.home_room != home_room:
					continue
				if sibling._attack_state == AttackState.LEAP_WINDUP or sibling._attack_state == AttackState.LEAP_DASH:
					if sibling._leap_target_pos.distance_squared_to(hero.global_position) <= claim_sq:
						claimed_by_sibling = true
						break
			if claimed_by_sibling:
				continue
		if d_sq > best_unclaimed_sq:
			best_unclaimed_sq = d_sq
			best_unclaimed = hero
	return best_unclaimed if best_unclaimed != null else best_fallback


func _start_leap(leap_target: Hero, cd_scale: float) -> bool:
	var diff: Vector2 = leap_target.global_position - global_position
	var raw_dist: float = clampf(diff.length(), _leap_min_dist, _leap_max_dist)
	var dir: Vector2 = (diff / diff.length()) if diff.length_squared() > 1.0 else (Vector2.LEFT if flip_h else Vector2.RIGHT)
	var clear_dist: float = _compute_clear_distance(dir, raw_dist, split_tier)
	if clear_dist < _leap_min_dist:
		return false
	_leap_target_pos = global_position + dir * clear_dist
	CombatAction.face_target(self, leap_target, 2.0)

	_attack_state = AttackState.LEAP_WINDUP
	_action_triggered = false
	_attack_elapsed = 0.0
	var windup: float = _enraged_leap_windup_time if is_enraged else _leap_windup_time
	_leap_windup_remaining = windup
	_leap_timer = _leap_cooldown * _tier_cooldown_mults[split_tier] * cd_scale
	_room_next_leap_msec[home_room] = Time.get_ticks_msec() + _min_room_leap_gap_msec
	combat_state = CombatState.ATTACKING

	_leap_telegraph.global_position = _leap_target_pos
	_leap_telegraph.radius = _tier_leap_radii[split_tier]
	_leap_telegraph.start(windup + 0.70, 0.70)
	Audio.play_sfx(Audio.Sfx.TELEGRAPH)
	if split_tier == 0:
		boss_action_announced.emit(&"Adirban prepares a crimson leap!", ANNOUNCE_COLOR)
	play(ANIM_ATTACK_MELEE2)
	return true


func _begin_leap_dash() -> void:
	_attack_state = AttackState.LEAP_DASH
	_attack_elapsed = 0.0
	_leap_start_pos = global_position
	var dash_speed: float = (_enraged_leap_speed if is_enraged else _leap_speed) * _tier_speed_mults[split_tier]
	_leap_duration = clampf(_leap_start_pos.distance_to(_leap_target_pos) / maxf(1.0, dash_speed), 0.30, 0.65)
	collision_mask = DASH_COLLISION_MASK
	play(ANIM_ATTACK_MELEE2)
	frame = LEAP_RELEASE_FRAME


func _execute_leap_impact() -> void:
	_animated_sprite.position.y = 0.0
	collision_mask = NORMAL_COLLISION_MASK
	_leap_telegraph.finish()
	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
	if split_tier == 0:
		boss_shake_requested.emit(3.6, 0.20)
	var center: Vector2 = _leap_telegraph.global_position
	var leap_rad: float = _leap_telegraph.radius
	var dmg: float = get_enraged_damage(_leap_damage * _tier_damage_mults[split_tier])
	var kb: float = _leap_knockback * _tier_damage_mults[split_tier]
	for hero: Hero in Hero.active_heroes.duplicate():
		if not CombatAction.is_valid_target(hero):
			continue
		var hit_range: float = leap_rad + hero.get_hurtbox_radius()
		if center.distance_squared_to(hero.get_hurtbox_position()) <= hit_range * hit_range:
			hero.take_damage(dmg)
			var push_dir: Vector2 = (hero.global_position - center).normalized()
			if push_dir.length_squared() < 0.01:
				push_dir = Vector2.LEFT if flip_h else Vector2.RIGHT
			hero.apply_knockback(push_dir * kb)
			attacked.emit(hero, dmg)
	_finish_attack_state()


func _start_slam(cd_scale: float) -> void:
	if CombatAction.is_valid_target(target):
		CombatAction.face_target(self, target, 2.0)
	_attack_state = AttackState.SLAM
	_action_triggered = false
	_attack_elapsed = 0.0
	_slam_impacted = false
	var windup: float = _enraged_slam_windup_time if is_enraged else _slam_windup_time
	_slam_windup_remaining = windup
	_slam_timer = _slam_cooldown * _tier_cooldown_mults[split_tier] * cd_scale
	combat_state = CombatState.ATTACKING
	_slam_telegraph.radius = _tier_slam_radii[split_tier]
	_slam_telegraph.start(windup, minf(0.25, windup * 0.26))
	Audio.play_sfx(Audio.Sfx.TELEGRAPH)
	if split_tier == 0:
		boss_action_announced.emit(&"Adirban raises a blood slam!", ANNOUNCE_COLOR)
	play(ANIM_ATTACK_MELEE1)


func _execute_slam_impact() -> void:
	_slam_telegraph.finish()
	play(ANIM_ATTACK_MELEE1)
	frame = SLAM_RELEASE_FRAME
	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
	if split_tier == 0:
		boss_shake_requested.emit(3.6, 0.20)
	var center: Vector2 = _slam_telegraph.global_position
	var slam_rad: float = _slam_telegraph.radius
	var dmg: float = get_enraged_damage(_slam_damage * _tier_damage_mults[split_tier])
	var kb: float = _slam_knockback * _tier_damage_mults[split_tier]
	for hero: Hero in Hero.active_heroes.duplicate():
		if not CombatAction.is_valid_target(hero):
			continue
		var hit_range: float = slam_rad + hero.get_hurtbox_radius()
		if center.distance_squared_to(hero.get_hurtbox_position()) <= hit_range * hit_range:
			hero.take_damage(dmg)
			var push_dir: Vector2 = (hero.global_position - center).normalized()
			if push_dir.length_squared() < 0.01:
				push_dir = Vector2.LEFT if flip_h else Vector2.RIGHT
			hero.apply_knockback(push_dir * kb)
			attacked.emit(hero, dmg)


func _start_claw(close_hero: Hero, cd_scale: float) -> void:
	_attack_state = AttackState.CLAW
	_action_triggered = false
	_attack_elapsed = 0.0
	_claw_timer = _claw_cooldown * _tier_cooldown_mults[split_tier] * cd_scale
	combat_state = CombatState.ATTACKING
	CombatAction.face_target(self, close_hero, 2.0)
	play(ANIM_ATTACK_MELEE1)


func _execute_claw_hit() -> void:
	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
	var face_dir: Vector2 = Vector2.LEFT if flip_h else Vector2.RIGHT
	var dmg: float = get_enraged_damage(_claw_damage * _tier_damage_mults[split_tier])
	var kb: float = _claw_knockback * _tier_damage_mults[split_tier]
	var claw_rad: float = _tier_claw_radii[split_tier]
	for hero: Hero in Hero.active_heroes.duplicate():
		if not CombatAction.is_valid_target(hero):
			continue
		var diff: Vector2 = hero.get_hurtbox_position() - get_hurtbox_position()
		var hit_range: float = claw_rad + hero.get_hurtbox_radius()
		if diff.length_squared() > hit_range * hit_range:
			continue
		if diff.length_squared() > 1.0 and diff.normalized().dot(face_dir) < -0.25:
			continue
		hero.take_damage(dmg)
		var push_dir: Vector2 = diff.normalized() if diff.length_squared() > 1.0 else face_dir
		hero.apply_knockback(push_dir * kb)
		attacked.emit(hero, dmg)


func _on_death() -> void:
	if split_tier < _max_split_tier and not _has_split:
		_trigger_split()
	super._on_death()
	_unregister_active_instance()


func _trigger_split() -> void:
	_has_split = true
	var perp: Vector2 = Vector2(0.0, 1.0)
	if CombatAction.is_valid_target(target):
		var to_target: Vector2 = (target.global_position - global_position).normalized()
		if to_target.length_squared() > 0.01:
			perp = Vector2(-to_target.y, to_target.x)
	var alt_axis: Vector2 = Vector2(-perp.y, perp.x)
	var child_tier: int = mini(split_tier + 1, _max_split_tier)
	var p_a: Vector2 = global_position - perp * _compute_clear_distance(-perp, _split_offset_dist, child_tier)
	var p_b: Vector2 = global_position + perp * _compute_clear_distance(perp, _split_offset_dist, child_tier)
	var alt_a: Vector2 = global_position - alt_axis * _compute_clear_distance(-alt_axis, _split_offset_dist, child_tier)
	var alt_b: Vector2 = global_position + alt_axis * _compute_clear_distance(alt_axis, _split_offset_dist, child_tier)
	var chosen_positions: Array[Vector2] = [p_a, p_b]
	if alt_a.distance_squared_to(alt_b) > p_a.distance_squared_to(p_b):
		chosen_positions = [alt_a, alt_b]

	var children_specs: Array[Dictionary] = []
	for i: int in range(2):
		(
			children_specs
			. append(
				{
					&"tier": split_tier + 1,
					&"flank_index": flank_index * 2 + i,
					&"origin_pos": global_position,
					&"pos": chosen_positions[i],
					&"encounter_max_hp": encounter_max_health,
				}
			)
		)
	boss_split_requested.emit(self, children_specs)
	var split_msg: StringName = &"Adirban splits in two!" if split_tier == 0 else &"Adirban fractures into mini horrors!"
	boss_action_announced.emit(split_msg, SPLIT_ANNOUNCE_COLOR)
	Audio.play_sfx(Audio.Sfx.NECRO_SUMMON)
	boss_shake_requested.emit(4.0, 0.24)


func _compute_clear_distance(dir: Vector2, max_dist: float, tier_idx: int) -> float:
	if map == null:
		return max_dist
	var radius: float = _tier_collision_radii[clampi(tier_idx, 0, _max_split_tier)]
	var wall_margin: float = radius + LEAP_WALL_MARGIN_PAD
	var side_offset: Vector2 = Vector2(-dir.y, dir.x) * (radius * 0.75)
	var interior: Rect2i = home_room.grow(-1) if home_room != Rect2i() else Rect2i()
	var limit: float = max_dist + wall_margin
	var max_clear: float = 0.0
	var step: float = LEAP_RAY_STEP
	while step <= limit:
		var center_pos: Vector2 = global_position + dir * step + COLLISION_FEET_OFFSET
		if not _is_footprint_walkable(center_pos, side_offset, interior):
			break
		max_clear = step
		step += LEAP_RAY_STEP
	return clampf(max_clear - wall_margin, 0.0, max_dist)


func _is_footprint_walkable(center_pos: Vector2, side_offset: Vector2, interior: Rect2i) -> bool:
	for probe: Vector2 in [center_pos, center_pos + side_offset, center_pos - side_offset]:
		var cell: Vector2i = map.local_to_map(probe)
		if interior.size != Vector2i.ZERO and not interior.has_point(cell):
			return false
		if not map.is_cell_walkable(cell):
			return false
	return true


func _clamp_point_in_room(world_pt: Vector2) -> Vector2:
	if map == null:
		return world_pt
	return map.clamp_to_walkable(world_pt, home_room, 2, global_position)


func _refresh_boss_target() -> void:
	var best: Hero = null
	var best_eff_sq: float = INF
	for hero: Hero in Hero.active_heroes:
		if not CombatAction.is_valid_target(hero):
			continue
		var eff_sq: float = get_effective_target_dist_sq(hero)
		if eff_sq < best_eff_sq:
			best_eff_sq = eff_sq
			best = hero
	if best != null and best != target:
		target = best
		_navigator.reset()


func _has_hero_within(radius: float) -> bool:
	return _find_closest_hero_within(radius) != null


func _find_closest_hero_within(radius: float) -> Hero:
	var best: Hero = null
	var best_sq: float = radius * radius
	for hero: Hero in Hero.active_heroes:
		if not CombatAction.is_valid_target(hero):
			continue
		var d_sq: float = global_position.distance_squared_to(hero.get_hurtbox_position())
		if d_sq <= best_sq:
			best_sq = d_sq
			best = hero
	return best


func _on_sprite_frame_changed() -> void:
	if is_dead:
		return
	if _attack_state == AttackState.LEAP_WINDUP and animation == ANIM_ATTACK_MELEE2 and frame >= LEAP_BRACE_FRAME:
		_animated_sprite.pause()
		frame = LEAP_BRACE_FRAME
		return
	if _attack_state == AttackState.SLAM and not _slam_impacted and animation == ANIM_ATTACK_MELEE1 and frame >= SLAM_BRACE_FRAME:
		_animated_sprite.pause()
		frame = SLAM_BRACE_FRAME
		return
	if not _action_triggered and _attack_state == AttackState.CLAW and animation == ANIM_ATTACK_MELEE1 and frame >= CLAW_HIT_FRAME:
		_action_triggered = true
		_execute_claw_hit()


func _on_animation_finished() -> void:
	if is_dead:
		super._on_animation_finished()
		return
	if _attack_state == AttackState.LEAP_WINDUP or _attack_state == AttackState.LEAP_DASH:
		return
	if _attack_state == AttackState.SLAM:
		if _slam_impacted:
			_finish_attack_state()
		return
	if _attack_state == AttackState.CLAW:
		_finish_attack_state()
		return
	super._on_animation_finished()


func _finish_attack_state() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_attack_elapsed = 0.0
	_slam_impacted = false
	_animated_sprite.position.y = 0.0
	collision_mask = NORMAL_COLLISION_MASK
	combat_state = CombatState.COOLDOWN
	play(ANIM_IDLE)


func _cleanup_boss_effects() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_attack_elapsed = 0.0
	_slam_impacted = false
	collision_mask = NORMAL_COLLISION_MASK
	if is_node_ready():
		_animated_sprite.position.y = 0.0
		_leap_telegraph.cancel()
		_slam_telegraph.cancel()
		if is_dead:
			_boss_seal.visible = false
