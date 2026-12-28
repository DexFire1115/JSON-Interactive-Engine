extends Node2D

@export var graphicsElements: Dictionary[String, VisImage] = {}
@export var boxDimensions := Vector2(1, 1)
@export var lastDimension := Vector2(0, 0)


func _ready() -> void:
	EventBus.connect("graphicsFunction", executeFunction)

func _process(_delta: float) -> void:
	if(lastDimension != boxDimensions):
		refresh()
	lastDimension = boxDimensions

func refresh():
	var x := boxDimensions.x
	var y := boxDimensions.y
	for e: VisImage in graphicsElements.values():
		e.position = Vector2(x * e.posX, y * e.posY)
		var s := x * e.size / 1920.0
		e.scale = Vector2(s, s)

func executeFunction(method: String, ...args: Array):
	callv(method, args)

func addElem(elemName: String, imageName: String, posX := 0.0, posY := 0.0, size := 1.0, anchor := "center", index := 5):
	var newNode := VisImage.create(imageName)
	if(newNode == null): return
	remElem(elemName)
	graphicsElements.set(elemName, newNode)
	add_child(graphicsElements[elemName])
	positionElem(elemName,posX, posY)
	resizeElem(elemName, size)
	zIndex(elemName, index)
	newNode.setAnchor(anchor)
	refresh()

func positionElem(elemName: String, x: float, y: float):
	var node: VisImage = graphicsElements.get(elemName)
	if(node == null): return
	node.posX = x
	node.posY = y

func resizeElem(elemName: String, s: float):
	var node: VisImage = graphicsElements.get(elemName)
	if(node == null): return
	node.size = s

func zIndex(elemName: String, z: int):
	var node: VisImage = graphicsElements.get(elemName)
	if(node == null): return
	node.z_index = z

func remElem(elemName: String):
	var node: VisImage = graphicsElements.get(elemName)
	if(node == null): return
	remove_child(node)
	graphicsElements.erase(elemName)
	
