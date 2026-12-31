extends Resource

class_name Map_data


@export_storage var map_size : Vector2i

@export_storage var terrain_map_data : Dictionary[Vector2i, Terrain_data] = {}
@export var object_map_data : Dictionary[Vector2i, Map_object] = {}
@export var enemy_map_data : Dictionary[Vector2i, Character_stats] = {}



@export var music : Array[AudioStream] = []
enum map_end_conditions { ENEMY, DOOR }
@export var end_condition : map_end_conditions
@export var magic_cost_adjustment : float = 1.0
@export_range(0, 3) var rot_stage : int = 0
@export var text_data : DialogueResource
@export var text_cue : String = "map_dialogue"
@export var next_map_path : String
@export var cutscene_cue : String = ""
@export var player_chars : Array[Character_stats] = []
@export var game_over_scene : String = ""
@export var game_over_scene_cue : String = ""
@export var environment : Environment
@export var environment_node : String = ""
