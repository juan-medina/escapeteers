# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Boss 2 (Esparraghorn): Lane Charger telegraphing red charge corridors and heavy cleaves.
class_name Esparraghorn
extends Boss

enum AttackState {
	NONE,
	CHARGE_WINDUP,
	CHARGE_DASH,
	CHARGE_RECOVER,
	CLEAVE,
	SWEEP,
}

const CHARGE_WALL_MARGIN: float = 14.0
const CHARGE_RAY_STEP: float = 8.0
const CHARGE_MAX_DASH_TIME: float = 1.45
const CHARGE_RUN_ANIM_SPEED: float = 2.2
const CHARGE_BRACE_FRAME: int = 3
const CHARGE_RECOVER_FRAME: int = 4

const CLEAVE_MAX_DURATION: float = 1.65

const SWEEP_HIT_FRAME: int = 4
const SWEEP_FALLBACK_HIT_TIME: float = 0.48
const SWEEP_MAX_DURATION: float = 1.05

const NORMAL_COLLISION_MASK: int = 1 | 2 | 4
const CHARGE_COLLISION_MASK: int = 1
const ANNOUNCE_COLOR: Color = Color(0.83, 0.64, 0.45, 1.0)
const RAMPAGE_COLOR: Color = Color(0.95, 0.72, 0.48, 1.0)

var _attack_state: AttackState = AttackState.NONE
var _action_triggered: bool = false
var _attack_elapsed: float = 0.0
var _charge_timer: float = 0.7
var _cleave_timer: float = 2.4
var _sweep_timer: float = 1.6

var _charge_count: int = 1
var _enraged_charge_count: int = 2
var _charge_lane_width: float = 44.0
var _charge_hit_radius: float = 24.0
var _charge_min_distance: float = 64.0
var _charge_max_distance: float = 256.0
var _charge_windup_time: float = 1.25
var _enraged_charge_windup_time: float = 1.05
var _chain_charge_windup_time: float = 0.95
var _charge_speed: float = 240.0
var _enraged_charge_speed: float = 275.0
var _charge_recover_time: float = 0.45
var _enraged_charge_recover_time: float = 0.34
var _charge_knockback: float = 240.0
var _charge_initial_delay: float = 0.7
var _charge_enraged_timer_cap: float = 0.7

var _cleave_trigger_radius: float = 68.0
var _cleave_impact_radius: float = 56.0
var _cleave_forward_offset: float = 24.0
var _cleave_windup_time: float = 1.05
var _enraged_cleave_windup_time: float = 0.90
var _cleave_knockback: float = 200.0
var _cleave_initial_delay: float = 2.4

var _sweep_trigger_radius: float = 54.0
var _sweep_hit_radius: float = 60.0
var _sweep_knockback: float = 150.0
var _sweep_initial_delay: float = 1.6

var _charge_windup_remaining: float = 0.0
var _charge_recover_remaining: float = 0.0
var _charge_dir: Vector2 = Vector2.RIGHT
var _charge_distance: float = 0.0
var _charge_traveled: float = 0.0
var _charges_remaining: int = 0
var _charge_hit_heroes: Dictionary[int, bool] = {}

var _cleave_windup_remaining: float = 0.0
var _cleave_impacted: bool = false

var _charge_damage: float = 14.0
var _charge_cooldown: float = 5.4
var _cleave_damage: float = 13.0
var _cleave_cooldown: float = 4.6
var _sweep_damage: float = 9.0
var _sweep_cooldown: float = 2.2

@onready var _charge_telegraph: TelegraphLane = $ChargeTelegraph
@onready var _cleave_telegraph: TelegraphCircle = $CleaveTelegraph
@onready var _boss_seal: GroundIndicator = $BossSeal


func _ready() -> void:
	boss_id = &"esparraghorn"
	boss_hurtbox_radius = 22.0
	boss_hurtbox_offset = Vector2(0.0, 2.0)
	super._ready()
	_apply_tuning()
	_refresh_skill_stats()
	_animated_sprite.frame_changed.connect(_on_sprite_frame_changed)


func _apply_tuning() -> void:
	if boss_data == null:
		return
	var ch: Dictionary = CharacterData.req_dict(boss_data.tuning, &"charge")
	_charge_count = CharacterData.req_int(ch, &"count")
	_enraged_charge_count = CharacterData.req_int(ch, &"enraged_count")
	_charge_lane_width = CharacterData.req_float(ch, &"lane_width")
	_charge_hit_radius = CharacterData.req_float(ch, &"hit_radius")
	_charge_min_distance = CharacterData.req_float(ch, &"min_distance")
	_charge_max_distance = CharacterData.req_float(ch, &"max_distance")
	_charge_windup_time = CharacterData.req_float(ch, &"windup_time")
	_enraged_charge_windup_time = CharacterData.req_float(ch, &"enraged_windup_time")
	_chain_charge_windup_time = CharacterData.req_float(ch, &"chain_windup_time")
	_charge_speed = CharacterData.req_float(ch, &"speed")
	_enraged_charge_speed = CharacterData.req_float(ch, &"enraged_speed")
	_charge_recover_time = CharacterData.req_float(ch, &"recover_time")
	_enraged_charge_recover_time = CharacterData.req_float(ch, &"enraged_recover_time")
	_charge_knockback = CharacterData.req_float(ch, &"knockback")
	_charge_initial_delay = CharacterData.req_float(ch, &"initial_delay")
	_charge_enraged_timer_cap = CharacterData.req_float(ch, &"enraged_timer_cap")

	var cl: Dictionary = CharacterData.req_dict(boss_data.tuning, &"cleave")
	_cleave_trigger_radius = CharacterData.req_float(cl, &"trigger_radius")
	_cleave_impact_radius = CharacterData.req_float(cl, &"impact_radius")
	_cleave_forward_offset = CharacterData.req_float(cl, &"forward_offset")
	_cleave_windup_time = CharacterData.req_float(cl, &"windup_time")
	_enraged_cleave_windup_time = CharacterData.req_float(cl, &"enraged_windup_time")
	_cleave_knockback = CharacterData.req_float(cl, &"knockback")
	_cleave_initial_delay = CharacterData.req_float(cl, &"initial_delay")

	var sw: Dictionary = CharacterData.req_dict(boss_data.tuning, &"sweep")
	_sweep_trigger_radius = CharacterData.req_float(sw, &"trigger_radius")
	_sweep_hit_radius = CharacterData.req_float(sw, &"hit_radius")
	_sweep_knockback = CharacterData.req_float(sw, &"knockback")
	_sweep_initial_delay = CharacterData.req_float(sw, &"initial_delay")
	_charge_timer = _charge_initial_delay
	_cleave_timer = _cleave_initial_delay
	_sweep_timer = _sweep_initial_delay


func set_level(new_level: int, _is_patrol: bool = false) -> void:
	super.set_level(new_level, _is_patrol)
	_refresh_skill_stats()


func _refresh_skill_stats() -> void:
	if boss_data == null or boss_data.skills.size() < 3:
		return
	var s_charge: Dictionary = CharacterData.eval_skill(boss_data.skills[0], level)
	_charge_damage = s_charge[&"amount"]
	_charge_cooldown = s_charge[&"cooldown"]

	var s_cleave: Dictionary = CharacterData.eval_skill(boss_data.skills[1], level)
	_cleave_damage = s_cleave[&"amount"]
	_cleave_cooldown = s_cleave[&"cooldown"]

	var s_sweep: Dictionary = CharacterData.eval_skill(boss_data.skills[2], level)
	_sweep_damage = s_sweep[&"amount"]
	_sweep_cooldown = s_sweep[&"cooldown"]


func _on_boss_awakened() -> void:
	_boss_seal.custom_ring_color = Color(0.83, 0.64, 0.45, 0.42)
	_charge_timer = _charge_initial_delay
	_cleave_timer = _cleave_initial_delay
	_sweep_timer = _sweep_initial_delay


func _on_boss_enraged() -> void:
	_charge_timer = minf(_charge_timer, _charge_enraged_timer_cap)


func _is_uninterruptible() -> bool:
	return _attack_state == AttackState.CHARGE_WINDUP or _attack_state == AttackState.CHARGE_DASH or _attack_state == AttackState.CLEAVE


func _on_boss_stunned() -> void:
	collision_mask = NORMAL_COLLISION_MASK
	_animated_sprite.speed_scale = 1.0
	_attack_state = AttackState.NONE
	_action_triggered = false
	_cleave_impacted = false
	_attack_elapsed = 0.0
	_charges_remaining = 0
	_charge_hit_heroes.clear()
	_charge_telegraph.cancel()
	_cleave_telegraph.cancel()
	_cleave_telegraph.position = Vector2(0.0, 6.0)
	combat_state = CombatState.COOLDOWN


func _process_boss_ai(delta: float) -> void:
	var cd_scale: float = enrage_cooldown_mult
	_charge_timer = maxf(0.0, _charge_timer - delta)
	_cleave_timer = maxf(0.0, _cleave_timer - delta)
	_sweep_timer = maxf(0.0, _sweep_timer - delta)

	_refresh_boss_target()

	if _attack_state != AttackState.NONE:
		_process_active_attack(delta)
		return

	if _charge_timer <= 0.0 and _try_start_charge(cd_scale):
		return

	if _cleave_timer <= 0.0 and _has_hero_within(_cleave_trigger_radius):
		_start_cleave(cd_scale)
		return

	if _sweep_timer <= 0.0:
		var close_hero: Hero = _find_closest_hero_within(_sweep_trigger_radius)
		if close_hero != null:
			_start_sweep(close_hero, cd_scale)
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
	match _attack_state:
		AttackState.CHARGE_WINDUP:
			_process_charge_windup(delta)
		AttackState.CHARGE_DASH:
			_process_charge_dash(delta)
		AttackState.CHARGE_RECOVER:
			_process_charge_recover(delta)
		AttackState.CLEAVE:
			_process_cleave(delta)
		AttackState.SWEEP:
			_process_sweep(delta)


func _process_charge_windup(delta: float) -> void:
	velocity = _knockback_velocity * 0.25
	if velocity.length_squared() > 1.0:
		move_and_slide()
		_enforce_home_room_bounds()
	if animation == ANIM_ATTACK_MELEE3 and frame >= CHARGE_BRACE_FRAME and _animated_sprite.is_playing():
		_animated_sprite.pause()
		frame = CHARGE_BRACE_FRAME
	_charge_windup_remaining -= delta
	if _charge_windup_remaining <= 0.0:
		_begin_charge_dash()


func _process_charge_dash(delta: float) -> void:
	var base_speed: float = _enraged_charge_speed if is_enraged else _charge_speed
	var charge_speed: float = base_speed * lerpf(1.0, _slow_multiplier, 0.35) * enrage_speed_mult
	var prev_pos: Vector2 = global_position
	velocity = _charge_dir * charge_speed
	move_and_slide()
	_enforce_home_room_bounds()
	var moved: float = global_position.distance_to(prev_pos)
	_charge_traveled += moved
	_apply_charge_hits()

	var hit_wall: bool = is_on_wall() or (_attack_elapsed > 0.08 and moved < charge_speed * delta * 0.25)
	if _charge_traveled >= _charge_distance or _attack_elapsed >= CHARGE_MAX_DASH_TIME or hit_wall:
		_begin_charge_recover()


func _process_charge_recover(delta: float) -> void:
	velocity = _knockback_velocity * 0.35
	if velocity.length_squared() > 1.0:
		move_and_slide()
		_enforce_home_room_bounds()
	_charge_recover_remaining -= delta
	if _charge_recover_remaining <= 0.0:
		if _charges_remaining > 1 and _try_start_chain_charge():
			return
		_finish_attack_state()


func _process_cleave(delta: float) -> void:
	velocity = _knockback_velocity * 0.35
	if velocity.length_squared() > 1.0:
		move_and_slide()
		_enforce_home_room_bounds()
	if not _cleave_impacted:
		_cleave_windup_remaining -= delta
		if _cleave_windup_remaining <= 0.0:
			_cleave_impacted = true
			_execute_cleave_impact()
	if _cleave_impacted and (not _animated_sprite.is_playing() or animation != ANIM_ATTACK_MELEE1 or _attack_elapsed >= CLEAVE_MAX_DURATION):
		_finish_attack_state()


func _process_sweep(_delta: float) -> void:
	velocity = _knockback_velocity * 0.35
	if velocity.length_squared() > 1.0:
		move_and_slide()
		_enforce_home_room_bounds()
	if not _action_triggered and (_attack_elapsed >= SWEEP_FALLBACK_HIT_TIME or (animation == ANIM_ATTACK_MELEE2 and frame >= SWEEP_HIT_FRAME)):
		_action_triggered = true
		_execute_sweep_hit()
	if not _animated_sprite.is_playing() or animation != ANIM_ATTACK_MELEE2 or _attack_elapsed >= SWEEP_MAX_DURATION:
		if not _action_triggered:
			_action_triggered = true
			_execute_sweep_hit()
		_finish_attack_state()


func _try_start_charge(cd_scale: float) -> bool:
	var aim_hero: Hero = _pick_charge_target()
	if aim_hero == null:
		return false
	var diff: Vector2 = aim_hero.global_position - global_position
	var dir: Vector2 = diff.normalized() if diff.length_squared() > 1.0 else (Vector2.LEFT if flip_h else Vector2.RIGHT)
	var dist: float = _compute_charge_distance(dir)
	if dist < _charge_min_distance:
		return false

	_charges_remaining = _enraged_charge_count if is_enraged else _charge_count
	_charge_timer = _charge_cooldown * cd_scale
	var windup: float = _enraged_charge_windup_time if is_enraged else _charge_windup_time
	_begin_charge_windup(dir, dist, windup, &"Esparraghorn charges!")
	return true


func _try_start_chain_charge() -> bool:
	_charges_remaining -= 1
	var aim_hero: Hero = _pick_charge_target()
	if aim_hero == null:
		return false
	var diff: Vector2 = aim_hero.global_position - global_position
	var dir: Vector2 = diff.normalized() if diff.length_squared() > 1.0 else (Vector2.LEFT if flip_h else Vector2.RIGHT)
	var dist: float = _compute_charge_distance(dir)
	if dist < _charge_min_distance:
		return false

	_begin_charge_windup(dir, dist, _chain_charge_windup_time, &"Esparraghorn charges again!")
	return true


func _begin_charge_windup(dir: Vector2, dist: float, windup: float, announce_msg: StringName) -> void:
	_attack_state = AttackState.CHARGE_WINDUP
	_action_triggered = false
	_attack_elapsed = 0.0
	_charge_dir = dir
	_charge_distance = dist
	_charge_traveled = 0.0
	_charge_hit_heroes.clear()
	_charge_windup_remaining = windup
	combat_state = CombatState.ATTACKING
	if absf(dir.x) > 0.1:
		flip_h = dir.x < 0.0
	_charge_telegraph.configure(dir, dist, _charge_lane_width)
	_charge_telegraph.start(windup, minf(0.32, windup * 0.30))
	Audio.play_sfx(Audio.Sfx.TELEGRAPH)
	boss_action_announced.emit(announce_msg, RAMPAGE_COLOR if is_enraged else ANNOUNCE_COLOR)
	_animated_sprite.speed_scale = 1.0
	play(ANIM_ATTACK_MELEE3)


func _begin_charge_dash() -> void:
	_charge_telegraph.finish()
	collision_mask = CHARGE_COLLISION_MASK
	_attack_state = AttackState.CHARGE_DASH
	_attack_elapsed = 0.0
	_charge_traveled = 0.0
	_charge_hit_heroes.clear()
	_animated_sprite.speed_scale = CHARGE_RUN_ANIM_SPEED
	play(ANIM_RUN)
	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
	boss_shake_requested.emit(2.4, 0.14)


func _begin_charge_recover() -> void:
	collision_mask = NORMAL_COLLISION_MASK
	_animated_sprite.speed_scale = 1.0
	_attack_state = AttackState.CHARGE_RECOVER
	_attack_elapsed = 0.0
	_charge_recover_remaining = _enraged_charge_recover_time if is_enraged else _charge_recover_time
	play(ANIM_ATTACK_MELEE3)
	frame = CHARGE_RECOVER_FRAME
	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
	boss_shake_requested.emit(3.2, 0.18)


func _apply_charge_hits() -> void:
	var center: Vector2 = get_hurtbox_position()
	var perp: Vector2 = Vector2(-_charge_dir.y, _charge_dir.x)
	var dmg: float = get_enraged_damage(_charge_damage)
	for hero: Hero in Hero.active_heroes.duplicate():
		if not CombatAction.is_valid_target(hero):
			continue
		var hid: int = hero.get_instance_id()
		if _charge_hit_heroes.has(hid):
			continue
		var hit_range: float = _charge_hit_radius + hero.get_hurtbox_radius()
		var hero_pos: Vector2 = hero.get_hurtbox_position()
		if center.distance_squared_to(hero_pos) > hit_range * hit_range:
			continue
		_charge_hit_heroes[hid] = true
		hero.take_damage(dmg)
		var to_hero: Vector2 = hero_pos - center
		var side_sign: float = 1.0 if to_hero.dot(perp) >= 0.0 else -1.0
		var push_dir: Vector2 = (perp * side_sign * 0.8 + _charge_dir * 0.35).normalized()
		hero.apply_knockback(push_dir * _charge_knockback)
		attacked.emit(hero, dmg)


func _pick_charge_target() -> Hero:
	var leader_hero: Hero = null
	for hero: Hero in Hero.active_heroes:
		if CombatAction.is_valid_target(hero) and hero.is_player:
			leader_hero = hero
			break
	if leader_hero != null:
		return leader_hero
	if CombatAction.is_valid_target(target):
		return target
	return _find_nearest_active_hero()


func _compute_charge_distance(dir: Vector2) -> float:
	if map == null:
		return _charge_max_distance
	var interior: Rect2i = home_room.grow(-1) if home_room != Rect2i() else Rect2i()
	var max_clear: float = 0.0
	var step: float = CHARGE_RAY_STEP
	while step <= _charge_max_distance:
		var probe_pos: Vector2 = global_position + dir * step
		var cell: Vector2i = map.local_to_map(probe_pos)
		if interior.size != Vector2i.ZERO and not interior.has_point(cell):
			break
		if not map.is_cell_walkable(cell):
			break
		max_clear = step
		step += CHARGE_RAY_STEP
	return maxf(0.0, max_clear - CHARGE_WALL_MARGIN)


func _start_cleave(cd_scale: float) -> void:
	var closest: Hero = _find_closest_hero_within(_cleave_trigger_radius)
	if closest != null:
		CombatAction.face_target(self, closest, 2.0)
	_attack_state = AttackState.CLEAVE
	_action_triggered = false
	_attack_elapsed = 0.0
	_cleave_impacted = false
	var windup: float = _enraged_cleave_windup_time if is_enraged else _cleave_windup_time
	_cleave_windup_remaining = windup
	_cleave_timer = _cleave_cooldown * cd_scale
	combat_state = CombatState.ATTACKING
	var forward_x: float = -_cleave_forward_offset if flip_h else _cleave_forward_offset
	_cleave_telegraph.position = Vector2(forward_x, 6.0)
	_cleave_telegraph.radius = _cleave_impact_radius
	_cleave_telegraph.start(windup, minf(0.24, windup * 0.28))
	Audio.play_sfx(Audio.Sfx.TELEGRAPH)
	boss_action_announced.emit(&"Esparraghorn winds up a heavy cleave!", ANNOUNCE_COLOR)
	_animated_sprite.speed_scale = 1.0
	play(ANIM_ATTACK_MELEE1)


func _execute_cleave_impact() -> void:
	_cleave_telegraph.finish()
	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
	boss_shake_requested.emit(3.8, 0.20)
	var center: Vector2 = _cleave_telegraph.global_position
	var dmg: float = get_enraged_damage(_cleave_damage)
	for hero: Hero in Hero.active_heroes.duplicate():
		if not CombatAction.is_valid_target(hero):
			continue
		var hit_range: float = _cleave_impact_radius + hero.get_hurtbox_radius()
		if center.distance_squared_to(hero.get_hurtbox_position()) <= hit_range * hit_range:
			hero.take_damage(dmg)
			var push_dir: Vector2 = (hero.global_position - center).normalized()
			if push_dir.length_squared() < 0.01:
				push_dir = Vector2.LEFT if flip_h else Vector2.RIGHT
			hero.apply_knockback(push_dir * _cleave_knockback)
			attacked.emit(hero, dmg)


func _start_sweep(close_hero: Hero, cd_scale: float) -> void:
	_attack_state = AttackState.SWEEP
	_action_triggered = false
	_attack_elapsed = 0.0
	_sweep_timer = _sweep_cooldown * cd_scale
	combat_state = CombatState.ATTACKING
	CombatAction.face_target(self, close_hero, 2.0)
	_animated_sprite.speed_scale = 1.0
	play(ANIM_ATTACK_MELEE2)


func _execute_sweep_hit() -> void:
	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
	var face_dir: Vector2 = Vector2.LEFT if flip_h else Vector2.RIGHT
	var dmg: float = get_enraged_damage(_sweep_damage)
	for hero: Hero in Hero.active_heroes.duplicate():
		if not CombatAction.is_valid_target(hero):
			continue
		var diff: Vector2 = hero.get_hurtbox_position() - get_hurtbox_position()
		var hit_range: float = _sweep_hit_radius + hero.get_hurtbox_radius()
		if diff.length_squared() > hit_range * hit_range:
			continue
		if diff.length_squared() > 1.0 and diff.normalized().dot(face_dir) < -0.25:
			continue
		hero.take_damage(dmg)
		var push_dir: Vector2 = diff.normalized() if diff.length_squared() > 1.0 else face_dir
		hero.apply_knockback(push_dir * _sweep_knockback)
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
	if _attack_state == AttackState.CHARGE_WINDUP and animation == ANIM_ATTACK_MELEE3 and frame >= CHARGE_BRACE_FRAME:
		_animated_sprite.pause()
		frame = CHARGE_BRACE_FRAME
		return
	if not _action_triggered and _attack_state == AttackState.SWEEP and animation == ANIM_ATTACK_MELEE2 and frame >= SWEEP_HIT_FRAME:
		_action_triggered = true
		_execute_sweep_hit()


func _on_animation_finished() -> void:
	if is_dead:
		super._on_animation_finished()
		return
	if _attack_state == AttackState.CHARGE_WINDUP or _attack_state == AttackState.CHARGE_DASH or _attack_state == AttackState.CHARGE_RECOVER:
		return
	if _attack_state == AttackState.CLEAVE:
		if _cleave_impacted:
			_finish_attack_state()
		return
	if _attack_state == AttackState.SWEEP:
		_finish_attack_state()
		return
	super._on_animation_finished()


func _finish_attack_state() -> void:
	collision_mask = NORMAL_COLLISION_MASK
	_animated_sprite.speed_scale = 1.0
	_attack_state = AttackState.NONE
	_action_triggered = false
	_attack_elapsed = 0.0
	_cleave_impacted = false
	_charges_remaining = 0
	_charge_hit_heroes.clear()
	_cleave_telegraph.position = Vector2(0.0, 6.0)
	combat_state = CombatState.COOLDOWN
	play(ANIM_IDLE)


func _cleanup_boss_effects() -> void:
	collision_mask = NORMAL_COLLISION_MASK
	_attack_state = AttackState.NONE
	_action_triggered = false
	_attack_elapsed = 0.0
	_cleave_impacted = false
	_charges_remaining = 0
	_charge_hit_heroes.clear()
	if is_node_ready():
		_animated_sprite.speed_scale = 1.0
		_charge_telegraph.cancel()
		_cleave_telegraph.cancel()
		_cleave_telegraph.position = Vector2(0.0, 6.0)
		if is_dead:
			_boss_seal.visible = false
