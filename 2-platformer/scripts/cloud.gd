## Decorative cloud that bobs up and down with randomized speed and phase.
extends Node3D

var _time: float = 0.0

var _velocity: float
var _start_time: float

# NODE METHODS

func _ready() -> void:
	_velocity = randf_range(0.1, 2.0)
	_start_time = randf_range(0.1, 2.0)

func _process(delta: float) -> void:
	position.y += cos(_time * _start_time) * _velocity * delta
	_time += delta
