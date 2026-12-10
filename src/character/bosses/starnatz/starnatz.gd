# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Boss 8 (Starnatz): Phantom Scythe Reaper blinking behind the squad and firing crescent fans.
class_name Starnatz
extends Boss

enum AttackState {
	NONE,
	AMBUSH_WINDUP,
	AMBUSH_STRIKE,
	AMBUSH_RECOVER,
	CRESCENT_WINDUP,
	CRESCENT_FIRE,
	SWIPE,
}

const CRESCENT_WAVE_SCENE: PackedScene = preload("res://projectile/crescent_wave/crescent_wave.tscn")
const AMBUSH_BRACE_FRAME: int = 5
const AMBUSH_TELEPORT_FRAME: int = 6
const AMBUSH_CYCLONE_FRAME: int = 9
const AMBUSH_FALLBACK_TIME: float = 0.28
const AMBUSH_MAX_DURATION: float = 1.15
const CRESCENT_BRACE_FRAME: int = 4
const CRESCENT_FIRE_FRAME: int = 7
const CRESCENT_FALLBACK_TIME: float = 0.26
const CRESCENT_MAX_DURATION: float = 1.15
const SWIPE_HIT_FRAME: int = 5
const SWIPE_FALLBACK_TIME: float = 0.45
const SWIPE_MAX_DURATION: float = 1.05
const ANNOUNCE_COLOR: Color = Color(0.22, 0.74, 0.97, 1.0)
const PHANTOM_FLASH_COLOR: Color = Color(1.5, 0.55, 0.85, 1.0)

var _attack_state: AttackState = AttackState.NONE
var _action_triggered: bool = false
var _attack_elapsed: float = 0.0

var _ambush_timer: float = 1.5
var _crescent_timer: float = 2.6
var _swipe_timer: float = 1.2

var _ambush_windup_remaining: float = 0.0
var _ambush_recover_remaining: float = 0.0
var _ambush_target: Vector2 = Vector2.ZERO
var _ambushes_remaining: int = 0
var _ambush_impacted: bool = false

var _crescent_windup_remaining: float = 0.0
var _crescent_dir: Vector2 = Vector2.RIGHT

var _ambush_count: int = 1
var _enraged_ambush_count: int = 2
var _ambush_trigger_radius: float = 320.0
var _ambush_impact_radius: float = 64.0
var _ambush_offset_dist: float = 42.0
var _ambush_windup_time: float = 1.15
var _enraged_ambush_windup_time: float = 0.98
var _chain_ambush_windup_time: float = 0.85
var _ambush_recover_time: float = 0.35
var _ambush_knockback: float = 195.0
var _ambush_initial_delay: float = 1.5
var _ambush_enraged_timer_cap: float = 0.7

var _crescent_trigger_radius: float = 240.0
var _crescent_range: float = 190.0
var _crescent_count: int = 3
var _enraged_crescent_count: int = 5
var _crescent_spread_deg: float = 54.0
var _enraged_crescent_spread_deg: float = 76.0
var _crescent_speed: float = 145.0
var _enraged_crescent_speed: float = 165.0
var _crescent_lifetime: float = 2.4
var _crescent_windup_time: float = 0.90
var _enraged_crescent_windup_time: float = 0.78
var _crescent_knockback: float = 130.0
var _crescent_initial_delay: float = 2.6

var _swipe_trigger_radius: float = 56.0
var _swipe_hit_radius: float = 62.0
var _swipe_knockback: float = 145.0
var _swipe_initial_delay: float = 1.2

var _ambush_damage: float = 15.0
var _ambush_cooldown: float = 6.0
var _crescent_damage: float = 13.0
var _crescent_cooldown: float = 4.8
var _swipe_damage: float = 9.5
var _swipe_cooldown: float = 2.2

var _active_waves: Array[CrescentWave] = []

@onready var _ambush_telegraph: TelegraphCircle = $AmbushTelegraph
@onready var _crescent_telegraph: TelegraphArc = $CrescentTelegraph
@onready var _boss_seal: GroundIndicator = $BossSeal


func _ready() -> void:
	boss_id = &"starnatz"
	boss_hurtbox_radius = 20.0
	boss_hurtbox_offset = Vector2(0.0, 2.0)
	super._ready()
	_apply_tuning()
	_refresh_skill_stats()
	_animated_sprite.frame_changed.connect(_on_sprite_frame_changed)


func _apply_tuning() -> void:
	if boss_data == null:
		return
	var am: Dictionary = CharacterData.req_dict(boss_data.tuning, &"ambush")
	_ambush_count = CharacterData.req_int(am, &"count")
	_enraged_ambush_count = CharacterData.req_int(am, &"enraged_count")
	_ambush_trigger_radius = CharacterData.req_float(am, &"trigger_radius")
	_ambush_impact_radius = CharacterData.req_float(am, &"impact_radius")
	_ambush_offset_dist = CharacterData.req_float(am, &"offset_dist")
	_ambush_windup_time = CharacterData.req_float(am, &"windup_time")
	_enraged_ambush_windup_time = CharacterData.req_float(am, &"enraged_windup_time")
	_chain_ambush_windup_time = CharacterData.req_float(am, &"chain_windup_time")
	_ambush_recover_time = CharacterData.req_float(am, &"recover_time")
	_ambush_knockback = CharacterData.req_float(am, &"knockback")
	_ambush_initial_delay = CharacterData.req_float(am, &"initial_delay")
	_ambush_enraged_timer_cap = CharacterData.req_float(am, &"enraged_timer_cap")

	var cr: Dictionary = CharacterData.req_dict(boss_data.tuning, &"crescent")
	_crescent_trigger_radius = CharacterData.req_float(cr, &"trigger_radius")
	_crescent_range = CharacterData.req_float(cr, &"telegraph_range")
	_crescent_count = CharacterData.req_int(cr, &"count")
	_enraged_crescent_count = CharacterData.req_int(cr, &"enraged_count")
	_crescent_spread_deg = CharacterData.req_float(cr, &"spread_deg")
	_enraged_crescent_spread_deg = CharacterData.req_float(cr, &"enraged_spread_deg")
	_crescent_speed = CharacterData.req_float(cr, &"speed")
	_enraged_crescent_speed = CharacterData.req_float(cr, &"enraged_speed")
	_crescent_lifetime = CharacterData.req_float(cr, &"lifetime")
	_crescent_windup_time = CharacterData.req_float(cr, &"windup_time")
	_enraged_crescent_windup_time = CharacterData.req_float(cr, &"enraged_windup_time")
	_crescent_knockback = CharacterData.req_float(cr, &"knockback")
	_crescent_initial_delay = CharacterData.req_float(cr, &"initial_delay")

	var sw: Dictionary = CharacterData.req_dict(boss_data.tuning, &"swipe")
	_swipe_trigger_radius = CharacterData.req_float(sw, &"trigger_radius")
	_swipe_hit_radius = CharacterData.req_float(sw, &"hit_radius")
	_swipe_knockback = CharacterData.req_float(sw, &"knockback")
	_swipe_initial_delay = CharacterData.req_float(sw, &"initial_delay")

	_ambush_timer = _ambush_initial_delay
	_crescent_timer = _crescent_initial_delay
	_swipe_timer = _swipe_initial_delay


func set_level(new_level: int, _is_patrol: bool = false) -> void:
	super.set_level(new_level, _is_patrol)
	_refresh_skill_stats()


func _refresh_skill_stats() -> void:
	if boss_data == null or boss_data.skills.size() < 3:
		return
	var s_ambush: Dictionary = CharacterData.eval_skill(boss_data.skills[0], level)
	_ambush_damage = s_ambush[&"amount"]
	_ambush_cooldown = s_ambush[&"cooldown"]

	var s_crescent: Dictionary = CharacterData.eval_skill(boss_data.skills[1], level)
	_crescent_damage = s_crescent[&"amount"]
	_crescent_cooldown = s_crescent[&"cooldown"]

	var s_swipe: Dictionary = CharacterData.eval_skill(boss_data.skills[2], level)
	_swipe_damage = s_swipe[&"amount"]
	_swipe_cooldown = s_swipe[&"cooldown"]


func _on_boss_awakened() -> void:
	_boss_seal.custom_ring_color = Color(0.22, 0.74, 0.97, 0.42)
	_ambush_timer = _ambush_initial_delay
	_crescent_timer = _crescent_initial_delay
	_swipe_timer = _swipe_initial_delay


func _on_boss_enraged() -> void:
	_ambush_timer = minf(_ambush_timer, _ambush_enraged_timer_cap)


func _is_uninterruptible() -> bool:
	return (
		_attack_state == AttackState.AMBUSH_WINDUP
		or _attack_state == AttackState.AMBUSH_STRIKE
		or _attack_state == AttackState.AMBUSH_RECOVER
		or _attack_state == AttackState.CRESCENT_WINDUP
	)


func _on_boss_stunned() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_attack_elapsed = 0.0
	_ambushes_remaining = 0
	_ambush_impacted = false
	_ambush_telegraph.cancel()
	_crescent_telegraph.cancel()
	combat_state = CombatState.COOLDOWN


func _process_boss_ai(delta: float) -> void:
	var cd_scale: float = enrage_cooldown_mult
	_ambush_timer = maxf(0.0, _ambush_timer - delta)
	_crescent_timer = maxf(0.0, _crescent_timer - delta)
	_swipe_timer = maxf(0.0, _swipe_timer - delta)

	_refresh_boss_target()

	if _attack_state != AttackState.NONE:
		_process_active_attack(delta)
		return

	if _ambush_timer <= 0.0 and _has_hero_within(_ambush_trigger_radius):
		_start_ambush(cd_scale)
		return

	if _crescent_timer <= 0.0 and _has_hero_within(_crescent_trigger_radius):
		_start_crescent(cd_scale)
		return

	if _swipe_timer <= 0.0:
		var close_hero: Hero = _find_closest_hero_within(_swipe_trigger_radius)
		if close_hero != null:
			_start_swipe(close_hero, cd_scale)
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
		AttackState.AMBUSH_WINDUP:
			_ambush_telegraph.global_position = _ambush_target
			if animation == ANIM_ATTACK_MELEE3 and frame >= AMBUSH_BRACE_FRAME:
				_animated_sprite.pause()
			_ambush_windup_remaining -= delta
			if _ambush_windup_remaining <= 0.0:
				_enter_ambush_strike()
		AttackState.AMBUSH_STRIKE:
			_ambush_telegraph.global_position = _ambush_target
			if (
				not _action_triggered
				and (_attack_elapsed >= AMBUSH_FALLBACK_TIME or (animation == ANIM_ATTACK_MELEE3 and frame >= AMBUSH_CYCLONE_FRAME))
			):
				_action_triggered = true
				_execute_ambush_cyclone()
			if not _animated_sprite.is_playing() or animation != ANIM_ATTACK_MELEE3 or _attack_elapsed >= AMBUSH_MAX_DURATION:
				if not _action_triggered:
					_action_triggered = true
					_execute_ambush_cyclone()
				_finish_ambush_strike()
		AttackState.AMBUSH_RECOVER:
			_ambush_recover_remaining -= delta
			if _ambush_recover_remaining <= 0.0:
				_begin_ambush_windup(true)
		AttackState.CRESCENT_WINDUP:
			if animation == ANIM_ATTACK_MELEE2 and frame >= CRESCENT_BRACE_FRAME:
				_animated_sprite.pause()
			_crescent_windup_remaining -= delta
			if not _crescent_telegraph.is_locked and CombatAction.is_valid_target(target):
				var aim_dir: Vector2 = (target.global_position - global_position).normalized()
				if aim_dir.length_squared() > 0.01:
					_crescent_dir = aim_dir
					CombatAction.face_target(self, target, 2.0)
					_crescent_telegraph.configure(_crescent_dir, _crescent_range, _get_crescent_arc_rad())
			if _crescent_windup_remaining <= 0.0:
				_enter_crescent_fire()
		AttackState.CRESCENT_FIRE:
			if (
				not _action_triggered
				and (_attack_elapsed >= CRESCENT_FALLBACK_TIME or (animation == ANIM_ATTACK_MELEE2 and frame >= CRESCENT_FIRE_FRAME))
			):
				_action_triggered = true
				_launch_crescent_fan()
			if not _animated_sprite.is_playing() or animation != ANIM_ATTACK_MELEE2 or _attack_elapsed >= CRESCENT_MAX_DURATION:
				if not _action_triggered:
					_action_triggered = true
					_launch_crescent_fan()
				_finish_attack_state()
		AttackState.SWIPE:
			if not _action_triggered and (_attack_elapsed >= SWIPE_FALLBACK_TIME or (animation == ANIM_ATTACK_MELEE1 and frame >= SWIPE_HIT_FRAME)):
				_action_triggered = true
				_execute_reaper_swipe()
			if not _animated_sprite.is_playing() or animation != ANIM_ATTACK_MELEE1 or _attack_elapsed >= SWIPE_MAX_DURATION:
				if not _action_triggered:
					_action_triggered = true
					_execute_reaper_swipe()
				_finish_attack_state()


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


func _find_player_leader() -> Hero:
	for hero: Hero in Hero.active_heroes:
		if hero.is_player and CombatAction.is_valid_target(hero):
			return hero
	return target if CombatAction.is_valid_target(target) else null


func _start_ambush(cd_scale: float) -> void:
	_ambushes_remaining = _enraged_ambush_count if is_enraged else _ambush_count
	_ambush_timer = _ambush_cooldown * cd_scale
	_begin_ambush_windup(false)


func _begin_ambush_windup(is_chain: bool) -> void:
	var landing: Vector2 = _pick_ambush_landing()
	if landing == Vector2.ZERO:
		_ambushes_remaining = 0
		_finish_attack_state()
		return
	_ambushes_remaining = maxi(0, _ambushes_remaining - 1)
	_attack_state = AttackState.AMBUSH_WINDUP
	_action_triggered = false
	_ambush_impacted = false
	_attack_elapsed = 0.0
	_ambush_target = landing
	var windup: float = _chain_ambush_windup_time if is_chain else (_enraged_ambush_windup_time if is_enraged else _ambush_windup_time)
	_ambush_windup_remaining = windup
	combat_state = CombatState.ATTACKING
	if CombatAction.is_valid_target(target):
		CombatAction.face_target(self, target, 2.0)
	_ambush_telegraph.global_position = _ambush_target
	_ambush_telegraph.radius = _ambush_impact_radius
	_ambush_telegraph.start(windup, minf(0.35, windup * 0.3))
	Audio.play_sfx(Audio.Sfx.TELEGRAPH)
	if is_chain:
		boss_action_announced.emit(&"Starnatz vanishes for a second strike!", ANNOUNCE_COLOR)
	elif is_enraged:
		boss_action_announced.emit(&"Starnatz prepares a Double Phantom Ambush!", ANNOUNCE_COLOR)
	else:
		boss_action_announced.emit(&"Starnatz marks the shadows behind you!", ANNOUNCE_COLOR)
	play(ANIM_ATTACK_MELEE3)


func _pick_ambush_landing() -> Vector2:
	var leader_hero: Hero = _find_player_leader()
	if leader_hero == null:
		return Vector2.ZERO
	var anchor: Vector2 = leader_hero.global_position
	var lead_dir: Vector2 = leader_hero.move_direction.normalized() if leader_hero.is_moving else (anchor - global_position).normalized()
	if lead_dir.length_squared() < 0.01:
		lead_dir = Vector2.RIGHT
	var raw_target: Vector2 = anchor + lead_dir * _ambush_offset_dist
	if map == null:
		return raw_target
	var cand: Vector2 = map.clamp_to_walkable(raw_target, home_room, 2, global_position)
	if _is_valid_room_cell(cand):
		return cand
	var anchor_cand: Vector2 = map.clamp_to_walkable(anchor, home_room, 2, global_position)
	if _is_valid_room_cell(anchor_cand):
		return anchor_cand
	return global_position if _is_valid_room_cell(global_position) else Vector2.ZERO


func _is_valid_room_cell(world_pos: Vector2) -> bool:
	if map == null:
		return true
	var interior: Rect2i = home_room.grow(-1) if home_room.size != Vector2i.ZERO else Rect2i()
	for offset: Vector2 in [Vector2.ZERO, Vector2(14.0, 8.0), Vector2(-14.0, 8.0), Vector2(0.0, 22.0), Vector2(0.0, -6.0)]:
		var cell: Vector2i = map.local_to_map(world_pos + offset)
		if interior.size != Vector2i.ZERO and not interior.has_point(cell):
			return false
		if not map.plan.is_floor(cell) or not map.is_cell_walkable(cell):
			return false
	return true


func _enter_ambush_strike() -> void:
	_attack_state = AttackState.AMBUSH_STRIKE
	_action_triggered = false
	_attack_elapsed = 0.0
	global_position = _ambush_target
	_enforce_home_room_bounds()
	_navigator.reset()
	_animated_sprite.modulate = PHANTOM_FLASH_COLOR
	var tween: Tween = create_tween()
	tween.tween_property(_animated_sprite, ^"modulate", _base_modulate, 0.22)
	play(ANIM_ATTACK_MELEE3)
	frame = AMBUSH_TELEPORT_FRAME


func _execute_ambush_cyclone() -> void:
	_ambush_impacted = true
	_ambush_telegraph.finish()
	_ambush_telegraph.position = Vector2.ZERO
	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
	boss_shake_requested.emit(3.6, 0.20)
	var center: Vector2 = get_hurtbox_position()
	var dmg: float = get_enraged_damage(_ambush_damage)
	for hero: Hero in Hero.active_heroes.duplicate():
		if not CombatAction.is_valid_target(hero):
			continue
		var diff: Vector2 = hero.get_hurtbox_position() - center
		var hit_range: float = _ambush_impact_radius + hero.get_hurtbox_radius()
		if diff.length_squared() > hit_range * hit_range:
			continue
		hero.take_damage(dmg)
		var push_dir: Vector2 = diff.normalized() if diff.length_squared() > 1.0 else Vector2.RIGHT
		hero.apply_knockback(push_dir * _ambush_knockback)
		attacked.emit(hero, dmg)


func _finish_ambush_strike() -> void:
	if _ambushes_remaining > 0:
		_attack_state = AttackState.AMBUSH_RECOVER
		_ambush_recover_remaining = _ambush_recover_time
		play(ANIM_IDLE)
		return
	_finish_attack_state()


func _get_crescent_arc_rad() -> float:
	var deg: float = _enraged_crescent_spread_deg if is_enraged else _crescent_spread_deg
	return deg_to_rad(deg + 10.0)


func _start_crescent(cd_scale: float) -> void:
	var focus: Hero = _find_closest_hero_within(_crescent_trigger_radius)
	if focus == null:
		return
	_attack_state = AttackState.CRESCENT_WINDUP
	_action_triggered = false
	_attack_elapsed = 0.0
	_crescent_timer = _crescent_cooldown * cd_scale
	var windup: float = _enraged_crescent_windup_time if is_enraged else _crescent_windup_time
	_crescent_windup_remaining = windup
	combat_state = CombatState.ATTACKING
	CombatAction.face_target(self, focus, 2.0)
	var aim: Vector2 = (focus.global_position - global_position).normalized()
	_crescent_dir = aim if aim.length_squared() > 0.01 else Vector2.RIGHT
	_crescent_telegraph.configure(_crescent_dir, _crescent_range, _get_crescent_arc_rad())
	_crescent_telegraph.start(windup, minf(0.25, windup * 0.3))
	Audio.play_sfx(Audio.Sfx.TELEGRAPH)
	boss_action_announced.emit(&"Starnatz draws a Crescent Fan!", ANNOUNCE_COLOR)
	play(ANIM_ATTACK_MELEE2)


func _enter_crescent_fire() -> void:
	_crescent_telegraph.finish()
	_attack_state = AttackState.CRESCENT_FIRE
	_action_triggered = false
	_attack_elapsed = 0.0
	play(ANIM_ATTACK_MELEE2)
	frame = CRESCENT_BRACE_FRAME + 1


func _launch_crescent_fan() -> void:
	Audio.play_sfx(Audio.Sfx.MELEE_SWOOSH)
	var count: int = _enraged_crescent_count if is_enraged else _crescent_count
	var spread_rad: float = deg_to_rad(_enraged_crescent_spread_deg if is_enraged else _crescent_spread_deg)
	var proj_speed: float = _enraged_crescent_speed if is_enraged else _crescent_speed
	var dmg: float = get_enraged_damage(_crescent_damage)
	var base_angle: float = _crescent_dir.angle()
	var origin: Vector2 = global_position + _crescent_dir * 14.0
	var parent_node: Node2D = projectiles_container if projectiles_container != null else get_parent() as Node2D

	for i: int in range(count):
		var t: float = 0.0 if count <= 1 else (float(i) / float(count - 1) - 0.5)
		var dir: Vector2 = Vector2.from_angle(base_angle + t * spread_rad)
		var wave: CrescentWave = CRESCENT_WAVE_SCENE.instantiate() as CrescentWave
		parent_node.add_child(wave)
		wave.launch(origin, dir, proj_speed, dmg, _crescent_knockback, _crescent_lifetime, self)
		wave.tree_exiting.connect(_on_wave_exiting.bind(wave))
		_active_waves.append(wave)


func _start_swipe(close_hero: Hero, cd_scale: float) -> void:
	_attack_state = AttackState.SWIPE
	_action_triggered = false
	_attack_elapsed = 0.0
	_swipe_timer = _swipe_cooldown * cd_scale
	combat_state = CombatState.ATTACKING
	CombatAction.face_target(self, close_hero, 2.0)
	play(ANIM_ATTACK_MELEE1)


func _execute_reaper_swipe() -> void:
	Audio.play_sfx(Audio.Sfx.MELEE_SWOOSH)
	var face_dir: Vector2 = Vector2.LEFT if flip_h else Vector2.RIGHT
	var dmg: float = get_enraged_damage(_swipe_damage)
	for hero: Hero in Hero.active_heroes.duplicate():
		if not CombatAction.is_valid_target(hero):
			continue
		var diff: Vector2 = hero.get_hurtbox_position() - get_hurtbox_position()
		var hit_range: float = _swipe_hit_radius + hero.get_hurtbox_radius()
		if diff.length_squared() > hit_range * hit_range:
			continue
		if diff.length_squared() > 1.0 and diff.normalized().dot(face_dir) < -0.25:
			continue
		hero.take_damage(dmg)
		var push_dir: Vector2 = diff.normalized() if diff.length_squared() > 1.0 else face_dir
		hero.apply_knockback(push_dir * _swipe_knockback)
		attacked.emit(hero, dmg)


func _on_sprite_frame_changed() -> void:
	if is_dead or _action_triggered:
		return
	if _attack_state == AttackState.AMBUSH_STRIKE and animation == ANIM_ATTACK_MELEE3 and frame >= AMBUSH_CYCLONE_FRAME:
		_action_triggered = true
		_execute_ambush_cyclone()
	elif _attack_state == AttackState.CRESCENT_FIRE and animation == ANIM_ATTACK_MELEE2 and frame >= CRESCENT_FIRE_FRAME:
		_action_triggered = true
		_launch_crescent_fan()
	elif _attack_state == AttackState.SWIPE and animation == ANIM_ATTACK_MELEE1 and frame >= SWIPE_HIT_FRAME:
		_action_triggered = true
		_execute_reaper_swipe()


func _on_animation_finished() -> void:
	if is_dead:
		super._on_animation_finished()
		return
	if _attack_state == AttackState.AMBUSH_STRIKE:
		if not _action_triggered:
			_action_triggered = true
			_execute_ambush_cyclone()
		_finish_ambush_strike()
		return
	if _attack_state == AttackState.CRESCENT_FIRE or _attack_state == AttackState.SWIPE:
		_finish_attack_state()
		return
	super._on_animation_finished()


func _finish_attack_state() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_attack_elapsed = 0.0
	_ambush_impacted = false
	combat_state = CombatState.COOLDOWN
	play(ANIM_IDLE)


func _on_wave_exiting(wave: CrescentWave) -> void:
	_active_waves.erase(wave)


func _cleanup_boss_effects() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_attack_elapsed = 0.0
	_ambushes_remaining = 0
	_ambush_impacted = false
	_ambush_telegraph.cancel()
	_crescent_telegraph.cancel()
	for wave: CrescentWave in _active_waves.duplicate():
		if is_instance_valid(wave):
			wave.cancel()
	_active_waves.clear()
	if is_dead and _boss_seal != null:
		_boss_seal.visible = false
