extends Character_node

class_name Mad_mage

func animate_skill(skill_node : Skill_animation_3d):
	await skill_node.animation_finished
	char_animation.play(id_to_name_back[current_id])
	await char_animation.animation_finished
	char_animation.play("Idle")

var id_to_name_wind : Array[String] = ["Spell_windup", "Spell_windup_02"]
var id_to_name_back : Array[String] = ["Spell_back", "Spell_back_02"]

func skill_windup(id := 0):
	current_id = id
	char_animation.play(id_to_name_wind[id])
	await char_animation.animation_finished

func make_jump(target_cell : Vector2i):
	var map_gen : Map_generator = ObjectLink.map_gen
	var a_star := AStarGrid2D.new()
	a_star.region = map_gen.selector_boundary
	a_star.cell_size = Vector2i(1,1)
	a_star.default_compute_heuristic = AStarGrid2D.HEURISTIC_CHEBYSHEV
	a_star.default_estimate_heuristic = AStarGrid2D.HEURISTIC_CHEBYSHEV
	a_star.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	a_star.update()
	
	var path := a_star.get_id_path(map_pos, target_cell)
	var max_height : float = map_gen.map_cells[map_pos].position.y
	for cell in path:
		if !map_gen.map_cells.has(cell):
			continue
		var height : float = map_gen.map_cells[cell].position.y + 1.0
		if map_gen.char_positions.has(cell):
			height += 2.0
		if max_height < height:
			max_height = height
	
	await get_tree().process_frame
	var dash_sfx : AudioStream = load("res://sound/SFX/Dash.wav")
	var jump_sfx : AudioStream = load("res://sound/SFX/Jump.wav")
	
	var next_pos := position
	next_pos.y = max_height
	#ADD sound jump
	var tween := create_tween()
	tween.tween_property(self, "position", next_pos, 0.5)
	SoundHandler.play_sfx(jump_sfx, -12)
	tween.tween_callback(SoundHandler.play_sfx.bind(dash_sfx, -12))
	path.remove_at(0)
	for cell in path:
		next_pos = Vector3(cell.x * 2.0, max_height, cell.y * 2.0)
		tween.tween_property(self, "position", next_pos, 0.25)
		if cell != path.back():
			tween.tween_callback(SoundHandler.play_sfx.bind(dash_sfx, -12))
	next_pos.y = map_gen.map_cells[path.back()].position.y
	tween.tween_property(self, "position", next_pos, 0.25)
	
	await tween.finished
	animation_ended.emit()









#
