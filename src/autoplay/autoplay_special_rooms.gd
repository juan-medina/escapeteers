# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name AutoplaySpecialRooms
extends RefCounted

const BOSS_BODY_AVOID_RADIUS: float = 72.0


static func is_active_special_room(map: Map, room: Rect2i, skip_cursed_events: bool = false) -> bool:
	if room == Rect2i():
		return false
	var event_type: WorldPlan.RoomEventType = map.plan.room_event_types.get(room, WorldPlan.RoomEventType.NONE)
	match event_type:
		WorldPlan.RoomEventType.CLOSING_SPIKES:
			var hazard: ClosingSpikeHazard = map.plan.closing_spike_hazards.get(room, null)
			return hazard != null and not hazard.is_cleared and (not skip_cursed_events or hazard.is_triggered)
		WorldPlan.RoomEventType.WAVE_AMBUSH:
			var ambush: WaveAmbush = map.plan.wave_ambushes.get(room, null)
			return ambush != null and not ambush.is_cleared and (not skip_cursed_events or ambush.state != WaveAmbush.State.WAITING)
		WorldPlan.RoomEventType.CURSED_OBELISKS:
			var enc: ObeliskEncounter = map.plan.obelisk_encounters.get(room, null)
			return enc != null and not enc.is_cleared and (not skip_cursed_events or enc.is_triggered)
		WorldPlan.RoomEventType.RUNE_PLATES:
			var rune_enc: RunePlateEncounter = map.plan.rune_encounters.get(room, null)
			return rune_enc != null and not rune_enc.is_cleared and (not skip_cursed_events or rune_enc.is_triggered)
		WorldPlan.RoomEventType.BOSS_LAIR:
			var boss_enc: BossEncounter = map.plan.boss_encounters.get(room, null)
			return boss_enc != null and not boss_enc.is_cleared
		_:
			return false


static func is_in_active_special_room(map: Map, leader: Hero, skip_cursed_events: bool = false) -> bool:
	var room: Rect2i = map.plan.get_room_at(map.local_to_map(leader.global_position))
	return is_active_special_room(map, room, skip_cursed_events)


static func is_in_closing_spikes_room(map: Map, leader: Hero) -> bool:
	var room: Rect2i = map.plan.get_room_at(map.local_to_map(leader.global_position))
	if room == Rect2i():
		return false
	if map.plan.room_event_types.get(room, WorldPlan.RoomEventType.NONE) != WorldPlan.RoomEventType.CLOSING_SPIKES:
		return false
	var hazard: ClosingSpikeHazard = map.plan.closing_spike_hazards.get(room, null)
	return hazard != null and hazard.is_triggered and not hazard.is_cleared


static func find_ready_chest_in_room(game: Game, room: Rect2i) -> Vector2:
	if room == Rect2i():
		return Vector2.ZERO
	var chest: CursedChest = game._event_director.get_unclaimed_chest_in_room(room)
	return chest.position if chest != null else Vector2.ZERO


static func decide_move(bot: AutoplayBot, game: Game, map: Map, leader: Hero, delta: float) -> Vector2:
	var room: Rect2i = map.plan.get_room_at(map.local_to_map(leader.global_position))
	var event_type: WorldPlan.RoomEventType = map.plan.room_event_types.get(room, WorldPlan.RoomEventType.NONE)
	match event_type:
		WorldPlan.RoomEventType.CLOSING_SPIKES:
			return _decide_closing_spikes_move(bot, game, map, leader, room, delta)
		WorldPlan.RoomEventType.WAVE_AMBUSH:
			return _decide_wave_ambush_move(bot, game, map, leader, room, delta)
		WorldPlan.RoomEventType.CURSED_OBELISKS:
			return _decide_obelisk_move(bot, game, map, leader, room, delta)
		WorldPlan.RoomEventType.RUNE_PLATES:
			return _decide_rune_plates_move(bot, game, map, leader, room, delta)
		WorldPlan.RoomEventType.BOSS_LAIR:
			return _decide_boss_lair_move(bot, game, map, leader, room, delta)
		_:
			return Vector2.ZERO


static func _decide_boss_lair_move(bot: AutoplayBot, game: Game, map: Map, leader: Hero, room: Rect2i, delta: float) -> Vector2:
	var enc: BossEncounter = map.plan.boss_encounters.get(room, null)
	if enc == null or enc.is_cleared:
		return Vector2.ZERO

	var active_boss: Boss = null
	var best_boss_dist_sq: float = INF
	for enemy: Enemy in game._enemies:
		if enemy is Boss and not enemy.is_dead and enemy.home_room == room:
			var d_sq: float = leader.global_position.distance_squared_to(enemy.global_position)
			if d_sq < best_boss_dist_sq:
				best_boss_dist_sq = d_sq
				active_boss = enemy as Boss

	var dodge_target: Vector2 = _pick_active_boss_dodge(map, room, game, leader, active_boss)
	if dodge_target != Vector2.ZERO:
		return _steer_boss_dodge(bot, map, leader, active_boss, dodge_target, delta)

	if active_boss != null:
		return _decide_active_boss_move(bot, game, map, leader, room, active_boss, delta)

	var safe_pickup: Vector2 = _find_safe_pickup(bot, game, map, leader, room)
	if safe_pickup != Vector2.ZERO:
		return bot._steer_toward(map, leader, safe_pickup, delta)

	var combat_target: Enemy = bot._find_priority_enemy(game, map, leader)
	if combat_target != null:
		return bot.tactics.compute_room_combat_move(bot, game, map, leader, combat_target, delta)

	var spawn_pos: Vector2 = map.clamp_to_walkable(map.map_to_local(enc.spawn_cell))
	if leader.global_position.distance_squared_to(spawn_pos) > 24.0 * 24.0:
		return bot._steer_toward(map, leader, spawn_pos, delta)
	return Vector2.ZERO


static func _pick_active_boss_dodge(map: Map, room: Rect2i, game: Game, leader: Hero, active_boss: Boss) -> Vector2:
	var dodge_target: Vector2 = Vector2.ZERO
	if active_boss is Esparraghorn:
		dodge_target = _decide_esparraghorn_dodge(map, room, game, leader, active_boss as Esparraghorn)
	elif active_boss is Mardelock:
		dodge_target = _decide_mardelock_dodge(map, room, game, leader, active_boss as Mardelock)
	elif active_boss is Sharnrisu:
		dodge_target = _decide_sharnrisu_dodge(map, room, game, leader, active_boss as Sharnrisu)
	elif active_boss is RightBigEye:
		dodge_target = _decide_rightbigeye_dodge(map, room, game, leader, active_boss as RightBigEye)
	elif active_boss is Starnatz:
		dodge_target = _decide_starnatz_dodge(map, room, game, leader, active_boss as Starnatz)
	if dodge_target != Vector2.ZERO:
		return dodge_target
	var dangers: Array[Dictionary] = _collect_boss_dangers(game, leader, active_boss)
	if dangers.is_empty() or not _is_squad_threatened_by_dangers(game, leader, dangers):
		return Vector2.ZERO
	var scoring: Array[Dictionary] = dangers.duplicate()
	if active_boss != null:
		scoring.append({&"pos": active_boss.global_position, &"radius": BOSS_BODY_AVOID_RADIUS})
	return _pick_boss_dodge_point(map, room, leader.global_position, scoring)


static func _steer_boss_dodge(bot: AutoplayBot, map: Map, leader: Hero, active_boss: Boss, dodge_target: Vector2, delta: float) -> Vector2:
	if leader.global_position.distance_squared_to(dodge_target) > 100.0:
		return bot._steer_toward(map, leader, dodge_target, delta)
	bot._cached_path = PackedVector2Array()
	if active_boss is Sharnrisu:
		var sharn: Sharnrisu = active_boss as Sharnrisu
		if sharn._attack_state == Sharnrisu.AttackState.RING and not sharn._ring_impacted:
			return _orbit_sharnrisu_core(bot, map, leader, sharn)
	if active_boss is RightBigEye:
		var rbe: RightBigEye = active_boss as RightBigEye
		if rbe._attack_state == RightBigEye.AttackState.BEAM_SWEEP:
			return _orbit_rightbigeye_beam(bot, map, leader, rbe)
	# Hold the safe spot until the telegraph resolves instead of walking back into it.
	return Vector2.ZERO


static func _orbit_sharnrisu_core(bot: AutoplayBot, map: Map, leader: Hero, sharn: Sharnrisu) -> Vector2:
	var center: Vector2 = sharn._ring_telegraph.global_position
	var radial: Vector2 = leader.global_position - center
	var dist: float = radial.length()
	var out_dir: Vector2 = radial / dist if dist > 1.0 else Vector2.RIGHT
	var correction: float = clampf((34.0 - dist) / 20.0, -1.0, 1.0)
	var tangent: Vector2 = Vector2(-out_dir.y, out_dir.x)
	for flip: float in [1.0, -1.0]:
		var candidate_sign: float = bot.tactics._orbit_sign * flip
		var step_dir: Vector2 = (tangent * candidate_sign + out_dir * correction).normalized()
		if bot._is_step_walkable(map, leader.global_position + step_dir * AutoplayTactics.STEP_PROBE):
			bot.tactics._orbit_sign = candidate_sign
			return step_dir
	return Vector2.ZERO


static func _orbit_rightbigeye_beam(bot: AutoplayBot, map: Map, leader: Hero, rbe: RightBigEye) -> Vector2:
	var center: Vector2 = rbe.global_position
	var radial: Vector2 = leader.global_position - center
	var dist: float = radial.length()
	var out_dir: Vector2 = radial / dist if dist > 1.0 else Vector2.RIGHT
	var correction: float = clampf((140.0 - dist) / 28.0, -1.0, 1.0)
	var tangent: Vector2 = Vector2(-out_dir.y, out_dir.x) * rbe._beam_sweep_dir
	var step_dir: Vector2 = (tangent + out_dir * correction).normalized()
	if bot._is_step_walkable(map, leader.global_position + step_dir * AutoplayTactics.STEP_PROBE):
		return step_dir
	var alt_dir: Vector2 = (tangent - out_dir * 0.5).normalized()
	if bot._is_step_walkable(map, leader.global_position + alt_dir * AutoplayTactics.STEP_PROBE):
		return alt_dir
	return Vector2.ZERO


static func _decide_active_boss_move(
	bot: AutoplayBot,
	game: Game,
	map: Map,
	leader: Hero,
	room: Rect2i,
	active_boss: Boss,
	delta: float,
) -> Vector2:
	if not active_boss.is_awakened and bot.tactics.wants_boss_topup(game, leader, delta):
		return bot.tactics.compute_regroup_move(bot, game, map, leader, room, delta)
	if not active_boss.is_awakened:
		return bot._steer_toward(map, leader, active_boss.global_position, delta)
	# Never regroup-retreat mid-fight against Mardelock: push him down fast before skeleton waves flood the room.
	if active_boss.is_awakened and not (active_boss is Mardelock) and bot.tactics.is_regrouping():
		var heal_pot: Vector2 = bot._find_nearest_potion(game, map, leader, true)
		if heal_pot != Vector2.ZERO and room.has_point(map.local_to_map(heal_pot)):
			return bot._steer_toward(map, leader, heal_pot, delta)
		var kite_dist: float = 225.0 if active_boss is Sharnrisu else 175.0
		return bot.tactics.compute_boss_kite_heal_move(bot, game, map, leader, active_boss, kite_dist, delta)
	var safe_pickup: Vector2 = _find_safe_pickup(bot, game, map, leader, room)
	if safe_pickup != Vector2.ZERO:
		return bot._steer_toward(map, leader, safe_pickup, delta)
	return bot.tactics.compute_boss_fight_move(bot, game, map, leader, active_boss, delta)


static func _decide_esparraghorn_dodge(map: Map, room: Rect2i, game: Game, leader: Hero, esp: Esparraghorn) -> Vector2:
	if esp._attack_state == Esparraghorn.AttackState.CHARGE_WINDUP or esp._attack_state == Esparraghorn.AttackState.CHARGE_DASH:
		return _pick_esparraghorn_lane_sidestep(map, room, game, leader, esp)
	if esp._attack_state == Esparraghorn.AttackState.CLEAVE and not esp._cleave_impacted:
		return _pick_circle_dodge(map, room, game, leader, esp._cleave_telegraph.global_position, esp._cleave_telegraph.radius)
	return Vector2.ZERO


static func _decide_mardelock_dodge(map: Map, room: Rect2i, game: Game, leader: Hero, mard: Mardelock) -> Vector2:
	if mard._attack_state == Mardelock.AttackState.SWEEP and not mard._sweep_impacted:
		return _pick_arc_dodge(map, room, game, leader, mard._sweep_telegraph, mard._sweep_dir)
	if mard._attack_state == Mardelock.AttackState.SLAM and not mard._slam_impacted:
		return _pick_circle_dodge(map, room, game, leader, mard._slam_telegraph.global_position, mard._slam_telegraph.radius)
	return Vector2.ZERO


static func _decide_starnatz_dodge(map: Map, room: Rect2i, game: Game, leader: Hero, star: Starnatz) -> Vector2:
	if star._attack_state == Starnatz.AttackState.CRESCENT_WINDUP and star._crescent_telegraph.is_locked:
		return _pick_arc_dodge(map, room, game, leader, star._crescent_telegraph, star._crescent_dir)
	if (
		(star._attack_state == Starnatz.AttackState.AMBUSH_WINDUP or star._attack_state == Starnatz.AttackState.AMBUSH_STRIKE)
		and not star._ambush_impacted
	):
		return _pick_circle_dodge(map, room, game, leader, star._ambush_telegraph.global_position, star._ambush_telegraph.radius)
	return Vector2.ZERO


static func _decide_sharnrisu_dodge(map: Map, room: Rect2i, game: Game, leader: Hero, sharn: Sharnrisu) -> Vector2:
	if sharn._attack_state == Sharnrisu.AttackState.SLAM and not sharn._slam_impacted:
		return _pick_circle_dodge(map, room, game, leader, sharn._slam_telegraph.global_position, sharn._slam_telegraph.radius)
	if sharn._attack_state == Sharnrisu.AttackState.RING and not sharn._ring_impacted:
		return _pick_sharnrisu_ring_dodge(map, room, game, leader, sharn)
	return Vector2.ZERO


static func _decide_rightbigeye_dodge(map: Map, room: Rect2i, game: Game, leader: Hero, rbe: RightBigEye) -> Vector2:
	if rbe._attack_state == RightBigEye.AttackState.SLAM and not rbe._slam_impacted:
		return _pick_circle_dodge(map, room, game, leader, rbe._slam_telegraph.global_position, rbe._slam_telegraph.radius)
	if (
		(rbe._attack_state == RightBigEye.AttackState.BEAM_WINDUP and rbe._beam_telegraph.is_locked)
		or rbe._attack_state == RightBigEye.AttackState.BEAM_SWEEP
	):
		return _pick_rightbigeye_beam_orbit(map, room, leader, rbe)
	return Vector2.ZERO


static func _pick_rightbigeye_beam_orbit(map: Map, room: Rect2i, leader: Hero, rbe: RightBigEye) -> Vector2:
	var inner: Rect2i = room.grow(-2)
	if inner.size.x <= 0 or inner.size.y <= 0:
		return Vector2.ZERO
	var min_w: Vector2 = map.map_to_local(inner.position)
	var max_w: Vector2 = map.map_to_local(inner.end - Vector2i.ONE)
	var origin: Vector2 = rbe.global_position
	var beam: TelegraphBeam = rbe._beam_telegraph
	var cur_angle: float = (leader.global_position - origin).angle()
	var base_angle: float = rbe._beam_angle
	var lead_a: float = fposmod((cur_angle - base_angle) * rbe._beam_sweep_dir, TAU)
	if rbe._beam_is_twin:
		var opp_angle: float = wrapf(base_angle + PI, -PI, PI)
		var lead_b: float = fposmod((cur_angle - opp_angle) * rbe._beam_sweep_dir, TAU)
		if lead_b < lead_a:
			base_angle = opp_angle

	var best_pos: Vector2 = Vector2.ZERO
	var best_score: float = -INF
	for rad: float in [140.0, 118.0, 162.0]:
		for ang_off: float in [1.10, 1.45, 1.80]:
			var cand_angle: float = base_angle + rbe._beam_sweep_dir * ang_off
			var raw_pt: Vector2 = (origin + Vector2.from_angle(cand_angle) * rad).clamp(min_w, max_w)
			var cand: Vector2 = map.clamp_to_walkable(raw_pt)
			if not map.is_cell_walkable(map.local_to_map(cand)):
				continue
			var in_beam: bool = beam.is_point_in_beam(cand, 16.0)
			var mid_in_beam: bool = beam.is_point_in_beam((leader.global_position + cand) * 0.5, 8.0)
			var score: float = (-240.0 if in_beam else 140.0) + (-140.0 if mid_in_beam else 0.0)
			score -= leader.global_position.distance_to(cand) * 0.35
			score -= absf(cand.distance_to(origin) - 140.0) * 0.4
			if score > best_score:
				best_score = score
				best_pos = cand
	return best_pos


static func _pick_sharnrisu_ring_dodge(map: Map, room: Rect2i, game: Game, leader: Hero, sharn: Sharnrisu) -> Vector2:
	var ring: TelegraphRing = sharn._ring_telegraph
	var center: Vector2 = ring.global_position
	var threatened: bool = ring.is_point_in_ring(leader.global_position, 22.0)
	if not threatened:
		for member: Hero in game._squad:
			if is_instance_valid(member) and not member.is_dead and ring.is_point_in_ring(member.global_position, 10.0):
				threatened = true
				break
	if not threatened:
		return Vector2.ZERO

	var inner: Rect2i = room.grow(-2)
	if inner.size.x <= 0 or inner.size.y <= 0:
		return Vector2.ZERO
	var min_w: Vector2 = map.map_to_local(inner.position)
	var max_w: Vector2 = map.map_to_local(inner.end - Vector2i.ONE)
	var safe_radius: float = ring.inner_radius * 0.45

	var candidates: Array[Vector2] = [map.clamp_to_walkable(center.clamp(min_w, max_w))]
	for step: int in range(8):
		var angle: float = float(step) * (TAU / 8.0)
		var raw_pt: Vector2 = (center + Vector2.from_angle(angle) * safe_radius).clamp(min_w, max_w)
		candidates.append(map.clamp_to_walkable(raw_pt))

	var best_pos: Vector2 = Vector2.ZERO
	var best_score: float = -INF
	for cand: Vector2 in candidates:
		if not map.is_cell_walkable(map.local_to_map(cand)):
			continue
		var dist: float = cand.distance_to(center)
		var in_ring: bool = ring.is_point_in_ring(cand, 6.0)
		var mid_in_ring: bool = ring.is_point_in_ring((leader.global_position + cand) * 0.5, 0.0)
		var score: float = (ring.inner_radius - dist) * 2.0 + (-240.0 if in_ring else 140.0) + (-80.0 if mid_in_ring else 0.0)
		score -= leader.global_position.distance_to(cand) * 0.35
		if score > best_score:
			best_score = score
			best_pos = cand
	return best_pos


static func _pick_arc_dodge(map: Map, room: Rect2i, game: Game, leader: Hero, arc: TelegraphArc, dir: Vector2) -> Vector2:
	var origin: Vector2 = arc.global_position
	var threatened: bool = arc.is_point_in_arc(leader.global_position, 32.0)
	if not threatened:
		for member: Hero in game._squad:
			if is_instance_valid(member) and not member.is_dead and arc.is_point_in_arc(member.global_position, 26.0):
				threatened = true
				break
	if not threatened:
		return Vector2.ZERO

	var inner: Rect2i = room.grow(-2)
	if inner.size.x <= 0 or inner.size.y <= 0:
		return Vector2.ZERO
	var min_w: Vector2 = map.map_to_local(inner.position)
	var max_w: Vector2 = map.map_to_local(inner.end - Vector2i.ONE)
	var ring_dist: float = arc.radius + 54.0
	var sweep_dir: Vector2 = dir.normalized() if dir.length_squared() > 0.01 else Vector2.RIGHT

	var candidates: Array[Vector2] = []
	for step: int in range(8):
		var angle: float = float(step) * (TAU / 8.0)
		var raw_pt: Vector2 = (origin + Vector2.from_angle(angle) * ring_dist).clamp(min_w, max_w)
		candidates.append(map.clamp_to_walkable(raw_pt))
	var flank_perp: Vector2 = Vector2(-sweep_dir.y, sweep_dir.x)
	for side: float in [-1.0, 1.0]:
		var flank_raw: Vector2 = (origin - sweep_dir * 68.0 + flank_perp * (side * 36.0)).clamp(min_w, max_w)
		candidates.append(map.clamp_to_walkable(flank_raw))

	var best_pos: Vector2 = Vector2.ZERO
	var best_score: float = -INF
	for cand: Vector2 in candidates:
		if not map.is_cell_walkable(map.local_to_map(cand)):
			continue
		var in_arc: bool = arc.is_point_in_arc(cand, 10.0)
		var mid_in_arc: bool = arc.is_point_in_arc((leader.global_position + cand) * 0.5, 4.0)
		var score: float = (-240.0 if in_arc else 140.0) + (-120.0 if mid_in_arc else 0.0)
		score -= leader.global_position.distance_to(cand) * 0.45
		score -= cand.distance_to(origin) * 0.20
		if score > best_score:
			best_score = score
			best_pos = cand
	return best_pos


static func _pick_esparraghorn_lane_sidestep(map: Map, room: Rect2i, game: Game, leader: Hero, esp: Esparraghorn) -> Vector2:
	var is_windup: bool = esp._attack_state == Esparraghorn.AttackState.CHARGE_WINDUP
	var seg_start: Vector2 = esp._charge_telegraph.global_position if is_windup else esp.global_position
	var rem_dist: float = esp._charge_distance if is_windup else maxf(24.0, esp._charge_distance - esp._charge_traveled)
	var dir: Vector2 = esp._charge_dir.normalized() if esp._charge_dir.length_squared() > 0.01 else Vector2.RIGHT
	var seg_end: Vector2 = seg_start + dir * rem_dist
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	var half_w: float = esp._charge_lane_width * 0.5

	var threatened: bool = _dist_to_segment(leader.global_position, seg_start, seg_end) <= half_w + 58.0
	if not threatened:
		var squad_thresh: float = half_w + 26.0
		for member: Hero in game._squad:
			if is_instance_valid(member) and not member.is_dead:
				if _dist_to_segment(member.global_position, seg_start, seg_end) <= squad_thresh:
					threatened = true
					break
	if not threatened:
		return Vector2.ZERO

	var inner: Rect2i = room.grow(-2)
	if inner.size.x <= 0 or inner.size.y <= 0:
		return Vector2.ZERO
	var min_w: Vector2 = map.map_to_local(inner.position)
	var max_w: Vector2 = map.map_to_local(inner.end - Vector2i.ONE)
	var proj: Vector2 = Geometry2D.get_closest_point_to_segment(leader.global_position, seg_start, seg_end)
	var offsets: Array[float] = [76.0, 96.0, 118.0]
	var axial_shifts: Array[float] = [0.0, 32.0, -32.0]

	var best_pos: Vector2 = Vector2.ZERO
	var best_score: float = -INF
	for side: float in [-1.0, 1.0]:
		for off: float in offsets:
			for axial: float in axial_shifts:
				var raw_pt: Vector2 = (proj + perp * (side * off) + dir * axial).clamp(min_w, max_w)
				var cand: Vector2 = map.clamp_to_walkable(raw_pt)
				if not map.is_cell_walkable(map.local_to_map(cand)):
					continue
				var clearance: float = _dist_to_segment(cand, seg_start, seg_end) - half_w
				var mid_clearance: float = _dist_to_segment((leader.global_position + cand) * 0.5, seg_start, seg_end) - half_w
				var cross_penalty: float = -180.0 if mid_clearance < 8.0 else 0.0
				var score: float = minf(clearance, 84.0) * 3.0 + cross_penalty
				score -= leader.global_position.distance_to(cand) * 0.45
				score -= cand.distance_to(seg_end) * 0.20
				if score > best_score:
					best_score = score
					best_pos = cand
	return best_pos


static func _pick_circle_dodge(map: Map, room: Rect2i, game: Game, leader: Hero, center: Vector2, impact_rad: float) -> Vector2:
	var threatened: bool = leader.global_position.distance_to(center) <= impact_rad + 42.0
	if not threatened:
		var squad_thresh_sq: float = (impact_rad + 18.0) * (impact_rad + 18.0)
		for member: Hero in game._squad:
			if is_instance_valid(member) and not member.is_dead and member.global_position.distance_squared_to(center) <= squad_thresh_sq:
				threatened = true
				break
	if not threatened:
		return Vector2.ZERO

	var inner: Rect2i = room.grow(-2)
	if inner.size.x <= 0 or inner.size.y <= 0:
		return Vector2.ZERO
	var min_w: Vector2 = map.map_to_local(inner.position)
	var max_w: Vector2 = map.map_to_local(inner.end - Vector2i.ONE)
	var ring_dist: float = impact_rad + 68.0

	var best_pos: Vector2 = Vector2.ZERO
	var best_score: float = -INF
	for step: int in range(8):
		var angle: float = float(step) * (TAU / 8.0)
		var raw_pt: Vector2 = (center + Vector2.from_angle(angle) * ring_dist).clamp(min_w, max_w)
		var cand: Vector2 = map.clamp_to_walkable(raw_pt)
		if not map.is_cell_walkable(map.local_to_map(cand)):
			continue
		var clearance: float = cand.distance_to(center) - impact_rad
		var mid_dist: float = ((leader.global_position + cand) * 0.5).distance_to(center)
		var cross_penalty: float = -140.0 if mid_dist < impact_rad else 0.0
		var score: float = minf(clearance, 64.0) * 3.0 + cross_penalty - leader.global_position.distance_to(cand) * 0.45
		if score > best_score:
			best_score = score
			best_pos = cand
	return best_pos


static func _dist_to_segment(pt: Vector2, seg_start: Vector2, seg_end: Vector2) -> float:
	return pt.distance_to(Geometry2D.get_closest_point_to_segment(pt, seg_start, seg_end))


static func _collect_boss_dangers(game: Game, leader: Hero, boss: Boss) -> Array[Dictionary]:
	var dangers: Array[Dictionary] = []
	var leader_pos: Vector2 = leader.global_position
	for child: Node in game._projectiles.get_children():
		if child is CannonballStrike:
			var strike: CannonballStrike = child as CannonballStrike
			if not strike._has_impacted:
				dangers.append({&"pos": strike.global_position, &"radius": strike._impact_radius})
		elif child is SolarPillar:
			var pillar: SolarPillar = child as SolarPillar
			if not pillar._has_impacted:
				dangers.append({&"pos": pillar.global_position, &"radius": pillar._impact_radius})
		elif child is CrescentWave:
			var wave: CrescentWave = child as CrescentWave
			var to_leader: Vector2 = leader_pos - wave.global_position
			if wave._direction.dot(to_leader) > 0.0 and to_leader.length_squared() <= 110.0 * 110.0:
				dangers.append({&"pos": wave.global_position + wave._direction * 28.0, &"radius": 22.0})
	if boss is Elozeny:
		var elo: Elozeny = boss as Elozeny
		if elo._attack_state == Elozeny.AttackState.STOMP and not elo._stomp_impacted:
			dangers.append({&"pos": elo._stomp_telegraph.global_position, &"radius": elo._stomp_telegraph.radius})
	elif boss is Starnatz:
		var star: Starnatz = boss as Starnatz
		if (
			(star._attack_state == Starnatz.AttackState.AMBUSH_WINDUP or star._attack_state == Starnatz.AttackState.AMBUSH_STRIKE)
			and not star._ambush_impacted
		):
			dangers.append({&"pos": star._ambush_telegraph.global_position, &"radius": star._ambush_telegraph.radius})
	if boss is Adirban:
		var boss_room: Rect2i = boss.home_room
		for enemy: Enemy in game._enemies:
			if enemy is Adirban and not enemy.is_dead and enemy.home_room == boss_room:
				var adir: Adirban = enemy as Adirban
				if adir._attack_state == Adirban.AttackState.LEAP_WINDUP or adir._attack_state == Adirban.AttackState.LEAP_DASH:
					dangers.append({&"pos": adir._leap_telegraph.global_position, &"radius": adir._leap_telegraph.radius})
				elif adir._attack_state == Adirban.AttackState.SLAM and not adir._slam_impacted:
					dangers.append({&"pos": adir._slam_telegraph.global_position, &"radius": adir._slam_telegraph.radius})
	return dangers


static func _is_squad_threatened_by_dangers(game: Game, leader: Hero, dangers: Array[Dictionary]) -> bool:
	for d: Dictionary in dangers:
		var d_pos: Vector2 = d[&"pos"]
		var d_rad: float = d[&"radius"]
		var leader_margin: float = 132.0 if d_rad >= 50.0 else (d_rad + 54.0)
		if leader.global_position.distance_squared_to(d_pos) <= leader_margin * leader_margin:
			return true
		var squad_margin: float = d_rad + (20.0 if d_rad >= 50.0 else 24.0)
		var squad_margin_sq: float = squad_margin * squad_margin
		for member: Hero in game._squad:
			if is_instance_valid(member) and not member.is_dead and member.global_position.distance_squared_to(d_pos) <= squad_margin_sq:
				return true
	return false


static func _pick_boss_dodge_point(map: Map, room: Rect2i, leader_pos: Vector2, dangers: Array[Dictionary]) -> Vector2:
	var danger_center: Vector2 = Vector2.ZERO
	for d: Dictionary in dangers:
		var d_pos: Vector2 = d[&"pos"]
		danger_center += d_pos
	danger_center /= float(maxi(1, dangers.size()))

	var inner: Rect2i = room.grow(-2)
	if inner.size.x <= 0 or inner.size.y <= 0:
		return Vector2.ZERO
	var min_w: Vector2 = map.map_to_local(inner.position)
	var max_w: Vector2 = map.map_to_local(inner.end - Vector2i.ONE)

	var candidates: Array[Vector2] = []
	for step: int in range(12):
		var angle: float = float(step) * (TAU / 12.0)
		var raw_pt: Vector2 = (danger_center + Vector2.from_angle(angle) * 150.0).clamp(min_w, max_w)
		candidates.append(map.clamp_to_walkable(raw_pt))
	for step: int in range(8):
		var angle: float = float(step) * (TAU / 8.0)
		var local_pt: Vector2 = (leader_pos + Vector2.from_angle(angle) * 96.0).clamp(min_w, max_w)
		candidates.append(map.clamp_to_walkable(local_pt))
	candidates.append(map.clamp_to_walkable(min_w))
	candidates.append(map.clamp_to_walkable(Vector2(max_w.x, min_w.y)))
	candidates.append(map.clamp_to_walkable(Vector2(min_w.x, max_w.y)))
	candidates.append(map.clamp_to_walkable(max_w))

	var best_pos: Vector2 = Vector2.ZERO
	var best_score: float = -INF
	for cand: Vector2 in candidates:
		if not map.is_cell_walkable(map.local_to_map(cand)):
			continue
		var min_clearance: float = INF
		var path_hazard_penalty: float = 0.0
		for d: Dictionary in dangers:
			var d_pos: Vector2 = d[&"pos"]
			var d_rad: float = d[&"radius"]
			min_clearance = minf(min_clearance, cand.distance_to(d_pos) - d_rad)
			for frac: float in [0.25, 0.50, 0.75]:
				var sample_pt: Vector2 = leader_pos.lerp(cand, frac)
				if sample_pt.distance_to(d_pos) <= d_rad + 10.0:
					path_hazard_penalty -= 140.0
		var score: float = min_clearance * 3.0 + cand.distance_to(danger_center) * 0.35 - leader_pos.distance_to(cand) * 0.35 + path_hazard_penalty
		if score > best_score:
			best_score = score
			best_pos = cand
	return best_pos


static func _decide_rune_plates_move(bot: AutoplayBot, game: Game, map: Map, leader: Hero, room: Rect2i, delta: float) -> Vector2:
	var enc: RunePlateEncounter = map.plan.rune_encounters.get(room, null)
	if enc == null or enc.is_cleared:
		return Vector2.ZERO
	if not enc.is_triggered:
		var bait_pos: Vector2 = map.clamp_to_walkable(map.map_to_local(enc.bait_cell))
		return bot._steer_toward(map, leader, bait_pos, delta)

	var plates: Array[RunePlate] = game._event_director.get_active_rune_plates_in_room(room)
	if plates.is_empty():
		return Vector2.ZERO

	var target_plate: RunePlate = null
	for plate: RunePlate in plates:
		if plate.progress > 0.0:
			target_plate = plate
			break
	if target_plate == null:
		target_plate = plates[0]
		var min_dist_sq: float = leader.global_position.distance_squared_to(target_plate.global_position)
		for i: int in range(1, plates.size()):
			var d_sq: float = leader.global_position.distance_squared_to(plates[i].global_position)
			if d_sq < min_dist_sq:
				min_dist_sq = d_sq
				target_plate = plates[i]

	var safe_pickup: Vector2 = _find_safe_pickup(bot, game, map, leader, room)
	if safe_pickup != Vector2.ZERO:
		if target_plate.progress <= 0.0 or target_plate.is_point_inside(safe_pickup):
			return bot._steer_toward(map, leader, safe_pickup, delta)

	if leader.global_position.distance_squared_to(target_plate.global_position) > 16.0 * 16.0:
		return bot._steer_toward(map, leader, target_plate.global_position, delta)
	return Vector2.ZERO


static func _decide_obelisk_move(bot: AutoplayBot, game: Game, map: Map, leader: Hero, room: Rect2i, delta: float) -> Vector2:
	var enc: ObeliskEncounter = map.plan.obelisk_encounters.get(room, null)
	if enc == null or enc.is_cleared:
		return Vector2.ZERO
	if not enc.is_triggered:
		var bait_pos: Vector2 = map.clamp_to_walkable(map.map_to_local(enc.bait_cell))
		return bot._steer_toward(map, leader, bait_pos, delta)

	var safe_pickup: Vector2 = _find_safe_pickup(bot, game, map, leader, room)
	if safe_pickup != Vector2.ZERO:
		return bot._steer_toward(map, leader, safe_pickup, delta)

	var obelisks: Array[CursedObelisk] = game._event_director.get_active_obelisks_in_room(room)
	if not obelisks.is_empty():
		var nearest: CursedObelisk = obelisks[0]
		var min_dist_sq: float = leader.global_position.distance_squared_to(nearest.global_position)
		for i: int in range(1, obelisks.size()):
			var d_sq: float = leader.global_position.distance_squared_to(obelisks[i].global_position)
			if d_sq < min_dist_sq:
				min_dist_sq = d_sq
				nearest = obelisks[i]
		return bot._compute_combat_move(game, map, leader, nearest, delta)

	var combat_target: Enemy = bot._find_priority_enemy(game, map, leader)
	if combat_target != null:
		return bot._compute_combat_move(game, map, leader, combat_target, delta)

	var center_pos: Vector2 = map.clamp_to_walkable(map.map_to_local(room.get_center()))
	if leader.global_position.distance_squared_to(center_pos) > 24.0 * 24.0:
		return bot._steer_toward(map, leader, center_pos, delta)
	return Vector2.ZERO


static func _decide_wave_ambush_move(bot: AutoplayBot, game: Game, map: Map, leader: Hero, room: Rect2i, delta: float) -> Vector2:
	var ambush: WaveAmbush = map.plan.wave_ambushes.get(room, null)
	if ambush == null or ambush.is_cleared:
		return Vector2.ZERO
	if ambush.state == WaveAmbush.State.WAITING:
		var bait_pos: Vector2 = map.clamp_to_walkable(map.map_to_local(ambush.bait_cell))
		return bot._steer_toward(map, leader, bait_pos, delta)

	if bot.tactics.is_regrouping() and not AutoplayTactics.has_threat_within(game, leader, AutoplayTactics.REGROUP_SAFE_DIST):
		return bot.tactics.compute_regroup_move(bot, game, map, leader, room, delta)

	var safe_pickup: Vector2 = _find_safe_pickup(bot, game, map, leader, room)
	if safe_pickup != Vector2.ZERO:
		return bot._steer_toward(map, leader, safe_pickup, delta)

	var combat_target: Enemy = bot._find_priority_enemy(game, map, leader)
	if combat_target != null:
		return bot.tactics.compute_room_combat_move(bot, game, map, leader, combat_target, delta)

	var center_pos: Vector2 = map.clamp_to_walkable(map.map_to_local(room.get_center()))
	if leader.global_position.distance_squared_to(center_pos) > 24.0 * 24.0:
		return bot._steer_toward(map, leader, center_pos, delta)
	return Vector2.ZERO


static func _compute_current_safe_rect(hazard: ClosingSpikeHazard) -> Rect2i:
	var closed_rings: int = 0
	for i: int in range(hazard.rings.size()):
		if hazard.rings[i].frame > 0:
			closed_rings = i + 1
	if closed_rings >= hazard.rings.size():
		return hazard.safe_rect
	var inner_bounds: Rect2i = Rect2i(
		hazard.room.position.x,
		hazard.room.position.y + 1,
		hazard.room.size.x,
		hazard.room.size.y - 1,
	)
	var inset: int = closed_rings * ClosingSpikeHazard.RING_THICKNESS
	var dynamic_safe: Rect2i = Rect2i(
		inner_bounds.position + Vector2i(inset, inset),
		inner_bounds.size - Vector2i(inset * 2, inset * 2),
	)
	if dynamic_safe.size.x <= 0 or dynamic_safe.size.y <= 0:
		return hazard.safe_rect
	return dynamic_safe


static func _decide_closing_spikes_move(bot: AutoplayBot, game: Game, map: Map, leader: Hero, room: Rect2i, delta: float) -> Vector2:
	var hazard: ClosingSpikeHazard = map.plan.closing_spike_hazards.get(room, null)
	if hazard == null or hazard.is_cleared:
		return Vector2.ZERO
	if not hazard.is_triggered:
		var bait_pos: Vector2 = map.clamp_to_walkable(map.map_to_local(hazard.bait_cell))
		return bot._steer_toward(map, leader, bait_pos, delta)

	var active_safe: Rect2i = _compute_current_safe_rect(hazard)
	var inner_safe: Rect2i = active_safe.grow(-1) if (active_safe.size.x >= 3 and active_safe.size.y >= 3) else active_safe
	var safe_center: Vector2 = map.clamp_to_walkable(map.map_to_local(hazard.safe_rect.get_center()))
	var leader_cell: Vector2i = map.local_to_map(leader.global_position)

	if not inner_safe.has_point(leader_cell):
		return bot._steer_toward(map, leader, safe_center, delta)

	var safe_pickup: Vector2 = _find_safe_pickup(bot, game, map, leader, inner_safe)
	if safe_pickup != Vector2.ZERO:
		return bot._steer_toward(map, leader, safe_pickup, delta)

	var combat_target: Enemy = bot._find_priority_enemy(game, map, leader)
	if combat_target != null:
		return _decide_safe_combat_move(bot, game, map, leader, combat_target, inner_safe, delta)

	if leader.global_position.distance_squared_to(safe_center) > 24.0 * 24.0:
		return bot._steer_toward(map, leader, safe_center, delta)
	return Vector2.ZERO


static func _find_safe_pickup(bot: AutoplayBot, game: Game, map: Map, leader: Hero, inner_safe: Rect2i) -> Vector2:
	var nearby_recruit: Unknown = bot._find_nearest_recruit(game, map, leader)
	if nearby_recruit != null and inner_safe.has_point(map.local_to_map(nearby_recruit.global_position)):
		return nearby_recruit.global_position
	var nearby_key: KeyPickup = bot._find_nearest_key(game, map, leader)
	if nearby_key != null and inner_safe.has_point(map.local_to_map(nearby_key.global_position)):
		return nearby_key.global_position
	var nearby_potion: Vector2 = bot._find_nearest_potion(game, map, leader, true)
	if nearby_potion != Vector2.ZERO and inner_safe.has_point(map.local_to_map(nearby_potion)):
		return nearby_potion
	return Vector2.ZERO


static func _decide_safe_combat_move(
	bot: AutoplayBot,
	game: Game,
	map: Map,
	leader: Hero,
	target: Enemy,
	inner_safe: Rect2i,
	delta: float,
) -> Vector2:
	var combat_dir: Vector2 = bot._compute_combat_move(game, map, leader, target, delta)
	if combat_dir != Vector2.ZERO:
		var probe_cell: Vector2i = map.local_to_map(leader.global_position + combat_dir * 24.0)
		if inner_safe.has_point(probe_cell):
			return combat_dir
	var target_cell: Vector2i = map.local_to_map(target.global_position)
	var clamped_x: int = clampi(target_cell.x, inner_safe.position.x, inner_safe.end.x - 1)
	var clamped_y: int = clampi(target_cell.y, inner_safe.position.y, inner_safe.end.y - 1)
	var clamped_pos: Vector2 = map.clamp_to_walkable(map.map_to_local(Vector2i(clamped_x, clamped_y)))
	if leader.global_position.distance_squared_to(clamped_pos) > AutoplayBot.WAYPOINT_REACHED_DIST_SQ:
		return bot._steer_toward(map, leader, clamped_pos, delta)
	return Vector2.ZERO


static func is_dangerous_spike_cell(map: Map, check_cell: Vector2i) -> bool:
	if map.is_spike_active_at(check_cell):
		return true
	if map.plan.event_spike_cell_rooms.has(check_cell):
		var event_room: Rect2i = map.plan.event_spike_cell_rooms[check_cell]
		var hazard: ClosingSpikeHazard = map.plan.closing_spike_hazards.get(event_room, null)
		return hazard != null and hazard.get_cell_frame(check_cell) >= 1
	return false
