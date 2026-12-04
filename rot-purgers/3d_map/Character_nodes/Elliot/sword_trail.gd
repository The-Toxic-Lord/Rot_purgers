extends Node3D

class_name Weapon_trail

@export var gpu_trail_3d: GPUTrail3D

func turn_off():
	hide()
	if gpu_trail_3d:
		gpu_trail_3d.length = 0

func turn_on():
	show()
	if gpu_trail_3d:
		gpu_trail_3d.length = 60
