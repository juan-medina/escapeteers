# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Boss 1 (Elozeny): Artillery Juggernaut firing scattered cannonballs and heavy knockback stomps.
class_name Elozeny
extends Boss

enum AttackState {
	NONE,
	BARRAGE,
	STOMP,
	BLAST,
}

const CANNONBALL_STRIKE_SCENE: PackedScene = preload("res://projectile/cannonball/cannonball_strike.tscn")
const BARRAGE_SHELL_COUNT: int = 5
const PHASE2_BARRAGE_SHELL_COUNT: int = 7
const BARRAGE_IMPACT_RADIUS: float = 28.0
const BARRAGE_FLIGHT_DURATION: float = 1.65
const PHASE2_BARRAGE_FLIGHT_DURATION: float = 1.40
const BARRAGE_KNOCKBACK: float = 140.0
const BARRAGE_MIN_SPACING: float = 40.0
const BARRAGE_FIRE_FRAME: int = 6
const BARRAGE_FALLBACK_FIRE_TIME: float = 0.72
const BARRAGE_MAX_DURATION: float = 1.35
const STOMP_TRIGGER_RADIUS: float = 72.0
const STOMP_IMPACT_RADIUS: float = 66.0
const STOMP_WINDUP_TIME: float = 1.25
const PHASE2_STOMP_WINDUP_TIME: float = 1.05
const STOMP_KNOCKBACK: float = 240.0
const STOMP_MAX_DURATION: float = 1.85
const BLAST_TRIGGER_RADIUS: float = 56.0
const BLAST_HIT_RADIUS: float = 60.0
const BLAST_KNOCKBACK: float = 175.0
const BLAST_HIT_FRAME: int = 5
const BLAST_FALLBACK_HIT_TIME: float = 0.55
const BLAST_MAX_DURATION: float = 1.15
const PHASE2_COOLDOWN_MULT: float = 0.76
const ANNOUNCE_COLOR: Color = Color(1.0, 0.55, 0.25, 1.0)
const OVERHEAT_COLOR: Color = Color(1.0, 0.42, 0.20, 1.0)

var _attack_state: AttackState = AttackState.NONE
var _action_triggered: bool = false
var _attack_elapsed: float = 0.0
var _stomp_windup_remaining: float = 0.0
var _stomp_impacted: bool = false
var _barrage_timer: float = 1.4
var _stomp_timer: float = 2.6
var _blast_timer: float = 1.0

var _barrage_damage: float = 16.0
var _barrage_cooldown: float = 4.8
var _stomp_damage: float = 20.0
var _stomp_cooldown: float = 4.2
var _blast_damage: float = 12.0
var _blast_cooldown: float = 2.0
var _active_strikes: Array[CannonballStrike] = []

@onready var _stomp_telegraph: TelegraphCircle = $StompTelegraph
@onready var _boss_seal: GroundIndicator = $BossSeal


func _ready() -> void:
	boss_id = &"elozeny"
	boss_hurtbox_radius = 22.0
	boss_hurtbox_offset = Vector2(0.0, 2.0)
	super._ready()
	_refresh_skill_stats()
	_animated_sprite.frame_changed.connect(_on_sprite_frame_changed)


func set_level(new_level: int, _is_patrol: bool = false) -> void:
	super.set_level(new_level, _is_patrol)
	_refresh_skill_stats()


func _refresh_skill_stats() -> void:
	if boss_data == null or boss_data.skills.size() < 3:
		return
	var s_barrage: Dictionary = CharacterData.eval_skill(boss_data.skills[0], level)
	_barrage_damage = s_barrage[&"amount"]
	_barrage_cooldown = s_barrage[&"cooldown"]

	var s_stomp: Dictionary = CharacterData.eval_skill(boss_data.skills[1], level)
	_stomp_damage = s_stomp[&"amount"]
	_stomp_cooldown = s_stomp[&"cooldown"]

	var s_blast: Dictionary = CharacterData.eval_skill(boss_data.skills[2], level)
	_blast_damage = s_blast[&"amount"]
	_blast_cooldown = s_blast[&"cooldown"]


func _on_boss_awakened() -> void:
	_boss_seal.custom_ring_color = Color(1.0, 0.35, 0.22, 0.42)
	_barrage_timer = 1.4
	_stomp_timer = 2.6
	_blast_timer = 1.0


func _enter_phase_two() -> void:
	_animated_sprite.modulate = Color(1.85, 0.85, 0.55, 1.0)
	var tween: Tween = create_tween()
	tween.tween_property(_animated_sprite, ^"modulate", _base_modulate, 0.28)
	boss_shake_requested.emit(4.5, 0.28)
	boss_action_announced.emit(&"Elozeny overheats! Barrage intensifies!", OVERHEAT_COLOR)
	_barrage_timer = minf(_barrage_timer, 0.6)


func _is_uninterruptible() -> bool:
	return _attack_state == AttackState.STOMP or _attack_state == AttackState.BARRAGE


func _on_boss_stunned() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_stomp_impacted = false
	_attack_elapsed = 0.0
	_stomp_telegraph.cancel()
	combat_state = CombatState.COOLDOWN


func _process_boss_ai(delta: float) -> void:
	var cd_scale: float = (PHASE2_COOLDOWN_MULT if is_phase_two else 1.0) * enrage_cooldown_mult
	_barrage_timer = maxf(0.0, _barrage_timer - delta)
	_stomp_timer = maxf(0.0, _stomp_timer - delta)
	_blast_timer = maxf(0.0, _blast_timer - delta)

	_refresh_boss_target()

	if _attack_state != AttackState.NONE:
		_process_active_attack(delta)
		return

	if _stomp_timer <= 0.0 and _has_hero_within(STOMP_TRIGGER_RADIUS):
		_start_stomp(cd_scale)
		return

	if _barrage_timer <= 0.0 and _has_living_hero():
		_start_barrage(cd_scale)
		return

	if _blast_timer <= 0.0:
		var close_hero: Hero = _find_closest_hero_within(BLAST_TRIGGER_RADIUS)
		if close_hero != null:
			_start_blast(close_hero, cd_scale)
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

	if _attack_state == AttackState.STOMP:
		if not _stomp_impacted:
			_stomp_windup_remaining -= delta
			if _stomp_windup_remaining <= 0.0:
				_stomp_impacted = true
				_execute_stomp_impact()
		if _stomp_impacted and (not _animated_sprite.is_playing() or animation != ANIM_ATTACK_MELEE1 or _attack_elapsed >= STOMP_MAX_DURATION):
			_finish_attack_state()
		return

	var is_barrage: bool = _attack_state == AttackState.BARRAGE
	var anim_name: StringName = ANIM_ATTACK_RANGED1 if is_barrage else ANIM_ATTACK_MELEE2
	var trigger_frame: int = BARRAGE_FIRE_FRAME if is_barrage else BLAST_HIT_FRAME
	var fallback_time: float = BARRAGE_FALLBACK_FIRE_TIME if is_barrage else BLAST_FALLBACK_HIT_TIME
	var max_dur: float = BARRAGE_MAX_DURATION if is_barrage else BLAST_MAX_DURATION
	if not _action_triggered and (_attack_elapsed >= fallback_time or (animation == anim_name and frame >= trigger_frame)):
		_action_triggered = true
		if is_barrage:
			_launch_barrage_shells()
		else:
			_execute_shield_blast()
	if not _animated_sprite.is_playing() or animation != anim_name or _attack_elapsed >= max_dur:
		if not _action_triggered:
			_action_triggered = true
			if is_barrage:
				_launch_barrage_shells()
			else:
				_execute_shield_blast()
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


func _start_stomp(cd_scale: float) -> void:
	_attack_state = AttackState.STOMP
	_action_triggered = false
	_attack_elapsed = 0.0
	_stomp_impacted = false
	var windup: float = PHASE2_STOMP_WINDUP_TIME if is_phase_two else STOMP_WINDUP_TIME
	_stomp_windup_remaining = windup
	_stomp_timer = _stomp_cooldown * cd_scale
	combat_state = CombatState.ATTACKING
	_stomp_telegraph.radius = STOMP_IMPACT_RADIUS
	_stomp_telegraph.start(windup, minf(0.25, windup * 0.30))
	Audio.play_sfx(Audio.Sfx.TELEGRAPH)
	boss_action_announced.emit(&"Elozeny prepares a heavy stomp!", ANNOUNCE_COLOR)
	play(ANIM_ATTACK_MELEE1)


func _execute_stomp_impact() -> void:
	_stomp_telegraph.finish()
	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
	boss_shake_requested.emit(4.0, 0.22)
	var center: Vector2 = _stomp_telegraph.global_position
	var dmg: float = get_enraged_damage(_stomp_damage)
	for hero: Hero in Hero.active_heroes.duplicate():
		if not CombatAction.is_valid_target(hero):
			continue
		var hit_range: float = STOMP_IMPACT_RADIUS + hero.get_hurtbox_radius()
		if center.distance_squared_to(hero.get_hurtbox_position()) <= hit_range * hit_range:
			hero.take_damage(dmg)
			var push_dir: Vector2 = (hero.global_position - center).normalized()
			if push_dir.length_squared() < 0.01:
				push_dir = Vector2.RIGHT
			hero.apply_knockback(push_dir * STOMP_KNOCKBACK)
			attacked.emit(hero, dmg)


func _start_barrage(cd_scale: float) -> void:
	_attack_state = AttackState.BARRAGE
	_action_triggered = false
	_attack_elapsed = 0.0
	_barrage_timer = _barrage_cooldown * cd_scale
	combat_state = CombatState.ATTACKING
	if CombatAction.is_valid_target(target):
		CombatAction.face_target(self, target, 2.0)
	Audio.play_sfx(Audio.Sfx.TELEGRAPH)
	boss_action_announced.emit(&"Elozeny launches cannon barrage!", ANNOUNCE_COLOR)
	play(ANIM_ATTACK_RANGED1)


func _launch_barrage_shells() -> void:
	var living: Array[Hero] = []
	var leader_hero: Hero = null
	for hero: Hero in Hero.active_heroes:
		if not CombatAction.is_valid_target(hero):
			continue
		living.append(hero)
		if hero.is_player:
			leader_hero = hero
	if living.is_empty():
		return

	var shell_count: int = PHASE2_BARRAGE_SHELL_COUNT if is_phase_two else BARRAGE_SHELL_COUNT
	var flight_time: float = PHASE2_BARRAGE_FLIGHT_DURATION if is_phase_two else BARRAGE_FLIGHT_DURATION
	var targets: Array[Vector2] = []
	var origin: Vector2 = get_spawn_position() + Vector2(-18.0 if flip_h else 18.0, -6.0)
	var min_spacing_sq: float = BARRAGE_MIN_SPACING * BARRAGE_MIN_SPACING

	for i: int in range(shell_count):
		var anchor_hero: Hero = leader_hero if (i == 0 and leader_hero != null) else living[randi() % living.size()]
		var jitter_radius: float = 10.0 if i == 0 else 34.0
		var chosen_pos: Vector2 = _pick_barrage_point(anchor_hero.global_position, jitter_radius, targets, min_spacing_sq)
		targets.append(chosen_pos)

	var dmg: float = get_enraged_damage(_barrage_damage)
	var parent_node: Node2D = projectiles_container if projectiles_container != null else get_parent() as Node2D
	for target_pos: Vector2 in targets:
		var strike: CannonballStrike = CANNONBALL_STRIKE_SCENE.instantiate() as CannonballStrike
		parent_node.add_child(strike)
		strike.launch(origin, target_pos, BARRAGE_IMPACT_RADIUS, flight_time, dmg, BARRAGE_KNOCKBACK, self)
		strike.tree_exiting.connect(_on_strike_exiting.bind(strike))
		_active_strikes.append(strike)

	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
	boss_shake_requested.emit(2.2, 0.14)


func _pick_barrage_point(anchor_pos: Vector2, jitter_radius: float, existing: Array[Vector2], min_spacing_sq: float) -> Vector2:
	var best_pos: Vector2 = _clamp_barrage_to_room(anchor_pos)
	for _attempt: int in range(8):
		var offset: Vector2 = Vector2.from_angle(randf() * TAU) * randf_range(0.0, jitter_radius)
		var cand: Vector2 = _clamp_barrage_to_room(anchor_pos + offset)
		var spaced: bool = true
		for prev: Vector2 in existing:
			if cand.distance_squared_to(prev) < min_spacing_sq:
				spaced = false
				break
		if spaced:
			return cand
		best_pos = cand
	return best_pos


func _clamp_barrage_to_room(world_pos: Vector2) -> Vector2:
	var clamped: Vector2 = world_pos
	if home_room != Rect2i() and map != null:
		clamped = _clamp_to_home_room(world_pos)
	if map != null:
		clamped = map.clamp_to_walkable(clamped)
	return clamped


func _start_blast(close_hero: Hero, cd_scale: float) -> void:
	_attack_state = AttackState.BLAST
	_action_triggered = false
	_attack_elapsed = 0.0
	_blast_timer = _blast_cooldown * cd_scale
	combat_state = CombatState.ATTACKING
	CombatAction.face_target(self, close_hero, 2.0)
	play(ANIM_ATTACK_MELEE2)


func _execute_shield_blast() -> void:
	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
	var face_dir: Vector2 = Vector2.LEFT if flip_h else Vector2.RIGHT
	var dmg: float = get_enraged_damage(_blast_damage)
	for hero: Hero in Hero.active_heroes.duplicate():
		if not CombatAction.is_valid_target(hero):
			continue
		var diff: Vector2 = hero.get_hurtbox_position() - get_hurtbox_position()
		var hit_range: float = BLAST_HIT_RADIUS + hero.get_hurtbox_radius()
		if diff.length_squared() > hit_range * hit_range:
			continue
		if diff.length_squared() > 1.0 and diff.normalized().dot(face_dir) < -0.25:
			continue
		hero.take_damage(dmg)
		var push_dir: Vector2 = diff.normalized() if diff.length_squared() > 1.0 else face_dir
		hero.apply_knockback(push_dir * BLAST_KNOCKBACK)
		attacked.emit(hero, dmg)


func _on_sprite_frame_changed() -> void:
	if is_dead or _action_triggered:
		return
	if _attack_state == AttackState.BARRAGE and animation == ANIM_ATTACK_RANGED1 and frame >= BARRAGE_FIRE_FRAME:
		_action_triggered = true
		_launch_barrage_shells()
	elif _attack_state == AttackState.BLAST and animation == ANIM_ATTACK_MELEE2 and frame >= BLAST_HIT_FRAME:
		_action_triggered = true
		_execute_shield_blast()


func _on_animation_finished() -> void:
	if is_dead:
		super._on_animation_finished()
		return
	if _attack_state == AttackState.STOMP:
		if _stomp_impacted:
			_finish_attack_state()
		return
	if _attack_state == AttackState.BARRAGE or _attack_state == AttackState.BLAST:
		_finish_attack_state()
		return
	super._on_animation_finished()


func _finish_attack_state() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_attack_elapsed = 0.0
	combat_state = CombatState.COOLDOWN
	play(ANIM_IDLE)


func _on_strike_exiting(strike: CannonballStrike) -> void:
	_active_strikes.erase(strike)


func _cleanup_boss_effects() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_attack_elapsed = 0.0
	_stomp_impacted = false
	_stomp_telegraph.cancel()
	for strike: CannonballStrike in _active_strikes.duplicate():
		if is_instance_valid(strike):
			strike.cancel()
	_active_strikes.clear()
	if is_dead and _boss_seal != null:
		_boss_seal.visible = false
