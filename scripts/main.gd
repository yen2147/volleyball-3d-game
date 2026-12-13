extends Node
## Entry point: hands control to the Game autoload.

func _ready() -> void:
	Game.boot(self)
