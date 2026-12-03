extends Node3D

class_name Spread_shader

var map : Image
@export var debug := true
@export var noise : Texture2D

var pixels : Array[Vector2i] = []
var neighbors : Array[Vector2i] = [
	Vector2i.UP,
	Vector2i.RIGHT,
	Vector2i.DOWN,
	Vector2i.LEFT,
	Vector2i.UP + Vector2i.LEFT,
	Vector2i.UP + Vector2i.RIGHT,
	Vector2i.DOWN + Vector2i.LEFT,
	Vector2i.DOWN + Vector2i.RIGHT
]
@export var step := 0.1
@export var invert := false
@export var cooldown_new_synapse := 10.0

@export var synapse_pass_threshhold := 0.25
@export var synapse_rise_speed := 0.05
@export var synapse_reset_timer := 1.0

@export var max_fill := 0.5
var pixels_num := 0
var rising_num := 0
var residing_num := 0

@export var use_cooldown := false

var rising_pixels : Array[Vector2i] = []
var residing_pixels : Array[Vector2i] = []
var cooldown_pixels : Array[Vector2i] = []

var values : Dictionary[Vector2i, float] = {}

var shader : ShaderMaterial

var prev_update_time : float
func _ready() -> void:
	map = noise.get_image()
	map.decompress()
	var size := map.get_size()
	var pixel_num : Dictionary[Vector2i, int] = {}
	for x in size.x:
		for y in size.y:
			@warning_ignore("integer_division")
			var v : Vector2i = Vector2i(x/4, y/4)
			if !pixel_num.has(v):
				pixel_num[v] = 0
			if map.get_pixel(x, y).r >= step and !invert:
				pixel_num[v] += 1
			elif map.get_pixel(x, y).r <= step and invert:
				pixel_num[v] += 1
	for pixel in pixel_num:
		if pixel_num[pixel] >= 4:
			pixels.append(pixel)
	pixels_num = pixels.size()
	map = Image.create(128, 128, false, Image.FORMAT_R8)
	var world_environment: WorldEnvironment = %WorldEnvironment
	shader = world_environment.environment.sky.sky_material
	shader.set_shader_parameter("vein_noise", noise)
	var test := Image.create(128, 128, false, Image.FORMAT_R8)
	if debug:
		for pixel in pixels:
			values[pixel] = 0.0
			test.set_pixelv(pixel, Color.RED)
	else:
		for pixel in pixels:
			values[pixel] = 0.0
	if debug:
		%TextureRect2.texture = ImageTexture.create_from_image(test)
	if !debug:
		%CanvasLayer.hide()
	prev_update_time = Time.get_unix_time_from_system()

@onready var texture_rect: TextureRect = %TextureRect

var new_synapse_timer := 0.0
var cooldown_timer := 0.0
var updating := false
var thread : Thread
var mutex_rise := Mutex.new()
var mutex_res := Mutex.new()
var mutex_pixels := Mutex.new()
var mutex_cooldown := Mutex.new()
func _physics_process(delta: float) -> void:
	if new_synapse_timer > 0.0:
		new_synapse_timer -= delta
	else:
		make_new_synapse()
	if !updating:
		updating = true
		thread = Thread.new()
		thread.start(synapse_update)
	if !use_cooldown:
		return
	if cooldown_timer > 0.0:
		cooldown_timer -= delta
	else:
		free_pixels()

func make_new_synapse():
	new_synapse_timer = cooldown_new_synapse
	mutex_pixels.lock()
	var start_v : Vector2i = pixels.pick_random()
	pixels.erase(start_v)
	pixels_num -= 1
	mutex_pixels.unlock()
	mutex_rise.lock()
	rising_pixels.append(start_v)
	rising_num += 1
	mutex_rise.unlock()

func synapse_update():
	var spread_stop := false
	mutex_rise.lock()
	mutex_res.lock()
	mutex_pixels.lock()
	if (rising_num + residing_num) as float / (rising_num + residing_num + pixels_num) >= max_fill:
		spread_stop = true
	if use_cooldown:
		mutex_pixels.unlock()
	var copy : Array[Vector2i] = rising_pixels.duplicate(true)
	for pixel in copy:
		var value : float = values[pixel]
		value += synapse_rise_speed
		if value >= synapse_pass_threshhold and\
		 value < synapse_pass_threshhold + synapse_rise_speed and !spread_stop:
			trigger_neib(pixel)
		if value >= 1.0:
			rising_pixels.erase(pixel)
			residing_pixels.append(pixel)
			rising_num -= 1
			residing_num += 1
		else:
			values[pixel] = value
			map.set_pixelv(pixel, Color(value,0,0,1))
	mutex_rise.unlock()
	mutex_cooldown.lock()
	copy = residing_pixels.duplicate(true)
	for pixel in copy:
		var value : float = values[pixel]
		value -= synapse_rise_speed
		if value <= 0.0:
			residing_pixels.erase(pixel)
			residing_num -= 1
			if use_cooldown:
				cooldown_pixels.append(pixel)
			else:
				pixels_num += 1
				pixels.append(pixel)
			map.set_pixelv(pixel, Color(0,0,0,1))
		else:
			values[pixel] = value
			map.set_pixelv(pixel, Color(value,0,0,1))
	mutex_res.unlock()
	mutex_cooldown.unlock()
	if !use_cooldown:
		mutex_pixels.unlock()
	call_deferred("finish_update")

func finish_update():
	var texture := ImageTexture.create_from_image(map)
	shader.set_shader_parameter("Synapse_map", texture)
	texture_rect.texture = texture
	thread.wait_to_finish()
	updating = false

func trigger_neib(v : Vector2i):
	for neib in neighbors:
		var new_v := v + neib
		if !pixels.has(new_v):
			continue
		mutex_pixels.lock()
		pixels.erase(new_v)
		pixels_num -= 1
		mutex_pixels.unlock()
		values[new_v] = 0.0
		mutex_rise.lock()
		rising_pixels.append(new_v)
		rising_num += 1
		mutex_rise.unlock()

func free_pixels():
	cooldown_timer = synapse_reset_timer
	mutex_pixels.lock()
	pixels.append_array(cooldown_pixels)
	pixels_num += cooldown_pixels.size()
	mutex_pixels.unlock()
	mutex_cooldown.lock()
	cooldown_pixels.clear()
	mutex_cooldown.unlock()

func _exit_tree() -> void:
	if thread.is_alive():
		thread.wait_to_finish()







#
