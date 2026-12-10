# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name SquadMember
extends RefCounted

const RING_BASE_RADIUS: float = 28.0
const RING_LAYER_SPACING: float = 22.0
const RING_BASE_CAPACITY: int = 6
const SEPARATION_RADIUS: float = 18.0
const SEPARATION_SPEED: float = 65.0
const PLAYER_CLEARANCE_RADIUS: float = 25.0
const PLAYER_PUSH_SPEED: float = 190.0
const FOLLOW_ARRIVAL_RADIUS: float = 16.0
const FOLLOW_STOP_DISTANCE: float = 1.5
const FOLLOW_ACCELERATION: float = 600.0
const REACTION_DELAY_BASE: float = 0.12
const REACTION_DELAY_STEP: float = 0.06
const REACTION_JITTER: float = 0.05
const TRAIL_STEP_DELAY: float = 0.045
const TRAIL_LANE_SPACING: float = 5.0
const FAR_CATCHUP_DISTANCE: float = 48.0
const MIN_MOVEMENT_THRESHOLD_SQUARED: float = 0.04
const MAX_CATCHUP_DISTANCE: float = 480.0
const MAX_CATCHUP_DISTANCE_SQ: float = MAX_CATCHUP_DISTANCE * MAX_CATCHUP_DISTANCE

static var catchup_teleport_count: int = 0

var slot_index: int = 0
var slot_offset: Vector2 = Vector2.ZERO
var slot_radius: float = RING_BASE_RADIUS
var slot_angle_offset: float = 0.0
var reaction_delay: float = REACTION_DELAY_BASE
var navigator: SquadNavigator = SquadNavigator.new()
var _move_velocity: Vector2 = Vector2.ZERO


func assign_formation_slot(ring: int, angle_offset: float, new_slot_index: int, _is_frontline: bool) -> void:
	slot_index = new_slot_index
	slot_angle_offset = angle_offset
	slot_radius = RING_BASE_RADIUS + (float(ring) * RING_LAYER_SPACING)
	slot_offset = Vector2(cos(slot_angle_offset), sin(slot_angle_offset)) * slot_radius

	var jitter: float = fmod(float(slot_index) * 0.6180339, 1.0) * REACTION_JITTER
	reaction_delay = REACTION_DELAY_BASE + (float(ring) * REACTION_DELAY_STEP) + jitter


func assign_escort_slot(new_slot_index: int, total_slots: int) -> void:
	slot_index = new_slot_index
	var remaining_index: int = slot_index
	var remaining_total: int = total_slots
	var ring: int = 0
	var ring_capacity: int = RING_BASE_CAPACITY

	while remaining_index >= ring_capacity:
		remaining_index -= ring_capacity
		remaining_total -= ring_capacity
		ring += 1
		ring_capacity = RING_BASE_CAPACITY * (ring + 1)

	var count_in_ring: int = mini(remaining_total, ring_capacity)
	var angle_step: float = TAU / float(maxi(count_in_ring, 1))
	var ring_stagger: float = float(ring) * 0.55

	var angle_offset: float = ring_stagger
	if remaining_index > 0:
		var pair: int = int(float(remaining_index + 1) / 2.0)
		var sign_val: float = 1.0 if (remaining_index % 2 == 1) else -1.0
		angle_offset = ring_stagger + (sign_val * float(pair) * angle_step)

	assign_formation_slot(ring, angle_offset, slot_index, false)


func get_formation_position(leader: Hero) -> Vector2:
	var pos: Vector2 = _compute_target_position(leader)
	var safe_rect: Rect2 = Hero.active_hazard_safe_rect
	if safe_rect.has_area() and safe_rect.has_point(leader.global_position):
		return pos.clamp(safe_rect.position, safe_rect.end)
	return pos


func teleport_to_leader(hero: Hero, map: Map) -> void:
	var leader: Hero = hero.leader
	if leader == null or leader.is_dead or hero.is_dead:
		return

	hero.position = map.clamp_to_walkable(leader.position)
	hero.velocity = Vector2.ZERO
	_move_velocity = Vector2.ZERO
	hero.clear_knockback()
	hero.is_moving = false
	if not hero.is_attacking:
		hero.active_target = null
	navigator.reset()
	catchup_teleport_count += 1
	hero.play_catchup_teleport_vfx()
	hero.update_visuals(Vector2.ZERO)


func update(hero: Hero, delta: float, squad: Array[Hero], map: Map) -> void:
	var leader: Hero = hero.leader
	if leader == null or leader.is_dead or hero.is_dead:
		hero.velocity = Vector2.ZERO
		_move_velocity = Vector2.ZERO
		hero.update_visuals(Vector2.ZERO)
		return

	if hero.position.distance_squared_to(leader.position) > MAX_CATCHUP_DISTANCE_SQ:
		teleport_to_leader(hero, map)
		return

	hero.speed = leader.speed * hero.companion_speed_multiplier

	var safe_rect: Rect2 = Hero.active_hazard_safe_rect
	var stay_in_safe: bool = safe_rect.has_area() and safe_rect.has_point(leader.global_position)
	var raw_formation_pos: Vector2 = _compute_target_position(leader)
	if stay_in_safe:
		raw_formation_pos = raw_formation_pos.clamp(safe_rect.position, safe_rect.end)
	var formation_pos: Vector2 = map.clamp_to_walkable(raw_formation_pos)

	var move_dest: Vector2 = formation_pos
	var current_leash: float = hero.get_current_leash()
	var dist_from_slot: float = hero.position.distance_to(formation_pos)

	var target_valid: bool = (
		hero.can_melee
		and current_leash > 0.0
		and hero.active_target is Enemy
		and CombatAction.is_valid_target(hero.active_target)
		and (not stay_in_safe or safe_rect.grow(hero.melee_range).has_point(hero.active_target.global_position))
		and formation_pos.distance_squared_to(hero.active_target.global_position) <= current_leash * current_leash
	)

	if target_valid:
		if dist_from_slot > current_leash:
			hero.movement_state = Character.MovementState.FALL_BACK
			move_dest = formation_pos
		else:
			var target_pos: Vector2 = hero.active_target.global_position
			if hero.can_reach_target(hero.active_target):
				hero.movement_state = Character.MovementState.IDLE
				move_dest = hero.position
				if not hero.is_attacking:
					CombatAction.face_target(hero, hero.active_target)
			else:
				hero.movement_state = Character.MovementState.NAVIGATING
				move_dest = target_pos.clamp(safe_rect.position, safe_rect.end) if stay_in_safe else target_pos
	else:
		if not CombatAction.is_valid_target(hero.active_target):
			hero.active_target = null
		if dist_from_slot > FOLLOW_STOP_DISTANCE:
			hero.movement_state = Character.MovementState.NAVIGATING
			move_dest = formation_pos
		else:
			hero.movement_state = Character.MovementState.IDLE
			move_dest = hero.position

	var waypoint: Vector2 = navigator.get_next_waypoint(hero, move_dest, map, delta)
	var to_waypoint: Vector2 = waypoint - hero.position
	var dist_to_waypoint: float = to_waypoint.length()
	var dist_to_dest: float = hero.position.distance_to(move_dest)

	var desired_velocity: Vector2 = Vector2.ZERO
	if dist_to_dest > FOLLOW_STOP_DISTANCE and dist_to_waypoint > 0.5:
		var target_speed: float = hero.speed
		if dist_to_dest < FOLLOW_ARRIVAL_RADIUS:
			target_speed = hero.speed * (dist_to_dest / FOLLOW_ARRIVAL_RADIUS)
		elif dist_to_dest > FAR_CATCHUP_DISTANCE:
			var catchup_factor: float = clampf((dist_to_dest - FAR_CATCHUP_DISTANCE) / FAR_CATCHUP_DISTANCE, 0.0, 1.5)
			target_speed = hero.speed * (1.5 + catchup_factor)
		else:
			target_speed = minf(hero.speed * 1.5, hero.speed + (dist_to_dest - FOLLOW_ARRIVAL_RADIUS) * 1.5)
		desired_velocity = (to_waypoint / dist_to_waypoint) * target_speed

	var sep_scale: float = 0.4 if dist_to_dest > FAR_CATCHUP_DISTANCE else 1.0
	var sep: Vector2 = _compute_separation(hero, squad) * sep_scale
	if stay_in_safe:
		if hero.position.x <= safe_rect.position.x and sep.x < 0.0:
			sep.x = 0.0
		elif hero.position.x >= safe_rect.end.x and sep.x > 0.0:
			sep.x = 0.0
		if hero.position.y <= safe_rect.position.y and sep.y < 0.0:
			sep.y = 0.0
		elif hero.position.y >= safe_rect.end.y and sep.y > 0.0:
			sep.y = 0.0
	desired_velocity += sep
	_move_velocity = _move_velocity.move_toward(desired_velocity, FOLLOW_ACCELERATION * hero.companion_speed_multiplier * delta)

	var kb: Vector2 = hero.consume_knockback(delta)
	if dist_to_dest <= FOLLOW_STOP_DISTANCE and desired_velocity.length_squared() < MIN_MOVEMENT_THRESHOLD_SQUARED:
		_move_velocity = Vector2.ZERO

	var prev_pos: Vector2 = hero.global_position
	hero.velocity = _move_velocity + kb
	hero.move_and_slide()
	if kb.length_squared() > 1.0:
		if hero.resolve_knockback_collision(prev_pos, map):
			_move_velocity *= 0.5
	else:
		_move_velocity = hero.velocity
	hero.is_moving = hero.velocity.length_squared() > 4.0
	hero.update_visuals(hero.velocity * delta)


func _compute_target_position(leader: Hero) -> Vector2:
	var forward_dir: Vector2 = leader.move_direction if leader.move_direction != Vector2.ZERO else Vector2.RIGHT
	var forward_angle: float = forward_dir.angle()
	var current_angle: float = forward_angle + slot_angle_offset
	var formation_pos: Vector2 = leader.position + Vector2(cos(current_angle), sin(current_angle)) * slot_radius

	if leader.crescent_blend <= 0.001:
		return formation_pos

	var tail_delay: float = minf(0.06 + float(slot_index) * TRAIL_STEP_DELAY, 1.8)
	var trail_pos: Vector2 = leader.get_delayed_position(tail_delay)

	var perp: Vector2 = Vector2(-leader.move_direction.y, leader.move_direction.x)
	var lane: float = float((slot_index % 3) - 1)
	var trail_target: Vector2 = trail_pos + perp * (lane * TRAIL_LANE_SPACING)

	var blend_factor: float = leader.crescent_blend
	var normalized_angle: float = absf(wrapf(slot_angle_offset, -PI, PI))
	if normalized_angle < (PI * 0.5):
		blend_factor *= 0.35

	return formation_pos.lerp(trail_target, blend_factor)


func _compute_separation(hero: Hero, squad: Array[Hero]) -> Vector2:
	var push: Vector2 = Vector2.ZERO
	var min_dist_sq: float = SEPARATION_RADIUS * SEPARATION_RADIUS
	var player_dist_sq: float = PLAYER_CLEARANCE_RADIUS * PLAYER_CLEARANCE_RADIUS

	for other: Hero in squad:
		if other == hero:
			continue
		var diff: Vector2 = hero.position - other.position
		var dist_sq: float = diff.length_squared()

		if other.is_player:
			if CombatAction.is_valid_target(hero.active_target):
				continue
			if dist_sq > 0.0001 and dist_sq < player_dist_sq:
				var dist: float = sqrt(dist_sq)
				var strength: float = (PLAYER_CLEARANCE_RADIUS - dist) / PLAYER_CLEARANCE_RADIUS
				var push_dir: Vector2 = diff / dist
				if other.is_moving and push_dir.dot(other.move_direction) > 0.7:
					var perp: Vector2 = Vector2(-other.move_direction.y, other.move_direction.x)
					if push_dir.dot(perp) < 0.0:
						perp = -perp
					push_dir = (push_dir + perp * 1.2).normalized()
				push += push_dir * (PLAYER_PUSH_SPEED * strength)
		elif dist_sq > 0.0001 and dist_sq < min_dist_sq:
			var dist: float = sqrt(dist_sq)
			var strength: float = (SEPARATION_RADIUS - dist) / SEPARATION_RADIUS
			push += (diff / dist) * (SEPARATION_SPEED * strength)

	return push


static func rebalance_slots(squad: Array[Hero]) -> void:
	if squad.size() <= 1:
		return

	var backline: Array[Hero] = []
	var frontline: Array[Hero] = []

	for i: int in range(1, squad.size()):
		var hero: Hero = squad[i]
		if _is_backline_hero(hero):
			backline.append(hero)
		else:
			frontline.append(hero)

	backline.sort_custom(_compare_hero_formation_priority)
	frontline.sort_custom(_compare_hero_formation_priority)

	squad.resize(1)
	squad.append_array(backline)
	squad.append_array(frontline)

	var ring: int = 0
	var backline_idx: int = 0
	var frontline_idx: int = 0
	var total_assigned: int = 0
	while backline_idx < backline.size() or frontline_idx < frontline.size():
		var ring_cap: int = RING_BASE_CAPACITY * (ring + 1)
		var ring_backline: Array[Hero] = []
		var ring_frontline: Array[Hero] = []
		while backline_idx < backline.size() and (ring_backline.size() + ring_frontline.size()) < ring_cap:
			ring_backline.append(backline[backline_idx])
			backline_idx += 1
		while frontline_idx < frontline.size() and (ring_backline.size() + ring_frontline.size()) < ring_cap:
			ring_frontline.append(frontline[frontline_idx])
			frontline_idx += 1
		var b_count: int = ring_backline.size()
		var f_count: int = ring_frontline.size()
		var b_angles: Array[float] = _calculate_arc_angles(b_count, false)
		var f_angles: Array[float] = _calculate_arc_angles(f_count, true)
		for i: int in range(b_count):
			var follower: Hero = ring_backline[i]
			follower.squad_member.assign_formation_slot(ring, b_angles[i], total_assigned, false)
			total_assigned += 1
		for i: int in range(f_count):
			var follower: Hero = ring_frontline[i]
			follower.squad_member.assign_formation_slot(ring, f_angles[i], total_assigned, true)
			total_assigned += 1
		ring += 1


static func _is_backline_hero(hero: Hero) -> bool:
	var role: HeroData.Role = hero.hero_data.role
	return role == HeroData.Role.HEALER or role == HeroData.Role.RANGED


static func _get_hero_formation_priority(hero: Hero) -> int:
	match hero.hero_data.role:
		HeroData.Role.HEALER:
			return 0
		HeroData.Role.RANGED:
			return 1
		HeroData.Role.HYBRID:
			return 2
		_:
			return 3


static func _compare_hero_formation_priority(a: Hero, b: Hero) -> bool:
	return _get_hero_formation_priority(a) < _get_hero_formation_priority(b)


static func _calculate_arc_angles(count: int, is_front: bool) -> Array[float]:
	var angles: Array[float] = []
	if count <= 0:
		return angles

	var center_angle: float = 0.0 if is_front else PI
	if count == 1:
		angles.append(center_angle)
		return angles

	var max_span: float = PI * 0.75
	var arc_span: float = minf(max_span, float(count - 1) * 0.6)
	var start_angle: float = center_angle - (arc_span * 0.5)
	var step_size: float = arc_span / float(count - 1)
	for i: int in range(count):
		angles.append(start_angle + float(i) * step_size)
	return angles
