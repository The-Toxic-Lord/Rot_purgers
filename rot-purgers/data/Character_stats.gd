@tool extends Resource

class_name Character_stats

enum stats { max_health, health, max_magic, magic, strength, 
defence, magic_strength, accuracy, speed, jump_height, move_speed }

@export_group("visual")
@export var name := "rename me"
@export var char_class := "class"
@export var age := 20
@export var sprite : Texture2D

@export_group("stats")
@export var max_health := 100
@export_storage var health : int
@export var max_magic := 100
@export_storage var magic : int
@export var strength : int = 10
@export var defence : int = 5
@export var magic_strength : int = 0
@export var accuracy : int = 10
@export var speed : int = 5
@export var attack_stat : stats = stats.strength
@export var defender_stat : stats = stats.defence
@export var magic_resist := 0.0

func get_stat(stat : stats) -> int:
	return get(stats.keys()[stat])

func get_stat_boosted(stat : stats) -> int:
	var value : int = get_stat(stat)
	if boosts.has(stat):
		value += boosts[stat]
	if penalties.has(stat):
		value -= penalties[stat]
	return value

func set_stat(stat : stats, value : int):
	set(stats.keys()[stat], value)

@export_group("randstats")
@export var move_speed : int = 4
@export var jump_height : int = 20
@export var attack_distance : int = 1
@export var attack_height : int = 10
@export var counter : int = 1
@export var trigger_distance : int = 0
@export_range(0, 3) var rot_stage : int = 0
@export var immune_to_rot : bool = false
@export_group("", "")
@export var node_UID : String
@export var start_dir : Map_generator.directions

enum AI_types { TURRET, NORMAL, CHARGER, MEATWALL, SPAWNER, FLYER, FLYER_CHARGE, NEIRO }
@export var AI_type : AI_types = AI_types.NORMAL:
	set(value):
		AI_type = value
		notify_property_list_changed()

@export var skills : Array[Skill_base]
@export var potential_skills : Array[Skill_base]
@export_storage var atlas_coords : Vector2i

@export var spawn_node_UUID : String
@export_storage var number_of_pc : int = 0
@export_storage var start_height : int = 20
@export var self_path : String
@export var can_rearrange_stats := true
@export var can_boost_stats := true

func new() -> void:
	health = max_health
	magic = max_magic
	await recalc_penalty()
	heal(0.0)

enum adjust_stats { max_health, strength, defence, accuracy, speed }

func stats_adjust():
	var magic_mod : float
	var map_magic_mod : float = GlobalData.map_magic_cost_adjustment
	if map_magic_mod <= 2.0:
		magic_mod = 1.2 - (map_magic_mod - 1.0) * 0.2
	else:
		magic_mod = 1.0 - (map_magic_mod - 2.0) * 0.2
	for st in adjust_stats:
		if st in ["accuracy", "speed", "max_health"]:
			set(st, snapped(int(get(st) * magic_mod), 5))
		else:
			set(st, int(get(st) * magic_mod))
	health = max_health
	magic = max_magic

var readjust_points : int = 0

func _validate_property(property: Dictionary) -> void:
	if property.name in ["spawn_node_UUID"]:
		if AI_type != AI_types.SPAWNER:
			property.usage = PROPERTY_USAGE_NO_EDITOR

func reset_stats():
	var normal_stats : Character_stats = ResourceLoader.load(self_path).duplicate(true)
	for prop in get_property_list():
		set(prop["name"], normal_stats.get(prop["name"]))

@export_storage var boosts : Dictionary[stats, int] = {}
@export_storage var boost_magic_cost : int = 0

var self_node : Character_node
func apply_boost_magic_cost():
	magic -= boost_magic_cost
	if boost_magic_cost > magic:
		boost_magic_cost = 0
		boosts.clear()
		if magic < 0:
			self_node.damage(-magic * GlobalData.map_magic_cost_adjustment)
			magic = 0

@export_storage var penalties : Dictionary[stats, int] = {}
@export_storage var health_pre_rot : int

func change_rot(value : int):
	if value > 0:
		health_pre_rot = health
	if immune_to_rot:
		return
	rot_stage = clampi(rot_stage + value, 0, 3)
	await recalc_penalty()

func recalc_penalty():
	for stat in GlobalData.rot_penalties.keys():
		penalties[stat] = GlobalData.rot_penalties[stat] * rot_stage
	heal(0.0)

func heal(value : float):
	var penalty : int = 0
	if penalties.has(stats.max_health):
		penalty = penalties[stats.max_health]
	health = clampi(health + int(max_health * value), 0, max_health - penalty)




#
