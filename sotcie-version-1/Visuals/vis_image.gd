extends Node2D
class_name VisImage
const scene_path := "res://Visuals/VisImage.tscn"

@export var imgName: String
@export var posX := 0.0
@export var posY := 0.0
@export var size := 1.0
@export var spanX := 500.0
@export var spanY := 500.0

@onready var visual := $Image

static func create(imageName: String) -> VisImage:
	var node = preload(scene_path).instantiate()
	node.imgName = imageName
	return node

func _ready() -> void:
	var img: Image = GameManager.imageDict.get(imgName)
	if(img != null):
		visual.texture = ImageTexture.create_from_image(img)
		spanX = img.get_width()
		spanY = img.get_height()

func setAnchor(value: String):
	value = value.to_upper()
	var x := 0.0
	var y := 0.0
	match(value):
		"CENTER", "TOP_CENTER", "BOT_CENTER": pass
		"TOP_LEFT", "MID_LEFT", "BOT_LEFT": x = spanX / 2
		"TOP_RIGHT", "MID_RIGHT", "BOT_RIGHT": x = -spanX / 2
	match(value):
		"MID_LEFT", "CENTER", "MID_RIGHT": pass
		"TOP_LEFT", "TOP_CENTER", "TOP_RIGHT": y = spanY / 2
		"BOT_LEFT", "BOT_CENTER", "BOT_RIGHT": y = -spanY / 2
	visual.offset = Vector2(x,y)
