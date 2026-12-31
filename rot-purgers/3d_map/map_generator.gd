extends Node3D

class_name Map_generator

var neighbors_sides : Array[Vector2i] = [
	Vector2i.UP,
	Vector2i.RIGHT,
	Vector2i.DOWN,
	Vector2i.LEFT,
]

enum states { SELECT, MOVE, ATTACK, MENU, SKILL, SKILL_TERRAIN, SKILL_PROTECT }
var state : states = states.SELECT
var state_to_zone : Dictionary[states, String] = {
	states.MOVE : "uid://bfinhl1dtgkyo",
	states.ATTACK : "uid://bnwwdeckahhsa"
}

@onready var camera : Camera_controller = %Camera_position
@onready var map_ui: Map_UI = %Map_UI

@export var cell_size := 2.0
var map_cells : Dictionary[Vector2i, Map_cell] = {}
var map_cell_to_data_cell : Dictionary[Map_cell, Vector2i] = {}
var selector_boundary : Rect2i
var env_node : Node3D

var terrain_map : Dictionary[Vector2i, Terrain_data]
var object_map : Dictionary[Vector2i, Map_object]

var selected_char : Character_node
var selected_map_cell : Map_cell
var selected_cell : Vector2i
var selected_skill : Skill_base

var freze_selector := false

var char_positions : Dictionary[Vector2i, Character_node] = {}
var select_zones : Dictionary[Vector2i, Node3D] = {}
var move_zones : Dictionary[Vector2i, Node3D] = {}
var unbound_spell_range : Dictionary[Vector2i, Node3D] = {}
var unbound_spell_center : Vector2i
var skill_animation_target_cell : Vector2i

var map_data : Map_data
var spawn_zones : Dictionary[Vector2i, Node3D] = {}
var exit_zones : Dictionary[Vector2i, Node3D] = {}
var map_objects : Dictionary[Vector2i, Node3D] = {}
signal map_loaded

var void_cells : Dictionary[Vector2i, Map_cell] = {}
var cell_to_multi_inst : Dictionary[Vector2i, MultiMeshInstance3D] = {}
@onready var multi_mesh_instance_holder: Node3D = %MultiMeshInstance_holder

var terrain_mod_menu_active : bool = false
var active := false

func _ready() -> void:
	BattleHandler.map_gen = self
	ObjectLink.map_gen = self
	ObjectLink.map_camera = %Camera_position
	rot_zone_sc = preload("uid://demjls6g6q0ro")

func load_map(map : Map_data):
	await get_tree().process_frame
	terrain_map = map.terrain_map_data
	object_map = map.object_map_data
	map_data = map
	GlobalData.map_magic_cost_adjustment = map_data.magic_cost_adjustment
	 
	await load_static_stuff(map)
	
	await map_ui.populate_spawn_list(map_data)
	
	TransitionScreen.set_lb("spawning enemies")
	await get_tree().process_frame
	await spawn_enemies(map.enemy_map_data)
	TransitionScreen.reset_progress_bar()
	
	if map_data.text_data != null:
		freze_selector = true
		DialogueBalloon.start(map_data.text_data, map_data.text_cue)
		dialogue_end()
	else:
		activate_controlls()
	
	load_music()
	name = "Map_generator"
	map_loaded.emit()

func load_music():
	if map_data.music.size() == 1:
		SoundHandler.play_music(map_data.music[0])
	elif map_data.music.size() == 2:
		SoundHandler.play_music_intro_loop(map_data.music[0], map_data.music[1])

func load_static_stuff(map : Map_data):
	await calculate_boundary()
	
	TransitionScreen.set_lb("spawning cells")
	await get_tree().process_frame
	await spawn_cells()
	TransitionScreen.reset_progress_bar()
	
	%Camera_position.cell_boundary = selector_boundary
	await move_selector_to_spawn()
	
	TransitionScreen.set_lb("spawning objects")
	await get_tree().process_frame
	await spawn_objects()
	TransitionScreen.reset_progress_bar()
	
	await make_multi_meshes()
	await BattleHandler.new_battle_start()
	
	if map.environment_node != "":
		env_node = load(map.environment_node).instantiate()
		add_child(env_node)

func dialogue_end():
	await DialogueManager.dialogue_ended
	activate_controlls()

func activate_controlls():
	freze_selector = false
	%Camera_position.set_process(true)
	active = true

func make_multi_meshes():
	var mat_to_multi : Dictionary[StandardMaterial3D, MultiMeshInstance3D] = {}
	var mat_to_cells : Dictionary[StandardMaterial3D, Array] = {}
	for cell in terrain_map:
		var terr_data : Terrain_data = terrain_map[cell]
		if terr_data.floor_material is not StandardMaterial3D:
			continue
		var mat : StandardMaterial3D = terr_data.floor_material
		if !mat_to_multi.has(mat):
			var multi_inst := MultiMeshInstance3D.new()
			multi_inst.multimesh = MultiMesh.new()
			var multi := multi_inst.multimesh
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.mesh = load("uid://yobxpbt374w4")
			multi_inst.material_override = mat
			mat_to_multi[mat] = multi_inst
			multi.instance_count = 1
			multi_mesh_instance_holder.add_child(multi_inst)
		else:
			mat_to_multi[mat].multimesh.instance_count += 1
		if mat_to_cells.has(mat):
			mat_to_cells[mat].append(cell)
		else:
			mat_to_cells[mat] = [cell]
		cell_to_multi_inst[cell] = mat_to_multi[mat]
	
	for multi_inst : MultiMeshInstance3D in mat_to_multi.values():
		multi_inst.multimesh.visible_instance_count = multi_inst.multimesh.instance_count
	
	for mat in mat_to_multi:
		var id := 0
		for cell : Vector2i in mat_to_cells[mat]:
			var multi : MultiMesh = cell_to_multi_inst[cell].multimesh
			multi.set_instance_transform(id, Transform3D(Basis(), map_cells[cell].position))
			map_cells[cell].multimesh_id = id
			id += 1

func hide_multi(cell : Vector2i, id : int):
	var multi : MultiMesh = cell_to_multi_inst[cell].multimesh
	multi.set_instance_transform(id, Transform3D(Basis(), Vector3(0,9999,0)))

func spawn_cells():
	void_cells = {}
	var cell_num : int = map_data.map_size.x * map_data.map_size.y
	var tick := Time.get_unix_time_from_system()
	var i := 0
	for x in map_data.map_size.x:
		for y in map_data.map_size.y:
			i += 1
			if Time.get_unix_time_from_system() - tick >= 1.0:
				tick = Time.get_unix_time_from_system()
				TransitionScreen.update_progress(i as float/cell_num)
				await get_tree().process_frame
			var cell := Vector2i(x, y)
			if terrain_map.has(cell):
				var terr_data : Terrain_data = terrain_map[cell]
				var map_cell : Map_cell = get_map_cell(cell)
				map_cells[cell] = map_cell
				map_cell.position = Vector3(cell.x * cell_size, terr_data.height * 0.1 , cell.y * cell_size)
				map_cell.make_meshes(terrain_map, cell)
			else:
				var map_cell : Map_cell = get_map_cell(cell)
				void_cells[cell] = map_cell
				map_cell.make_void()
				map_cell.position = Vector3(cell.x * cell_size, 0 , cell.y * cell_size)

func get_map_cell(cell : Vector2i) -> Map_cell:
	var map_cell : Map_cell = load("uid://b57jse1cfeshi").instantiate()
	%Map_cell_holder.add_child(map_cell)
	map_cell.name = str(cell)
	map_cell.camera_entered.connect(move_selector.bind(map_cell, false))
	map_cell_to_data_cell[map_cell] = cell
	return map_cell

func calculate_boundary():
	var corners : Array[Vector2i] = [Vector2i.ZERO, map_data.map_size]
	for cell in terrain_map:
		if corners[0].x > cell.x:
			corners[0].x = cell.x
		if corners[0].y > cell.y:
			corners[0].y = cell.y
		if corners[1].x < cell.x:
			corners[1].x = cell.x
		if corners[1].y < cell.y:
			corners[1].y = cell.y
	selector_boundary = Rect2i(corners[0], corners[1] - corners[0] + Vector2i(1, 1))
	var camera_boundary : Rect2 = Rect2((corners[0] - Vector2i(1, 1)) * cell_size,\
	 (selector_boundary.size + Vector2i(1, 1)) * cell_size)
	camera.move_boundary = camera_boundary

func move_selector_to_spawn():
	var focus_cell : Vector2i
	for cell in object_map:
		if object_map[cell].name == "spawn_zone":
			focus_cell = cell
			break
	%Selector.position = map_cells[focus_cell].position
	selected_cell = focus_cell
	map_ui.update_height(terrain_map[selected_cell].height)
	%Camera_position.position = %Selector.position
	%Camera_position.move_target = %Selector.position
	%Camera_position.camera_cell = selected_cell

func get_position_height(pos : Vector3) -> float:
	var cell : Vector2i = Vector2(round(pos.x), round(pos.z)) / 2
	if map_cells.has(cell):
		return map_cells[cell].position.y
	return 0.0

func move_selector(map_cell : Map_cell, mouse_move := true):
	if freze_selector or BattleHandler.state != Battle_handler.states.PLAYER:
		return
	if state == states.SKILL:
		if !selected_skill.skill_map.bound_to_char:
			if !unbound_spell_range.has(map_cell_to_data_cell[map_cell]):
				return
	if state == states.SKILL_TERRAIN:
		var mouse_pos : Vector2 = get_viewport().get_mouse_position()
		var dead_zone : Rect2 = map_ui.dead_zone
		if dead_zone.has_point(mouse_pos):
			return
	if mouse_move and %Camera_position.moving:
		return
	if selected_cell == map_cell_to_data_cell[map_cell]:
		return
	%Selector.position = map_cell.position
	var prev_selector_cell := selected_cell
	selected_map_cell = map_cell
	selected_cell = map_cell_to_data_cell[selected_map_cell]
	if !mouse_move:
		%Camera_position.camera_cell = selected_cell
	if terrain_map.has(selected_cell):
		map_ui.update_height(terrain_map[selected_cell].height)
	else:
		map_ui.update_height(0)
	if char_positions.has(selected_cell):
		map_ui.show_mini_stats(char_positions[selected_cell].stats)
	else:
		map_ui.hide_mini_stats()
	if state == states.SKILL:
		if showing_move_zone:
			if move_zones.has(selected_cell):
				move_char_skill()
		else:
			await turn_to_selection()
			if !selected_skill.skill_map.bound_to_char:
				await move_skill(selected_cell, prev_selector_cell)
	await get_tree().process_frame
	check_accuracy_ui()

func check_accuracy_ui():
	var targets : Array[Character_stats]
	if state == states.ATTACK:
		if char_positions.has(selected_cell) and select_zones.has(selected_cell):
			if char_positions[selected_cell] != selected_char:
				targets = [char_positions[selected_cell].stats]
				map_ui.show_accuracy(targets, null)
	if state == states.SKILL:
		for cell in select_zones.keys():
			if char_positions.has(cell):
				if char_positions[cell] == selected_char:
					continue
				if selected_skill.line_of_sight_check:
					if !ObjectLink.enemy_manager.pretend_fire(selected_char.position, char_positions[cell].position):
						continue
				var height : float = char_positions[cell].position.y
				if abs(height - selected_char.position.y) <= selected_skill.max_height_difference * 0.1:
					targets.append(char_positions[cell].stats)
		map_ui.show_accuracy(targets, selected_skill)
	if targets.is_empty():
		map_ui.hide_accuracy()

func set_selector(cell : Vector2i):
	selected_cell = cell
	if map_cells.has(cell):
		%Selector.position = map_cells[cell].position
		map_ui.update_height(terrain_map[selected_cell].height)
	else:
		%Selector.position = Vector3(cell.x * 2.0, 0.0, cell.y * 2.0)
	if char_positions.has(selected_cell):
		map_ui.show_mini_stats(char_positions[selected_cell].stats)

func turn_to_selection():
	var angle : float
	var dir : Vector2 = (selected_cell - selected_char.map_pos)
	dir = dir.normalized()
	angle = dir.angle_to(dir_to_vector[selected_char.current_direction])
	angle = rad_to_deg(angle)
	if angle > -50 and angle < 50:
		return
	var id : int = dir_arr.find(selected_char.current_direction)
	var new_dir : directions
	if angle > 50 and angle < 140:
		if id == 0:
			id = 4
		new_dir = dir_arr[id - 1]
	elif angle < -50 and angle > -140:
		if id == 3:
			id = -1
		new_dir = dir_arr[id + 1]
	else:
		if id >= 2:
			id -= 4
		new_dir = dir_arr[id + 2]
	selected_char.turn(new_dir, true)
	await selected_char.direction_changed
	if selected_skill.skill_map.bound_to_char:
		await rotate_skill(selected_char.previous_direction)

func spawn_objects():
	var i := 0
	var tick := Time.get_unix_time_from_system()
	var size := object_map.size()
	var rot_zone : Node3D = load("uid://demjls6g6q0ro").instantiate()
	for cell in object_map:
		i += 1
		if Time.get_unix_time_from_system() - tick >= 1.0:
			tick = Time.get_unix_time_from_system()
			TransitionScreen.update_progress(i as float/size)
			await get_tree().process_frame
		var zone : Node3D
		if object_map[cell].node_UID == "uid://demjls6g6q0ro":
			zone = rot_zone.duplicate()
		else:
			zone = load(object_map[cell].node_UID).instantiate()
		add_child(zone)
		if map_cells.has(cell):
			zone.position = map_cells[cell].position
			if object_map[cell].height != 0:
				zone.position.y = object_map[cell].height * 0.1
		else:
			zone.position = Vector3(cell.x * 2.0, object_map[cell].height * 0.1, cell.y * 2.0)
		match object_map[cell].object_type: 
			Map_object.types.SPAWN:
				spawn_zones[cell] = zone
			Map_object.types.EXIT:
				exit_zones[cell] = zone
				if object_map[cell].dialogue_cue == "secret":
					zone.hide()
		map_objects[cell] = zone
	rot_zone.queue_free()

var showing_move_zone := false

func _unhandled_input(event: InputEvent) -> void:
	if !active:
		return
	if event is InputEventMouse:
		var cam : Camera3D = %Camera_position.camera
		var origin := cam.project_ray_origin(event.position)
		var end := origin + cam.project_ray_normal(event.position) * 1000
		var query := PhysicsRayQueryParameters3D.create(origin, end)
		query.collide_with_areas = true
		
		var space_state = get_world_3d().direct_space_state
		var result = space_state.intersect_ray(query)
		if result.has("collider"):
			if result["collider"].get_parent() is Map_cell:
				if !%Camera_position.moving:
					move_selector(result["collider"].get_parent())

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("show_skill_move_zone") and state == states.SKILL and !showing_move_zone:
		if selected_skill.skill_map.bound_to_char and selected_char.can_move:
			spawn_move_skill_cells()
			showing_move_zone = true
			char_skill_move_cell = selected_char.map_pos
	if event.is_action_released("show_skill_move_zone") and showing_move_zone:
		clear_select_zone()
		showing_move_zone = false
		pause_skill_move()
	if DialogueBalloon.is_working:
		return
	if BattleHandler.state != Battle_handler.states.PLAYER:
		return
	if event.is_action_pressed("rotate_skill") and state == states.SKILL:
		if !selected_skill.skill_map.bound_to_char:
			await rotate_unbound_skill()
			check_accuracy_ui()
		return
	if event.is_action_pressed("rotate_skill") and state == states.SKILL_TERRAIN:
		if terrain_mod_menu_active:
			get_viewport().gui_release_focus()
			terrain_mod_menu_active = false
		else:
			map_ui.switch_to_height_mod()
			terrain_mod_menu_active = true
	if event.is_action_pressed("undo") and state == states.SELECT:
		if char_positions.has(selected_cell):
			var char_node : Character_node = char_positions[selected_cell]
			if char_node.has_order:
				BattleHandler.remove_order(char_node)
				char_node.has_order = false
				char_node.can_attack = true
				return
			if char_node.is_defending:
				char_node.can_attack = true
				char_node.is_defending = false
				char_node.has_order = false
				return
			if char_node.can_undo_move:
				if char_positions.has(char_node.previous_map_pos):
					# ADD Error sound
					return
				char_positions.erase(char_node.map_pos)
				await char_node.undo_move(map_cells)
				char_positions[char_node.map_pos] = char_node
				camera.move_target = char_node.position
		return
	if event.is_action_pressed("game_menu") and state == states.SELECT:
		state = states.MENU
		map_ui.open_turn_menu()
	if event.is_action_pressed("menu_back"):
		match state:
			states.MOVE, states.ATTACK:
				state = states.MENU
				clear_select_zone()
				map_ui.open_char_action_menu(selected_char, 1)
				map_ui.hide_accuracy()
			states.SELECT:
				if event.device == 0:
					return
				state = states.MENU
				map_ui.open_turn_menu()
			states.MENU:
				map_ui.close_all()
			states.SKILL:
				move_char_skill_back()
				state = states.MENU
				clear_select_zone()
				map_ui.back_to_skill_selection()
				map_ui.hide_accuracy()
			states.SKILL_PROTECT:
				state = states.MENU
				clear_select_zone()
				clear_select_zone()
				map_ui.back_to_skill_selection()
		return
	if terrain_mod_menu_active:
		return
	if event is InputEventMouseButton or event.is_action_pressed("ui_accept"):
		if event is InputEventMouseButton:
			if event.button_index != MOUSE_BUTTON_LEFT:
				return
		if event.is_pressed():
			match state:
				states.SELECT:
					if freze_selector:
						return
					if char_positions.has(selected_cell):
						state = states.MENU
						selected_char = char_positions[selected_cell]
						map_ui.open_char_action_menu(char_positions[selected_cell])
						return
					if spawn_zones.has(selected_cell):
						state = states.MENU
						$Map_UI.open_spawn_menu()
						return
				states.MOVE:
					if move_zones.has(selected_cell):
						move_character()
					else:
						SoundHandler.play_error()
						return
				states.ATTACK:
					if select_zones.has(selected_cell) and char_positions.has(selected_cell):
						attack_character()
						return
					else:
						SoundHandler.play_error()
						return
				states.SKILL:
					#if !selected_skill.skill_map.bound_to_char:
						#if !check_unbound_skill_height():
							#return
					if showing_move_zone:
						finalize_skill_move()
					else:
						add_skill_order()
				states.SKILL_TERRAIN:
					if !terrain_map.has(selected_cell):
						return
					if !terrain_map[selected_cell].can_be_modified:
						return
					if selected_skill.terrain_mod == Skill_base.terrain_mods.HEIGHT:
						if event is InputEventMouseButton:
							var _mouse_pos : Vector2 = event.position
							var dead_zone : Rect2 = map_ui.dead_zone
							if dead_zone.has_point(_mouse_pos):
								return
						if terrain_mod_selected_cells.has(selected_cell):
							remove_cell_from_terrain_modification(selected_cell)
						else:
							add_cell_for_terrain_modification(selected_cell)
				states.SKILL_PROTECT:
					selected_char.can_attack = false
					selected_char.has_order = true
					BattleHandler.add_protect(selected_char, selected_skill)
					clear_select_zone()
					state = states.SELECT

func spawn_ally(ch : Character_stats):
	var char_node : Character_node = load(ch.node_UID).instantiate()
	add_child(char_node)
	var cell : Vector2i = selected_cell
	char_node.position = spawn_zones[cell].position
	char_node.set_stats(ch)
	char_node.name = ch.name
	char_node.is_enemy = false
	char_positions[cell] = char_node
	char_node.map_pos = selected_cell
	map_ui.show_mini_stats(char_positions[selected_cell].stats)
	BattleHandler.allies.append(char_node)
	selected_char = char_node
	char_node.new_round()
	map_ui.open_char_action_menu(char_node)

func spawn_select_zone(ch_node : Character_node, st : states):
	var move_cells : Array[Vector2i] = []
	
	var dist : int
	var ignore_chars : bool = true
	var ignore_enemies : bool = true
	match st:
		states.MOVE:
			dist = ch_node.stats.get_stat_boosted(Character_stats.stats.move_speed)
			var jump : int = ch_node.stats.get_stat_boosted(Character_stats.stats.jump_height)
			#dist = ch_node.stats.move_speed
			ignore_chars = false
			ignore_enemies = false
			move_cells = get_flow_cells(ch_node.map_pos, dist, ignore_chars, ignore_enemies, jump)
		states.ATTACK:
			for target in get_targets(ch_node):
				move_cells.append(target.map_pos)
	
	move_cells.erase(ch_node.map_pos)
	if st == states.MOVE:
		for ally in BattleHandler.allies:
			move_cells.erase(ally.map_pos)
	
	
	for cell in move_cells:
		var move_zone : Node3D = load(state_to_zone[st]).instantiate()
		add_child(move_zone)
		move_zone.position = map_cells[cell].position
		if st == states.MOVE:
			move_zones[cell] = move_zone
		else:
			select_zones[cell] = move_zone

func get_flow_cells(start_cell : Vector2i, dist : int = 1, ignore_chars := true, ignore_enemies := true,
height_limit : int = 9999, ignore_player := true, height_limit_between_neib := true,
ignore_all := false) -> Array[Vector2i]:
	var select_cells : Array[Vector2i] = []
	var border : Array[Vector2i] = [start_cell]
	dist += 1
	for i in dist:
		var new_border : Array[Vector2i] = []
		for cell in border:
			select_cells.append(cell)
			for neib in neighbors_sides:
				var check_cell : Vector2i = cell + neib
				if !ignore_all:
					if !terrain_map.has(check_cell):
						continue
					if !terrain_map[check_cell].passable:
						continue
					if object_map.has(check_cell):
						if !object_map[check_cell].passable:
							continue
					if char_positions.has(check_cell) and !ignore_chars:
						if BattleHandler.enemies.has(char_positions[check_cell]) and !ignore_enemies:
							continue
						if BattleHandler.allies.has(char_positions[check_cell]) and !ignore_player:
							continue
					if height_limit_between_neib:
						var current_height : int = terrain_map[cell].height
						var ch_c_h : int = terrain_map[check_cell].height
						if ch_c_h - current_height > height_limit:
							continue
					else:
						var current_height : int = terrain_map[start_cell].height
						var ch_c_h : int = terrain_map[check_cell].height
						if abs(ch_c_h - current_height) > height_limit:
							continue
				if !border.has(check_cell) and !select_cells.has(check_cell) and !new_border.has(check_cell):
					new_border.append(check_cell)
		border = new_border
	
	return select_cells

func get_targets(char_node : Character_node) -> Array[Character_node]:
	var a_star := AStarGrid2D.new()
	a_star.region = selector_boundary
	a_star.cell_size = Vector2i(1,1)
	a_star.default_compute_heuristic = AStarGrid2D.HEURISTIC_CHEBYSHEV
	a_star.default_estimate_heuristic = AStarGrid2D.HEURISTIC_CHEBYSHEV
	a_star.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	a_star.update()
	
	a_star.fill_solid_region(a_star.region, false)
	a_star.update()
	
	var targets : Array[Character_node] = []
	
	for enemy in BattleHandler.enemies:
		var path : Array[Vector2i] = a_star.get_id_path(char_node.map_pos, enemy.map_pos)
		if path.size() <= char_node.stats.attack_distance + 1:
			var height : float = enemy.position.y
			if abs(height - char_node.position.y) <= char_node.stats.attack_height * 0.1:
				targets.append(enemy)
	return targets

func clear_select_zone():
	for cell in move_zones:
		move_zones[cell].queue_free()
	move_zones.clear()
	if !showing_move_zone:
		for cell in select_zones:
			select_zones[cell].queue_free()
		select_zones.clear()
	for cell in unbound_spell_range:
		unbound_spell_range[cell].queue_free()
	unbound_spell_range.clear()

func move_character():
	BattleHandler.start_animation_freeze()
	camera.follow_target = selected_char
	char_positions.erase(selected_char.map_pos)
	selected_char.move(selected_cell, terrain_map, move_zones.keys(), selector_boundary, map_cells)
	clear_select_zone()
	await selected_char.move_finished
	camera.follow_target = null
	BattleHandler.stop_animation_freeze()
	selected_char.can_move = false
	update_char_position(selected_char, selected_cell)
	if check_exit(selected_cell):
		return
	if selected_char.can_attack:
		state = states.MENU
		map_ui.open_char_action_menu(selected_char)
		return
	state = states.SELECT

func check_exit(cell : Vector2i) -> bool:
	if exit_zones.has(cell):
		if object_map[cell].dialogue_cue == "secret":
			if GlobalData.dead_chars.size() != 0 or GlobalData.difficulty != Global_data.Difficulty.EASY:
				DialogueBalloon.start(load("uid://bljae404ietm2"), "secret_path")
				return false
			return true
		BattleHandler.end_battle(map_data.object_map_data[cell])
		return true
	return false

func update_char_position(char_node : Character_node, new_pos : Vector2i):
	char_positions.erase(char_node.map_pos)
	char_positions[new_pos] = char_node
	char_node.map_pos = new_pos

func attack_character():
	clear_select_zone()
	BattleHandler.add_attack(selected_char, char_positions[selected_cell])
	selected_char.can_attack = false
	selected_char.has_order = true
	state = states.SELECT
	map_ui.hide_accuracy()

func state_select():
	state = states.SELECT

func set_camera_target(char_node : Character_node = null):
	camera.follow_target = char_node

func try_mouse_raycast():
	var spaceState := get_world_3d().direct_space_state
	var mousePos := get_viewport().get_mouse_position()
	var _camera := get_tree().root.get_camera_3d()
	
	var rayOrigin := _camera.project_ray_origin(mousePos)
	var rayEnd = rayOrigin + _camera.project_ray_normal(mousePos) * 200
	var params = PhysicsRayQueryParameters3D.create(rayOrigin, rayEnd)
	params.collide_with_areas = true
	var rayArray = spaceState.intersect_ray(params)
	
	if !rayArray.is_empty():
		var collider = rayArray["collider"]
		if collider is Area3D and collider.name == "Mouse_detector":
			move_selector(collider.get_parent())

func spawn_enemies(enemy_map : Dictionary[Vector2i, Character_stats]):
	var size : int = enemy_map.size()
	var i := 0
	var tick := Time.get_unix_time_from_system()
	for cell in enemy_map:
		i += 1
		if Time.get_unix_time_from_system() - tick >= 1.0:
			tick = Time.get_unix_time_from_system()
			TransitionScreen.update_progress(i as float/size)
			await get_tree().process_frame
		if enemy_map[cell].number_of_pc > GlobalData.ally_team.size():
			continue
		var char_node : Character_node = load(enemy_map[cell].node_UID).duplicate(true).instantiate()
		await char_node.set_stats(enemy_map[cell])
		add_child(char_node)
		if map_cells.has(cell) and enemy_map[cell].AI_type != Character_stats.AI_types.FLYER:
			char_node.position = map_cells[cell].position
			if char_node.stats.AI_type == Character_stats.AI_types.FLYER or\
			char_node.stats.AI_type == Character_stats.AI_types.FLYER_CHARGE:
				char_node.position.y = char_node.stats.start_height * 0.1
		else:
			char_node.position = Vector3(cell.x * 2.0, enemy_map[cell].start_height * 0.1, cell.y * 2.0)
		char_node.name = enemy_map[cell].name
		char_node.map_pos = cell
		#char_node.set_rot(enemy_map[cell].rot_stage)
		char_node.turn(enemy_map[cell].start_dir, true)
		BattleHandler.enemies.append(char_node)
		char_positions[cell] = char_node

func spawn_enemy(enemy_stats : Character_stats, cell : Vector2i, dir : directions):
	var char_node : Character_node = load(enemy_stats.node_UID).duplicate(true).instantiate()
	add_child(char_node)
	char_node.position = map_cells[cell].position
	await char_node.set_stats(enemy_stats)
	char_node.name = enemy_stats.name
	char_node.map_pos = cell
	char_node.turn(dir, true)
	BattleHandler.enemies.append(char_node)
	char_positions[cell] = char_node

func remove_enemy(ch_node : Character_node):
	char_positions.erase(ch_node.map_pos)
	#ch_node.queue_free()

func display_skill(skill : Skill_base):
	selected_skill = skill
	selected_char.pre_move_dir = selected_char.current_direction
	
	#if skill.line_of_sight_check:
		#make_projectile_skill(skill)
		#return
	
	if skill.skill_map and skill.skill_map.bound_to_char:
		selected_char.previous_map_pos = selected_char.map_pos
		make_bound_skill(skill)
	else:
		make_unboun_skill(skill)

func make_bound_skill(skill : Skill_base):
	var i := 0
	
	skill_animation_target_cell = skill.skill_map.animation_target + selected_char.map_pos
	
	for damage_cell in skill.skill_map.damage_cells:
		var damage_zone : Node3D = load("uid://bnwwdeckahhsa").instantiate()
		add_child(damage_zone)
		damage_zone.name = "damage_zone_" + str(i)
		i += 1
		if map_cells.has(selected_char.map_pos + damage_cell):
			damage_zone.position = map_cells[selected_char.map_pos + damage_cell].position
		else:
			damage_zone.position = Vector3((selected_char.map_pos.x + damage_cell.x) * cell_size, 0, 
			(selected_char.map_pos.y + damage_cell.y) * cell_size)
		select_zones[selected_char.map_pos + damage_cell] = damage_zone
	
	i = 0
	
	for move_cell in skill.skill_map.move_cells:
		var move_zone : Node3D = load("uid://oklfeugj4gp7").instantiate()
		add_child(move_zone)
		move_zone.name = "move_zone_" + str(i)
		i += 1
		if map_cells.has(selected_char.map_pos + move_cell):
			move_zone.position = map_cells[selected_char.map_pos + move_cell].position
		else:
			move_zone.position = Vector3((selected_char.map_pos.x + move_cell.x) * cell_size, 0, 
			(selected_char.map_pos.y + move_cell.y) * cell_size)
		select_zones[selected_char.map_pos + move_cell] = move_zone
	
	if selected_char.current_direction != Map_generator.directions.N:
		rotate_skill(directions.N)
	start_skill_move_position = selected_char.map_pos

func make_unboun_skill(skill : Skill_base):
	var i := 0
	
	skill_animation_target_cell = skill.skill_map.animation_target + selected_char.map_pos
	unbound_spell_center = selected_cell
	
	for damage_cell in skill.skill_map.damage_cells:
		var damage_zone : Node3D = load("uid://bnwwdeckahhsa").instantiate()
		add_child(damage_zone)
		damage_zone.name = "damage_zone_" + str(i)
		i += 1
		if map_cells.has(selected_cell + damage_cell):
			damage_zone.position = map_cells[selected_cell + damage_cell].position
		else:
			damage_zone.position = Vector3((selected_char.map_pos.x + damage_cell.x) * cell_size, 0, 
			(selected_char.map_pos.y + damage_cell.y) * cell_size)
		select_zones[selected_cell + damage_cell] = damage_zone
	
	var range_cells := get_flow_cells(selected_char.map_pos, skill.max_dist,
	 true, true, skill.max_height_difference, true, false, true)
	
	i = 0
	
	for cell in range_cells:
		var move_zone : Node3D = load("uid://crfwn05yop7k6").instantiate()
		add_child(move_zone)
		move_zone.name = "move_zone_" + str(i)
		unbound_spell_range[cell] = move_zone
		if map_cells.has(cell):
			move_zone.position = map_cells[cell].position
		else:
			move_zone.position = Vector3(cell.x * cell_size, 0, cell.y * cell_size)
		i += 1
	
	for cell in select_zones:
		if unbound_spell_range.has(cell):
			unbound_spell_range[cell].hide()

func make_projectile_skill(skill : Skill_base):
	var range_cells := get_flow_cells(selected_char.map_pos, skill.max_dist,
	 true, true, skill.max_height_difference, true, false, true)
	var targets : Array[Character_node] = []
	for cell in range_cells:
		if !char_positions.has(cell):
			continue
		var char_node : Character_node = char_positions[cell]
		if BattleHandler.allies.has(char_node):
			continue
		if ObjectLink.enemy_manager.pretend_fire(selected_char.position, char_node.position):
			targets.append(char_node)
	if targets.is_empty():
		return
	for i in targets.size():
		var damage_zone : Node3D = load("uid://bnwwdeckahhsa").instantiate()
		add_child(damage_zone)
		damage_zone.name = "damage_zone_" + str(i)
		if map_cells.has(targets[i].map_pos):
			damage_zone.position = map_cells[targets[i].map_pos].position
		else:
			damage_zone.position = Vector3(targets[i].position.x, 0, 
			targets[i].position.z)
		select_zones[targets[i].map_pos] = damage_zone
		i += 1

enum directions { N, E, S, W }
var dir_arr : Array[directions] = [directions.N, directions.E, directions.S, directions.W]
var dir_to_rad : Dictionary[directions, float] = {
	directions.N : 0,
	directions.E : PI/2,
	directions.S : PI,
	directions.W : 3*PI/2
}
var dir_to_vector : Dictionary[directions, Vector2i] = {
	directions.N : Vector2i(0, -1),
	directions.S : Vector2i(0, 1),
	directions.E : Vector2i(1, 0),
	directions.W : Vector2i(-1, 0)
}
var vector_to_dir : Dictionary[Vector2i, directions] = {
	Vector2i.UP : directions.N,
	Vector2i.RIGHT : directions.E,
	Vector2i.DOWN : directions.S,
	Vector2i.LEFT : directions.W
}

func rotate_skill(prev_dir : directions):
	if selected_skill == null:
		return
	var new_select_zone : Dictionary[Vector2i, Node3D] = {}
	var skill_animation_target_cell_rotated := false
	for cell in select_zones:
		var zone : Node3D = select_zones[cell]
		var temp_v : Vector2 = cell - selected_char.map_pos
		var angle : float = dir_to_rad[selected_char.current_direction] - dir_to_rad[prev_dir]
		temp_v = temp_v.rotated(angle)
		var new_cell : Vector2i = selected_char.map_pos + Vector2i(round(temp_v.x), round(temp_v.y))
		new_select_zone[new_cell] = zone
		if cell == skill_animation_target_cell and !skill_animation_target_cell_rotated:
			skill_animation_target_cell = new_cell
			skill_animation_target_cell_rotated = true
		if map_cells.has(new_cell):
			zone.position = map_cells[new_cell].position
		else:
			zone.position = Vector3(new_cell.x * cell_size, 0, new_cell.y * cell_size)
	select_zones.clear()
	select_zones = new_select_zone

func move_skill(new_pos : Vector2i, old_pos : Vector2i):
	unbound_spell_center = new_pos
	var dir := new_pos - old_pos
	var new_select_zones : Dictionary[Vector2i, Node3D] = {}
	
	for cell in select_zones:
		if unbound_spell_range.has(cell):
			unbound_spell_range[cell].show()
	
	var skill_animation_target_cell_moved := false
	
	var temp_cell : Vector2i
	for cell in select_zones:
		var new_pos_cell := cell + dir
		if cell == skill_animation_target_cell and !skill_animation_target_cell_moved:
			temp_cell = new_pos_cell
			skill_animation_target_cell_moved = true
		if map_cells.has(new_pos_cell):
			select_zones[cell].position = map_cells[new_pos_cell].position
			new_select_zones[new_pos_cell] = select_zones[cell]
		else:
			select_zones[cell].position = Vector3(new_pos_cell.x * cell_size, 0, new_pos_cell.y * cell_size)
			new_select_zones[new_pos_cell] = select_zones[cell]
	
	skill_animation_target_cell = temp_cell
	select_zones.clear()
	select_zones = new_select_zones
	
	
	
	for cell in select_zones:
		if unbound_spell_range.has(cell):
			unbound_spell_range[cell].hide()

func rotate_unbound_skill():
	for cell in select_zones:
		if unbound_spell_range.has(cell):
			unbound_spell_range[cell].show()
	
	var new_select_zone : Dictionary[Vector2i, Node3D] = {}
	var angle : float = PI / 2
	var skill_animation_target_cell_rotated := false
	for cell in select_zones:
		var zone : Node3D = select_zones[cell]
		var temp_v : Vector2 = cell - unbound_spell_center
		temp_v = temp_v.rotated(angle)
		var new_cell : Vector2i = unbound_spell_center + Vector2i(round(temp_v.x), round(temp_v.y))
		new_select_zone[new_cell] = zone
		if cell == skill_animation_target_cell and !skill_animation_target_cell_rotated:
			skill_animation_target_cell = new_cell
			skill_animation_target_cell_rotated = true
		if map_cells.has(new_cell):
			zone.position = map_cells[new_cell].position
		else:
			zone.position = Vector3(new_cell.x * cell_size, 0, new_cell.y * cell_size)
	select_zones.clear()
	select_zones = new_select_zone
	
	for cell in select_zones:
		if unbound_spell_range.has(cell):
			unbound_spell_range[cell].hide()

func add_skill_order():
	if !selected_skill.line_of_sight_check:
		var damage_cells : Array[Vector2i] = []
		var move_cells : Array[Vector2i] = []
		for cell in select_zones:
			var zone_name := select_zones[cell].name
			if zone_name.contains("damage_zone_"):
				damage_cells.append(cell)
			else:
				move_cells.append(cell)
		for cell in move_cells:
			if !map_cells.has(cell):
				SoundHandler.play_error()
				return
			if abs(map_cells[cell].position.y - selected_char.position.y) >\
			selected_skill.max_height_difference * 0.1:
				SoundHandler.play_error()
				return
		BattleHandler.add_skill(selected_char, selected_skill, damage_cells, move_cells, skill_animation_target_cell)
		skill_state_finish()
	else:
		if select_zones.has(selected_cell):
			var temp : Array[Vector2i] = [selected_cell]
			var zero_arr : Array[Vector2i] = []
			BattleHandler.add_skill(selected_char, selected_skill, temp, zero_arr, selected_cell)
			skill_state_finish()

func skill_state_finish():
	clear_select_zone()
	map_ui.flush_skill_menu()
	selected_char.can_attack = false
	selected_char.has_order = true
	if !selected_skill.line_of_sight_check:
		if selected_skill.skill_map.bound_to_char:
			if selected_char.map_pos != start_skill_move_position:
				finalize_skill_move()
	state = states.SELECT
	map_ui.hide_accuracy()

func check_unbound_skill_height() -> bool:
	for cell in select_zones:
		if !terrain_map.has(cell):
			continue
		var height : int = terrain_map[cell].height
		var h_diff : int = height - terrain_map[selected_char.map_pos].height
		if h_diff <= selected_skill.max_height_difference:
			return true
	return false

func load_save(game_save : Game_save):
	await get_tree().process_frame
	#var game_save : Game_save = Game_save.new()
	#game_save = ResourceLoader.load("user://save.tres")
	BattleHandler.map_gen = self
	terrain_map = game_save.terrain_map
	object_map = game_save.object_map
	map_data = game_save.map_data
	
	await load_static_stuff(game_save.map_data)
	
	await load_chars(game_save)
	await map_ui.populate_spawn_list(map_data, true)
	
	BattleHandler.order_array = game_save.orders
	%Camera_position.set_process(true)
	active = true
	
	load_music()
	map_loaded.emit()

func load_chars(game_save : Game_save):
	for save_char_data : Save_char_data in game_save.char_data:
		var char_node : Character_node = load(save_char_data.stats.node_UID).instantiate()
		add_child(char_node)
		await char_node.load_state(save_char_data)
		char_node.name = save_char_data.name
		char_node.position = save_char_data.position
		char_positions[char_node.map_pos] = char_node
		char_node.turn(save_char_data.current_direction, true)
		if char_node.is_enemy:
			BattleHandler.enemies.append(char_node)
		else:
			BattleHandler.allies.append(char_node)

func spawn_move_skill_cells():
	var move_cells : Array[Vector2i] = []
	var dist : int = selected_char.stats.get_stat_boosted(Character_stats.stats.move_speed)
	var jump : int = selected_char.stats.get_stat_boosted(Character_stats.stats.jump_height)
	move_cells = get_flow_cells(start_skill_move_position, 
	dist, false, false, jump)
	
	for ally in BattleHandler.allies:
		if ally == selected_char:
			continue
		move_cells.erase(ally.map_pos)
	
	for cell in move_cells:
		var move_zone : Node3D = load(state_to_zone[states.MOVE]).instantiate()
		add_child(move_zone)
		move_zone.position = map_cells[cell].position
		move_zones[cell] = move_zone

var char_skill_move_cell : Vector2i
var prev_cell : Vector2i
var start_skill_move_position : Vector2i
func move_char_skill():
	#camera.follow_target = selected_char
	prev_cell = char_skill_move_cell
	char_skill_move_cell = selected_cell
	selected_char.position = map_cells[selected_cell].position
	await get_tree().process_frame
	#camera.follow_target = null
	move_skill(char_skill_move_cell, prev_cell)

func pause_skill_move():
	selected_char.map_pos = char_skill_move_cell

func finalize_skill_move():
	selected_char.previous_map_pos = start_skill_move_position
	char_positions.erase(start_skill_move_position)
	char_positions[char_skill_move_cell] = selected_char
	selected_char.can_move = false
	selected_char.can_undo_move = true
	selected_char.check_stepped_cell()

var terrain_mod_selected_cells : Array[Vector2i] = []
var terrain_mod_data : Dictionary[Vector2i, Terrain_data] = {}
func terrain_skill_selected(skill : Skill_base):
	selected_skill = skill
	terrain_mod_selected_cells.clear()
	terrain_mod_data.clear()
	if skill.terrain_mod == Skill_base.terrain_mods.HEIGHT:
		var range_cells : Array[Vector2i] = get_flow_cells(selected_char.map_pos, skill.max_dist,
		true, true, 9999, true, true, true)
		var delete : Array[Vector2i] = []
		for cell in range_cells:
			if !terrain_map.has(cell):
				delete.append(cell)
				continue
			if !terrain_map[cell].can_be_modified:
				delete.append(cell)
		for cell in delete:
			range_cells.erase(cell)
		var i := 0
		select_zones.clear()
		for cell in range_cells:
			var zone : Node3D = load("uid://crfwn05yop7k6").instantiate()
			add_child(zone)
			zone.name = "move_zone_" + str(i)
			if map_cells.has(cell):
				zone.position = map_cells[cell].position
			else:
				zone.position = Vector3(cell.x * cell_size, 0, cell.y * cell_size)
			i += 1
			select_zones[cell] = zone

func add_cell_for_terrain_modification(cell : Vector2i):
	if terrain_mod_selected_cells.has(cell) or !select_zones.has(cell):
		return
	terrain_mod_selected_cells.append(cell)
	select_zones[cell].queue_free()
	var zone : Node3D = load("uid://bnwwdeckahhsa").instantiate()
	add_zone(zone, cell)
	var terr_data := terrain_map[cell].duplicate(true)
	terrain_mod_data[cell] = terr_data

func remove_cell_from_terrain_modification(cell : Vector2i):
	if !terrain_mod_selected_cells.has(cell):
		return
	terrain_mod_data.erase(cell)
	terrain_mod_selected_cells.erase(cell)
	select_zones[cell].queue_free()
	var zone : Node3D = load("uid://crfwn05yop7k6").instantiate()
	await add_zone(zone, cell)
	map_cells[cell].update_height(terrain_map[cell].height, select_zones[map_cell_to_data_cell[map_cells[cell]]])

func reset_map_cells_height():
	terrain_mod_menu_active = false
	for cell : Vector2i in terrain_mod_data.keys():
		map_cells[cell].update_height(terrain_map[cell].height, select_zones[map_cell_to_data_cell[map_cells[cell]]])

func add_zone(zone : Node3D, cell : Vector2i):
	add_child(zone)
	if map_cells.has(cell):
		zone.position = map_cells[cell].position
	else:
		zone.position = Vector3(cell.x * cell_size, 0, cell.y * cell_size)
	select_zones[cell] = zone
	rename_zones()
	map_ui.update_terrain_cells(terrain_mod_selected_cells.size())

func rename_zones():
	for i in terrain_mod_selected_cells.size():
		var cell : Vector2i = terrain_mod_selected_cells[i]
		select_zones[cell].name = "Cell " + str(i + 1)

func move_camera_to_cell(id : int):
	var cell : Vector2i = terrain_mod_selected_cells[id]
	camera.move_target = map_cells[cell].position
	move_selector(map_cells[cell])

func move_map_cell_height(id : int):
	var map_cell : Map_cell = map_cells[terrain_mod_selected_cells[id]]
	var height : int = terrain_mod_data[map_cell.cell_position].height
	map_cell.update_height(height, select_zones[map_cell_to_data_cell[map_cell]])
	# modify neib walls
	hide_multi(map_cell.cell_position, map_cell.multimesh_id)
	map_cell.show_floor()

func cast_terrain_mod():
	for cell in terrain_mod_data:
		terrain_map[cell] = terrain_mod_data[cell]
	for cell in select_zones:
		select_zones[cell].queue_free()
	select_zones.clear()
	selected_char.can_attack = false
	state = states.SELECT
	terrain_mod_menu_active = false

func teleport_char(char_node : Character_node, new_cell : Vector2i):
	char_positions.erase(char_node.map_pos)
	char_node.position = map_cells[new_cell].position
	char_node.map_pos = new_cell
	char_positions[new_cell] = char_node
	check_exit(new_cell)

func update_map_cells(dirs : Array[directions]):
	for map_cell in map_cells.values():
		map_cell.check_dirs(dirs)

func move_char_skill_back():
	if selected_char.can_undo_move:
		return
	if selected_char.previous_map_pos != Vector2i(-1, -1):
		selected_char.position = map_cells[selected_char.previous_map_pos].position
		selected_char.map_pos = selected_char.previous_map_pos
		selected_char.turn(selected_char.pre_move_dir, true)
		selected_char.previous_map_pos = Vector2i(-1, -1)

@warning_ignore("unused_parameter")
func _physics_process(delta: float) -> void:
	if state != states.SKILL_TERRAIN:
		return
	if map_cells.has(selected_cell):
		%Selector.position = map_cells[selected_cell].position

func hide_map_ui():
	%Map_UI.hide()

func show_map_ui():
	%Map_UI.show()

func show_defend_zone(skill : Skill_base):
	selected_skill = skill
	
	var cells : Array[Vector2i] = [selected_char.map_pos]
	var checked_cells : Array[Vector2i] = []
	for i in skill.max_dist:
		var add_cells : Array[Vector2i] = []
		for cell in cells:
			if checked_cells.has(cell):
				continue
			for n_v in neighbors_sides:
				var ch_cell := n_v + cell
				if cells.has(ch_cell) or add_cells.has(ch_cell):
					continue
				add_cells.append(ch_cell)
			checked_cells.append(cell)
		cells.append_array(add_cells)
	
	for cell in cells:
		var zone : Node3D = load("uid://oklfeugj4gp7").instantiate()
		add_child(zone)
		select_zones[cell] = zone
		zone.position = Vector3(cell.x * 2.0, 0, cell.y * 2.0)
		if map_cells.has(cell):
			zone.position.y = map_cells[cell].position.y

var rot_zone_sc : PackedScene
func spawn_rot_zone(target_cell):
	if map_cells.has(target_cell):
		if !map_objects.has(target_cell):
			var zone : Node3D = rot_zone_sc.instantiate()
			ObjectLink.map_gen.add_child(zone)
			ObjectLink.map_gen.map_objects[target_cell] = zone
			zone.global_position = ObjectLink.map_gen.map_cells[target_cell].position
			var rot_object : Map_object = preload("uid://cflmtp0sjhrg0")
			ObjectLink.map_gen.object_map[target_cell] = rot_object







#
