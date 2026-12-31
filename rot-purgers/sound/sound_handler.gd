extends Node

class_name Sound_handler

@onready var damage_player: AudioStreamPlayer = %Damage
#@onready var music_player: AudioStreamPlayer = %Music
@onready var sfx_player: AudioStreamPlayer = %Sfx

@onready var music_player : AudioStreamPlayer = %Music
@export var music_to_db : Dictionary[String, int] = {}
var last_stream : AudioStream

func _ready() -> void:
	music_player.volume_db = -60

func play_damage():
	damage_player.play()

func play_music(music : AudioStream, sound_db := 0, time := 0.5):
	if music_player.stream == music:
			return
	music_player.stream = music
	var path : String = music.resource_path
	if check_turn_down():
		turn_down_tween.kill()
	await get_tree().process_frame
	if music_to_db.has(path) and sound_db == 0:
		music_turn_up(music_to_db[path], time)
	else:
		music_turn_up(sound_db, time)
	music_player.play()
	last_stream = music

func stop_music(stream := last_stream):
	if stream == last_stream:
		music_player.stop()

var turn_down_tween : Tween
signal turn_complete
func music_turn_down(time := 1.5):
	turn_down_tween = create_tween()
	turn_down_tween.tween_property(music_player, "volume_db", -60, time)
	turn_down_tween.tween_callback(stop_music.bind(last_stream))
	turn_down_tween.tween_callback(turn_complete.emit)

func music_turn_up(sound_db : int, time := 0.5):
	turn_down_tween = create_tween()
	turn_down_tween.tween_property(music_player, "volume_db", sound_db, time)
	turn_down_tween.tween_callback(turn_complete.emit)

func check_turn_down() -> bool:
	if turn_down_tween != null and turn_down_tween.is_running():
		return true
	return false 

func play_sfx(sfx : AudioStream, sound_db := 0):
	sfx_player.stream = sfx
	sfx_player.volume_db = sound_db
	sfx_player.play()

func stop_sfx():
	sfx_player.stop()

func play_menu():
	play_music(load("res://sound/Music/Dark Procession OGG.ogg"))

@export var error_sfx : AudioStream
func play_error():
	play_sfx(error_sfx)

func play_music_intro_loop(intro : AudioStream, loop : AudioStream, intro_db := 0, loop_db := 0):
	play_music(intro, intro_db)
	await music_player.finished
	if last_stream == intro:
		play_music(loop, loop_db)









#
