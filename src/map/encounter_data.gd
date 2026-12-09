# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

## Loads and exposes typed tuning data for special event room encounters from encounters.json.
class_name EncounterData
extends RefCounted


class RunePlateTier:
	extends RefCounted
	var min_depth: int = 1
	var opening_spawn: int = 5
	var trickle_spawn: int = 3
	var trickle_interval: float = 4.0
	var max_alive: int = 10
	var plate_surge: int = 2

	static func from_dict(dict: Dictionary) -> RunePlateTier:
		var tier: RunePlateTier = RunePlateTier.new()
		tier.min_depth = CharacterData.req_int(dict, &"min_depth")
		tier.opening_spawn = CharacterData.req_int(dict, &"opening_spawn")
		tier.trickle_spawn = CharacterData.req_int(dict, &"trickle_spawn")
		tier.trickle_interval = CharacterData.req_float(dict, &"trickle_interval")
		tier.max_alive = CharacterData.req_int(dict, &"max_alive")
		tier.plate_surge = CharacterData.req_int(dict, &"plate_surge")
		return tier


class RosterTier:
	extends RefCounted
	var min_depth: int = 1
	var cycle: Array[StringName] = []

	static func from_dict(dict: Dictionary) -> RosterTier:
		var tier: RosterTier = RosterTier.new()
		tier.min_depth = CharacterData.req_int(dict, &"min_depth")
		tier.cycle = CharacterData.req_string_name_array(dict, &"cycle")
		return tier

	static func parse_list(raw: Array) -> Array[RosterTier]:
		var result: Array[RosterTier] = []
		for item: Variant in raw:
			assert(item is Dictionary, "Invalid RosterTier entry")
			var entry: Dictionary = item
			result.append(RosterTier.from_dict(entry))
		assert(not result.is_empty(), "RosterTier list cannot be empty")
		return result

	static func pick_cycle(tiers: Array[RosterTier], depth: int) -> Array[StringName]:
		var chosen: RosterTier = tiers[0]
		for tier: RosterTier in tiers:
			if depth >= tier.min_depth:
				chosen = tier
		return chosen.cycle


class RunePlatesConfig:
	extends RefCounted
	var max_xp_grants: int = 10
	var plate_radius: float = 44.0
	var charge_duration: float = 5.5
	var decay_rate: float = 1.0 / 16.5
	var shockwave_radius: float = 110.0
	var shockwave_knockback: float = 280.0
	var spawn_tiers: Array[RunePlateTier] = []
	var roster_tiers: Array[RosterTier] = []

	static func from_dict(dict: Dictionary) -> RunePlatesConfig:
		var cfg: RunePlatesConfig = RunePlatesConfig.new()
		cfg.max_xp_grants = CharacterData.req_int(dict, &"max_xp_grants")
		cfg.plate_radius = CharacterData.req_float(dict, &"plate_radius")
		cfg.charge_duration = CharacterData.req_float(dict, &"charge_duration")
		var decay_duration: float = CharacterData.req_float(dict, &"decay_duration")
		assert(decay_duration > 0.0, "decay_duration must be > 0")
		cfg.decay_rate = 1.0 / decay_duration
		cfg.shockwave_radius = CharacterData.req_float(dict, &"shockwave_radius")
		cfg.shockwave_knockback = CharacterData.req_float(dict, &"shockwave_knockback")
		for item: Variant in CharacterData.req_array(dict, &"spawn_tiers"):
			assert(item is Dictionary, "Invalid spawn_tier entry")
			var entry: Dictionary = item
			cfg.spawn_tiers.append(RunePlateTier.from_dict(entry))
		assert(not cfg.spawn_tiers.is_empty(), "spawn_tiers cannot be empty")
		cfg.roster_tiers = RosterTier.parse_list(CharacterData.req_array(dict, &"roster_tiers"))
		return cfg

	func get_spawn_tier(depth: int) -> RunePlateTier:
		var chosen: RunePlateTier = spawn_tiers[0]
		for tier: RunePlateTier in spawn_tiers:
			if depth >= tier.min_depth:
				chosen = tier
		return chosen

	func get_roster_cycle(depth: int) -> Array[StringName]:
		return RosterTier.pick_cycle(roster_tiers, depth)


class ObeliskGuardTier:
	extends RefCounted
	var min_depth: int = 1
	var even_roster: Array[StringName] = []
	var odd_roster: Array[StringName] = []

	static func from_dict(dict: Dictionary) -> ObeliskGuardTier:
		var tier: ObeliskGuardTier = ObeliskGuardTier.new()
		tier.min_depth = CharacterData.req_int(dict, &"min_depth")
		tier.even_roster = CharacterData.req_string_name_array(dict, &"even")
		tier.odd_roster = CharacterData.req_string_name_array(dict, &"odd")
		return tier


class CursedObelisksConfig:
	extends RefCounted
	var aura_radius_room_ratio: float = 0.42
	var min_aura_radius: float = 128.0
	var max_aura_radius: float = 224.0
	var default_aura_radius: float = 144.0
	var base_health: float = 260.0
	var health_growth: float = 0.18
	var guard_tiers: Array[ObeliskGuardTier] = []

	static func from_dict(dict: Dictionary) -> CursedObelisksConfig:
		var cfg: CursedObelisksConfig = CursedObelisksConfig.new()
		cfg.aura_radius_room_ratio = CharacterData.req_float(dict, &"aura_radius_room_ratio")
		cfg.min_aura_radius = CharacterData.req_float(dict, &"min_aura_radius")
		cfg.max_aura_radius = CharacterData.req_float(dict, &"max_aura_radius")
		cfg.default_aura_radius = CharacterData.req_float(dict, &"default_aura_radius")
		cfg.base_health = CharacterData.req_float(dict, &"base_health")
		cfg.health_growth = CharacterData.req_float(dict, &"health_growth")
		for item: Variant in CharacterData.req_array(dict, &"guard_tiers"):
			assert(item is Dictionary, "Invalid guard_tier entry")
			var entry: Dictionary = item
			cfg.guard_tiers.append(ObeliskGuardTier.from_dict(entry))
		assert(not cfg.guard_tiers.is_empty(), "guard_tiers cannot be empty")
		return cfg

	func get_guard_roster(depth: int, is_even: bool) -> Array[StringName]:
		var chosen: ObeliskGuardTier = guard_tiers[0]
		for tier: ObeliskGuardTier in guard_tiers:
			if depth >= tier.min_depth:
				chosen = tier
		if is_even:
			return chosen.even_roster.duplicate()
		return chosen.odd_roster.duplicate()


class WaveCountTier:
	extends RefCounted
	var min_depth: int = 1
	var count: int = 2

	static func from_dict(dict: Dictionary) -> WaveCountTier:
		var tier: WaveCountTier = WaveCountTier.new()
		tier.min_depth = CharacterData.req_int(dict, &"min_depth")
		tier.count = CharacterData.req_int(dict, &"count")
		return tier


class AmbushWaveConfig:
	extends RefCounted
	var min_count: int = 4
	var quota_mult: float = 0.55
	var roster_tiers: Array[RosterTier] = []

	static func from_dict(dict: Dictionary) -> AmbushWaveConfig:
		var cfg: AmbushWaveConfig = AmbushWaveConfig.new()
		cfg.min_count = CharacterData.req_int(dict, &"min_count")
		cfg.quota_mult = CharacterData.req_float(dict, &"quota_mult")
		cfg.roster_tiers = RosterTier.parse_list(CharacterData.req_array(dict, &"roster_tiers"))
		return cfg

	func get_roster_cycle(depth: int) -> Array[StringName]:
		return RosterTier.pick_cycle(roster_tiers, depth)


class WaveAmbushConfig:
	extends RefCounted
	var total_waves: int = 3
	var wave_start_delay: float = 0.8
	var inter_wave_delay: float = 1.4
	var pentagram_delay: float = 0.65
	var wave_1: AmbushWaveConfig = null
	var wave_2: AmbushWaveConfig = null
	var necromancer_tiers: Array[WaveCountTier] = []
	var escort_min_count: int = 4
	var escort_quota_mult: float = 0.50
	var escort_roster_tiers: Array[RosterTier] = []

	static func from_dict(dict: Dictionary) -> WaveAmbushConfig:
		var cfg: WaveAmbushConfig = WaveAmbushConfig.new()
		cfg.total_waves = CharacterData.req_int(dict, &"total_waves")
		cfg.wave_start_delay = CharacterData.req_float(dict, &"wave_start_delay")
		cfg.inter_wave_delay = CharacterData.req_float(dict, &"inter_wave_delay")
		cfg.pentagram_delay = CharacterData.req_float(dict, &"pentagram_delay")
		cfg.wave_1 = AmbushWaveConfig.from_dict(CharacterData.req_dict(dict, &"wave_1"))
		cfg.wave_2 = AmbushWaveConfig.from_dict(CharacterData.req_dict(dict, &"wave_2"))
		var final_dict: Dictionary = CharacterData.req_dict(dict, &"final_wave")
		for item: Variant in CharacterData.req_array(final_dict, &"necromancer_tiers"):
			assert(item is Dictionary, "Invalid necromancer_tier entry")
			var entry: Dictionary = item
			cfg.necromancer_tiers.append(WaveCountTier.from_dict(entry))
		assert(not cfg.necromancer_tiers.is_empty(), "necromancer_tiers cannot be empty")
		cfg.escort_min_count = CharacterData.req_int(final_dict, &"escort_min_count")
		cfg.escort_quota_mult = CharacterData.req_float(final_dict, &"escort_quota_mult")
		cfg.escort_roster_tiers = RosterTier.parse_list(CharacterData.req_array(final_dict, &"escort_roster_tiers"))
		return cfg

	func get_necromancer_count(depth: int) -> int:
		var chosen: WaveCountTier = necromancer_tiers[0]
		for tier: WaveCountTier in necromancer_tiers:
			if depth >= tier.min_depth:
				chosen = tier
		return chosen.count

	func get_final_escort_cycle(depth: int) -> Array[StringName]:
		return RosterTier.pick_cycle(escort_roster_tiers, depth)


class ClosingSpikesConfig:
	extends RefCounted
	var initial_arm_delay: float = 0.6
	var ring_telegraph_1_time: float = 1.0
	var ring_telegraph_2_time: float = 0.35
	var next_ring_interval: float = 3.0
	var retract_step_time: float = 0.10
	var retreat_reset_delay: float = 1.0
	var damage_max_hp_ratio: float = 0.30
	var hit_cooldown: float = 0.45

	static func from_dict(dict: Dictionary) -> ClosingSpikesConfig:
		var cfg: ClosingSpikesConfig = ClosingSpikesConfig.new()
		cfg.initial_arm_delay = CharacterData.req_float(dict, &"initial_arm_delay")
		cfg.ring_telegraph_1_time = CharacterData.req_float(dict, &"ring_telegraph_1_time")
		cfg.ring_telegraph_2_time = CharacterData.req_float(dict, &"ring_telegraph_2_time")
		cfg.next_ring_interval = CharacterData.req_float(dict, &"next_ring_interval")
		cfg.retract_step_time = CharacterData.req_float(dict, &"retract_step_time")
		cfg.retreat_reset_delay = CharacterData.req_float(dict, &"retreat_reset_delay")
		cfg.damage_max_hp_ratio = CharacterData.req_float(dict, &"damage_max_hp_ratio")
		cfg.hit_cooldown = CharacterData.req_float(dict, &"hit_cooldown")
		return cfg


const ENCOUNTERS_JSON_PATH: StringName = &"res://map/encounters.json"

static var _initialized: bool = false
static var rune_plates: RunePlatesConfig = null
static var cursed_obelisks: CursedObelisksConfig = null
static var wave_ambush: WaveAmbushConfig = null
static var closing_spikes: ClosingSpikesConfig = null


static func initialize() -> void:
	if _initialized:
		return

	var root: Dictionary = await CharacterData.load_json_file(ENCOUNTERS_JSON_PATH)
	if root.is_empty():
		return
	rune_plates = RunePlatesConfig.from_dict(CharacterData.req_dict(root, &"rune_plates"))
	cursed_obelisks = CursedObelisksConfig.from_dict(CharacterData.req_dict(root, &"cursed_obelisks"))
	wave_ambush = WaveAmbushConfig.from_dict(CharacterData.req_dict(root, &"wave_ambush"))
	closing_spikes = ClosingSpikesConfig.from_dict(CharacterData.req_dict(root, &"closing_spikes"))
	_initialized = true
