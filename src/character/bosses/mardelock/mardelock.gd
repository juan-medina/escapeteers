# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Boss 3 (Mardelock): Undead Warlord combining wide sweeping arc cleaves with edge-spawned skeleton waves.
class_name Mardelock
extends Boss

enum AttackState {
	NONE,
	SWEEP,
	SLAM,
	SUMMON,
	THRUST,
}

const SWEEP_BRACE_FRAME: int = 4
const SWEEP_RELEASE_FRAME: int = 5
const SWEEP_MAX_DURATION: float = 1.75

const SLAM_BRACE_FRAME: int = 5
const SLAM_RELEASE_FRAME: int = 6
const SLAM_MAX_DURATION: float = 1.85

const SUMMON_MAX_DURATION: float = 1.25

const THRUST_HIT_FRAME: int = 4
const THRUST_FALLBACK_HIT_TIME: float = 0.46
const THRUST_MAX_DURATION: float = 1.05

const ANNOUNCE_COLOR: Color = Color(0.42, 0.92, 0.58, 1.0)
const WRATH_COLOR: Color = Color(0.32, 1.0, 0.52, 1.0)

var _attack_state: AttackState = AttackState.NONE
var _action_triggered: bool = false
var _attack_elapsed: float = 0.0
var _sweep_windup_remaining: float = 0.0
var _sweep_impacted: bool = false
var _sweep_dir: Vector2 = Vector2.RIGHT
var _slam_windup_remaining: float = 0.0
var _slam_impacted: bool = false
var _summon_windup_remaining: float = 0.0
var _summon_triggered: bool = false

var _summon_timer: float = 1.4
var _sweep_timer: float = 1.8
var _slam_timer: float = 3.2
var _thrust_timer: float = 1.2

var _sweep_trigger_radius: float = 92.0
var _sweep_radius: float = 86.0
var _enraged_sweep_radius: float = 94.0
var _sweep_arc_angle: float = 2.53
var _enraged_sweep_arc_angle: float = 3.05
var _sweep_windup_time: float = 1.15
var _enraged_sweep_windup_time: float = 0.95
var _sweep_knockback: float = 210.0
var _sweep_initial_delay: float = 1.8

var _slam_trigger_radius: float = 76.0
var _slam_impact_radius: float = 62.0
var _slam_forward_offset: float = 28.0
var _slam_windup_time: float = 1.20
var _enraged_slam_windup_time: float = 1.00
var _slam_knockback: float = 240.0
var _slam_initial_delay: float = 3.2

var _summon_windup_time: float = 0.85
var _summon_wave_count: int = 3
var _enraged_summon_wave_count: int = 4
var _summon_wave_bonus_per_wing: int = 1
var _summon_min_leader_dist: float = 56.0
var _summon_min_spacing: float = 34.0
var _summon_initial_delay: float = 1.4
var _summon_enraged_timer_cap: float = 0.8

var _thrust_trigger_radius: float = 58.0
var _thrust_hit_radius: float = 66.0
var _thrust_cooldown: float = 2.4
var _thrust_damage_mult: float = 0.65
var _thrust_knockback: float = 150.0
var _thrust_initial_delay: float = 1.2

var _sweep_damage: float = 15.0
var _sweep_cooldown: float = 4.6
var _slam_damage: float = 18.0
var _slam_cooldown: float = 5.4
var _summon_cooldown: float = 7.8

@onready var _sweep_telegraph: TelegraphArc = $SweepTelegraph
@onready var _slam_telegraph: TelegraphCircle = $SlamTelegraph
@onready var _boss_seal: GroundIndicator = $BossSeal


func _ready() -> void:
	boss_id = &"mardelock"
	boss_hurtbox_radius = 22.0
	boss_hurtbox_offset = Vector2(0.0, 2.0)
	super._ready()
	_apply_tuning()
	_refresh_skill_stats()
	_animated_sprite.frame_changed.connect(_on_sprite_frame_changed)


func _apply_tuning() -> void:
	if boss_data == null:
		return
	var sw: Dictionary = CharacterData.req_dict(boss_data.tuning, &"sweep")
	_sweep_trigger_radius = CharacterData.req_float(sw, &"trigger_radius")
	_sweep_radius = CharacterData.req_float(sw, &"radius")
	_enraged_sweep_radius = CharacterData.req_float(sw, &"enraged_radius")
	_sweep_arc_angle = CharacterData.req_float(sw, &"arc_angle")
	_enraged_sweep_arc_angle = CharacterData.req_float(sw, &"enraged_arc_angle")
	_sweep_windup_time = CharacterData.req_float(sw, &"windup_time")
	_enraged_sweep_windup_time = CharacterData.req_float(sw, &"enraged_windup_time")
	_sweep_knockback = CharacterData.req_float(sw, &"knockback")
	_sweep_initial_delay = CharacterData.req_float(sw, &"initial_delay")

	var sl: Dictionary = CharacterData.req_dict(boss_data.tuning, &"slam")
	_slam_trigger_radius = CharacterData.req_float(sl, &"trigger_radius")
	_slam_impact_radius = CharacterData.req_float(sl, &"impact_radius")
	_slam_forward_offset = CharacterData.req_float(sl, &"forward_offset")
	_slam_windup_time = CharacterData.req_float(sl, &"windup_time")
	_enraged_slam_windup_time = CharacterData.req_float(sl, &"enraged_windup_time")
	_slam_knockback = CharacterData.req_float(sl, &"knockback")
	_slam_initial_delay = CharacterData.req_float(sl, &"initial_delay")

	var su: Dictionary = CharacterData.req_dict(boss_data.tuning, &"summon")
	_summon_windup_time = CharacterData.req_float(su, &"windup_time")
	_summon_wave_count = CharacterData.req_int(su, &"wave_count")
	_enraged_summon_wave_count = CharacterData.req_int(su, &"enraged_wave_count")
	_summon_wave_bonus_per_wing = CharacterData.req_int(su, &"wave_bonus_per_wing")
	_summon_min_leader_dist = CharacterData.req_float(su, &"min_leader_dist")
	_summon_min_spacing = CharacterData.req_float(su, &"min_spacing")
	_summon_initial_delay = CharacterData.req_float(su, &"initial_delay")
	_summon_enraged_timer_cap = CharacterData.req_float(su, &"enraged_timer_cap")

	var th: Dictionary = CharacterData.req_dict(boss_data.tuning, &"thrust")
	_thrust_trigger_radius = CharacterData.req_float(th, &"trigger_radius")
	_thrust_hit_radius = CharacterData.req_float(th, &"hit_radius")
	_thrust_cooldown = CharacterData.req_float(th, &"cooldown")
	_thrust_damage_mult = CharacterData.req_float(th, &"damage_mult")
	_thrust_knockback = CharacterData.req_float(th, &"knockback")
	_thrust_initial_delay = CharacterData.req_float(th, &"initial_delay")
	_summon_timer = _summon_initial_delay
	_sweep_timer = _sweep_initial_delay
	_slam_timer = _slam_initial_delay
	_thrust_timer = _thrust_initial_delay


func set_level(new_level: int, _is_patrol: bool = false) -> void:
	super.set_level(new_level, _is_patrol)
	_refresh_skill_stats()


func _refresh_skill_stats() -> void:
	if boss_data == null or boss_data.skills.size() < 3:
		return
	var s_sweep: Dictionary = CharacterData.eval_skill(boss_data.skills[0], level)
	_sweep_damage = s_sweep[&"amount"]
	_sweep_cooldown = s_sweep[&"cooldown"]

	var s_slam: Dictionary = CharacterData.eval_skill(boss_data.skills[1], level)
	_slam_damage = s_slam[&"amount"]
	_slam_cooldown = s_slam[&"cooldown"]

	var s_summon: Dictionary = CharacterData.eval_skill(boss_data.skills[2], level)
	_summon_cooldown = s_summon[&"cooldown"]


func _on_boss_awakened() -> void:
	_boss_seal.custom_ring_color = Color(0.32, 0.85, 0.48, 0.42)
	_summon_timer = _summon_initial_delay
	_sweep_timer = _sweep_initial_delay
	_slam_timer = _slam_initial_delay
	_thrust_timer = _thrust_initial_delay


func _on_boss_enraged() -> void:
	_summon_timer = minf(_summon_timer, _summon_enraged_timer_cap)


func _is_uninterruptible() -> bool:
	return _attack_state == AttackState.SWEEP or _attack_state == AttackState.SLAM or _attack_state == AttackState.SUMMON


func _on_boss_stunned() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_sweep_impacted = false
	_slam_impacted = false
	_summon_triggered = false
	_attack_elapsed = 0.0
	_sweep_telegraph.cancel()
	_slam_telegraph.cancel()
	_slam_telegraph.position = Vector2(0.0, 6.0)
	combat_state = CombatState.COOLDOWN


func _process_boss_ai(delta: float) -> void:
	var cd_scale: float = enrage_cooldown_mult
	_summon_timer = maxf(0.0, _summon_timer - delta)
	_sweep_timer = maxf(0.0, _sweep_timer - delta)
	_slam_timer = maxf(0.0, _slam_timer - delta)
	_thrust_timer = maxf(0.0, _thrust_timer - delta)

	_refresh_boss_target()

	if _attack_state != AttackState.NONE:
		_process_active_attack(delta)
		return

	if _summon_timer <= 0.0 and _has_living_hero():
		_start_summon()
		return

	if _slam_timer <= 0.0 and _has_hero_within(_slam_trigger_radius):
		_start_slam(cd_scale)
		return

	if _sweep_timer <= 0.0 and _has_hero_within(_sweep_trigger_radius):
		_start_sweep(cd_scale)
		return

	if _thrust_timer <= 0.0:
		var close_hero: Hero = _find_closest_hero_within(_thrust_trigger_radius)
		if close_hero != null:
			_start_thrust(close_hero, cd_scale)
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
		AttackState.SWEEP:
			_process_sweep(delta)
		AttackState.SLAM:
			_process_slam(delta)
		AttackState.SUMMON:
			_process_summon(delta)
		AttackState.THRUST:
			_process_thrust()


func _process_sweep(delta: float) -> void:
	if not _sweep_impacted:
		if animation == ANIM_ATTACK_MELEE1 and frame >= SWEEP_BRACE_FRAME and _animated_sprite.is_playing():
			_animated_sprite.pause()
			frame = SWEEP_BRACE_FRAME
		_sweep_windup_remaining -= delta
		if _sweep_windup_remaining <= 0.0:
			_sweep_impacted = true
			_execute_sweep_impact()
	if _sweep_impacted and (not _animated_sprite.is_playing() or animation != ANIM_ATTACK_MELEE1 or _attack_elapsed >= SWEEP_MAX_DURATION):
		_finish_attack_state()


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
		_finish_attack_state()


func _process_summon(delta: float) -> void:
	if not _summon_triggered:
		_summon_windup_remaining -= delta
		if _summon_windup_remaining <= 0.0:
			_summon_triggered = true
			_execute_summon_wave()
	if _summon_triggered and (not _animated_sprite.is_playing() or animation != ANIM_SUMMON or _attack_elapsed >= SUMMON_MAX_DURATION):
		_finish_attack_state()


func _process_thrust() -> void:
	if not _action_triggered and (_attack_elapsed >= THRUST_FALLBACK_HIT_TIME or (animation == ANIM_ATTACK_MELEE3 and frame >= THRUST_HIT_FRAME)):
		_action_triggered = true
		_execute_thrust_hit()
	if not _animated_sprite.is_playing() or animation != ANIM_ATTACK_MELEE3 or _attack_elapsed >= THRUST_MAX_DURATION:
		if not _action_triggered:
			_action_triggered = true
			_execute_thrust_hit()
		_finish_attack_state()


func _start_sweep(cd_scale: float) -> void:
	var aim_hero: Hero = _find_closest_hero_within(_sweep_trigger_radius)
	if aim_hero == null:
		aim_hero = target
	var diff: Vector2 = (aim_hero.global_position - global_position) if CombatAction.is_valid_target(aim_hero) else Vector2.ZERO
	_sweep_dir = diff.normalized() if diff.length_squared() > 1.0 else (Vector2.LEFT if flip_h else Vector2.RIGHT)
	if absf(_sweep_dir.x) > 0.1:
		flip_h = _sweep_dir.x < 0.0

	_attack_state = AttackState.SWEEP
	_action_triggered = false
	_attack_elapsed = 0.0
	_sweep_impacted = false
	var windup: float = _enraged_sweep_windup_time if is_enraged else _sweep_windup_time
	_sweep_windup_remaining = windup
	_sweep_timer = _sweep_cooldown * cd_scale
	combat_state = CombatState.ATTACKING

	var arc_radius: float = _enraged_sweep_radius if is_enraged else _sweep_radius
	var arc_angle: float = _enraged_sweep_arc_angle if is_enraged else _sweep_arc_angle
	_sweep_telegraph.configure(_sweep_dir, arc_radius, arc_angle)
	_sweep_telegraph.start(windup, minf(0.26, windup * 0.28))
	Audio.play_sfx(Audio.Sfx.TELEGRAPH)
	boss_action_announced.emit(&"Mardelock winds up a sweeping cleave!", WRATH_COLOR if is_enraged else ANNOUNCE_COLOR)
	play(ANIM_ATTACK_MELEE1)


func _execute_sweep_impact() -> void:
	_sweep_telegraph.finish()
	play(ANIM_ATTACK_MELEE1)
	frame = SWEEP_RELEASE_FRAME
	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
	boss_shake_requested.emit(3.6, 0.20)
	var origin: Vector2 = _sweep_telegraph.global_position
	var dmg: float = get_enraged_damage(_sweep_damage)
	for hero: Hero in Hero.active_heroes.duplicate():
		if not CombatAction.is_valid_target(hero):
			continue
		var hero_pos: Vector2 = hero.get_hurtbox_position()
		if not _sweep_telegraph.is_point_in_arc(hero_pos, hero.get_hurtbox_radius()):
			continue
		hero.take_damage(dmg)
		var push_dir: Vector2 = (hero_pos - origin).normalized()
		if push_dir.length_squared() < 0.01:
			push_dir = _sweep_dir
		hero.apply_knockback(push_dir * _sweep_knockback)
		attacked.emit(hero, dmg)


func _start_slam(cd_scale: float) -> void:
	var closest: Hero = _find_closest_hero_within(_slam_trigger_radius)
	if closest != null:
		CombatAction.face_target(self, closest, 2.0)
	_attack_state = AttackState.SLAM
	_action_triggered = false
	_attack_elapsed = 0.0
	_slam_impacted = false
	var windup: float = _enraged_slam_windup_time if is_enraged else _slam_windup_time
	_slam_windup_remaining = windup
	_slam_timer = _slam_cooldown * cd_scale
	combat_state = CombatState.ATTACKING
	var forward_x: float = -_slam_forward_offset if flip_h else _slam_forward_offset
	_slam_telegraph.position = Vector2(forward_x, 6.0)
	_slam_telegraph.radius = _slam_impact_radius
	_slam_telegraph.start(windup, minf(0.26, windup * 0.28))
	Audio.play_sfx(Audio.Sfx.TELEGRAPH)
	boss_action_announced.emit(&"Mardelock raises his greatsword!", ANNOUNCE_COLOR)
	play(ANIM_ATTACK_MELEE2)


func _execute_slam_impact() -> void:
	_slam_telegraph.finish()
	play(ANIM_ATTACK_MELEE2)
	frame = SLAM_RELEASE_FRAME
	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
	boss_shake_requested.emit(4.2, 0.22)
	var center: Vector2 = _slam_telegraph.global_position
	var dmg: float = get_enraged_damage(_slam_damage)
	for hero: Hero in Hero.active_heroes.duplicate():
		if not CombatAction.is_valid_target(hero):
			continue
		var hit_range: float = _slam_impact_radius + hero.get_hurtbox_radius()
		if center.distance_squared_to(hero.get_hurtbox_position()) <= hit_range * hit_range:
			hero.take_damage(dmg)
			var push_dir: Vector2 = (hero.global_position - center).normalized()
			if push_dir.length_squared() < 0.01:
				push_dir = Vector2.LEFT if flip_h else Vector2.RIGHT
			hero.apply_knockback(push_dir * _slam_knockback)
			attacked.emit(hero, dmg)


func _start_summon() -> void:
	_attack_state = AttackState.SUMMON
	_action_triggered = false
	_attack_elapsed = 0.0
	_summon_triggered = false
	_summon_windup_remaining = _summon_windup_time
	_summon_timer = _summon_cooldown
	combat_state = CombatState.ATTACKING
	if CombatAction.is_valid_target(target):
		CombatAction.face_target(self, target, 2.0)
	Audio.play_sfx(Audio.Sfx.TELEGRAPH)
	boss_action_announced.emit(&"Mardelock raises skeletons from the edges!", WRATH_COLOR if is_enraged else ANNOUNCE_COLOR)
	play(ANIM_SUMMON)


func _execute_summon_wave() -> void:
	if map == null or home_room == Rect2i():
		return
	var inner: Rect2i = home_room.grow(-2)
	if inner.size.x <= 0 or inner.size.y <= 0:
		return

	var leader_pos: Vector2 = global_position
	var has_leader: bool = false
	for hero: Hero in Hero.active_heroes:
		if CombatAction.is_valid_target(hero) and hero.is_player:
			leader_pos = hero.global_position
			has_leader = true
			break

	var edge_positions: Array[Vector2] = []
	for y: int in range(inner.position.y, inner.end.y):
		for x: int in range(inner.position.x, inner.end.x):
			var on_edge: bool = x == inner.position.x or x == inner.end.x - 1 or y == inner.position.y or y == inner.end.y - 1
			if not on_edge:
				continue
			var cell: Vector2i = Vector2i(x, y)
			if not map.is_cell_walkable(cell):
				continue
			edge_positions.append(map.map_to_local(cell))

	if edge_positions.is_empty():
		return
	edge_positions.shuffle()

	var enc: BossEncounter = map.plan.boss_encounters.get(home_room, null)
	var wing: int = enc.wing_index if enc != null else 1
	var base_wave: int = _enraged_summon_wave_count if is_enraged else _summon_wave_count
	var wave_count: int = base_wave + maxi(0, wing - 1) * _summon_wave_bonus_per_wing
	var chosen: Array[Vector2] = _pick_edge_spawn_points(
		edge_positions,
		wave_count,
		leader_pos,
		has_leader,
		true,
		_summon_min_leader_dist,
		_summon_min_spacing,
	)
	if chosen.size() < wave_count:
		var extra: Array[Vector2] = _pick_edge_spawn_points(
			edge_positions,
			wave_count - chosen.size(),
			leader_pos,
			false,
			false,
			_summon_min_leader_dist,
			_summon_min_spacing,
			chosen,
		)
		chosen.append_array(extra)

	for pos: Vector2 in chosen:
		minion_summon_requested.emit(pos, home_room, level)

	if not chosen.is_empty():
		Audio.play_sfx(Audio.Sfx.NECRO_SUMMON)
		boss_shake_requested.emit(2.2, 0.14)


static func _pick_edge_spawn_points(
	candidates: Array[Vector2],
	needed: int,
	leader_pos: Vector2,
	avoid_leader: bool,
	enforce_spacing: bool,
	min_leader_dist: float,
	min_spacing: float,
	existing: Array[Vector2] = [],
) -> Array[Vector2]:
	var picked: Array[Vector2] = []
	var min_leader_sq: float = min_leader_dist * min_leader_dist
	var min_spacing_sq: float = min_spacing * min_spacing
	for pos: Vector2 in candidates:
		if picked.size() >= needed:
			break
		if avoid_leader and pos.distance_squared_to(leader_pos) < min_leader_sq:
			continue
		if existing.has(pos):
			continue
		if enforce_spacing:
			var too_close: bool = false
			for prev: Vector2 in picked:
				if pos.distance_squared_to(prev) < min_spacing_sq:
					too_close = true
					break
			if too_close:
				continue
		picked.append(pos)
	return picked


func _start_thrust(close_hero: Hero, cd_scale: float) -> void:
	_attack_state = AttackState.THRUST
	_action_triggered = false
	_attack_elapsed = 0.0
	_thrust_timer = _thrust_cooldown * cd_scale
	combat_state = CombatState.ATTACKING
	CombatAction.face_target(self, close_hero, 2.0)
	play(ANIM_ATTACK_MELEE3)


func _execute_thrust_hit() -> void:
	Audio.play_sfx(Audio.Sfx.HEAVY_IMPACT)
	var face_dir: Vector2 = Vector2.LEFT if flip_h else Vector2.RIGHT
	var dmg: float = get_enraged_damage(_sweep_damage * _thrust_damage_mult)
	for hero: Hero in Hero.active_heroes.duplicate():
		if not CombatAction.is_valid_target(hero):
			continue
		var diff: Vector2 = hero.get_hurtbox_position() - get_hurtbox_position()
		var hit_range: float = _thrust_hit_radius + hero.get_hurtbox_radius()
		if diff.length_squared() > hit_range * hit_range:
			continue
		if diff.length_squared() > 1.0 and diff.normalized().dot(face_dir) < -0.25:
			continue
		hero.take_damage(dmg)
		var push_dir: Vector2 = diff.normalized() if diff.length_squared() > 1.0 else face_dir
		hero.apply_knockback(push_dir * _thrust_knockback)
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
	if _attack_state == AttackState.SWEEP and not _sweep_impacted and animation == ANIM_ATTACK_MELEE1 and frame >= SWEEP_BRACE_FRAME:
		_animated_sprite.pause()
		frame = SWEEP_BRACE_FRAME
		return
	if _attack_state == AttackState.SLAM and not _slam_impacted and animation == ANIM_ATTACK_MELEE2 and frame >= SLAM_BRACE_FRAME:
		_animated_sprite.pause()
		frame = SLAM_BRACE_FRAME
		return
	if not _action_triggered and _attack_state == AttackState.THRUST and animation == ANIM_ATTACK_MELEE3 and frame >= THRUST_HIT_FRAME:
		_action_triggered = true
		_execute_thrust_hit()


func _on_animation_finished() -> void:
	if is_dead:
		super._on_animation_finished()
		return
	if _attack_state == AttackState.SWEEP:
		if _sweep_impacted:
			_finish_attack_state()
		return
	if _attack_state == AttackState.SLAM:
		if _slam_impacted:
			_finish_attack_state()
		return
	if _attack_state == AttackState.SUMMON:
		if _summon_triggered:
			_finish_attack_state()
		return
	if _attack_state == AttackState.THRUST:
		_finish_attack_state()
		return
	super._on_animation_finished()


func _finish_attack_state() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_attack_elapsed = 0.0
	_sweep_impacted = false
	_slam_impacted = false
	_summon_triggered = false
	_slam_telegraph.position = Vector2(0.0, 6.0)
	combat_state = CombatState.COOLDOWN
	play(ANIM_IDLE)


func _cleanup_boss_effects() -> void:
	_attack_state = AttackState.NONE
	_action_triggered = false
	_attack_elapsed = 0.0
	_sweep_impacted = false
	_slam_impacted = false
	_summon_triggered = false
	if is_node_ready():
		_sweep_telegraph.cancel()
		_slam_telegraph.cancel()
		_slam_telegraph.position = Vector2(0.0, 6.0)
		if is_dead:
			_boss_seal.visible = false
