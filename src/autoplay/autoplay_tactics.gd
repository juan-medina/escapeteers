# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Player-style combat decisions for the autoplay bot: push by default, heal-up waits between fights,
## retreats from slow bosses when low, snake kiting around archer packs, and projectile dodging.
class_name AutoplayTactics
extends RefCounted

const THREAT_RADIUS: float = 220.0
const REGROUP_ENTER_LEADER_HP: float = 0.45
const REGROUP_ENTER_SQUAD_HP: float = 0.55
const REGROUP_EXIT_HP: float = 0.80
const REGROUP_MAX_TIME: float = 9.0
const REGROUP_COOLDOWN: float = 6.0
const REGROUP_SAFE_DIST: float = 170.0
const REGROUP_REPICK_TIME: float = 0.5
const REGROUP_ARRIVE_DIST_SQ: float = 12.0 * 12.0
const REGROUP_CANDIDATE_RADII: Array[float] = [72.0, 128.0]
const REGROUP_CANDIDATE_STEPS: int = 16
const BOSS_TOPUP_HP: float = 0.90
const BOSS_TOPUP_MAX_TIME: float = 12.0
const SNAKE_MIN_RANGED: int = 2
const SNAKE_ORBIT_RADIUS: float = 56.0
const SNAKE_APPROACH_SLACK: float = 60.0
const SNAKE_FLIP_TIME: float = 5.0
const PROJECTILE_LOOKAHEAD: float = 0.7
const PROJECTILE_LATERAL_HIT: float = 13.0
const STEP_PROBE: float = 20.0

var _regrouping: bool = false
var _regroup_time: float = 0.0
var _regroup_cooldown: float = 0.0
var _regroup_point: Vector2 = Vector2.ZERO
var _regroup_repick: float = 0.0
var _topup_time: float = 0.0
var _orbit_sign: float = 1.0
var _orbit_timer: float = SNAKE_FLIP_TIME


func reset() -> void:
	_regrouping = false
	_regroup_time = 0.0
	_regroup_cooldown = 0.0
	_regroup_point = Vector2.ZERO
	_regroup_repick = 0.0
	_topup_time = 0.0
	_orbit_sign = 1.0
	_orbit_timer = SNAKE_FLIP_TIME


func is_regrouping() -> bool:
	return _regrouping


func update(game: Game, leader: Hero, delta: float) -> void:
	_regroup_cooldown = maxf(0.0, _regroup_cooldown - delta)
	_regroup_repick = maxf(0.0, _regroup_repick - delta)
	_orbit_timer -= delta
	if _orbit_timer <= 0.0:
		_orbit_timer = SNAKE_FLIP_TIME
		_orbit_sign = -_orbit_sign
	_update_regroup_state(game, leader, delta)


func _update_regroup_state(game: Game, leader: Hero, delta: float) -> void:
	var leader_hp: float = leader.health / maxf(1.0, leader.max_health)
	var squad_hp: float = get_squad_hp_ratio(game)
	var healers: int = count_living_healers(game)
	if leader_hp >= REGROUP_EXIT_HP and squad_hp >= BOSS_TOPUP_HP:
		_topup_time = 0.0
	if _regrouping:
		_regroup_time += delta
		var healed: bool = leader_hp >= REGROUP_EXIT_HP and squad_hp >= REGROUP_EXIT_HP
		if healed or healers == 0 or _regroup_time >= REGROUP_MAX_TIME:
			_regrouping = false
			_regroup_cooldown = 0.0 if healed else REGROUP_COOLDOWN
		return
	if _regroup_cooldown > 0.0 or healers == 0:
		return
	if leader_hp < REGROUP_ENTER_LEADER_HP or squad_hp < REGROUP_ENTER_SQUAD_HP:
		_regrouping = true
		_regroup_time = 0.0
		_regroup_repick = 0.0


## Before pulling a boss, wait (capped) for healers to top the squad up, like a player would.
func wants_boss_topup(game: Game, leader: Hero, delta: float) -> bool:
	if count_living_healers(game) == 0 or _topup_time >= BOSS_TOPUP_MAX_TIME:
		return false
	var leader_hp: float = leader.health / maxf(1.0, leader.max_health)
	if leader_hp >= REGROUP_EXIT_HP and get_squad_hp_ratio(game) >= BOSS_TOPUP_HP:
		return false
	_topup_time += delta
	return true


static func get_squad_hp_ratio(game: Game) -> float:
	var ratio_sum: float = 0.0
	var alive: int = 0
	for member: Hero in game._squad:
		if is_instance_valid(member) and not member.is_dead:
			ratio_sum += member.health / maxf(1.0, member.max_health)
			alive += 1
	return ratio_sum / float(maxi(1, alive))


static func count_living_healers(game: Game) -> int:
	var count: int = 0
	for member: Hero in game._squad:
		if is_instance_valid(member) and not member.is_dead and member.can_heal:
			count += 1
	return count


static func collect_threats(game: Game, leader: Hero, radius: float) -> Array[Enemy]:
	var out: Array[Enemy] = []
	var radius_sq: float = radius * radius
	for enemy: Enemy in game._enemies:
		if not is_instance_valid(enemy) or enemy.is_dead or not enemy.visible or enemy.is_sleeping:
			continue
		if leader.global_position.distance_squared_to(enemy.global_position) <= radius_sq:
			out.append(enemy)
	return out


## Sidestep perpendicular to the nearest enemy projectile that will hit the leader soon.
static func find_projectile_dodge(bot: AutoplayBot, game: Game, map: Map, leader: Hero) -> Vector2:
	var pos: Vector2 = leader.global_position
	var best_t: float = PROJECTILE_LOOKAHEAD
	var best_dir: Vector2 = Vector2.ZERO
	for child: Node in game._projectiles.get_children():
		var proj: Projectile = child as Projectile
		if proj == null or proj.is_effect or proj.source_hero != null or not proj.is_physics_processing() or proj.speed <= 1.0:
			continue
		if proj.direction.length_squared() < 0.01:
			continue
		var dir: Vector2 = proj.direction.normalized()
		var rel: Vector2 = pos - proj.global_position
		var along: float = rel.dot(dir)
		if along <= 0.0:
			continue
		var t: float = along / proj.speed
		if t >= best_t:
			continue
		var perp: Vector2 = Vector2(-dir.y, dir.x)
		var lateral: float = rel.dot(perp)
		if absf(lateral) > PROJECTILE_LATERAL_HIT:
			continue
		best_t = t
		best_dir = perp * (1.0 if lateral >= 0.0 else -1.0)
	if best_dir == Vector2.ZERO:
		return Vector2.ZERO
	if bot._is_step_walkable(map, pos + best_dir * 16.0):
		return best_dir
	if bot._is_step_walkable(map, pos - best_dir * 16.0):
		return -best_dir
	return Vector2.ZERO


## Normal-room fighting: hold the formation against melee waves, snake around archer packs, dive necromancers.
func compute_room_combat_move(bot: AutoplayBot, game: Game, map: Map, leader: Hero, target: Enemy, delta: float) -> Vector2:
	var dodge: Vector2 = find_projectile_dodge(bot, game, map, leader)
	if dodge != Vector2.ZERO:
		return dodge
	if target is Necromancer or target.is_damage_immune or game._squad.size() <= 2:
		return bot._compute_combat_move(game, map, leader, target, delta)

	var threats: Array[Enemy] = collect_threats(game, leader, THREAT_RADIUS)
	var ranged_count: int = 0
	var melee_count: int = 0
	for enemy: Enemy in threats:
		if enemy.can_ranged:
			ranged_count += 1
		else:
			melee_count += 1

	# Push by default; only snake around pure archer packs so the squad never stands still in a volley lane.
	if ranged_count >= SNAKE_MIN_RANGED and melee_count == 0:
		return _compute_snake_move(bot, map, leader, target, delta)
	return bot._compute_combat_move(game, map, leader, target, delta)


static func has_threat_within(game: Game, leader: Hero, radius: float) -> bool:
	return not collect_threats(game, leader, radius).is_empty()


static func has_live_cannonballs(game: Game) -> bool:
	for child: Node in game._projectiles.get_children():
		var strike: CannonballStrike = child as CannonballStrike
		if strike != null and not strike._has_impacted:
			return true
	return false


func _compute_snake_move(bot: AutoplayBot, map: Map, leader: Hero, target: Enemy, delta: float) -> Vector2:
	var pos: Vector2 = leader.global_position
	var center: Vector2 = target.global_position
	var radial: Vector2 = pos - center
	var dist: float = radial.length()
	if dist < 1.0:
		radial = Vector2.RIGHT
		dist = 1.0
	if dist > SNAKE_ORBIT_RADIUS + SNAKE_APPROACH_SLACK or not SquadNavigator.has_line_of_sight(leader, center):
		return bot._steer_toward(map, leader, center, delta)

	bot._cached_path = PackedVector2Array()
	var out_dir: Vector2 = radial / dist
	var correction: float = clampf((SNAKE_ORBIT_RADIUS - dist) / 40.0, -1.0, 1.0)
	var move: Vector2 = (Vector2(-out_dir.y, out_dir.x) * _orbit_sign + out_dir * correction).normalized()
	if bot._is_step_walkable(map, pos + move * STEP_PROBE):
		return move
	_orbit_sign = -_orbit_sign
	_orbit_timer = SNAKE_FLIP_TIME
	move = (Vector2(-out_dir.y, out_dir.x) * _orbit_sign + out_dir * correction).normalized()
	if bot._is_step_walkable(map, pos + move * STEP_PROBE):
		return move
	return bot._steer_toward(map, leader, center, delta)


## Grab a heal potion if one is close, otherwise back off from nearby enemies and let the healers work.
## A non-empty potion_room restricts potion pickups to that room (locked event rooms).
func compute_regroup_move(bot: AutoplayBot, game: Game, map: Map, leader: Hero, potion_room: Rect2i, delta: float) -> Vector2:
	var heal_potion: Vector2 = bot._find_nearest_potion(game, map, leader, true)
	if heal_potion != Vector2.ZERO and (potion_room == Rect2i() or potion_room.has_point(map.local_to_map(heal_potion))):
		return bot._steer_toward(map, leader, heal_potion, delta)
	var dodge: Vector2 = find_projectile_dodge(bot, game, map, leader)
	if dodge != Vector2.ZERO:
		return dodge
	var threats: Array[Enemy] = collect_threats(game, leader, THREAT_RADIUS)
	var pos: Vector2 = leader.global_position
	var nearest_dist: float = INF
	var centroid: Vector2 = Vector2.ZERO
	for enemy: Enemy in threats:
		nearest_dist = minf(nearest_dist, pos.distance_to(enemy.global_position))
		centroid += enemy.global_position
	if threats.is_empty() or nearest_dist >= REGROUP_SAFE_DIST:
		bot._cached_path = PackedVector2Array()
		return Vector2.ZERO

	if _regroup_repick <= 0.0 or pos.distance_squared_to(_regroup_point) <= REGROUP_ARRIVE_DIST_SQ:
		_regroup_point = _pick_retreat_point(bot, map, leader, threats)
		_regroup_repick = REGROUP_REPICK_TIME
	if _regroup_point == Vector2.ZERO:
		centroid /= float(threats.size())
		bot._cached_path = PackedVector2Array()
		return bot._pick_safe_kite_direction(map, pos, (pos - centroid).normalized())
	return bot._steer_toward(map, leader, _regroup_point, delta)


static func _pick_retreat_point(bot: AutoplayBot, map: Map, leader: Hero, threats: Array[Enemy]) -> Vector2:
	var pos: Vector2 = leader.global_position
	var best_pos: Vector2 = Vector2.ZERO
	var best_score: float = -INF
	for radius: float in REGROUP_CANDIDATE_RADII:
		for step: int in range(REGROUP_CANDIDATE_STEPS):
			var cand: Vector2 = pos + Vector2.from_angle(float(step) * TAU / float(REGROUP_CANDIDATE_STEPS)) * radius
			if not bot._is_step_walkable(map, cand) or not SquadNavigator.has_line_of_sight(leader, cand):
				continue
			var min_dist: float = INF
			var mid_min_dist: float = INF
			var mid: Vector2 = (pos + cand) * 0.5
			for enemy: Enemy in threats:
				min_dist = minf(min_dist, cand.distance_to(enemy.global_position))
				mid_min_dist = minf(mid_min_dist, mid.distance_to(enemy.global_position))
			var score: float = minf(min_dist, 260.0) + minf(mid_min_dist, 120.0) * 0.5 - radius * 0.15
			if score > best_score:
				best_score = score
				best_pos = cand
	return best_pos


## Orbit or hold at desired_dist from the boss while Priests heal the squad.
func compute_boss_kite_heal_move(
	bot: AutoplayBot,
	game: Game,
	map: Map,
	leader: Hero,
	boss: Boss,
	desired_dist: float,
	_delta: float,
) -> Vector2:
	var dodge: Vector2 = find_projectile_dodge(bot, game, map, leader)
	if dodge != Vector2.ZERO:
		return dodge
	var pos: Vector2 = leader.global_position
	var away: Vector2 = pos - boss.global_position
	var dist: float = away.length()
	var away_dir: Vector2 = away / dist if dist > 1.0 else Vector2.RIGHT
	bot._cached_path = PackedVector2Array()
	if dist < desired_dist - 16.0:
		return bot._pick_safe_kite_direction(map, pos, away_dir)
	if dist > desired_dist + 36.0:
		return Vector2.ZERO
	var base_tangent: Vector2 = Vector2(-away_dir.y, away_dir.x)
	for flip: float in [1.0, -1.0]:
		var candidate_sign: float = _orbit_sign * flip
		var tangent: Vector2 = base_tangent * candidate_sign
		if bot._is_step_walkable(map, pos + tangent * STEP_PROBE):
			_orbit_sign = candidate_sign
			return tangent
	return Vector2.ZERO


## Boss fights: push for fast kills; against Elozeny hold a clear window during barrages instead of walking into falling shells.
func compute_boss_fight_move(bot: AutoplayBot, game: Game, map: Map, leader: Hero, boss: Boss, delta: float) -> Vector2:
	var dodge: Vector2 = find_projectile_dodge(bot, game, map, leader)
	if dodge != Vector2.ZERO:
		return dodge
	if boss is Elozeny:
		var elo: Elozeny = boss as Elozeny
		var live_shells: bool = has_live_cannonballs(game)
		if elo._attack_state == Elozeny.AttackState.BARRAGE or live_shells:
			var pos: Vector2 = leader.global_position
			var away: Vector2 = pos - boss.global_position
			var dist: float = away.length()
			if dist < 105.0:
				bot._cached_path = PackedVector2Array()
				var away_dir: Vector2 = away / dist if dist > 1.0 else Vector2.RIGHT
				var kite_dir: Vector2 = bot._pick_safe_kite_direction(map, pos, away_dir)
				return Vector2.ZERO if _is_step_near_cannonball(game, pos, kite_dir) else kite_dir
			if live_shells or dist <= 136.0:
				bot._cached_path = PackedVector2Array()
				return Vector2.ZERO
			var step_in: Vector2 = bot._steer_toward(map, leader, boss.global_position, delta)
			return Vector2.ZERO if _is_step_near_cannonball(game, pos, step_in) else step_in
	return bot._compute_combat_move(game, map, leader, boss, delta)


static func _is_step_near_cannonball(game: Game, pos: Vector2, move_dir: Vector2) -> bool:
	if move_dir.length_squared() < 0.01:
		return false
	var step_pos: Vector2 = pos + move_dir.normalized() * STEP_PROBE
	for child: Node in game._projectiles.get_children():
		var strike: CannonballStrike = child as CannonballStrike
		if strike == null or strike._has_impacted:
			continue
		var margin: float = strike._impact_radius + 22.0
		if step_pos.distance_squared_to(strike.global_position) <= margin * margin:
			return true
	return false
