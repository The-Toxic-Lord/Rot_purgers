extends Node

class_name Enemy_manager

signal enemies_turn_ended

var map_gen : Map_generator
@export var temp : Array[Skill_able_data]
var char_planned_moves : Dictionary[Character_node, Planned_move_data] = {}
var occupied_cells : Array[Vector2i]

func _ready() -> void:
	ObjectLink.enemy_manager = self

func start_enemy_turn():
	char_planned_moves.clear()
	occupied_cells = map_gen.char_positions.keys().duplicate(true)
	await get_tree().process_frame
	for enemy in BattleHandler.enemies:
		#map_gen.set_camera_target(enemy)
		match enemy.stats.AI_type:
			Character_stats.AI_types.TURRET:
				await handle_turret_AI(enemy)
			Character_stats.AI_types.NORMAL:
				await handle_normal_AI(enemy)
			Character_stats.AI_types.CHARGER:
				await handle_charger_AI(enemy)
			Character_stats.AI_types.SPAWNER:
				await handle_spawner_AI(enemy)
			Character_stats.AI_types.FLYER, Character_stats.AI_types.FLYER_CHARGE:
				await handle_Flyer_IA(enemy)
			Character_stats.AI_types.NEIRO:
				handle_Neiro(enemy)
				await enemy_plan_finished
	for enemy in char_planned_moves:
		match enemy.stats.AI_type:
			Character_stats.AI_types.FLYER, Character_stats.AI_types.FLYER_CHARGE:
				enemy.move_flyer(char_planned_moves[enemy])
				var pos : Vector3 = char_planned_moves[enemy].target_pos
				var cell : Vector2i = Vector2i(roundi(pos.x / 2.0), roundi(pos.z / 2.0))
				map_gen.update_char_position(enemy, cell)
			_:
				
				enemy.make_planned_move(char_planned_moves[enemy])
				map_gen.update_char_position(enemy, char_planned_moves[enemy].target_cell)
	await get_tree().process_frame
	while true:
		await get_tree().create_timer(0.1).timeout
		var check := true
		for enemy in char_planned_moves:
			if !enemy.can_undo_move:
				check = false
		if check:
			break
	if !BattleHandler.order_array.is_empty():
		BattleHandler.execute_orders()
		await BattleHandler.orders_executed
	end_enemy_turn()

func end_enemy_turn():
	enemies_turn_ended.emit()

func handle_turret_AI(enemy : Character_node):
	
	if AI_can_attack([enemy.map_pos], enemy):
		return
	
	#var a_star := AStarGrid2D.new()
	#a_star.region = map_gen.selector_boundary
	#a_star.cell_size = Vector2i(1,1)
	#a_star.default_compute_heuristic = AStarGrid2D.HEURISTIC_CHEBYSHEV
	#a_star.default_estimate_heuristic = AStarGrid2D.HEURISTIC_CHEBYSHEV
	#a_star.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	#a_star.update()
	#
	#a_star.fill_solid_region(a_star.region, false)
	#a_star.update()
	#
	#for ally in BattleHandler.allies:
		#var path : Array[Vector2i] = a_star.get_id_path(enemy.map_pos, ally.map_pos)
		#if path.size() <= enemy.stats.attack_distance + 1 + enemy.stats.move_speed:
			#if path.size() <= enemy.stats.attack_distance + 1:
				#var height : int = map_gen.terrain_map[ally.map_pos].height
				#if abs(height - map_gen.terrain_map[enemy.map_pos].height) < enemy.stats.attack_height:
					#BattleHandler.add_attack(enemy, ally)
					#return
	
	#var target_cells : Array[Vector2i] = map_gen.get_flow_cells(enemy.map_pos, enemy.stats.attack_distance,
	#true, true, enemy.stats.attack_height)
	#var targets : Array[Character_node] = []
	#for cell in target_cells:
		#if map_gen.char_positions.has(cell):
			#var new_target : Character_node = map_gen.char_positions[cell]
			#if BattleHandler.allies.has(new_target):
				#targets.append(new_target)
	#if targets.is_empty():
		#return
	#var target : Character_node = targets.pick_random()
	#BattleHandler.add_attack(enemy, target)

func handle_normal_AI(enemy : Character_node):
	var move_cells : Array[Vector2i] = get_move_cells(enemy)
	
	if check_trigger(enemy):
		enemy.stats.AI_type = Character_stats.AI_types.CHARGER
		await handle_charger_AI(enemy)
		return
	
	for cell in occupied_cells:
		move_cells.erase(cell)
	move_cells.append(enemy.map_pos)
	if await AI_can_use_skill(move_cells, enemy):
		enemy.stats.AI_type = Character_stats.AI_types.CHARGER
		return
	
	if AI_can_attack(move_cells, enemy):
		enemy.stats.AI_type = Character_stats.AI_types.CHARGER
		return

func handle_charger_AI(enemy : Character_node):
	var move_cells : Array[Vector2i] = get_move_cells(enemy)
	
	for cell in occupied_cells:
		move_cells.erase(cell)
	move_cells.insert(0, enemy.map_pos)
	if await AI_can_use_skill(move_cells, enemy):
		return
	
	if AI_can_attack(move_cells, enemy):
		return
	
	await move_as_charger(enemy, move_cells)

func move_as_charger(enemy : Character_node, move_cells : Array[Vector2i]):
	var a_star := AStarGrid2D.new()
	a_star.region = map_gen.selector_boundary
	a_star.cell_size = Vector2i(1,1)
	a_star.default_compute_heuristic = AStarGrid2D.HEURISTIC_CHEBYSHEV
	a_star.default_estimate_heuristic = AStarGrid2D.HEURISTIC_CHEBYSHEV
	a_star.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	a_star.update()
	
	a_star.fill_solid_region(a_star.region)
	for cell in map_gen.terrain_map:
		a_star.set_point_solid(cell, false)
	for ally in BattleHandler.allies:
		a_star.set_point_solid(ally.map_pos, true)
	a_star.update()
	
	var targets : Array[Character_node] = []
	var paths : Array[Array] = []
	
	for ally in BattleHandler.allies:
		a_star.set_point_solid(ally.map_pos, false)
		var new_path : Array[Vector2i] = a_star.get_id_path(enemy.map_pos, ally.map_pos, true)
		if !new_path.is_empty():
			paths.append(new_path)
			targets.append(ally)
		a_star.set_point_solid(ally.map_pos, true)
	
	if paths.is_empty():
		return
	
	var path_id := 0
	for i in paths.size():
		var ch_path : Array = paths[i]
		if ch_path.size() < paths[path_id].size():
			path_id = i
	
	var target_cell : Vector2i = paths[path_id].back()
	var move_cell := enemy.map_pos
	var distance : int = get_flow_distance(move_cell, target_cell)
	for cell in move_cells:
		var ch_dist : int = get_flow_distance(cell, target_cell)
		if ch_dist < distance:
			distance = ch_dist
			move_cell = cell
	
	if move_cell != enemy.map_pos:
		var move := Planned_move_data.new()
		move.set_target(move_cell, move_cells, Map_generator.directions.S)
		char_planned_moves[enemy] = move
		
		occupied_cells.erase(enemy.map_pos)
		occupied_cells.append(move_cell)

func handle_spawner_AI(enemy : Character_node):
	var move_cells : Array[Vector2i] = get_move_cells(enemy)
	
	var dist_check := false
	for ally in BattleHandler.allies:
		if (ally.position - enemy.position).length() < enemy.stats.trigger_distance * 2.0:
			dist_check = true
	
	if !dist_check:
		return
	
	for cell in occupied_cells:
		move_cells.erase(cell)
	move_cells.insert(0, enemy.map_pos)
	
	if !AI_can_spawn(move_cells, enemy):
		#ADD
		pass

func handle_Flyer_IA(enemy : Character_node):
	var pos_pos : Array[Vector3] = [enemy.position]
	var desired_height : float = enemy.position.y
	if enemy.stats.move_speed != 0:
		pos_pos = get_possible_flyer_possition(enemy)
		desired_height = find_flyer_desired_height(enemy)
		if check_trigger(enemy):
			enemy.stats.AI_type = Character_stats.AI_types.FLYER_CHARGE
	
	if await flyer_can_attack(enemy, pos_pos, desired_height):
		if enemy.stats.move_speed != 0:
			enemy.stats.AI_type = Character_stats.AI_types.FLYER_CHARGE
			return
	
	if enemy.stats.AI_type == Character_stats.AI_types.FLYER_CHARGE:
		await move_closest_position(pos_pos, enemy)

func get_move_cells(enemy : Character_node, start_cell : Vector2i = enemy.map_pos) -> Array[Vector2i]:
	var dist : int = enemy.stats.get_stat_boosted(Character_stats.stats.move_speed)
	var jump : int = enemy.stats.get_stat_boosted(Character_stats.stats.jump_height)
	var move_cells : Array[Vector2i] = map_gen.get_flow_cells(start_cell, dist,
	false, true, jump, false)
	return move_cells

signal enemy_plan_finished

func move_closest_position(pos_pos : Array[Vector3], enemy : Character_node):
	var min_dist : float = 999999.0
	var selected_pos := Vector3.ZERO
	for pos in pos_pos:
		for ally in BattleHandler.allies:
			var dist : float = (pos - ally.position).length()
			if dist < min_dist:
				min_dist = dist
				selected_pos = pos
	if min_dist != 999999.0:
		await move_flyer(selected_pos, pos_pos, enemy)

func flyer_can_attack(enemy : Character_node, pos_pos : Array[Vector3], desired_height : float,
order_salvage := false) -> bool:
	var possible_pos : Dictionary[Vector3, Array] = {}
	for pos in pos_pos:
		for ally in BattleHandler.allies:
			if (ally.position - pos).length() > enemy.stats.attack_distance * 2.0:
				continue
			if pretend_fire(pos, ally.position, Vector3.ZERO):
				if possible_pos.has(pos):
					possible_pos[pos].append(ally)
				else:
					possible_pos[pos] = [ally]
				continue
	
	if !possible_pos.is_empty():
		for pos in possible_pos:
			if pos.y == desired_height:
				await move_flyer(pos, pos_pos, enemy)
				BattleHandler.add_attack(enemy, possible_pos[pos].pick_random())
				return true
		var pos = possible_pos.keys().pick_random()
		if !order_salvage:
			await move_flyer(pos, pos_pos, enemy)
		BattleHandler.add_attack(enemy, possible_pos[pos].pick_random())
		return true
	
	return false

func move_flyer(pos : Vector3, pos_pos : Array[Vector3], enemy : Character_node):
	var pl_pos := Planned_move_data.new()
	pl_pos.set_3d(pos, pos_pos)
	char_planned_moves[enemy] = pl_pos
	
	occupied_cells.erase(enemy.map_pos)
	var cell : Vector2i = Vector2i(roundi(pos.x / 2.0), roundi(pos.z / 2.0))
	occupied_cells.append(cell)

func find_flyer_desired_height(enemy : Character_node) -> float:
	var desired_height : float
	var dist : int = enemy.stats.get_stat_boosted(Character_stats.stats.move_speed)
	var cells := map_gen.get_flow_cells(
		enemy.map_pos, dist, true, true,
		9999, true, true, true
	)
	var h_d : Dictionary[float, int] = {}
	for cell in cells:
		if !map_gen.map_cells.has(cell):
			continue
		if h_d.has(map_gen.map_cells[cell].position.y):
			h_d[map_gen.map_cells[cell].position.y] += 1
		else:
			h_d[map_gen.map_cells[cell].position.y] = 1
	var d_h_num := 0
	for height : float in h_d.keys():
		if d_h_num < h_d[height]:
			desired_height = height
			d_h_num = h_d[height]
	return desired_height

var neib_3d : Array[Vector3] = [
	Vector3i.UP, Vector3i.DOWN, Vector3i.FORWARD * 2.0, 
	Vector3i.BACK * 2.0, Vector3i.RIGHT * 2.0, Vector3i.LEFT * 2.0
]
func get_possible_flyer_possition(enemy : Character_node) -> Array[Vector3]:
	var distance : int = enemy.stats.move_speed * enemy.stats.jump_height
	var border : Array[Vector3] = [enemy.position]
	var checked_pos : Array[Vector3] = []
	while distance > 0:
		var new_border : Array[Vector3] = []
		for pos in border:
			checked_pos.append(pos)
			for neib in neib_3d:
				var new_pos : Vector3 = pos + neib
				if checked_pos.has(new_pos):
					continue
				if new_border.has(new_pos):
					continue
				var cell : Vector2i = Vector2i(roundi(new_pos.x / 2.0), roundi(new_pos.z / 2.0))
				if occupied_cells.has(cell) and cell != enemy.map_pos:
					continue
				if map_gen.map_cells.has(cell):
					var height : float = map_gen.map_cells[cell].position.y
					var cell_is_ground : bool = true if map_gen.terrain_map[cell].depth == 0 else false
					if cell_is_ground and new_pos.y <= height:
						continue
					elif !cell_is_ground:
						var depth : float = map_gen.terrain_map[cell].depth * 0.1
						if new_pos.y >= height - depth:
							continue
				new_border.append(new_pos)
		border = new_border
		distance -= 10
	checked_pos.append_array(border)
	#var delete_3d : Array[Vector3] = []
	#for pos in checked_pos:
		#var cell : Vector2i = Vector2i(roundi(pos.x / 2.0), roundi(pos.z / 2.0))
		#if !map_gen.map_cells.has(cell):
			#continue
		#if pos.y <= map_gen.map_cells[cell].position.y or (occupied_cells.has(cell) and cell != enemy.map_pos):
			#delete_3d.append(pos)
	#for pos in delete_3d:
		#checked_pos.erase(pos)
	
	return checked_pos

func AI_can_spawn(move_cells : Array[Vector2i], enemy : Character_node) -> bool:
	move_cells.shuffle()
	for cell in move_cells:
		for n_c in neib_side:
			var new_cell : Vector2i = cell + n_c
			if !map_gen.map_cells.has(new_cell):
				continue
			if occupied_cells.has(new_cell):
				continue
			if !map_gen.terrain_map[new_cell].passable:
				continue
			occupied_cells.append(new_cell)
			var enemy_stats : Character_stats = ResourceLoader.load(enemy.stats.spawn_node_UUID)
			var dir : Map_generator.directions = map_gen.vector_to_dir[n_c]
			var move := Planned_move_data.new()
			move.set_target(cell, move_cells, dir)
			char_planned_moves[enemy] = move
			BattleHandler.add_spawn(enemy_stats, new_cell, dir, enemy)
			
			occupied_cells.erase(enemy.map_pos)
			occupied_cells.append(cell)
			
			#if cell != enemy.map_pos:
				#enemy.move(cell, map_gen.terrain_map, move_cells, 
				#map_gen.selector_boundary, map_gen.map_cells)
				#await enemy.move_finished
			#if enemy.current_direction != dir:
				#enemy.turn(dir)
				#await enemy.direction_changed
			
			#await map_gen.spawn_enemy(enemy_stats, new_cell, dir)
			return true
	return false

func AI_can_use_skill(move_cells : Array[Vector2i], enemy : Character_node,
 order_salvage := false) -> bool:
	var skill_possibilities : Array[Skill_able_data] = []
	for cell in move_cells:
		skill_possibilities.append_array(can_use_skills_in_position(enemy, cell))
	temp = skill_possibilities
	if !skill_possibilities.is_empty():
		# ADD difficulty paths
		# on hight difficulties enemies must evade damage cells in already issued orders
		# ADD maybe randomness to chosen skill among best, but this add time to calculation
		# ADD dificulty priority to target weak targets
		var max_targets := 0
		var frienly_targets := 0
		var chosen_possibility : Skill_able_data
		for skill_possible in skill_possibilities:
			if max_targets < skill_possible.enemy_targets.size():
				chosen_possibility = skill_possible
				max_targets = skill_possible.enemy_targets.size()
				frienly_targets = skill_possible.targets.size() - max_targets
			elif max_targets == skill_possible.enemy_targets.size() and\
			 frienly_targets > skill_possible.targets.size() - skill_possible.enemy_targets.size():
				chosen_possibility = skill_possible
				max_targets = skill_possible.enemy_targets.size()
				frienly_targets = skill_possible.targets.size() - max_targets
		
		await skill_possibility_to_order(chosen_possibility, move_cells, enemy, order_salvage)
		return true
	return false

func skill_possibility_to_order(chosen_possibility : Skill_able_data, 
move_cells : Array[Vector2i], enemy : Character_node, order_salvage := false):
	if !order_salvage:
		var move : Planned_move_data
		
		if chosen_possibility.skill.skill_map.bound_to_char:
			move = Planned_move_data.new()
			move.set_target(chosen_possibility.used_position, 
		move_cells, chosen_possibility.dir)
		else:
			move = Planned_move_data.new()
			move.set_target(chosen_possibility.used_position, 
		move_cells, get_new_dir(chosen_possibility.used_position, chosen_possibility.target_cell))
	
		char_planned_moves[enemy] = move
		occupied_cells.erase(enemy.map_pos)
		occupied_cells.append(chosen_possibility.used_position)
		
	BattleHandler.add_skill(enemy, chosen_possibility.skill, 
	chosen_possibility.damage_cells, chosen_possibility.move_cells, chosen_possibility.target_cell)

func AI_can_attack(move_cells : Array[Vector2i], enemy : Character_node,
order_salvage := false) -> bool:
	var attack_possibilities : Dictionary[Vector2i, Array] = {}
	for cell in move_cells:
		@warning_ignore("confusable_local_declaration")
		var targets : Array[Vector2i] = can_attack_fom_position(
			enemy.stats.attack_distance, cell, enemy.stats.attack_height)
		if !targets.is_empty():
			attack_possibilities[cell] = targets
	
	if !attack_possibilities.is_empty():
		var chosen_possibility : Vector2i = attack_possibilities.keys().pick_random()
		var target : Vector2i = attack_possibilities[chosen_possibility].pick_random()
		
		var dir : Map_generator.directions = get_new_dir(chosen_possibility, target)
		
		if !order_salvage:
			var move := Planned_move_data.new()
			move.set_target(chosen_possibility, 
			move_cells, dir)
			char_planned_moves[enemy] = move
			occupied_cells.erase(enemy.map_pos)
			occupied_cells.append(chosen_possibility)
		
		BattleHandler.add_attack(enemy, map_gen.char_positions[target])
		return true
	return false

func get_new_dir(cell : Vector2i, target_cell : Vector2i) -> Map_generator.directions:
	var diff : Vector2i = target_cell - cell
	var angle : float = rad_to_deg(Vector2(0, -1).angle_to(diff))
	if angle <= 45 and angle >= -45:
		return Map_generator.directions.N
	elif angle > 45 and angle <= 135:
		return Map_generator.directions.E
	elif angle < -45 and angle >= -135:
		return Map_generator.directions.W
	else:
		return Map_generator.directions.S

var neib_side : Array[Vector2i] = [
	Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT
]

func can_attack_fom_position(attack_distance : int, position_cell : Vector2i,
char_attack_height : int) -> Array[Vector2i]:
	var range_cells : Array[Vector2i] = map_gen.get_flow_cells(position_cell, attack_distance,
	true, true, 9999, true, true, true)
	var targers : Array[Vector2i] = []
	var char_height : int = map_gen.terrain_map[position_cell].height
	for cell in range_cells:
		if !map_gen.char_positions.has(cell):
			continue
		var char_node : Character_node = map_gen.char_positions[cell]
		if !BattleHandler.allies.has(char_node):
			continue
		var cell_height : int = map_gen.terrain_map[cell].height
		if abs(cell_height - char_height) > char_attack_height:
			continue
		var pos : Vector3 = map_gen.map_cells[position_cell].position
		if pretend_fire(pos, char_node.position):
			targers.append(cell)
	return targers

func can_use_skills_in_position(char_node : Character_node, 
position_cell : Vector2i) -> Array[Skill_able_data]:
	var skills_able_data : Array[Skill_able_data] = []
	for skill in char_node.stats.skills:
		if skill.magic_cost > char_node.stats.magic:
			continue
		if skill.skill_map.bound_to_char:
			skills_able_data.append_array(can_use_bound_skill_in_position(skill, position_cell))
		else:
			var char_height : int = map_gen.terrain_map[position_cell].height
			skills_able_data.append_array(can_use_unbound_skill_in_position(skill, 
			position_cell, char_height, char_node.map_pos))
	return skills_able_data

func can_use_bound_skill_in_position(skill : Skill_base, 
char_map_pos : Vector2i) -> Array[Skill_able_data]:
	var char_height : int = map_gen.terrain_map[char_map_pos].height
	var dir_able : Dictionary[Map_generator.directions, bool] = {
		Map_generator.directions.N : false,
		Map_generator.directions.E : false,
		Map_generator.directions.S : false,
		Map_generator.directions.W : false
	}
	var skill_able_data_arr : Array[Skill_able_data] = []
	for dir in Map_generator.directions.values():
		var damage_cells : Array[Vector2i] = skill.skill_map.damage_cells.duplicate(true)
		for i in damage_cells.size():
			damage_cells[i] += char_map_pos
		if dir != Map_generator.directions.N:
			damage_cells = rotare_skill_cells_around_position(damage_cells, char_map_pos, dir)
		for cell in damage_cells:
			if map_gen.char_positions.has(cell):
				var cell_height : int = map_gen.terrain_map[cell].height
				if abs(cell_height - char_height) > skill.max_height_difference:
					continue
				var char_node : Character_node = map_gen.char_positions[cell]
				if BattleHandler.allies.has(char_node):
					dir_able[dir] = true
		var move_cells : Array[Vector2i] = skill.skill_map.move_cells.duplicate(true)
		if dir_able[dir] and !move_cells.is_empty():
			for i in move_cells.size():
				move_cells[i] += char_map_pos
			if dir != Map_generator.directions.N:
				move_cells = rotare_skill_cells_around_position(move_cells, char_map_pos, dir)
			for cell in move_cells:
				if map_gen.char_positions.has(cell):
					dir_able[dir] = false
				if !map_gen.map_cells.has(cell):
					dir_able[dir] = false
		if skill.line_of_sight_check:
			var check := false
			var attacker_pos : Vector3 = map_gen.map_cells[char_map_pos].position
			for cell in damage_cells:
				if map_gen.char_positions.has(cell):
					if BattleHandler.allies.has(map_gen.char_positions[cell]):
						var target_pos : Vector3 = map_gen.map_cells[cell].position
						if pretend_fire(attacker_pos, target_pos):
							check = true
			if !check:
				dir_able[dir] = false
			pass
		if dir_able[dir]:
			var skill_able_data := Skill_able_data.new()
			skill_able_data.skill = skill
			skill_able_data.dir = dir
			skill_able_data.damage_cells = damage_cells
			skill_able_data.used_position = char_map_pos
			skill_able_data.target_cell = map_gen.dir_to_vector[dir] + char_map_pos
			skill_able_data.move_cells = move_cells
			skill_able_data_arr.append(skill_able_data)
			for cell in damage_cells:
				if map_gen.char_positions.has(cell):
					var cell_height : int = map_gen.terrain_map[cell].height
					if abs(cell_height - char_height) > skill.max_height_difference:
						continue
					skill_able_data.targets.append(cell)
					var char_node : Character_node = map_gen.char_positions[cell]
					if BattleHandler.allies.has(char_node):
						skill_able_data.enemy_targets.append(cell)
	return skill_able_data_arr

func rotare_skill_cells_around_position(cells : Array[Vector2i], 
cell_pos : Vector2i, dir : Map_generator.directions) -> Array[Vector2i]:
	var rotated_cells : Array[Vector2i] = []
	for cell in cells:
		var temp_v : Vector2 = cell - cell_pos
		var angle : float = map_gen.dir_to_rad[dir] - map_gen.dir_to_rad[Map_generator.directions.N]
		temp_v = temp_v.rotated(angle)
		var new_cell : Vector2i = cell_pos + Vector2i(round(temp_v.x), round(temp_v.y))
		rotated_cells.append(new_cell)
	return rotated_cells

func can_use_unbound_skill_in_position(skill : Skill_base, 
map_pos : Vector2i, char_height : int, char_current_pos : Vector2i) -> Array[Skill_able_data]:
	var range_cells : Array[Vector2i] = map_gen.get_flow_cells(
		map_pos, skill.max_dist, true, true, skill.max_height_difference, true, false
	)
	var skill_able_data_arr : Array[Skill_able_data] = []
	for range_cell in range_cells:
		#var cell_height : int = map_gen.terrain_map[range_cell].height
		#if abs(cell_height - char_height) > skill.max_height_difference:
			#continue
		for dir in Map_generator.directions.values():
			var damage_cells : Array[Vector2i] = skill.skill_map.damage_cells.duplicate(true)
			for i in damage_cells.size():
				damage_cells[i] += range_cell
			if dir != Map_generator.directions.N:
				damage_cells = rotare_skill_cells_around_position(damage_cells, range_cell, dir)
			var check := false
			for cell in damage_cells:
				if map_gen.char_positions.has(cell):
					var cell_height : int = map_gen.terrain_map[cell].height
					if abs(cell_height - char_height) > skill.max_height_difference:
						continue
					var char_node : Character_node = map_gen.char_positions[cell]
					if BattleHandler.allies.has(char_node):
						check = true
			if check:
				var skill_able_data := Skill_able_data.new()
				skill_able_data.skill = skill
				skill_able_data.dir = dir
				skill_able_data.damage_cells = damage_cells
				skill_able_data.used_position = map_pos
				skill_able_data.target_cell = range_cell
				skill_able_data_arr.append(skill_able_data)
				for cell in damage_cells:
					if map_gen.char_positions.has(cell):
						if cell == char_current_pos and map_pos != char_current_pos:
							continue
						skill_able_data.targets.append(cell)
						var char_node : Character_node = map_gen.char_positions[cell]
						if BattleHandler.allies.has(char_node):
							skill_able_data.enemy_targets.append(cell)
					if cell == map_pos and !skill_able_data.targets.has(cell):
						skill_able_data.targets.append(cell)
	return skill_able_data_arr

func pretend_fire(attacker : Vector3, target : Vector3, 
attacker_offset : Vector3 = Vector3(0, 1.5, 0)) -> bool:
	var query := PhysicsRayQueryParameters3D.create(attacker + attacker_offset, target + Vector3(0, 1.5, 0))
	query.collide_with_areas = true
	query.collision_mask = 0x0002
	var space_state = ObjectLink.map_gen.get_world_3d().direct_space_state
	var result = space_state.intersect_ray(query)
	
	if result.has("collider"):
		return false
	return true

var neighbors_sides : Array[Vector2i] = [
	Vector2i.UP,
	Vector2i.RIGHT,
	Vector2i.DOWN,
	Vector2i.LEFT,
]


func get_flow_distance(cell : Vector2i, target_cell : Vector2i) -> int:
	if cell == target_cell:
		return 0
	var checked_cells : Array[Vector2i] = []
	var border : Array[Vector2i] = [cell]
	var terrain_map : Array[Vector2i] = map_gen.terrain_map.keys()
	var iter := 0
	while true:
		iter += 1
		var new_border : Array[Vector2i] = []
		for b_cell in border:
			for n_c in neighbors_sides:
				var new_cell : Vector2i = n_c + b_cell
				if !terrain_map.has(new_cell):
					continue
				if checked_cells.has(new_cell):
					continue
				if new_border.has(new_cell):
					continue
				new_border.append(new_cell)
			checked_cells.append(b_cell)
		border = new_border
		var check := false
		for b_cell in border:
			if b_cell == target_cell:
				check = true
				break
		if check:
			break
		if iter > 1000:
			break
	return iter

func check_trigger(enemy : Character_node) -> bool:
	var trigger_cell := map_gen.get_flow_cells(enemy.map_pos, enemy.stats.trigger_distance,
	true, true, 9999, true, false, true)
	for cell in trigger_cell:
		if !map_gen.char_positions.has(cell):
			continue
		var char_node : Character_node = map_gen.char_positions[cell]
		if BattleHandler.allies.has(char_node):
			return true
	return false

func salwage_failed_order(enemy : Character_node) -> bool:
	
	if enemy.stats.AI_type not in [Character_stats.AI_types.FLYER_CHARGE, 
	Character_stats.AI_types.FLYER_CHARGE]:
		var pos : Array[Vector2i] = [enemy.map_pos]
		if await AI_can_use_skill(pos, enemy, true):
			return true
		
		if AI_can_attack(pos, enemy):
			return true
	else:
		var pos : Array[Vector3] = [enemy.position]
		if await flyer_can_attack(enemy, pos, enemy.position.y):
			return true
	
	
	return false

func handle_Neiro(enemy : Character_node):
	await get_tree().process_frame
	var move_cells : Array[Vector2i] = get_move_cells(enemy)
	
	for cell in occupied_cells:
		move_cells.erase(cell)
	move_cells.insert(0, enemy.map_pos)
	
	if move_cells.size() == 1:
		Neiro_run_away(enemy)
		return
	
	var attack_possibilities : Dictionary[Vector2i, Array] = {}
	for cell in move_cells:
		@warning_ignore("confusable_local_declaration")
		var targets : Array[Vector2i] = can_attack_fom_position(
			enemy.stats.attack_distance, cell, enemy.stats.attack_height)
		if !targets.is_empty():
			attack_possibilities[cell] = targets
	
	# check for a kill
	if await check_for_kill(attack_possibilities, enemy, move_cells):
		return
	
	# if cannot kill look for rot targets
	var skill_possibilities : Array[Skill_able_data] = []
	for cell in move_cells:
		skill_possibilities.append_array(can_use_skills_in_position(enemy, cell))
	temp = skill_possibilities
	var best_possibilities : Array[Skill_able_data] = []
	var rot_added := 0
	if !skill_possibilities.is_empty():
		for skill_possible in skill_possibilities:
			var skill_rot_power : int = skill_possible.skill.rot_stage_add
			var _rot_added : int = 0
			for target_cell in skill_possible.enemy_targets:
				var rot_stage : int = map_gen.char_positions[target_cell].stats.rot_stage
				if rot_stage == 3:
					continue
				_rot_added += clampi(rot_stage + skill_rot_power, 0, 3) - rot_stage
			if _rot_added > rot_added:
				best_possibilities.clear()
				best_possibilities.append(skill_possible)
				rot_added = _rot_added
			elif _rot_added == rot_added:
				best_possibilities.append(skill_possible)
	
	if !best_possibilities.is_empty():
		if rot_added >= 3:
			var chosen_possibility := find_best_further_possibility(best_possibilities)
			skill_possibility_to_order(chosen_possibility, move_cells, enemy)
			enemy_plan_finished.emit()
			return
		elif rot_added == 2:
			#ADD check if target has zero rot
			if randf() > 0.5:
				var chosen_possibility := find_best_further_possibility(best_possibilities)
				skill_possibility_to_order(chosen_possibility, move_cells, enemy)
				enemy_plan_finished.emit()
				return
	
	if !attack_possibilities.is_empty():
		#ADD hard seek for better hit chance
		var possibility : Vector2i = attack_possibilities.keys().pick_random()
		var target_cell : Vector2i
		var rot_value : int = -1
		for target : Vector2i in attack_possibilities[possibility]:
			if map_gen.char_positions[target].stats.rot_stage > rot_value:
				rot_value = map_gen.char_positions[target].stats.rot_stage
				target_cell = target
		var dir : Map_generator.directions = get_new_dir(possibility, target_cell)
		await make_attack_order(possibility, enemy, target_cell, move_cells, dir)
		enemy_plan_finished.emit()
		return
	
	
	await move_as_charger(enemy, move_cells)
	enemy_plan_finished.emit()

func check_for_kill(attack_possibilities : Dictionary[Vector2i, Array],
 enemy : Character_node, move_cells : Array[Vector2i], order_salvage := false) -> bool:
	var rejected_targets : Array[Character_node] = []
	var selected_cell : Vector2i
	var selected_target : Character_node = null
	for cell in attack_possibilities.keys():
		var found_check := false
		for target_cell : Vector2i in attack_possibilities[cell]:
			var target : Character_node = map_gen.char_positions[target_cell]
			if rejected_targets.has(target):
				continue
			var hit_chance : float = ObjectLink.damage_manager.calc_hit_chance(target, enemy)
			var dmg_bonus : float = ObjectLink.damage_manager.cals_hit_acc_dmg_bonus(hit_chance)
			var damage : float = ObjectLink.damage_manager.calc_atk_damage(target, enemy, dmg_bonus)
			if damage > target.stats.health:
				selected_cell = cell
				selected_target = target
				found_check = true
				break
			else:
				rejected_targets.append(target)
		if found_check:
			break
	if selected_target != null:
		var dir : Map_generator.directions = get_new_dir(selected_cell, selected_target.map_pos)
		await make_attack_order(selected_cell, enemy, selected_target.map_pos,
		move_cells, dir, order_salvage)
		#if !order_salvage:
			#var move := Planned_move_data.new()
			#move.set_target(selected_cell, move_cells, dir)
			#char_planned_moves[enemy] = move
			#occupied_cells.erase(enemy.map_pos)
			#occupied_cells.append(selected_cell)
		#BattleHandler.add_attack(enemy, map_gen.char_positions[selected_target.map_pos])
		enemy_plan_finished.emit()
		return true
	return false

func find_best_further_possibility(best_possibilities : Array[Skill_able_data]) -> Skill_able_data:
	var dist : int = 99
	var chosen_possibility := best_possibilities[0]
	for target in best_possibilities[0].enemy_targets:
		var _dist : int = get_flow_distance(best_possibilities[0].used_position, target)
		if _dist < dist:
			dist = _dist
	for possibility in best_possibilities:
		var pos : Vector2i = possibility.used_position
		var pos_dist : int = 99
		for target in possibility.enemy_targets:
			var _dist : int = get_flow_distance(pos, target)
			if _dist < pos_dist:
				pos_dist = _dist
		if pos_dist > dist:
			dist = pos_dist
			chosen_possibility = possibility
	return chosen_possibility

func make_attack_order(chosen_possibility : Vector2i, enemy : Character_node, target : Vector2i, 
move_cells : Array[Vector2i], dir : Map_generator.directions, order_salvage := false):
	if !order_salvage:
		var move := Planned_move_data.new()
		move.set_target(chosen_possibility, 
		move_cells, dir)
		char_planned_moves[enemy] = move
		occupied_cells.erase(enemy.map_pos)
		occupied_cells.append(chosen_possibility)
	
	BattleHandler.add_attack(enemy, map_gen.char_positions[target])

func Neiro_run_away(enemy : Character_node):
	var jump_cells : Array[Vector2i] = map_gen.get_flow_cells(enemy.map_pos, 3,
	true, true, 9999, true)
	
	for cell in occupied_cells:
		jump_cells.erase(cell)
	
	var max_dist := 0
	var furthest_cell : Vector2i
	var move_cells_found : Array[Vector2i]
	var selected_jump_cell : Vector2i
	for cell in jump_cells:
		if !map_gen.map_cells.has(cell):
			continue
		var move_cells : Array[Vector2i] = get_move_cells(enemy, cell)
		for move_cell in move_cells:
			var dist : int = get_flow_distance(enemy.map_pos, move_cell)
			if dist <= max_dist:
				continue
			max_dist = dist
			furthest_cell = move_cell
			move_cells_found = move_cells
			selected_jump_cell = cell
	
	if selected_jump_cell != null:
		enemy.make_jump(selected_jump_cell)
		await enemy.animation_ended
		map_gen.teleport_char(enemy, selected_jump_cell)
		
		var move := Planned_move_data.new()
		move.set_target(furthest_cell, move_cells_found, Map_generator.directions.S)
		char_planned_moves[enemy] = move
	
	await get_tree().process_frame
	enemy_plan_finished.emit()







#
