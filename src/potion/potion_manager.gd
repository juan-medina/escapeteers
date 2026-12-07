# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name PotionManager
extends RefCounted

const POTION_SCENE: PackedScene = preload("res://potion/potion_pickup.tscn")
const COIN_SCENE: PackedScene = preload("res://coin/coin.tscn")
const MAX_HEAL_VFX_PER_TICK: int = 6
const COMBAT_DROP_COOLDOWN: float = 10.0
const MAX_ACTIVE_COMBAT_DROPS: int = 2
const COMBAT_HEALTH_DROP_CHANCE: float = 0.10
const COMBAT_FURY_DROP_CHANCE: float = 0.08
const SQUAD_INJURED_HP_RATIO: float = 0.85
const HERO_INJURED_HP_RATIO: float = 0.80

var _pickups: Node2D = null
var _projectiles: Node2D = null
var _hud: Hud = null
var _heal_effect_scene: PackedScene = null
var _potions: Array[PotionPickup] = []
var _haste_timer: float = 0.0
var _fury_timer: float = 0.0
var _haste_active: bool = false
var _fury_active: bool = false
var _heal_ticks_left: int = 0
var _heal_tick_timer: float = 0.0
var _xp_ticks_left: int = 0
var _xp_tick_timer: float = 0.0
var _xp_pending: float = 0.0
var _combat_drop_cooldown: float = 0.0


func setup(pickups: Node2D, projectiles: Node2D, hud: Hud, heal_effect_scene: PackedScene) -> void:
	_pickups = pickups
	_projectiles = projectiles
	_hud = hud
	_heal_effect_scene = heal_effect_scene


func spawn_at(pos: Vector2, potion_type: PotionPickup.PotionType, is_combat_drop: bool = false, pop: bool = false) -> PotionPickup:
	var potion: PotionPickup = POTION_SCENE.instantiate() as PotionPickup
	potion.is_combat_drop = is_combat_drop
	_pickups.add_child(potion)
	potion.position = pos
	potion.setup(potion_type)
	if pop:
		potion.play_drop_pop()
	_potions.append(potion)
	return potion


func spawn_list(spawns: Array[Dictionary], pop: bool = false) -> void:
	for item: Dictionary in spawns:
		var pos: Vector2 = item[&"pos"]
		var potion_type: PotionPickup.PotionType = item[&"type"]
		spawn_at(pos, potion_type, false, pop)


func spawn_pickups(pickups: Dictionary, coins: Array[Coin], pop: bool = false) -> void:
	var coin_positions: Array[Vector2] = pickups[&"coins"]
	for pos: Vector2 in coin_positions:
		_spawn_coin_at(pos, coins, pop)
	var potion_spawns: Array[Dictionary] = pickups[&"potions"]
	spawn_list(potion_spawns, pop)


func spawn_cell_pickups(coin_cells: Array[Vector2i], potion_spawns: Array[Dictionary], map: Map, coins: Array[Coin]) -> void:
	for cell: Vector2i in coin_cells:
		_spawn_coin_at(map.map_to_local(cell), coins)
	for item: Dictionary in potion_spawns:
		var cell: Vector2i = item[&"cell"]
		var potion_type: PotionPickup.PotionType = item[&"type"]
		spawn_at(map.map_to_local(cell), potion_type)


func _spawn_coin_at(pos: Vector2, coins: Array[Coin], pop: bool = false) -> void:
	var coin: Coin = COIN_SCENE.instantiate() as Coin
	_pickups.add_child(coin)
	coin.position = pos
	if pop:
		coin.play_drop_pop()
	coins.append(coin)


func check_coin_pickups(coins: Array[Coin], leader: Hero, delta: float) -> int:
	var gained: int = 0
	for i: int in range(coins.size() - 1, -1, -1):
		var coin: Coin = coins[i]
		if delta > 0.0:
			apply_magnet(coin, leader, delta, Coin.MAGNET_DISTANCE, Coin.MAGNET_MIN_SPEED, Coin.MAGNET_MAX_SPEED)
		if is_hero_touching(leader, coin.position, Coin.PICKUP_DISTANCE):
			coins.remove_at(i)
			coin.queue_free()
			gained += 1
			Codex.discover(Codex.Category.ITEMS, &"reroll_coin")
			Audio.play_sfx(Audio.Sfx.COIN_PICKUP)
	return gained


func check_pickups(squad: Array[Hero], leader: Hero, xp_required: float, delta: float) -> void:
	var any_injured: bool = is_squad_any_injured(squad)
	var i: int = _potions.size() - 1
	while i >= 0:
		var potion: PotionPickup = _potions[i]
		if delta > 0.0 and (potion.potion_type != PotionPickup.PotionType.HEALTH or any_injured):
			apply_magnet(
				potion,
				leader,
				delta,
				PotionPickup.MAGNET_DISTANCE,
				PotionPickup.MAGNET_MIN_SPEED,
				PotionPickup.MAGNET_MAX_SPEED,
			)
		if is_hero_touching(leader, potion.position, PotionPickup.PICKUP_DISTANCE):
			var potion_type: PotionPickup.PotionType = potion.potion_type
			_potions.remove_at(i)
			potion.queue_free()
			_apply_effect(potion_type, squad, leader, xp_required)
		i -= 1


func update_buffs(delta: float, squad: Array[Hero], leader: Hero) -> float:
	if leader.is_dead:
		return 0.0
	_combat_drop_cooldown = maxf(0.0, _combat_drop_cooldown - delta)
	if _haste_timer <= 0.0 and _fury_timer <= 0.0 and not _haste_active and not _fury_active and _heal_ticks_left <= 0 and _xp_ticks_left <= 0:
		return 0.0

	_haste_timer = maxf(0.0, _haste_timer - delta)
	_fury_timer = maxf(0.0, _fury_timer - delta)
	var haste_now: bool = _haste_timer > 0.0
	var fury_now: bool = _fury_timer > 0.0
	if haste_now != _haste_active or fury_now != _fury_active:
		_sync_squad_buffs(squad)

	if _heal_ticks_left > 0:
		_heal_tick_timer -= delta
		if _heal_tick_timer <= 0.0:
			_apply_heal_tick(squad)

	var xp_gained: float = 0.0
	if _xp_ticks_left > 0:
		_xp_tick_timer -= delta
		if _xp_tick_timer <= 0.0:
			var chunk: float = _xp_pending if _xp_ticks_left == 1 else roundf(_xp_pending / float(_xp_ticks_left))
			_xp_pending = maxf(0.0, _xp_pending - chunk)
			_xp_ticks_left -= 1
			if _xp_ticks_left > 0:
				_xp_tick_timer = PotionPickup.XP_TICK_INTERVAL
			if _xp_ticks_left == 2 or _xp_ticks_left == 0:
				leader.play_level_up_vfx()
			Audio.play_sfx(Audio.Sfx.POTION_XP)
			xp_gained = chunk

	_hud.update_potion_buffs(_haste_timer, _fury_timer, _heal_ticks_left > 0, _xp_ticks_left > 0)
	return xp_gained


func apply_buffs_to_hero(hero: Hero) -> void:
	hero.attack_speed_multiplier = PotionPickup.HASTE_ATTACK_SPEED_MULTIPLIER if _haste_timer > 0.0 else 1.0
	hero.damage_multiplier = PotionPickup.FURY_DAMAGE_MULTIPLIER if _fury_timer > 0.0 else 1.0


func get_speed_multiplier() -> float:
	return PotionPickup.HASTE_SPEED_MULTIPLIER if _haste_timer > 0.0 else 1.0


static func is_hero_touching(hero: Hero, pos: Vector2, dist: float) -> bool:
	return not hero.is_dead and pos.distance_squared_to(hero.position) <= dist * dist


static func apply_magnet(pickup: Node2D, leader: Hero, delta: float, magnet_dist: float, min_speed: float, max_speed: float) -> void:
	var to_leader: Vector2 = leader.position - pickup.position
	var dist_sq: float = to_leader.length_squared()
	if dist_sq <= 0.001 or dist_sq > magnet_dist * magnet_dist:
		return
	var dist: float = sqrt(dist_sq)
	var t: float = 1.0 - (dist / magnet_dist)
	var speed: float = lerpf(min_speed, max_speed, t)
	pickup.position += (to_leader / dist) * minf(dist, speed * delta)


static func is_squad_any_injured(squad: Array[Hero]) -> bool:
	for member: Hero in squad:
		if not member.is_dead and member.health < member.max_health:
			return true
	return false


static func is_squad_combat_injured(squad: Array[Hero]) -> bool:
	var total_hp: float = 0.0
	var total_max: float = 0.0
	for member: Hero in squad:
		if member.is_dead:
			continue
		if (member.health / maxf(1.0, member.max_health)) < HERO_INJURED_HP_RATIO:
			return true
		total_hp += member.health
		total_max += member.max_health
	return total_max > 0.0 and (total_hp / total_max) < SQUAD_INJURED_HP_RATIO


func try_spawn_enemy_drop(
	dead_enemy: Enemy,
	room: Rect2i,
	enemies: Array[Enemy],
	room_remaining: Dictionary[Rect2i, int],
	squad: Array[Hero],
	map: Map,
) -> void:
	if _combat_drop_cooldown > 0.0 or _count_active_combat_drops() >= MAX_ACTIVE_COMBAT_DROPS:
		return
	var pos: Vector2 = map.clamp_to_walkable(dead_enemy.global_position, room, 1) if room != Rect2i() else dead_enemy.global_position
	if is_squad_combat_injured(squad) and randf() < COMBAT_HEALTH_DROP_CHANCE:
		spawn_at(pos, PotionPickup.PotionType.HEALTH, true, true)
		_combat_drop_cooldown = COMBAT_DROP_COOLDOWN
		return
	var has_other_alive: bool = _has_other_alive_combat_enemies(dead_enemy, room, enemies, room_remaining)
	if has_other_alive and not _fury_active and not _has_active_fury_pickup() and randf() < COMBAT_FURY_DROP_CHANCE:
		spawn_at(pos, PotionPickup.PotionType.FURY, true, true)
		_combat_drop_cooldown = COMBAT_DROP_COOLDOWN


func _has_other_alive_combat_enemies(
	dead_enemy: Enemy,
	room: Rect2i,
	enemies: Array[Enemy],
	room_remaining: Dictionary[Rect2i, int],
) -> bool:
	if room != Rect2i() and room_remaining.get(room, 0) > 0:
		return true
	for other: Enemy in enemies:
		if other == dead_enemy or other.is_dead or not other.visible:
			continue
		if room != Rect2i() and other.home_room == room:
			return true
		if other.global_position.distance_squared_to(dead_enemy.global_position) <= 260.0 * 260.0:
			return true
	return false


func _count_active_combat_drops() -> int:
	var count: int = 0
	for potion: PotionPickup in _potions:
		if potion.is_combat_drop:
			count += 1
	return count


func _has_active_fury_pickup() -> bool:
	for potion: PotionPickup in _potions:
		if potion.potion_type == PotionPickup.PotionType.FURY:
			return true
	return false


func _apply_effect(potion_type: PotionPickup.PotionType, squad: Array[Hero], leader: Hero, xp_required: float) -> void:
	Codex.discover(Codex.Category.ITEMS, PotionPickup.get_codex_id(potion_type))
	_hud.show_event_toast(PotionPickup.get_toast_text(potion_type), PotionPickup.get_display_color(potion_type))
	match potion_type:
		PotionPickup.PotionType.HEALTH:
			_heal_ticks_left = PotionPickup.HEALTH_TICK_COUNT
			_heal_tick_timer = 0.0
			_apply_heal_tick(squad, false)
			Audio.play_sfx(Audio.Sfx.POTION_HEALTH)
		PotionPickup.PotionType.HASTE:
			_haste_timer = PotionPickup.HASTE_DURATION
			_sync_squad_buffs(squad)
			Audio.play_sfx(Audio.Sfx.POTION_HASTE)
		PotionPickup.PotionType.FURY:
			_fury_timer = PotionPickup.FURY_DURATION
			_sync_squad_buffs(squad)
			Audio.play_sfx(Audio.Sfx.POTION_FURY)
		PotionPickup.PotionType.XP:
			_xp_pending += roundf(xp_required * PotionPickup.XP_LEVEL_RATIO)
			_xp_ticks_left = PotionPickup.XP_TICK_COUNT
			_xp_tick_timer = PotionPickup.XP_START_DELAY
			leader.play_level_up_vfx()
			Audio.play_sfx(Audio.Sfx.POTION_XP)
	_hud.update_potion_buffs(_haste_timer, _fury_timer, _heal_ticks_left > 0, _xp_ticks_left > 0)


func _apply_heal_tick(squad: Array[Hero], play_sfx: bool = true) -> void:
	_heal_ticks_left -= 1
	if _heal_ticks_left > 0:
		_heal_tick_timer = PotionPickup.HEALTH_TICK_INTERVAL

	var vfx_targets: Array[Hero] = []
	for member: Hero in squad:
		if member.is_dead:
			continue
		var was_injured: bool = member.health < member.max_health
		member.heal(roundf(member.max_health * PotionPickup.HEALTH_TICK_RATIO))
		if was_injured and vfx_targets.size() < MAX_HEAL_VFX_PER_TICK:
			vfx_targets.append(member)

	for member: Hero in squad:
		if vfx_targets.size() >= MAX_HEAL_VFX_PER_TICK:
			break
		if not member.is_dead and not vfx_targets.has(member):
			vfx_targets.append(member)

	for member: Hero in vfx_targets:
		var effect: Projectile = Projectile.acquire(_heal_effect_scene)
		effect.global_position = member.global_position
		if effect.get_parent() == null:
			_projectiles.add_child(effect)
		effect.launch()

	if play_sfx:
		Audio.play_sfx(Audio.Sfx.HEAL)


func _sync_squad_buffs(squad: Array[Hero]) -> void:
	_haste_active = _haste_timer > 0.0
	_fury_active = _fury_timer > 0.0
	var atk_mult: float = PotionPickup.HASTE_ATTACK_SPEED_MULTIPLIER if _haste_active else 1.0
	var dmg_mult: float = PotionPickup.FURY_DAMAGE_MULTIPLIER if _fury_active else 1.0
	for member: Hero in squad:
		if not member.is_dead:
			member.attack_speed_multiplier = atk_mult
			member.damage_multiplier = dmg_mult
