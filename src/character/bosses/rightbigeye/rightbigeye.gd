# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Boss 5 (RightBigEye): Sweeping Laser boss forcing whole-squad orbiting, plus tentacle slams.
class_name RightBigEye
extends Boss

enum AttackState {
	NONE,
	BEAM_WINDUP,
	BEAM_SWEEP,
	SLAM,
	LASH,
}

const BEAM_CHARGE_FRAME: int = 1

const SLAM_BRACE_FRAME: int = 4
const SLAM_RELEASE_FRAME: int = 5
const SLAM_MAX_DURATION: float = 2.05

const LASH_HIT_FRAME: int = 5
const LASH_FALLBACK_HIT_TIME: float = 0.50
const LASH_MAX_DURATION: float = 1.05

const ANNOUNCE_COLOR: Color = Color(0.92, 0.36, 0.98, 1.0)
const ENRAGED_ANNOUNCE_COLOR: Color = Color(1.0, 0.24, 0.56, 1.0)

var _attack_state: AttackState = AttackState.NONE
var _action_triggered: bool = false
var _attack_elapsed: float = 0.0
var _beam_windup_remaining: float = 0.0
var _beam_sweep_remaining: float = 0.0
var _beam_angle: float = 0.0
var _beam_sweep_dir: float = 1.0
var _beam_is_twin: bool = false
var _beam_hero_tick_timers: Dictionary[int, float] = {}

var _slam_windup_remaining: float = 0.0
var _slam_impacted: bool = false

var _beam_timer: float = 1.6
var _slam_timer: float = 3.4
var _lash_timer: float = 1.4

var _beam_max_length: float = 320.0
var _beam_width: float = 20.0
var _beam_windup_time: float = 1.15
var _enraged_beam_windup_time: float = 0.95
var _beam_sweep_duration: float = 3.0
var _enraged_beam_sweep_duration: float = 3.2
var _beam_angular_speed: float = 0.54
var _enraged_beam_angular_speed: float = 0.60
var _beam_tick_interval: float = 0.55
var _beam_knockback: float = 80.0
var _post_beam_slam_delay: float = 2.4
var _beam_initial_delay: float = 1.6
var _beam_enraged_timer_cap: float = 1.2

var _slam_trigger_radius: float = 104.0
var _slam_impact_radius: float = 66.0
var _enraged_slam_impact_radius: float = 72.0
var _slam_windup_time: float = 1.35
var _enraged_slam_windup_time: float = 1.25
var _slam_knockback: float = 220.0
var _post_slam_beam_delay: float = 2.0
var _slam_initial_delay: float = 3.4

var _lash_trigger_radius: float = 56.0
var _lash_hit_radius: float = 64.0
var _lash_knockback: float = 140.0
var _lash_initial_delay: float = 1.4

var _beam_damage: float = 11.5
var _beam_cooldown: float = 6.2
var _slam_damage: float = 15.0
var _slam_cooldown: float = 5.4
var _lash_damage: float = 10.5
var _lash_cooldown: float = 2.3

@onready var _slam_telegraph: TelegraphCircle = $SlamTelegraph
@onready var _beam_telegraph: TelegraphBeam = $BeamTelegraph
@onready var _boss_seal: GroundIndicator = $BossSeal


func _ready() -> void:
	boss_id = &"rightbigeye"
	is_flying = true
	boss_hurtbox_radius = 22.0
	boss_hurtbox_offset = Vector2(0.0, 2.0)
	super._ready()
	_apply_tuning()
	_refresh_skill_stats()
	_animated_sprite.frame_changed.connect(_on_sprite_frame_changed)


func _apply_tuning() -> void:
	if boss_data == null:
		return
	var bm: Dictionary = CharacterData.req_dict(boss_data.tuning, &"beam")
	_beam_max_length = CharacterData.req_float(bm, &"max_length")
	_beam_width = CharacterData.req_float(bm, &"width")
	_beam_windup_time = CharacterData.req_float(bm, &"windup_time")
	_enraged_beam_windup_time = CharacterData.req_float(bm, &"enraged_windup_time")
	_beam_sweep_duration = CharacterData.req_float(bm, &"sweep_duration")
	_enraged_beam_sweep_duration = CharacterData.req_float(bm, &"enraged_sweep_duration")
	_beam_angular_speed = CharacterData.req_float(bm, &"angular_speed")
	_enraged_beam_angular_speed = CharacterData.req_float(bm, &"enraged_angular_speed")
	_beam_tick_interval = CharacterData.req_float(bm, &"tick_interval")
	_beam_knockback = CharacterData.req_float(bm, &"knockback")
	_post_beam_slam_delay = CharacterData.req_float(bm, &"post_beam_slam_delay")
	_beam_initial_delay = CharacterData.req_float(bm, &"initial_delay")
	_beam_enraged_timer_cap = CharacterData.req_float(bm, &"enraged_timer_cap")

	var sl: Dictionary = CharacterData.req_dict(boss_data.tuning, &"slam")
	_slam_trigger_radius = CharacterData.req_float(sl, &"trigger_radius")
	_slam_impact_radius = CharacterData.req_float(sl, &"impact_radius")
	_enraged_slam_impact_radius = CharacterData.req_float(sl, &"enraged_impact_radius")
	_slam_windup_time = CharacterData.req_float(sl, &"windup_time")
	_enraged_slam_windup_time = CharacterData.req_float(sl, &"enraged_windup_time")
	_slam_knockback = CharacterData.req_float(sl, &"knockback")
	_post_slam_beam_delay = CharacterData.req_float(sl, &"post_slam_beam_delay")
	_slam_initial_delay = CharacterData.req_float(sl, &"initial_delay")

	var ls: Dictionary = CharacterData.req_dict(boss_data.tuning, &"lash")
	_lash_trigger_radius = CharacterData.req_float(ls, &"trigger_radius")
	_lash_hit_radius = CharacterData.req_float(ls, &"hit_radius")
	_lash_knockback = CharacterData.req_float(ls, &"knockback")
	_lash_initial_delay = CharacterData.req_float(ls, &"initial_delay")
	_beam_timer = _beam_initial_delay
	_slam_timer = _slam_initial_delay
	_lash_timer = _lash_initial_delay


func set_level(new_level: int, _is_patrol: bool = false) -> void:
	super.set_level(new_level, _is_patrol)
	_refresh_skill_stats()


func _refresh_skill_stats() -> void:
	if boss_data == null or boss_data.skills.size() < 3:
		return
	var s_beam: Dictionary = CharacterData.eval_skill(boss_data.skills[0], level)
	_beam_damage = s_beam[&"amount"]
	_beam_cooldown = s_beam[&"cooldown"]

	var s_slam: Dictionary = CharacterData.eval_skill(boss_data.skills[1], level)
	_slam_damage = s_slam[&"amount"]
	_slam_cooldown = s_slam[&"cooldown"]

	var s_lash: Dictionary = CharacterData.eval_skill(boss_data.skills[2], level)
	_lash_damage = s_lash[&"amount"]
	_lash_cooldown = s_lash[&"cooldown"]


func _on_boss_awakened() -> void:
	_boss_seal.custom_ring_color = Color(0.85, 0.28, 0.94, 0.42)
	_beam_timer = _beam_initial_delay
	_slam_timer = _slam_initial_delay
	_lash_timer = _lash_initial_delay
	_beam_sweep_dir = -1.0 if randi() % 2 == 0 else 1.0


func _on_boss_enraged() -> void:
	_beam_timer = minf(_beam_timer, _beam_enraged_timer_cap)
	_slam_timer = maxf(_slam_timer, _post_beam_slam_delay)


func _is_uninterruptible() -> bool:
	return _attack_state == AttackState.BEAM_WINDUP or _attack_state == AttackState.BEAM_SWEEP or _attack_state == AttackState.SLAM


func _on_boss_stunned() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_slam_impacted = false
	_attack_elapsed = 0.0
	_beam_hero_tick_timers.clear()
	_beam_telegraph.cancel()
	_slam_telegraph.cancel()
	combat_state = CombatState.COOLDOWN


func _process_boss_ai(delta: float) -> void:
	var cd_scale: float = enrage_cooldown_mult
	_beam_timer = maxf(0.0, _beam_timer - delta)
	_slam_timer = maxf(0.0, _slam_timer - delta)
	_lash_timer = maxf(0.0, _lash_timer - delta)

	_refresh_boss_target()

	if _attack_state != AttackState.NONE:
		_process_active_attack(delta)
		return

	if _beam_timer <= 0.0 and _has_living_hero():
		_start_beam()
		return

	if _slam_timer <= 0.0 and _has_hero_within(_slam_trigger_radius):
		_start_slam()
		return

	if _lash_timer <= 0.0:
		var close_hero: Hero = _find_closest_hero_within(_lash_trigger_radius)
		if close_hero != null:
			_start_lash(close_hero, cd_scale)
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
		AttackState.BEAM_WINDUP:
			_process_beam_windup(delta)
		AttackState.BEAM_SWEEP:
			_process_beam_sweep(delta)
		AttackState.SLAM:
			_process_slam(delta)
		AttackState.LASH:
			_process_lash()


func _process_beam_windup(delta: float) -> void:
	if animation == ANIM_ATTACK_RANGED1 and frame >= BEAM_CHARGE_FRAME and _animated_sprite.is_playing():
		_animated_sprite.pause()
		frame = BEAM_CHARGE_FRAME
	_beam_windup_remaining -= delta
	if _beam_windup_remaining <= 0.0:
		_begin_beam_sweep()


func _process_beam_sweep(delta: float) -> void:
	_beam_sweep_remaining -= delta
	var angular_speed: float = _enraged_beam_angular_speed if is_enraged else _beam_angular_speed
	_beam_angle = wrapf(_beam_angle + _beam_sweep_dir * angular_speed * delta, -PI, PI)
	_beam_telegraph.set_beam_angle(_beam_angle)
	flip_h = cos(_beam_angle) < 0.0

	for hero_id: int in _beam_hero_tick_timers.keys():
		_beam_hero_tick_timers[hero_id] = maxf(0.0, _beam_hero_tick_timers[hero_id] - delta)

	var dmg: float = get_enraged_damage(_beam_damage)
	var primary_dir: Vector2 = Vector2.from_angle(_beam_angle)
	var beam_origin: Vector2 = _beam_telegraph.global_position
	for hero: Hero in Hero.active_heroes.duplicate():
		if not CombatAction.is_valid_target(hero):
			continue
		var hero_pos: Vector2 = hero.get_hurtbox_position()
		if not _beam_telegraph.is_point_in_beam(hero_pos, hero.get_hurtbox_radius()):
			continue
		var hero_id: int = hero.get_instance_id()
		if _beam_hero_tick_timers.get(hero_id, 0.0) > 0.0:
			continue
		_beam_hero_tick_timers[hero_id] = _beam_tick_interval
		hero.take_damage(dmg)
		var ray_dir: Vector2 = primary_dir
		if _beam_is_twin and (hero_pos - beam_origin).dot(primary_dir) < 0.0:
			ray_dir = -primary_dir
		var behind_tangent: Vector2 = Vector2(-ray_dir.y, ray_dir.x) * (-_beam_sweep_dir)
		hero.apply_knockback(behind_tangent * _beam_knockback)
		attacked.emit(hero, dmg)

	if _beam_sweep_remaining <= 0.0:
		_beam_timer = _beam_cooldown * enrage_cooldown_mult
		_slam_timer = maxf(_slam_timer, _post_beam_slam_delay)
		_beam_telegraph.finish()
		_finish_attack_state()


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


func _process_lash() -> void:
	if not _action_triggered and (_attack_elapsed >= LASH_FALLBACK_HIT_TIME or (animation == ANIM_ATTACK_MELEE2 and frame >= LASH_HIT_FRAME)):
		_action_triggered = true
		_execute_lash_hit()
	if not _animated_sprite.is_playing() or animation != ANIM_ATTACK_MELEE2 or _attack_elapsed >= LASH_MAX_DURATION:
		if not _action_triggered:
			_action_triggered = true
			_execute_lash_hit()
		_finish_attack_state()


func _start_beam() -> void:
	var aim_hero: Hero = target if CombatAction.is_valid_target(target) else _find_nearest_active_hero()
	var aim_dir: Vector2 = Vector2.RIGHT
	if aim_hero != null:
		var diff: Vector2 = aim_hero.get_hurtbox_position() - _beam_telegraph.global_position
		if diff.length_squared() > 1.0:
			aim_dir = diff.normalized()
	_beam_angle = aim_dir.angle()
	_beam_sweep_dir = -_beam_sweep_dir
	_beam_is_twin = is_enraged
	flip_h = cos(_beam_angle) < 0.0

	_attack_state = AttackState.BEAM_WINDUP
	_action_triggered = false
	_attack_elapsed = 0.0
	var windup: float = _enraged_beam_windup_time if is_enraged else _beam_windup_time
	_beam_windup_remaining = windup
	combat_state = CombatState.ATTACKING
	_beam_hero_tick_timers.clear()

	_beam_telegraph.configure(_beam_angle, _beam_max_length, _beam_width, _beam_sweep_dir, _beam_is_twin)
	_beam_telegraph.start(windup, minf(0.28, windup * 0.25))
	Audio.play_sfx(Audio.Sfx.TELEGRAPH)
	var msg: StringName = &"RightBigEye charges twin sweeping lasers!" if _beam_is_twin else &"RightBigEye charges a sweeping laser!"
	boss_action_announced.emit(msg, ENRAGED_ANNOUNCE_COLOR if is_enraged else ANNOUNCE_COLOR)
	play(ANIM_ATTACK_RANGED1)


func _begin_beam_sweep() -> void:
	_attack_state = AttackState.BEAM_SWEEP
	_beam_sweep_remaining = _enraged_beam_sweep_duration if is_enraged else _beam_sweep_duration
	_beam_hero_tick_timers.clear()
	_beam_telegraph.begin_firing()
	Audio.play_sfx(Audio.Sfx.MAGIC_CAST)
	boss_shake_requested.emit(2.8, 0.25)


func _start_slam() -> void:
	if CombatAction.is_valid_target(target):
		CombatAction.face_target(self, target, 2.0)
	_attack_state = AttackState.SLAM
	_action_triggered = false
	_attack_elapsed = 0.0
	_slam_impacted = false
	var windup: float = _enraged_slam_windup_time if is_enraged else _slam_windup_time
	_slam_windup_remaining = windup
	combat_state = CombatState.ATTACKING
	_slam_telegraph.radius = _enraged_slam_impact_radius if is_enraged else _slam_impact_radius
	_slam_telegraph.start(windup, minf(0.28, windup * 0.28))
	Audio.play_sfx(Audio.Sfx.TELEGRAPH)
	boss_action_announced.emit(&"RightBigEye slams the floor!", ENRAGED_ANNOUNCE_COLOR if is_enraged else ANNOUNCE_COLOR)
	play(ANIM_ATTACK_MELEE1)


func _execute_slam_impact() -> void:
	_slam_timer = _slam_cooldown * enrage_cooldown_mult
	_beam_timer = maxf(_beam_timer, _post_slam_beam_delay)
	_slam_telegraph.finish()
	play(ANIM_ATTACK_MELEE1)
	frame = SLAM_RELEASE_FRAME
	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
	boss_shake_requested.emit(3.8, 0.20)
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


func _start_lash(close_hero: Hero, cd_scale: float) -> void:
	_attack_state = AttackState.LASH
	_action_triggered = false
	_attack_elapsed = 0.0
	_lash_timer = _lash_cooldown * cd_scale
	combat_state = CombatState.ATTACKING
	CombatAction.face_target(self, close_hero, 2.0)
	play(ANIM_ATTACK_MELEE2)


func _execute_lash_hit() -> void:
	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
	var face_dir: Vector2 = Vector2.LEFT if flip_h else Vector2.RIGHT
	var dmg: float = get_enraged_damage(_lash_damage)
	for hero: Hero in Hero.active_heroes.duplicate():
		if not CombatAction.is_valid_target(hero):
			continue
		var diff: Vector2 = hero.get_hurtbox_position() - get_hurtbox_position()
		var hit_range: float = _lash_hit_radius + hero.get_hurtbox_radius()
		if diff.length_squared() > hit_range * hit_range:
			continue
		if diff.length_squared() > 1.0 and diff.normalized().dot(face_dir) < -0.25:
			continue
		hero.take_damage(dmg)
		var push_dir: Vector2 = diff.normalized() if diff.length_squared() > 1.0 else face_dir
		hero.apply_knockback(push_dir * _lash_knockback)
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
	if _attack_state == AttackState.BEAM_WINDUP and animation == ANIM_ATTACK_RANGED1 and frame >= BEAM_CHARGE_FRAME:
		_animated_sprite.pause()
		frame = BEAM_CHARGE_FRAME
		return
	if _attack_state == AttackState.SLAM and not _slam_impacted and animation == ANIM_ATTACK_MELEE1 and frame >= SLAM_BRACE_FRAME:
		_animated_sprite.pause()
		frame = SLAM_BRACE_FRAME
		return
	if not _action_triggered and _attack_state == AttackState.LASH and animation == ANIM_ATTACK_MELEE2 and frame >= LASH_HIT_FRAME:
		_action_triggered = true
		_execute_lash_hit()


func _on_animation_finished() -> void:
	if is_dead:
		super._on_animation_finished()
		return
	if _attack_state == AttackState.BEAM_WINDUP or _attack_state == AttackState.BEAM_SWEEP:
		return
	if _attack_state == AttackState.SLAM:
		if _slam_impacted:
			_finish_attack_state()
		return
	if _attack_state == AttackState.LASH:
		_finish_attack_state()
		return
	super._on_animation_finished()


func _finish_attack_state() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_attack_elapsed = 0.0
	_slam_impacted = false
	_beam_hero_tick_timers.clear()
	combat_state = CombatState.COOLDOWN
	play(ANIM_IDLE)


func _cleanup_boss_effects() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_attack_elapsed = 0.0
	_slam_impacted = false
	_beam_hero_tick_timers.clear()
	if is_node_ready():
		_beam_telegraph.cancel()
		_slam_telegraph.cancel()
		if is_dead:
			_boss_seal.visible = false
