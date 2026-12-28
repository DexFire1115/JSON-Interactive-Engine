extends Node2D

@onready var divider = $Divider
@onready var consoleframe = $Divider/Console
@onready var console = $Divider/Console/GUIArea
@onready var graphicsContrainer = $Divider/Control
@onready var graphics = $Divider/Control/Graphics
@onready var sound = $Sound

func _ready() -> void:
	EventBus.connect("playSound", playSound)

func _process(_delta: float) -> void:
	divider.position = Vector2(0,0)
	divider.size = get_window().size
	graphics.boxDimensions = graphicsContrainer.size
	#console.position = Vector2(0,0)
	#console.size = get_window().size

func playSound(audio):
	sound.stream = audio
	sound.play()
