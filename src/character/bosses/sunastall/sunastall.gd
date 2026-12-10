# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Boss 7 (Sunastall): Solar Pillar Caster weaving radial flame crosses, pursuit flares, and arena blinks.
class_name Sunastall
extends Boss

enum AttackState {
	NONE,
	CROSS,
	PURSUIT,
	REPEL,
	BLINK,
}

const SOLAR_PILLAR_SCENE: PackedScene = preload("res://projectile/solar_pillar/solar_pillar.tscn")
const CAST_FIRE_FRAME: int = 3
const CAST_FALLBACK_TIME: float = 0.42
const CAST_MAX_DURATION: float = 1.05
const REPEL_HIT_FRAME: int = 4
const REPEL_FALLBACK_TIME: float = 0.46
const REPEL_MAX_DURATION: float = 1.05
const ANNOUNCE_COLOR: Color = Color(1.0, 0.72, 0.24, 1.0)
const BLINK_FLASH_COLOR: Color = Color(1.85, 1.45, 0.75, 1.0)

var _attack_state: AttackState = AttackState.NONE
var _action_triggered: bool = false
var _attack_elapsed: float = 0.0
var _blink_windup_remaining: float = 0.0
var _blink_target: Vector2 = Vector2.ZERO

var _cross_timer: float = 1.6
var _pursuit_timer: float = 3.0
var _repel_timer: float = 1.4
var _blink_timer: float = 9.0
var _cross_use_diagonal: bool = false

var _enraged_cross_pending: bool = false
var _enraged_cross_delay_remaining: float = 0.0
var _enraged_cross_diagonal: bool = false

var _pursuit_flares_remaining: int = 0
var _pursuit_step_timer: float = 0.0

var _cross_ring_distances: Array[float] = [52.0, 108.0, 164.0]
var _cross_ring_stagger: float = 0.08
var _cross_impact_radius: float = 28.0
var _cross_windup_time: float = 1.15
var _enraged_cross_windup_time: float = 0.98
var _cross_followup_delay: float = 0.95
var _cross_knockback: float = 120.0
var _cross_initial_delay: float = 1.6
var _cross_enraged_timer_cap: float = 0.7

var _pursuit_count: int = 3
var _enraged_pursuit_count: int = 5
var _pursuit_interval: float = 0.52
var _enraged_pursuit_interval: float = 0.42
var _pursuit_impact_radius: float = 28.0
var _pursuit_windup_time: float = 1.05
var _enraged_pursuit_windup_time: float = 0.92
var _pursuit_knockback: float = 110.0
var _pursuit_initial_delay: float = 3.0

var _repel_trigger_radius: float = 56.0
var _repel_hit_radius: float = 64.0
var _repel_knockback: float = 185.0
var _repel_initial_delay: float = 1.4

var _blink_cooldown: float = 11.0
var _enraged_blink_cooldown: float = 9.0
var _blink_windup_time: float = 0.65
var _blink_min_dist: float = 120.0
var _blink_max_dist: float = 220.0
var _blink_initial_delay: float = 9.0

var _cross_damage: float = 13.5
var _cross_cooldown: float = 5.4
var _pursuit_damage: float = 12.5
var _pursuit_cooldown: float = 6.2
var _repel_damage: float = 10.0
var _repel_cooldown: float = 2.5

var _active_pillars: Array[SolarPillar] = []

@onready var _blink_telegraph: TelegraphCircle = $BlinkTelegraph
@onready var _boss_seal: GroundIndicator = $BossSeal


func _ready() -> void:
	boss_id = &"sunastall"
	boss_hurtbox_radius = 20.0
	boss_hurtbox_offset = Vector2(0.0, 2.0)
	super._ready()
	_apply_tuning()
	_refresh_skill_stats()
	_animated_sprite.frame_changed.connect(_on_sprite_frame_changed)


func _apply_tuning() -> void:
	if boss_data == null:
		return
	var cr: Dictionary = CharacterData.req_dict(boss_data.tuning, &"cross")
	_cross_ring_distances = CharacterData.req_float_array(cr, &"ring_distances")
	_cross_ring_stagger = CharacterData.req_float(cr, &"ring_stagger")
	_cross_impact_radius = CharacterData.req_float(cr, &"impact_radius")
	_cross_windup_time = CharacterData.req_float(cr, &"windup_time")
	_enraged_cross_windup_time = CharacterData.req_float(cr, &"enraged_windup_time")
	_cross_followup_delay = CharacterData.req_float(cr, &"followup_delay")
	_cross_knockback = CharacterData.req_float(cr, &"knockback")
	_cross_initial_delay = CharacterData.req_float(cr, &"initial_delay")
	_cross_enraged_timer_cap = CharacterData.req_float(cr, &"enraged_timer_cap")

	var pu: Dictionary = CharacterData.req_dict(boss_data.tuning, &"pursuit")
	_pursuit_count = CharacterData.req_int(pu, &"count")
	_enraged_pursuit_count = CharacterData.req_int(pu, &"enraged_count")
	_pursuit_interval = CharacterData.req_float(pu, &"interval")
	_enraged_pursuit_interval = CharacterData.req_float(pu, &"enraged_interval")
	_pursuit_impact_radius = CharacterData.req_float(pu, &"impact_radius")
	_pursuit_windup_time = CharacterData.req_float(pu, &"windup_time")
	_enraged_pursuit_windup_time = CharacterData.req_float(pu, &"enraged_windup_time")
	_pursuit_knockback = CharacterData.req_float(pu, &"knockback")
	_pursuit_initial_delay = CharacterData.req_float(pu, &"initial_delay")

	var rp: Dictionary = CharacterData.req_dict(boss_data.tuning, &"repel")
	_repel_trigger_radius = CharacterData.req_float(rp, &"trigger_radius")
	_repel_hit_radius = CharacterData.req_float(rp, &"hit_radius")
	_repel_knockback = CharacterData.req_float(rp, &"knockback")
	_repel_initial_delay = CharacterData.req_float(rp, &"initial_delay")

	var bl: Dictionary = CharacterData.req_dict(boss_data.tuning, &"blink")
	_blink_cooldown = CharacterData.req_float(bl, &"cooldown")
	_enraged_blink_cooldown = CharacterData.req_float(bl, &"enraged_cooldown")
	_blink_windup_time = CharacterData.req_float(bl, &"windup_time")
	_blink_min_dist = CharacterData.req_float(bl, &"min_dist")
	_blink_max_dist = CharacterData.req_float(bl, &"max_dist")
	_blink_initial_delay = CharacterData.req_float(bl, &"initial_delay")

	_cross_timer = _cross_initial_delay
	_pursuit_timer = _pursuit_initial_delay
	_repel_timer = _repel_initial_delay
	_blink_timer = _blink_initial_delay


func set_level(new_level: int, _is_patrol: bool = false) -> void:
	super.set_level(new_level, _is_patrol)
	_refresh_skill_stats()


func _refresh_skill_stats() -> void:
	if boss_data == null or boss_data.skills.size() < 3:
		return
	var s_cross: Dictionary = CharacterData.eval_skill(boss_data.skills[0], level)
	_cross_damage = s_cross[&"amount"]
	_cross_cooldown = s_cross[&"cooldown"]

	var s_pursuit: Dictionary = CharacterData.eval_skill(boss_data.skills[1], level)
	_pursuit_damage = s_pursuit[&"amount"]
	_pursuit_cooldown = s_pursuit[&"cooldown"]

	var s_repel: Dictionary = CharacterData.eval_skill(boss_data.skills[2], level)
	_repel_damage = s_repel[&"amount"]
	_repel_cooldown = s_repel[&"cooldown"]


func _on_boss_awakened() -> void:
	_boss_seal.custom_ring_color = Color(1.0, 0.72, 0.24, 0.42)
	_cross_timer = _cross_initial_delay
	_pursuit_timer = _pursuit_initial_delay
	_repel_timer = _repel_initial_delay
	_blink_timer = _blink_initial_delay
	_cross_use_diagonal = false
	_enraged_cross_pending = false
	_pursuit_flares_remaining = 0


func _on_boss_enraged() -> void:
	_cross_timer = minf(_cross_timer, _cross_enraged_timer_cap)


func _is_uninterruptible() -> bool:
	return _attack_state == AttackState.CROSS or _attack_state == AttackState.BLINK


func _on_boss_stunned() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_attack_elapsed = 0.0
	_blink_telegraph.cancel()
	combat_state = CombatState.COOLDOWN


func _process_boss_ai(delta: float) -> void:
	var cd_scale: float = enrage_cooldown_mult
	_cross_timer = maxf(0.0, _cross_timer - delta)
	_pursuit_timer = maxf(0.0, _pursuit_timer - delta)
	_repel_timer = maxf(0.0, _repel_timer - delta)
	_blink_timer = maxf(0.0, _blink_timer - delta)

	_process_pending_sequences(delta)
	_refresh_boss_target()

	if _attack_state != AttackState.NONE:
		_process_active_attack(delta)
		return

	if _cross_timer <= 0.0 and _has_living_hero():
		_start_cross(cd_scale)
		return

	if _pursuit_timer <= 0.0 and _pursuit_flares_remaining <= 0 and _has_living_hero():
		_start_pursuit(cd_scale)
		return

	if _repel_timer <= 0.0:
		var close_hero: Hero = _find_closest_hero_within(_repel_trigger_radius)
		if close_hero != null:
			_start_repel(close_hero, cd_scale)
			return

	if _blink_timer <= 0.0 and CombatAction.is_valid_target(target):
		_start_blink(cd_scale)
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


func _process_pending_sequences(delta: float) -> void:
	if _enraged_cross_pending:
		_enraged_cross_delay_remaining -= delta
		if _enraged_cross_delay_remaining <= 0.0:
			_enraged_cross_pending = false
			_spawn_solar_cross_wave(_enraged_cross_diagonal)

	if _pursuit_flares_remaining > 0:
		_pursuit_step_timer -= delta
		if _pursuit_step_timer <= 0.0:
			_pursuit_flares_remaining -= 1
			_pursuit_step_timer = _enraged_pursuit_interval if is_enraged else _pursuit_interval
			_spawn_pursuit_flare()


func _process_active_attack(delta: float) -> void:
	_attack_elapsed += delta
	velocity = _knockback_velocity * 0.35
	if velocity.length_squared() > 1.0:
		move_and_slide()
		_enforce_home_room_bounds()

	if _attack_state == AttackState.BLINK:
		_blink_telegraph.global_position = _blink_target
		_blink_windup_remaining -= delta
		if _blink_windup_remaining <= 0.0:
			_execute_blink()
		return

	var is_repel: bool = _attack_state == AttackState.REPEL
	var anim_name: StringName = ANIM_ATTACK_MELEE1 if is_repel else ANIM_ATTACK_RANGED1
	var trigger_frame: int = REPEL_HIT_FRAME if is_repel else CAST_FIRE_FRAME
	var fallback_time: float = REPEL_FALLBACK_TIME if is_repel else CAST_FALLBACK_TIME
	var max_dur: float = REPEL_MAX_DURATION if is_repel else CAST_MAX_DURATION

	if not _action_triggered and (_attack_elapsed >= fallback_time or (animation == anim_name and frame >= trigger_frame)):
		_action_triggered = true
		_fire_current_attack()
	if not _animated_sprite.is_playing() or animation != anim_name or _attack_elapsed >= max_dur:
		if not _action_triggered:
			_action_triggered = true
			_fire_current_attack()
		_finish_attack_state()


func _fire_current_attack() -> void:
	match _attack_state:
		AttackState.CROSS:
			_execute_solar_cross()
		AttackState.PURSUIT:
			_begin_pursuit_sequence()
		AttackState.REPEL:
			_execute_sunburst_repel()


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


func _start_cross(cd_scale: float) -> void:
	_attack_state = AttackState.CROSS
	_action_triggered = false
	_attack_elapsed = 0.0
	_cross_timer = _cross_cooldown * cd_scale
	combat_state = CombatState.ATTACKING
	if CombatAction.is_valid_target(target):
		CombatAction.face_target(self, target, 2.0)
	Audio.play_sfx(Audio.Sfx.TELEGRAPH)
	boss_action_announced.emit(&"Sunastall summons a Solar Cross!", ANNOUNCE_COLOR)
	play(ANIM_ATTACK_RANGED1)


func _execute_solar_cross() -> void:
	var use_diag: bool = _cross_use_diagonal
	_cross_use_diagonal = not _cross_use_diagonal
	_spawn_solar_cross_wave(use_diag)
	if is_enraged:
		_enraged_cross_pending = true
		_enraged_cross_delay_remaining = _cross_followup_delay
		_enraged_cross_diagonal = not use_diag


func _spawn_solar_cross_wave(diagonal: bool) -> void:
	var base_angle: float = PI * 0.25 if diagonal else 0.0
	var base_windup: float = _enraged_cross_windup_time if is_enraged else _cross_windup_time
	var dmg: float = get_enraged_damage(_cross_damage)
	var parent_node: Node2D = projectiles_container if projectiles_container != null else get_parent() as Node2D
	var origin: Vector2 = global_position

	for ring_idx: int in range(_cross_ring_distances.size()):
		var dist: float = _cross_ring_distances[ring_idx]
		var windup: float = base_windup + float(ring_idx) * _cross_ring_stagger
		var ring_sfx_played: bool = false
		for arm: int in range(4):
			var angle: float = base_angle + float(arm) * (PI * 0.5)
			var pos: Vector2 = origin + Vector2.from_angle(angle) * dist
			if not _is_valid_pillar_pos(pos):
				continue
			var pillar: SolarPillar = SOLAR_PILLAR_SCENE.instantiate() as SolarPillar
			parent_node.add_child(pillar)
			pillar.launch(pos, _cross_impact_radius, windup, dmg, _cross_knockback, self, not ring_sfx_played)
			pillar.tree_exiting.connect(_on_pillar_exiting.bind(pillar))
			_active_pillars.append(pillar)
			ring_sfx_played = true


func _start_pursuit(cd_scale: float) -> void:
	_attack_state = AttackState.PURSUIT
	_action_triggered = false
	_attack_elapsed = 0.0
	_pursuit_timer = _pursuit_cooldown * cd_scale
	combat_state = CombatState.ATTACKING
	if CombatAction.is_valid_target(target):
		CombatAction.face_target(self, target, 2.0)
	Audio.play_sfx(Audio.Sfx.TELEGRAPH)
	boss_action_announced.emit(&"Sunastall rains Pursuit Flares!", ANNOUNCE_COLOR)
	play(ANIM_ATTACK_RANGED1)


func _begin_pursuit_sequence() -> void:
	var total: int = _enraged_pursuit_count if is_enraged else _pursuit_count
	_spawn_pursuit_flare()
	_pursuit_flares_remaining = maxi(0, total - 1)
	_pursuit_step_timer = _enraged_pursuit_interval if is_enraged else _pursuit_interval


func _spawn_pursuit_flare() -> void:
	var leader_hero: Hero = _find_player_leader()
	if leader_hero == null:
		_pursuit_flares_remaining = 0
		return
	var target_pos: Vector2 = leader_hero.global_position
	if map != null:
		target_pos = map.clamp_to_walkable(target_pos, home_room, 1, global_position)
	var windup: float = _enraged_pursuit_windup_time if is_enraged else _pursuit_windup_time
	var dmg: float = get_enraged_damage(_pursuit_damage)
	var parent_node: Node2D = projectiles_container if projectiles_container != null else get_parent() as Node2D
	var pillar: SolarPillar = SOLAR_PILLAR_SCENE.instantiate() as SolarPillar
	parent_node.add_child(pillar)
	pillar.launch(target_pos, _pursuit_impact_radius, windup, dmg, _pursuit_knockback, self, true)
	pillar.tree_exiting.connect(_on_pillar_exiting.bind(pillar))
	_active_pillars.append(pillar)


func _start_repel(close_hero: Hero, cd_scale: float) -> void:
	_attack_state = AttackState.REPEL
	_action_triggered = false
	_attack_elapsed = 0.0
	_repel_timer = _repel_cooldown * cd_scale
	combat_state = CombatState.ATTACKING
	CombatAction.face_target(self, close_hero, 2.0)
	play(ANIM_ATTACK_MELEE1)


func _execute_sunburst_repel() -> void:
	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
	var center: Vector2 = get_hurtbox_position()
	var dmg: float = get_enraged_damage(_repel_damage)
	for hero: Hero in Hero.active_heroes.duplicate():
		if not CombatAction.is_valid_target(hero):
			continue
		var diff: Vector2 = hero.get_hurtbox_position() - center
		var hit_range: float = _repel_hit_radius + hero.get_hurtbox_radius()
		if diff.length_squared() > hit_range * hit_range:
			continue
		hero.take_damage(dmg)
		var push_dir: Vector2 = diff.normalized() if diff.length_squared() > 1.0 else Vector2.RIGHT
		hero.apply_knockback(push_dir * _repel_knockback)
		attacked.emit(hero, dmg)


func _start_blink(cd_scale: float) -> void:
	var dest: Vector2 = _pick_blink_destination()
	if dest == Vector2.ZERO:
		_blink_timer = 3.0
		return
	_attack_state = AttackState.BLINK
	_action_triggered = false
	_attack_elapsed = 0.0
	_blink_target = dest
	_blink_windup_remaining = _blink_windup_time
	var base_cd: float = _enraged_blink_cooldown if is_enraged else _blink_cooldown
	_blink_timer = base_cd * cd_scale
	combat_state = CombatState.ATTACKING
	_blink_telegraph.global_position = dest
	_blink_telegraph.radius = 28.0
	_blink_telegraph.start(_blink_windup_time, minf(0.20, _blink_windup_time * 0.3))
	Audio.play_sfx(Audio.Sfx.TELEGRAPH)
	play(ANIM_IDLE)


func _execute_blink() -> void:
	_blink_telegraph.finish()
	_blink_telegraph.position = Vector2.ZERO
	global_position = _blink_target
	_enforce_home_room_bounds()
	_navigator.reset()
	_animated_sprite.modulate = BLINK_FLASH_COLOR
	var tween: Tween = create_tween()
	tween.tween_property(_animated_sprite, ^"modulate", _base_modulate, 0.25)
	_finish_attack_state()


func _pick_blink_destination() -> Vector2:
	if map == null or home_room.size == Vector2i.ZERO:
		return Vector2.ZERO
	var leader_hero: Hero = _find_player_leader()
	var anchor: Vector2 = leader_hero.global_position if leader_hero != null else global_position
	var away_angle: float = (global_position - anchor).angle()
	var inner: Rect2i = home_room.grow(-2)
	if inner.size.x <= 0 or inner.size.y <= 0:
		return Vector2.ZERO

	var best_pos: Vector2 = Vector2.ZERO
	var best_score: float = -INF
	for step: int in range(8):
		var angle: float = away_angle + randf_range(-PI * 0.65, PI * 0.65) + float(step) * 0.35
		var dist: float = randf_range(_blink_min_dist, _blink_max_dist)
		var cand: Vector2 = map.clamp_to_walkable(anchor + Vector2.from_angle(angle) * dist, home_room, 2, global_position)
		if not _is_valid_blink_footprint(cand):
			continue
		var d_self_sq: float = cand.distance_squared_to(global_position)
		if d_self_sq < 64.0 * 64.0:
			continue
		var d_anchor: float = cand.distance_to(anchor)
		if d_anchor > best_score:
			best_score = d_anchor
			best_pos = cand
	return best_pos


func _is_valid_blink_footprint(world_pos: Vector2) -> bool:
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


func _is_valid_pillar_pos(world_pos: Vector2) -> bool:
	if map == null:
		return true
	var cell: Vector2i = map.local_to_map(world_pos)
	if home_room.size != Vector2i.ZERO and not home_room.grow(-1).has_point(cell):
		return false
	return map.is_cell_walkable(cell)


func _on_sprite_frame_changed() -> void:
	if is_dead or _action_triggered:
		return
	if (_attack_state == AttackState.CROSS or _attack_state == AttackState.PURSUIT) and animation == ANIM_ATTACK_RANGED1 and frame >= CAST_FIRE_FRAME:
		_action_triggered = true
		_fire_current_attack()
	elif _attack_state == AttackState.REPEL and animation == ANIM_ATTACK_MELEE1 and frame >= REPEL_HIT_FRAME:
		_action_triggered = true
		_execute_sunburst_repel()


func _on_animation_finished() -> void:
	if is_dead:
		super._on_animation_finished()
		return
	if _attack_state == AttackState.CROSS or _attack_state == AttackState.PURSUIT or _attack_state == AttackState.REPEL:
		_finish_attack_state()
		return
	super._on_animation_finished()


func _finish_attack_state() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_attack_elapsed = 0.0
	combat_state = CombatState.COOLDOWN
	play(ANIM_IDLE)


func _on_pillar_exiting(pillar: SolarPillar) -> void:
	_active_pillars.erase(pillar)


func _cleanup_boss_effects() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_attack_elapsed = 0.0
	_enraged_cross_pending = false
	_pursuit_flares_remaining = 0
	_blink_telegraph.cancel()
	for pillar: SolarPillar in _active_pillars.duplicate():
		if is_instance_valid(pillar):
			pillar.cancel()
	_active_pillars.clear()
	if is_dead and _boss_seal != null:
		_boss_seal.visible = false
