extends Node3D
## The host places this root facing -Z. The figure faces +Z in its own frame.
var figure: Node3D


func _init(body: Node3D) -> void:
	figure = body
	figure.rotation.y = PI
	add_child(figure)
