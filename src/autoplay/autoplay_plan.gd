# SPDX-FileCopyrightText: 2026 Juan Medina
# SPDX-License-Identifier: MIT

class_name AutoplayPlan
extends WorldPlan

var forced_seed: int = 0
var forced_max_depth: int = WorldPlan.MAX_DEPTH
var forced_boss_id: StringName = &""


func generate(seed_val: int = 0, max_depth: int = WorldPlan.MAX_DEPTH) -> void:
	var target_seed: int = forced_seed if forced_seed != 0 else seed_val
	var target_depth: int = forced_max_depth if forced_max_depth > 0 else max_depth
	if target_seed != 0:
		seed(target_seed)
	super.generate(target_seed, target_depth)
	if forced_boss_id != &"":
		for enc: BossEncounter in boss_encounters.values():
			enc.boss_id = forced_boss_id


static func build_room_graph(map: Map) -> Dictionary[Rect2i, Array]:
	var graph: Dictionary[Rect2i, Array] = {}
	var plan: WorldPlan = map.plan
	graph[plan.hero_room] = []

	for room: Rect2i in plan.rooms:
		graph[room] = []

	for d1_room: Rect2i in plan.get_depth_rooms(1):
		_connect_rooms(graph, plan.hero_room, d1_room)

	for parent_room: Rect2i in plan.room_children:
		var children: Array = plan.room_children[parent_room]
		for child_var: Variant in children:
			if child_var is Rect2i:
				var child_room: Rect2i = child_var
				_connect_rooms(graph, parent_room, child_room)

	for room_a: Rect2i in plan._room_neighbors:
		var neighbors: Array = plan._room_neighbors[room_a]
		for n_var: Variant in neighbors:
			if n_var is Rect2i:
				var n_room: Rect2i = n_var
				_connect_rooms(graph, room_a, n_room)

	return graph


static func _connect_rooms(graph: Dictionary[Rect2i, Array], room_a: Rect2i, room_b: Rect2i) -> void:
	if not graph.has(room_a):
		graph[room_a] = []
	if not graph[room_a].has(room_b):
		graph[room_a].append(room_b)
	if not graph.has(room_b):
		graph[room_b] = []
	if not graph[room_b].has(room_a):
		graph[room_b].append(room_a)
