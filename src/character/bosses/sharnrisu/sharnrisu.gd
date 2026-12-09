# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Boss 4 (Sharnrisu): Ring Crusher alternating inner core slams and outer flame rings.
class_name Sharnrisu
extends Boss

enum AttackState {
	NONE,
	SLAM,
	RING,
	COMBO_PAUSE,
	FIST,
}

const SLAM_BRACE_FRAME: int = 4
const SLAM_RELEASE_FRAME: int = 5
const SLAM_MAX_DURATION: float = 1.85

const RING_BRACE_FRAME: int = 4
const RING_RELEASE_FRAME: int = 5
const RING_MAX_DURATION: float = 1.95

const FIST_HIT_FRAME: int = 6
const FIST_FALLBACK_HIT_TIME: float = 0.58
const FIST_MAX_DURATION: float = 1.15

const ANNOUNCE_COLOR: Color = Color(1.0, 0.56, 0.22, 1.0)
const IGNITE_COLOR: Color = Color(1.0, 0.78, 0.24, 1.0)

var _attack_state: AttackState = AttackState.NONE
var _action_triggered: bool = false
var _attack_elapsed: float = 0.0
var _slam_windup_remaining: float = 0.0
var _slam_impacted: bool = false
var _ring_windup_remaining: float = 0.0
var _ring_impacted: bool = false
var _combo_pause_remaining: float = 0.0
var _combo_remaining: int = 0
var _next_is_ring: bool = false

var _crusher_timer: float = 1.5
var _fist_timer: float = 1.2

var _slam_trigger_radius: float = 115.0
var _slam_impact_radius: float = 82.0
var _enraged_slam_impact_radius: float = 88.0
var _slam_windup_time: float = 1.25
var _enraged_slam_windup_time: float = 1.05
var _slam_knockback: float = 240.0

var _ring_inner_radius: float = 74.0
var _ring_outer_radius: float = 196.0
var _enraged_ring_outer_radius: float = 212.0
var _ring_windup_time: float = 1.35
var _enraged_ring_windup_time: float = 1.15
var _ring_pull_knockback: float = 135.0

var _combo_pause_time: float = 0.42
var _combo_enraged_extra_pulses: int = 1
var _combo_initial_delay: float = 1.5
var _combo_enraged_timer_cap: float = 0.7

var _fist_trigger_radius: float = 56.0
var _fist_hit_radius: float = 62.0
var _fist_knockback: float = 150.0
var _fist_initial_delay: float = 1.2

var _slam_damage: float = 17.0
var _slam_cooldown: float = 5.0
var _ring_damage: float = 16.0
var _ring_cooldown: float = 5.2
var _fist_damage: float = 11.0
var _fist_cooldown: float = 2.4

@onready var _slam_telegraph: TelegraphCircle = $SlamTelegraph
@onready var _ring_telegraph: TelegraphRing = $RingTelegraph
@onready var _boss_seal: GroundIndicator = $BossSeal


func _ready() -> void:
	boss_id = &"sharnrisu"
	boss_hurtbox_radius = 22.0
	boss_hurtbox_offset = Vector2(0.0, 2.0)
	super._ready()
	_apply_tuning()
	_refresh_skill_stats()
	_animated_sprite.frame_changed.connect(_on_sprite_frame_changed)


func _apply_tuning() -> void:
	if boss_data == null:
		return
	var sl: Dictionary = CharacterData.req_dict(boss_data.tuning, &"slam")
	_slam_trigger_radius = CharacterData.req_float(sl, &"trigger_radius")
	_slam_impact_radius = CharacterData.req_float(sl, &"impact_radius")
	_enraged_slam_impact_radius = CharacterData.req_float(sl, &"enraged_impact_radius")
	_slam_windup_time = CharacterData.req_float(sl, &"windup_time")
	_enraged_slam_windup_time = CharacterData.req_float(sl, &"enraged_windup_time")
	_slam_knockback = CharacterData.req_float(sl, &"knockback")

	var rg: Dictionary = CharacterData.req_dict(boss_data.tuning, &"ring")
	_ring_inner_radius = CharacterData.req_float(rg, &"inner_radius")
	_ring_outer_radius = CharacterData.req_float(rg, &"outer_radius")
	_enraged_ring_outer_radius = CharacterData.req_float(rg, &"enraged_outer_radius")
	_ring_windup_time = CharacterData.req_float(rg, &"windup_time")
	_enraged_ring_windup_time = CharacterData.req_float(rg, &"enraged_windup_time")
	_ring_pull_knockback = CharacterData.req_float(rg, &"pull_knockback")

	var cb: Dictionary = CharacterData.req_dict(boss_data.tuning, &"combo")
	_combo_pause_time = CharacterData.req_float(cb, &"pause_time")
	_combo_enraged_extra_pulses = CharacterData.req_int(cb, &"enraged_extra_pulses")
	_combo_initial_delay = CharacterData.req_float(cb, &"initial_delay")
	_combo_enraged_timer_cap = CharacterData.req_float(cb, &"enraged_timer_cap")

	var ft: Dictionary = CharacterData.req_dict(boss_data.tuning, &"fist")
	_fist_trigger_radius = CharacterData.req_float(ft, &"trigger_radius")
	_fist_hit_radius = CharacterData.req_float(ft, &"hit_radius")
	_fist_knockback = CharacterData.req_float(ft, &"knockback")
	_fist_initial_delay = CharacterData.req_float(ft, &"initial_delay")
	_crusher_timer = _combo_initial_delay
	_fist_timer = _fist_initial_delay


func set_level(new_level: int, _is_patrol: bool = false) -> void:
	super.set_level(new_level, _is_patrol)
	_refresh_skill_stats()


func _refresh_skill_stats() -> void:
	if boss_data == null or boss_data.skills.size() < 3:
		return
	var s_slam: Dictionary = CharacterData.eval_skill(boss_data.skills[0], level)
	_slam_damage = s_slam[&"amount"]
	_slam_cooldown = s_slam[&"cooldown"]

	var s_ring: Dictionary = CharacterData.eval_skill(boss_data.skills[1], level)
	_ring_damage = s_ring[&"amount"]
	_ring_cooldown = s_ring[&"cooldown"]

	var s_fist: Dictionary = CharacterData.eval_skill(boss_data.skills[2], level)
	_fist_damage = s_fist[&"amount"]
	_fist_cooldown = s_fist[&"cooldown"]


func _on_boss_awakened() -> void:
	_boss_seal.custom_ring_color = Color(1.0, 0.42, 0.14, 0.42)
	_crusher_timer = _combo_initial_delay
	_fist_timer = _fist_initial_delay
	_next_is_ring = false
	_combo_remaining = 0


func _on_boss_enraged() -> void:
	_crusher_timer = minf(_crusher_timer, _combo_enraged_timer_cap)


func _is_uninterruptible() -> bool:
	return _attack_state == AttackState.SLAM or _attack_state == AttackState.RING or _attack_state == AttackState.COMBO_PAUSE


func _on_boss_stunned() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_slam_impacted = false
	_ring_impacted = false
	_combo_remaining = 0
	_attack_elapsed = 0.0
	_slam_telegraph.cancel()
	_ring_telegraph.cancel()
	combat_state = CombatState.COOLDOWN


func _process_boss_ai(delta: float) -> void:
	var cd_scale: float = enrage_cooldown_mult
	_crusher_timer = maxf(0.0, _crusher_timer - delta)
	_fist_timer = maxf(0.0, _fist_timer - delta)

	_refresh_boss_target()

	if _attack_state != AttackState.NONE:
		_process_active_attack(delta)
		return

	if _crusher_timer <= 0.0 and _has_living_hero():
		var use_ring: bool = _next_is_ring or not _has_hero_within(_slam_trigger_radius)
		_combo_remaining = _combo_enraged_extra_pulses if is_enraged else 0
		_next_is_ring = not use_ring
		if use_ring:
			_start_ring(cd_scale)
		else:
			_start_slam(cd_scale)
		return

	if _fist_timer <= 0.0:
		var close_hero: Hero = _find_closest_hero_within(_fist_trigger_radius)
		if close_hero != null:
			_start_fist(close_hero, cd_scale)
			return

	if not CombatAction.is_valid_target(target):
		velocity = Vector2.ZERO
		update_visuals(Vector2.ZERO)
		return

	CombatAction.face_target(self, target, 2.0)
	var chase_goal: Vector2 = _get_chase_goal(delta)
	var waypoint: Vector2 = _navigator.get_next_waypoint(self, chase_goal, map, delta)
	var move_vec: Vector2 = (waypoint - global_position).normalized()
	velocity = (move_vec * get_enraged_speed()) + _knockback_velocity
	move_and_slide()
	_enforce_home_room_bounds()
	update_visuals(velocity * delta)


func _process_active_attack(delta: float) -> void:
	_attack_elapsed += delta
	velocity = _knockback_velocity * 0.35
	if velocity.length_squared() > 1.0:
		move_and_slide()
		_enforce_home_room_bounds()

	match _attack_state:
		AttackState.SLAM:
			_process_slam(delta)
		AttackState.RING:
			_process_ring(delta)
		AttackState.COMBO_PAUSE:
			_process_combo_pause(delta)
		AttackState.FIST:
			_process_fist()


func _process_slam(delta: float) -> void:
	if not _slam_impacted:
		if animation == ANIM_ATTACK_MELEE2 and frame >= SLAM_BRACE_FRAME and _animated_sprite.is_playing():
			_animated_sprite.pause()
			frame = SLAM_BRACE_FRAME
		_slam_windup_remaining -= delta
		if _slam_windup_remaining <= 0.0:
			_slam_impacted = true
			_execute_slam_impact()
	if _slam_impacted and (not _animated_sprite.is_playing() or animation != ANIM_ATTACK_MELEE2 or _attack_elapsed >= SLAM_MAX_DURATION):
		_complete_crusher_pulse()


func _process_ring(delta: float) -> void:
	if not _ring_impacted:
		if animation == ANIM_ATTACK_MELEE3 and frame >= RING_BRACE_FRAME and _animated_sprite.is_playing():
			_animated_sprite.pause()
			frame = RING_BRACE_FRAME
		_ring_windup_remaining -= delta
		if _ring_windup_remaining <= 0.0:
			_ring_impacted = true
			_execute_ring_impact()
	if _ring_impacted and (not _animated_sprite.is_playing() or animation != ANIM_ATTACK_MELEE3 or _attack_elapsed >= RING_MAX_DURATION):
		_complete_crusher_pulse()


func _process_combo_pause(delta: float) -> void:
	_combo_pause_remaining -= delta
	if _combo_pause_remaining > 0.0:
		return
	if not _has_living_hero():
		_finish_attack_state()
		return
	var cd_scale: float = enrage_cooldown_mult
	var use_ring: bool = _next_is_ring
	_next_is_ring = not use_ring
	if use_ring:
		_start_ring(cd_scale)
	else:
		_start_slam(cd_scale)


func _process_fist() -> void:
	if not _action_triggered and (_attack_elapsed >= FIST_FALLBACK_HIT_TIME or (animation == ANIM_ATTACK_MELEE1 and frame >= FIST_HIT_FRAME)):
		_action_triggered = true
		_execute_fist_hit()
	if not _animated_sprite.is_playing() or animation != ANIM_ATTACK_MELEE1 or _attack_elapsed >= FIST_MAX_DURATION:
		if not _action_triggered:
			_action_triggered = true
			_execute_fist_hit()
		_finish_attack_state()


func _complete_crusher_pulse() -> void:
	if _combo_remaining > 0 and _has_living_hero():
		_combo_remaining -= 1
		_attack_state = AttackState.COMBO_PAUSE
		_action_triggered = false
		_slam_impacted = false
		_ring_impacted = false
		_attack_elapsed = 0.0
		_combo_pause_remaining = _combo_pause_time
		play(ANIM_IDLE)
		return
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
	_crusher_timer = _slam_cooldown * cd_scale
	combat_state = CombatState.ATTACKING
	_slam_telegraph.radius = _enraged_slam_impact_radius if is_enraged else _slam_impact_radius
	_slam_telegraph.start(windup, minf(0.28, windup * 0.28))
	Audio.play_sfx(Audio.Sfx.TELEGRAPH)
	boss_action_announced.emit(&"Sharnrisu charges a molten core slam!", IGNITE_COLOR if is_enraged else ANNOUNCE_COLOR)
	play(ANIM_ATTACK_MELEE2)


func _execute_slam_impact() -> void:
	_slam_telegraph.finish()
	play(ANIM_ATTACK_MELEE2)
	frame = SLAM_RELEASE_FRAME
	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
	boss_shake_requested.emit(4.2, 0.22)
	var center: Vector2 = _slam_telegraph.global_position
	var slam_rad: float = _slam_telegraph.radius
	var dmg: float = get_enraged_damage(_slam_damage)
	for hero: Hero in Hero.active_heroes.duplicate():
		if not CombatAction.is_valid_target(hero):
			continue
		var hit_range: float = slam_rad + hero.get_hurtbox_radius()
		if center.distance_squared_to(hero.get_hurtbox_position()) <= hit_range * hit_range:
			hero.take_damage(dmg)
			var push_dir: Vector2 = (hero.global_position - center).normalized()
			if push_dir.length_squared() < 0.01:
				push_dir = Vector2.LEFT if flip_h else Vector2.RIGHT
			hero.apply_knockback(push_dir * _slam_knockback)
			attacked.emit(hero, dmg)


func _start_ring(cd_scale: float) -> void:
	if CombatAction.is_valid_target(target):
		CombatAction.face_target(self, target, 2.0)
	_attack_state = AttackState.RING
	_action_triggered = false
	_attack_elapsed = 0.0
	_ring_impacted = false
	var windup: float = _enraged_ring_windup_time if is_enraged else _ring_windup_time
	_ring_windup_remaining = windup
	_crusher_timer = _ring_cooldown * cd_scale
	combat_state = CombatState.ATTACKING
	var outer_rad: float = _enraged_ring_outer_radius if is_enraged else _ring_outer_radius
	_ring_telegraph.configure(_ring_inner_radius, outer_rad)
	_ring_telegraph.start(windup, minf(0.28, windup * 0.28))
	Audio.play_sfx(Audio.Sfx.TELEGRAPH)
	boss_action_announced.emit(&"Sharnrisu ignites an outer pyre ring!", IGNITE_COLOR if is_enraged else ANNOUNCE_COLOR)
	play(ANIM_ATTACK_MELEE3)


func _execute_ring_impact() -> void:
	_ring_telegraph.finish()
	play(ANIM_ATTACK_MELEE3)
	frame = RING_RELEASE_FRAME
	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
	boss_shake_requested.emit(4.4, 0.24)
	var center: Vector2 = _ring_telegraph.global_position
	var dmg: float = get_enraged_damage(_ring_damage)
	for hero: Hero in Hero.active_heroes.duplicate():
		if not CombatAction.is_valid_target(hero):
			continue
		var hero_pos: Vector2 = hero.get_hurtbox_position()
		if not _ring_telegraph.is_point_in_ring(hero_pos, hero.get_hurtbox_radius()):
			continue
		hero.take_damage(dmg)
		var pull_dir: Vector2 = (center - hero_pos).normalized()
		if pull_dir.length_squared() < 0.01:
			pull_dir = Vector2.UP
		hero.apply_knockback(pull_dir * _ring_pull_knockback)
		attacked.emit(hero, dmg)


func _start_fist(close_hero: Hero, cd_scale: float) -> void:
	_attack_state = AttackState.FIST
	_action_triggered = false
	_attack_elapsed = 0.0
	_fist_timer = _fist_cooldown * cd_scale
	combat_state = CombatState.ATTACKING
	CombatAction.face_target(self, close_hero, 2.0)
	play(ANIM_ATTACK_MELEE1)


func _execute_fist_hit() -> void:
	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
	var face_dir: Vector2 = Vector2.LEFT if flip_h else Vector2.RIGHT
	var dmg: float = get_enraged_damage(_fist_damage)
	for hero: Hero in Hero.active_heroes.duplicate():
		if not CombatAction.is_valid_target(hero):
			continue
		var diff: Vector2 = hero.get_hurtbox_position() - get_hurtbox_position()
		var hit_range: float = _fist_hit_radius + hero.get_hurtbox_radius()
		if diff.length_squared() > hit_range * hit_range:
			continue
		if diff.length_squared() > 1.0 and diff.normalized().dot(face_dir) < -0.25:
			continue
		hero.take_damage(dmg)
		var push_dir: Vector2 = diff.normalized() if diff.length_squared() > 1.0 else face_dir
		hero.apply_knockback(push_dir * _fist_knockback)
		attacked.emit(hero, dmg)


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


func _has_living_hero() -> bool:
	for hero: Hero in Hero.active_heroes:
		if CombatAction.is_valid_target(hero):
			return true
	return false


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
	if _attack_state == AttackState.SLAM and not _slam_impacted and animation == ANIM_ATTACK_MELEE2 and frame >= SLAM_BRACE_FRAME:
		_animated_sprite.pause()
		frame = SLAM_BRACE_FRAME
		return
	if _attack_state == AttackState.RING and not _ring_impacted and animation == ANIM_ATTACK_MELEE3 and frame >= RING_BRACE_FRAME:
		_animated_sprite.pause()
		frame = RING_BRACE_FRAME
		return
	if not _action_triggered and _attack_state == AttackState.FIST and animation == ANIM_ATTACK_MELEE1 and frame >= FIST_HIT_FRAME:
		_action_triggered = true
		_execute_fist_hit()


func _on_animation_finished() -> void:
	if is_dead:
		super._on_animation_finished()
		return
	if _attack_state == AttackState.SLAM:
		if _slam_impacted:
			_complete_crusher_pulse()
		return
	if _attack_state == AttackState.RING:
		if _ring_impacted:
			_complete_crusher_pulse()
		return
	if _attack_state == AttackState.COMBO_PAUSE:
		return
	if _attack_state == AttackState.FIST:
		_finish_attack_state()
		return
	super._on_animation_finished()


func _finish_attack_state() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_attack_elapsed = 0.0
	_slam_impacted = false
	_ring_impacted = false
	_combo_remaining = 0
	combat_state = CombatState.COOLDOWN
	play(ANIM_IDLE)


func _cleanup_boss_effects() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_attack_elapsed = 0.0
	_slam_impacted = false
	_ring_impacted = false
	_combo_remaining = 0
	if is_node_ready():
		_slam_telegraph.cancel()
		_ring_telegraph.cancel()
		if is_dead:
			_boss_seal.visible = false
