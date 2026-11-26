extends Node

class_name Sound_handler

@onready var damage_player: AudioStreamPlayer = %Damage
#@onready var music_player: AudioStreamPlayer = %Music
@onready var sfx_player: AudioStreamPlayer = %Sfx

@onready var music_player : AudioStreamPlayer = %Music
@export var music_to_db : Dictionary[String, int] = {}

func play_damage():
	damage_player.play()

func play_music(music : AudioStream, sound_db := 0):
	if music_player.stream == music:
			return
	music_player.stream = music
	var path : String = music.resource_path
	if music_to_db.has(path) and sound_db == 0:
		music_player.volume_db = music_to_db[path]
	else:
		music_player.volume_db = sound_db
	music_player.play()

func stop_music():
	music_player.stop()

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










#
