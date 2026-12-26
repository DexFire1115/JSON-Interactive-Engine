extends Control

@onready var logs = $GUIArea/VBox/Logs
@onready var input = $GUIArea/VBox/HBox/Input
var isScanner := false
var canScan := false
var unitCase := false
var switches: Dictionary[String, bool] = {
	"unitCase": false,
	"censorHealth": false,
	"skillUseDisp": false,
	"visPrintStatement": true
}
var swaliases: Dictionary[String, String] = {
	"uc": "unitCase",
	"ch": "censorHealth",
	"sud": "skillUseDisp"
}
var jcaliases: Dictionary[String, String] = {
	"": ""
}
var commandHistory: Array[String] = [""]
var mutatedHistory: Dictionary[int, String] = {0: ""}
var historyIndex := 0
var logLength := 100

func _ready() -> void:
	EventBus.connect("consoleStore", consoleStore)
	EventBus.connect("RefreshConsole", refreshConsole)
	EventBus.connect("dmgConsole", damageCommand)
	EventBus.connect("dmgDisplay", dmgVisual)
	EventBus.connect("lightDisplay", lightVisual)
	EventBus.connect("emotionDisplay", emotionVisual)
	EventBus.connect("clashConsole", displayClash)
	EventBus.connect("consoleInput", textPrompt)
	EventBus.connect("killedDisplay", killedPrint)
	EventBus.connect("staggeredDisplay", staggeredPrint)
	EventBus.connect("skillListDisplay", displaySkillOptions)
	EventBus.connect("savediceListDisplay", displaySaveDiceOptions)
	EventBus.connect("targetListDisplay", displayTargetOptions)
	Functions.switches = switches

func _on_input_gui_input(event: InputEvent) -> void:
	if(event.is_action_pressed("HistoryUp")): moveHistory(1)
	if(event.is_action_pressed("HistoryDown")): moveHistory(-1)

func moveHistory(delta: int):
	if(isScanner): return
	mutatedHistory.set(historyIndex, input.text)
	historyIndex += delta;
	historyIndex = clamp(historyIndex, 0, commandHistory.size() - 1)
	input.text = mutatedHistory.get_or_add(historyIndex, commandHistory[historyIndex])
	input.caret_column = input.text.length()

func _on_input_text_changed(new_text: String) -> void:
	if(isScanner): return
	mutatedHistory.set(historyIndex, new_text)

func _on_input_text_submitted(new_text: String) -> void:
	if(new_text.is_empty()): return
	if(isScanner): 
		addPushConsole(boldStr("> ") + italicStr(new_text))
		canScan = false
		isScanner = false
	else: 
		readCommand(new_text.replace("[", "[lb]"))
		mutatedHistory.set(historyIndex, new_text)
		commandHistory[0] = mutatedHistory.get(historyIndex, "")
		if(commandHistory.size() > 1 && commandHistory[0] == commandHistory[1]):
			commandHistory[0] = ""
		else:
			commandHistory.push_front("")
		mutatedHistory.clear()
		mutatedHistory.set(0, "")
		historyIndex = 0
	input.text = ""
	
func _on_logs_meta_clicked(meta: Variant) -> void:
	if(!meta is String): return
	if(str(meta).begins_with("*")): await readCommand(meta)
	else: input.emit_signal("text_submitted", str(meta))

func textPrompt(query := ""):
	if(!query.is_empty()): addPushConsole(query)
	canScan = true
	isScanner = true
	_on_input_text_submitted("")
	var s = await input.text_submitted
	if(s == "pause" || s == "`"): 
		canScan = true
		return
	EventBus.emit_signal("queryOutput", s)

func readCommand(text: String) -> int:
	switches["visPrintStatement"] = text.left(1) != "*"
	var args := text.trim_prefix("*").split(" ", false)
	var errorCode := -1
	match args[0]:
		"switch", "sw":
			argPrint(args, "64ffff", "ffcc64", "ff6464")
			errorCode = switchCommand(args)
		"echo", "e":
			argPrint(args, "64ffff")
			errorCode = echoCommand(args)
		"history", "h":
			argPrint(args, "64ffff", "ff6464")
			errorCode = historyCommand(args)
		"search":
			argPrint(args, "64ffff", "ffff64")
			errorCode = searchCommand(args)
		"loglen", "ll":
			argPrint(args, "64ffff", "ffff64")
			errorCode = logLengthCommand(args)
		"edit":
			argPrint(args, "64ffff", "ffff64", "ff64aa")
			errorCode = editCommand(args)
		"unitsearch":
			argPrint(args, "64ffff", "aa64ff", "ffff64")
			errorCode = searchUnitCommand(args)
		"editunit":
			argPrint(args, "64ffff", "aa64ff", "ffff64", "ff64aa")
			errorCode = editUnitCommand(args)
		"resume", "`":
			argPrint(args, "ffffff")
			errorCode = resumeCommand(args)
		"scene", "s":
			argPrint(args, "64ffff")
			errorCode = startSceneCommand(args)
		"exfn":
			argPrint(args, "64ffff")
			errorCode = await executeFunctionCommand(args)
		"roll", "r":
			argPrint(args, "64ffff", "aa64ff", "ff64ff")
			errorCode = await rollCommand(args)
		"light", "lc":
			argPrint(args, "64ffff", "aa64ff", "ff64ff")
			errorCode = changeLightCommand(args)
		"emotion", "emo", "ec":
			argPrint(args, "64ffff", "aa64ff", "ff64ff")
			errorCode = changeEmotionCommand(args)
		"dmgunit", "du":
			argPrint(args, "64ffff", "aa64ff", "ff6464", "ffff64")
			errorCode = damageCommand(args)
		"exsk":
			argPrint(args, "64ffff", "ff6464", "64ff64", "ffaa64", "64ffaa")
			errorCode = executeSkillsCommand(args)
		"exaw":
			argPrint(args, "64ffff", "ff6464")
			errorCode = executeAWSkillCommand(args)
		"buff", "b":
			argPrint(args, "64ffff", "aa64ff", "ffaa64", "ffff64", "64ff64")
			errorCode = statusInflictionCommand(args)
		"dispbuff", "bp":
			argPrint(args, "64ffff", "aa64ff")
			errorCode = displayBuffsCommand(args)
		"savedice":
			argPrint(args, "64ffff", "aa64ff")
			errorCode = displaySaveDiceCommand(args)
		"dispskill", "dsk":
			argPrint(args, "64ffff", "ffff64")
			errorCode = displaySkillCommand(args)
		"dispunit", "dun":
			argPrint(args, "64ffff", "aa64ff")
			errorCode = await displayUnitCommand(args)
		"dispskilllist", "dsl":
			argPrint(args, "64ffff", "aa64ff", "ffff64")
			errorCode = displaySkillListCommand(args)
		"dispspeed", "dsp":
			argPrint(args, "64ffff")
			errorCode = displaySpeedDiceCommand(args)
		"holddice":
			argPrint(args, "64ffff", "ffcc64")
			errorCode = saveDiceCommand(args)
		"remdice":
			argPrint(args, "64ffff", "ffcc64")
			errorCode = removeSpeedDiceCommand(args)
		"nextturn", "nt":
			argPrint(args, "64ffff", "ffcc64")
			errorCode = nextTurnCommand(args)
		"clockget", "cg":
			argPrint(args, "64ffff")
			errorCode = clockGetCommand(args)
#		"fload":
#			argPrint(args, "64ffff")
#			errorCode = fileLoadCommand(args)
		_:
			errorCode = await jCommand(args)
			if(errorCode == -1): errorCode = failedCommand(args)
	errorCommand(errorCode)
	refreshConsole()
	return errorCode

func jCommand(args: PackedStringArray) -> int:
	var command: String = jcaliases.get(args[0], "")
	if(command.is_empty()): return -1
	var commandData = DataTree.new(Functions.fileTree.dget("Macros/" + command, {}))
	if(commandData.isEmpty()): return -1
	var argPrintArr = [args]
	argPrintArr.append_array(commandData.dget("Args", []))
	callv("argPrint", argPrintArr)
	var commands: Array = commandData.dget("Commands", [])
	var outputs := []
	Functions.references.set("&" + command + "_args", args)
	Functions.references.set("&" + command + "_out", outputs)
	for c in commands:
		if(c is Array): c = await Functions.sequence("seq", c.duplicate_deep(), {
			"&" + command + "_args": args,
			"&" + command + "_out": outputs
		})
		if(c is Dictionary): c = await Functions.isNestedArg(c.duplicate_deep())
		if(c is float || c is int): return int(c)
		if(c is String && !str(c).is_empty()): c = await readCommand(c)
		outputs.append(c)
	Functions.references.erase("&" + command + "_args")
	Functions.references.erase("&" + command + "_out")
	return 0

func fileLoadCommand(_args: PackedStringArray) -> int:
	GameManager.loadArchive.popup()
	return 0

func switchCommand(args: PackedStringArray) -> int:
	if(args.size() < 2): return 1
	var switchName = swaliases.get(args[1], args[1])
	if(!switches.has(switchName)): return -3
	var text := "Assert: " + addStyle(switchName, "64ccff")
	var state := switches[switchName]
	if(args.size() == 2): 
		addPushConsole(boldStr(
			text + " is " + addStyle(str(state), "ff6464", false, true)
		))
		return 0
	var switch := state
	match args[2]:
		"flip", "x": switch = !state
		"true", "t": switch = true
		"false", "f": switch = false
		_: return 5
	switches[switchName] = switch
	addPushConsole(boldStr(
		text + " was " + addStyle(str(state), "ff6464", false, true) +
		" and is now " + addStyle(str(switch), "ff6464", false, true) 
	))
	return 0

func fetchSwitches() -> Dictionary:
	return switches

func echoCommand(args: PackedStringArray) -> int:
	addPushConsole(" ".join(args.slice(1)))
	return 0

func historyCommand(args: PackedStringArray) -> int:
	var arr: Array
	if(args.size() > 1 && args[1].is_valid_int()):
		var num := int(args[1])
		arr = commandHistory.slice(1, num + 1) if(num >= 0)else commandHistory.slice(num)
	else:
		arr = commandHistory.slice(1)
	for i in arr.size():
		addLog(str(i) + " | " + arr[arr.size() - i - 1])
	return 0

func searchCommand(args: PackedStringArray) -> int:
	if(args.size() < 2): return 1
	GameManager.search(args[1])
	return 0

func searchUnitCommand(args: PackedStringArray) -> int:
	if(args.size() < 2): return 1
	if(args.size() < 3):
		addPushConsole(JSON.stringify(GameManager.fetchUnit(args[1]), "    ",false))
		return 0
	addPushConsole(JSON.stringify(GameManager.fetchUnit(args[1] + "/" + args[2]), "    ",false))
	return 0

func editCommand(args: PackedStringArray) -> int:
	if(args.size() < 3): return 1
	var val = args[2]
	if(args[2].ends_with("f") && args[2].trim_suffix("f").is_valid_float()):
		val = args[2].trim_suffix("f").to_float()
	if(args[2].ends_with("i") && args[2].trim_suffix("i").is_valid_int()):
		val = args[2].trim_suffix("i").to_int()
	if(args[2] == "[]arr*" || args[2] == "[lb]]arr*"): val = []
	if(args[2] == "{}obj*"): val = {}
	Functions.fileTree.dset(args[1], val)
	return 0

func editUnitCommand(args: PackedStringArray) -> int:
	if(args.size() < 4): return 1
	var unitData := Functions.unitList[args[1]].dataSet
	var val = args[3]
	if(args[3].ends_with("f") && args[3].trim_suffix("f").is_valid_float()):
		val = args[3].trim_suffix("f").to_float()
	if(args[3].ends_with("i") && args[3].trim_suffix("i").is_valid_int()):
		val = args[3].trim_suffix("i").to_int()
	if(args[3] == "[]arr*" || args[3] == "[lb]]arr*"): val = []
	if(args[3] == "{}obj*"): val = {}
	addPushConsole(JSON.stringify(unitData.dset(args[2],val), "    ",false))
	return 0

func resumeCommand(_args: PackedStringArray) -> int:
	if(!canScan): return -2
	isScanner = true
	textPrompt()
	return 0

func startSceneCommand(_args: PackedStringArray) -> int:
	Functions.sceneStart()
	return 0

func saveDiceCommand(args: PackedStringArray) -> int:
	var dice := ""
	if(args.size() >= 2):
		dice = args[1]
		if(!Functions.diceList.has(dice)): return 4
	Functions.saveSpeedDice(dice)
	return 0

func removeSpeedDiceCommand(args: PackedStringArray) -> int:
	var dice := ""
	if(args.size() >= 2):
		dice = args[1]
		if(!(Functions.diceList.has(dice) || Functions.saveList.has(dice))): return 4
	Functions.removeSpeedDice(dice)
	return 0

func nextTurnCommand(args: PackedStringArray) -> int:
	if(args.size() < 1): return 1
	Functions.nextTurn("" if(args.size() == 1)else args[1])
	return 0

func executeFunctionCommand(args: PackedStringArray) -> int:
	if(args.size() < 2): return 1
	var json = JSON.parse_string( " ".join( args.slice(1) ).replace("[lb]","[") )
	if(json == null):
		json = {}
		var arr = []
		json.set(args[1], arr)
		for a in args.slice(2):
			if(a.begins_with("\"") && a.ends_with("\"")):
				arr.append(a.substr(1, a.length() - 1))
				continue
			if(a == "true"):
				arr.append(true)
				continue
			if(a == "false"):
				arr.append(false)
				continue
			if(a == "null"):
				arr.append(null)
				continue
			if(a.is_valid_int()):
				arr.append(int(a))
				continue
			if(a.is_valid_float()):
				arr.append(float(a))
				continue
			arr.append(a)
	var result = await Functions.isNestedArg(json)
	addLog(addStyle("Result : ", "ffffff", true) + str(result))
	return 0

func rollCommand(args: PackedStringArray) -> int:
	if(args.size() < 2): return 1
	if(args.size() < 3):
		addLog(addStyle("Result : ", "ffcc64", true) + 
			# addStyle(str(Functions.roll(args[1].to_int(), 0)), "ffffff"))
			addStyle(str(await Functions.callj("roll", [args[1].to_int(), 0])), "ffffff"))
		return 0
	addLog(addStyle("Result : ", "ffcc64", true) + 
		# addStyle(str(Functions.roll(args[1].to_int(), args[2].to_int())),"ffffff"))
		addStyle(str(await Functions.callj("roll", [args[1].to_int(), args[2].to_int()])), "ffffff"))
	return 0

func displayUnitCommand(args: PackedStringArray) -> int:
	if(args.size() < 2): return 1
	var unit := unitCaps(args[1])
	if(!Functions.unitList.has(unit)): return 3
	var unitData = Functions.unitList.get(unit).dataSet
	if(unitData == null): return 3
	var text := "[u]"
	text += addStyle("Name: ", "ffffff", true)
	text += getNameTag(unit)
	text += " [lb]"
	text += addStyle(unitData.dget("Type", ""), "ffffff")
	text += " , "
	text += addStyle(unitData.dget("Class", ""), "ffffff")
	text += "][/u]\n"
	
	text += addStyle(" Health", "ff6464", true)
	text += ": "
	text += displayHealth(unit, unitData.dget("Attributes/CurrentHealth", 0))
	text += "/"
	text += displayHealth(unit, unitData.dget("Attributes/MaxHealth", 0))
	text += " | "
	text += addStyle("Stagger", "ffff64", true)
	text += ": "
	text += addStyle(castNumDataToString(unitData.dget("Attributes/CurrentStagger", 0)), "ffff64")
	text += "/"
	text += addStyle(castNumDataToString(unitData.dget("Attributes/MaxStagger", 0)), "ffff64")
	text += "\n"
	
	text += addStyle(" Light", "ffffcc", true)
	text += ": "
	text += addStyle(castNumDataToString(unitData.dget("Attributes/CurrentLight", 0)), "ffffcc")
	text += "/"
	text += addStyle(castNumDataToString(unitData.dget("Attributes/MaxLight", 0)), "ffffcc")
	text += " ("
	text += addStyle(castNumDataToString(unitData.dget("Attributes/LightRegen", 0)), "ccffff")
	text += ") | "
	text += addStyle(" Emotion", "aa64ff", true)
	text += ": "
	text += addStyle(castNumDataToString(unitData.dget("Attributes/EmotionPoints", 0)), "aa64ff")
	text += "\n"
	
	text += addStyle(" Speed", "ffaa64", true)
	text += ": "
	text += addStyle("1d", "ffaa64", true)
	text += addStyle(castNumDataToString(unitData.dget("Attributes/SpeedDiceSize", 0)), "ffaa64")
	text += "+"
	text += addStyle(castNumDataToString(unitData.dget("Attributes/SpeedDiceBase", 0)), "ffaa64")
	text += " ("
	text += addStyle(castNumDataToString(unitData.dget("Attributes/SpeedDiceAmt", 0)), "ff64aa")
	text += ")\n"
	
	text += addStyle(" Slash ", "ffcccc", true)
	var temp = await Functions.getResistance(unit, "Slash")
	text += ": "
	text += weaknessPrint(temp[0])
	text += " , "
	text += weaknessPrint(temp[1], true)
	text += "\n"
	text += addStyle(" Pierce", "ccffcc", true)
	temp = await Functions.getResistance(unit, "Pierce")
	text += ": "
	text += weaknessPrint(temp[0])
	text += " , "
	text += weaknessPrint(temp[1], true)
	text += "\n"
	text += addStyle(" Blunt ", "ccccff", true)
	temp = await Functions.getResistance(unit, "Blunt")
	text += ": "
	text += weaknessPrint(temp[0])
	text += " , "
	text += weaknessPrint(temp[1], true)
	text += "\n"
	
	addPushConsole(text)
	return 0

func weaknessPrint(val: int, isStagger := false) -> String:
	var text := ""
	var c1 := "ff"
	var c2 := "ff"
	if(val > 0):
		text = "+"
		c2 = "64"
	if(val < 0):
		c1 = "aa"
		c2 = "32"
	if(val == 0):
		text = " "
		c1 = "cc"
		c2 = "50"
	return addStyle(text + str(val), c1 + (c1 if(isStagger) else c2) + c2)

func displaySaveDiceCommand(args: PackedStringArray) -> int:
	if(args.size() < 2): return 1
	var unit := unitCaps(args[1])
	if (!Functions.unitList.has(unit)): return 3
	var unitObj := Functions.unitList[unit]
	for d in unitObj.savedDice:
		var dieParse := d.rsplit("/", true, 1)
		displaySkillDice(dieParse[0], int(dieParse[1]))
	return 0

func displaySkillCommand(args: PackedStringArray) -> int:
	if(args.size() < 2): return 1
	var data = DataTree.new(GameManager.filetree.dget("Actions/" + args[1], {}))
	if(data.isEmpty()): return 2
	addLog(getSkillHeader(data))
	for l in data.safeGet("PreText", TYPE_ARRAY):
		if(l is String): addLog("  " + addStyle(l, "aaaaaa"))
	
	displaySkillDice(data, -1)
	
	for l in data.safeGet("PostText", TYPE_ARRAY):
		if(l is String): addLog("  " + addStyle(l, "aaaaaa"))
	refreshConsole()
	return 0

func getSkillHeader(data: DataTree, isUsable := true, useOverride := -1, unit := "", index := -1) -> String:
	var text := ""
	text += addStyle("[" + displaySkillTextField(data, "Cost") + "] ", "ffaa64", true)
	if(data.has("Emotion")):
		text += addStyle("[" + displaySkillTextField(data, "Emotion") + "] ", "aa64ff", true)
	var skillName = displaySkillTextField(data, "Name", "ffffff" if(isUsable)else "808080", true)
	if(index >= 0): skillName = urlStr(skillName, "*dsl " + unit + " " + str(index))
	text += skillName
	if(data.has("Limit")):
		var uses = data.dget("Uses", 0) if(useOverride == -1)else useOverride
		var limit = data.dget("Limit", 0)
		var color := "ffff64" if(uses < limit)else "aaaaaa"
		text += addStyle(" [" + castNumDataToString(uses) + "/" + 
			castNumDataToString(limit) + "]", color, true)
	return text

func displaySkillDice(action, index: int):
	var data: DataTree
	if(action is String): data = DataTree.new(Functions.fileTree.safeGet("Actions/" + action, TYPE_DICTIONARY))
	if(action is DataTree): data = action
	if(!(data is DataTree)): return
	
	var diceList = data.safeGet("Dice", TYPE_ARRAY)
	if(diceList.size() < index): return
	
	if(index < 0):
		for i in diceList.size():
			displaySkillDice(data, i)
		return
	
	var d = DataTree.new(diceList[index])
	addLog("  " + getDieHeader(d))
	
	for l in d.safeGet("Text", TYPE_ARRAY):
		if(l is String): addLog("    " + addStyle(l, "aaaaaa"))

func getDieHeader(dieData: DataTree) -> String:
	var dicePower := int(displaySkillTextField(dieData, "Dice"))
	var diceBase := int(displaySkillTextField(dieData, "Base"))
	var diceText = "" if (dicePower == 0) else ("1d" + str(abs(dicePower)))
	if(dicePower < 0): diceText = ("" if (diceBase == 0) else str(diceBase)) + "-" + diceText
	elif(dicePower > 0): diceText += "" if (diceBase == 0) else (("+" if (diceBase > 0) else "") + str(diceBase))
	else: diceText = str(diceBase)
	var type := displaySkillTextField(dieData, "Type")
	return getTypeDisplay(type) + " " + addStyle(diceText, getTypeColor(type))

func displaySkillTextField(dict: DataTree, field: String, color := "", bold := false) -> String:
	var data = dict.dget(field, 0)
	var text: String
	if(dict.isComplex(data)):
		text = "N/A"
		color = "646464"
		bold = true
	else: text = str(int(data) if (data is float) else data)
	if(color.is_empty()): return text
	return addStyle(text, color, bold)

func getTypeDisplay(type: String) -> String:
	var typeDisp := "[lb]N/A]"
	if(type.contains("Offense")):
		typeDisp = "[lb]" + type.substr(0,1) + "O]"
	if(type == "Block"):
		typeDisp = "[lb]B]"
	if(type == "Evade"):
		typeDisp = "[lb]E]"
	if(type.contains("Counter")):
		typeDisp = "[lb]" + type.substr(0,1) + "C]"
	return addStyle(typeDisp, getTypeColor(type), true)

func getTypeColor(type: String) -> String:
	if(type.contains("Offense")):
		return "ff6464"
	if(type == "Block"):
		return "64ccff"
	if(type == "Evade"):
		return "6480ff"
	if(type.contains("Counter")):
		return "ffcc64"
	return "aaaaaa"

func displaySkillListCommand(args: PackedStringArray) -> int:
	if(args.size() < 2): return 1
	var unit := unitCaps(args[1])
	if (!Functions.unitList.has(unit)): return 3
	var actionArr: Array = Functions.unitList[unit].dataSet.safeGet("Actions", TYPE_ARRAY)
	if(args.size() > 2):
		var index := int(args[2])
		if(index < 0 || index >= actionArr.size()): return 2
		displaySkillCommand(["", actionArr[index]])
		return 0
	for i in actionArr.size():
		displaySkillListItem(unit, actionArr, i)
	return 0

func displaySkillOptions(unit: String, options: Array, describe := -1):
	if(describe >= 0):
		addLog("")
		displaySkillListCommand(["", unit, describe])
		addLog("")
		return
	for i in options.size():
		displaySkillListItem(unit, options, i, true)

func displaySaveDiceOptions(unit: String, savedice: Array, options: Array):
	if (!Functions.unitList.has(unit)):
		addLog(addStyle("<Unit does not exist!>", "ff6464", true))
		return
	for o in options:
		var text := ""
		var strIndex = str(o)
		text += addStyle(" " + urlStr(strIndex, strIndex) + " | ", "ffeecc", true)
		if(!range(savedice.size()).has(o)):
			addLog(addStyle("<Die out of bounds!>", "ff6464", true))
			continue
		if(savedice[o].begins_with("*")): 
			text += savedice[o].substr(1)
			addLog(text)
			continue
		var dieParse: Array = savedice[o].rsplit("/", true, 1)
		text += getDieHeader(DataTree.new(
			Functions.fileTree.safeGet("Actions/" + dieParse[0] + "/Dice/" + dieParse[1], 
			TYPE_DICTIONARY)))
		addLog(text)
	refreshConsole()

func displaySkillListItem(unit: String, actionArr: Array, index: int, queuing := false) -> int:
	if (!Functions.unitList.has(unit)): 
		addPushConsole(addStyle("<Unit does not exist!>", "ff6464", true))
		return 3
	var strIndex := str(index)
	var unitData := Functions.unitList[unit].dataSet
	var actionName = str(actionArr[index])
	var actionData = DataTree.new(
		GameManager.filetree.dget("Actions/" + actionName, {}))
	var actionPos := Array(unitData.dget("Actions")).find(actionName)
	if(actionData.isEmpty()):
		if(actionName.begins_with("*")): 
			var temp := strIndex
			if(queuing): temp = urlStr(strIndex, strIndex)
			addPushConsole(
				addStyle(" " + temp + " | ", "cceeff", true) + 
				actionName.substr(1)
			)
			return 0
		addPushConsole(addStyle("<Action does not exist!>", "ff6464", true))
		return 2
	var text := ""
	var isUsable := Functions.isUsable(unitData, actionData, actionName)
	var color := "ffeecc" if(isUsable)else "808080"
	var temp2 := strIndex
	if(queuing): temp2 = urlStr(strIndex, strIndex)
	text += addStyle(" " + temp2 + " | ", color, true)
	text += getSkillHeader(actionData, isUsable, Functions.getSkillUses(unitData, actionName), unit, actionPos)
	addPushConsole(text)
	return 0

func displayTargetOptions(options: Array):
	for i in options.size():
		var strIndex := str(i)
		var text := ""
		if(options[i].begins_with("*")):
			text += addStyle(" " + urlStr(strIndex, strIndex) + " | ", "cceeff", true)
			if(options[i] == "*v"):
				text += "[b][color=ff6480]Void Speed Die[/color][/b]"
			else:
				text += "[b][color=6480ff]Hold Speed Die[/color][/b]"
		else:
			text += addStyle(" " + urlStr(strIndex, strIndex) + " | ", "ffeecc", true)
			text += urlStr(getNameTag(options[i]), "*dun " + options[i])
		addLog(text)
	refreshConsole()

func displaySpeedDiceCommand(_args: PackedStringArray) -> int:
	addLog(underlineStr(boldStr("Speed Dice Turn Order")))
	for d in Functions.sortSpeedDice(Functions.diceList):
		printSpeedDice(d, 0)
	for d in Functions.sortSpeedDice(Functions.saveList):
		printSpeedDice(d, 1)
	for d in Functions.sortSpeedDice(Functions.usedList):
		printSpeedDice(d, 2)
	return 0

func printSpeedDice(dice: String, listID := 0) -> void:
	var unit := Functions.getUnitFromDice(dice)
	if(!Functions.unitList.has(unit)): return
	var unitData := Functions.unitList[unit].dataSet
	var dict: Dictionary[String, int]
	var color: String
	match listID:
		1: 
			dict = Functions.saveList
			color = "64aaff"
		2: 
			dict = Functions.usedList
			color = "ff64aa" if(Functions.getStatus("Killed", 0, unit) == 0)else "646464"
		_: 
			dict = Functions.diceList
			color = "ffaa64"
	var speed := dict[dice]
	if(speed == null): return
	var text := " "
	text += addStyle(str(speed), color, true)
	text += " | "
	text += getNameTag(unit)
	text += " "
	var curLight = unitData.dget("Attributes/CurrentLight", 0)
	var maxLight = unitData.dget("Attributes/MaxLight", 0)
	text += addStyle("⬢".repeat(curLight),"ffffcc")
	text += addStyle("⬢".repeat(maxLight - curLight),"646464")
	text += " ("
	text += addStyle(dice, "ffcc64")
	text += ")"
	var aggro = Functions.getStatus("Aggro", 0, unit)
	if(aggro > 0):
		text += addStyle(" {", "ffccaa")
		text += addStyle("!" + str(aggro), "ff8064")
		text += addStyle("}", "ffccaa")
	addLog(text)

func executeAWSkillCommand(args: PackedStringArray) -> int:
	if(args.size() < 6): return 1
	var u1 := args[1]
	var u2 := []
	var a1 := ""
	var a2 := []
	var i = 2
	var delimiter = false
	while(i < args.size()):
		if(delimiter):
			a2.append(args[i])
		elif(args[i] == ","):
			delimiter = true
			i += 1
			if(i < args.size()):
				a1 = args[i]
		else:
			u2.append(args[i])
		i += 1
	Functions.executeAWSkill(u1, u2, a1, a2)
	return 0

func executeSkillsCommand(args: PackedStringArray) -> int:
	if(args.size() < 5): return 1
	var u1 := unitCaps(args[1])
	var u2 := unitCaps(args[2])
	# displaySkillCommand(["",args[3]])
	# displaySkillCommand(["",args[4]])
	Functions.executeSkills(u1, u2, args[3], args[4])
	return 0

func statusInflictionCommand(args: PackedStringArray) -> int:
	if(args.size() < 4): return 1
	var unit := unitCaps(args[1])
	if(!Functions.unitList.has(unit)): return 3
	if(!args[3].is_valid_int()): return 5
	if(args.size() > 4 && args[4] == "s"):
		Functions.setStatus(args[2], int(args[3]), unit)
		return 0
	Functions.statusInflict(args[2], int(args[3]), unit)
	return 0

func displayBuffsCommand(args: PackedStringArray) -> int:
	if(args.size() < 2): return 1
	var unit := unitCaps(args[1])
	if(!Functions.unitList.has(unit)): return 3
	var statusList := DataTree.new(Functions.getUnitData(unit).safeGet("Statuses", TYPE_DICTIONARY))
	var text = ""
	for s in statusList.dataset:
		var statusFile := DataTree.new(Functions.fileTree.dget(statusList.dget(s + "/File", ""), {}))
		text += addStyle(statusFile.dget("Name", ""), statusFile.dget("Color", ""), true)
		text += " : "
		text += boldStr(str(statusList.dget(s + "/Stack", 0)))
		if(statusList.safeGet(s + "/NextStack", -1) > 0):
			text += " "
			text += addStyle("(" + str(statusList.dget(s + "/NextStack", 0)) + ")", "808080")
		text += "\n"
	text = text.rsplit("\n", true, 1)[0]
	addPushConsole(text)
	return 0

func changeLightCommand(args: PackedStringArray) -> int:
	if(args.size() < 3): return 1
	var unit := unitCaps(args[1])
	if(!Functions.unitList.has(unit)): return 3
	if(!args[2].is_valid_int()): return 5
	var diff := int(args[2])
	Functions.changeLight(diff, unit)
	return 0

func lightVisual(unit: String, data: Array):
	if(data.size() != 3): return
	var text := ""
	text += getNameTag(unit)
	text += ": "
	text += addStyle("⬢".repeat(data[0]), "ffffcc")
	text += addStyle("⬢".repeat(data[1] - data[0]), "646464")
	text += " -> "
	text += addStyle("⬢".repeat(data[2]), "ffffcc")
	text += addStyle("⬢".repeat(data[1] - data[2]), "646464")
	addPushConsole(text)

func changeEmotionCommand(args: PackedStringArray) -> int:
	if(args.size() < 3): return 1
	var unit := unitCaps(args[1])
	if(!Functions.unitList.has(unit)): return 3
	if(!args[2].is_valid_int()): return 5
	var diff := int(args[2])
	Functions.changeEmotion(diff, unit)
	return 0

func emotionVisual(unit: String, data: Array):
	if(data.size() != 2): return
	var text := ""
	var color := "ff6464" if(data[0] > data[1])else "64ff64"
	text += getNameTag(unit)
	text += ": "
	
	text += addStyle(castNumDataToString(data[0]) + "ep", "aa64ff")
	text += addStyle(" -> ", color)
	text += addStyle(castNumDataToString(data[1]) + "ep", "aa64ff")
	addPushConsole(text)

func damageCommand(args: PackedStringArray) -> int:
	if(args.size() < 3): return 1
	var unit := unitCaps(args[1])
	if(!Functions.unitList.has(unit)): return 3
	if(!args[2].is_valid_int()): return 5
	var hdmg := int(args[2])
	var sdmg: int
	if(args.size() < 4): sdmg = hdmg
	elif(!args[3].is_valid_int()): return 5
	else: sdmg = int(args[3])
	Functions.dealCombinedDamage([hdmg, sdmg, ["Console"], hdmg < 0, sdmg < 0], "Console", unit)
	return 0

func dmgVisual(unit: String, data: Array):
	if(data.size() != 5): return
	var text := ""
	text += boldStr(getNameTag(unit))
	text += ": [lb] "
	text += addStyle("Hlt", "ff6464", true)
	text += ": "
	text += displayHealth(unit, data[0])
	if(data[0] != data[2]):
		text += " -> "
		text += displayHealth(unit, data[2])
	text += " | "
	text += addStyle("Stg", "ffff64", true)
	text += ": "
	text += addStyle(castNumDataToString(data[1]), "646464" if(data[1] <= 0) else "ffff64")
	if(data[1] != data[3]):
		text += " -> "
		text += addStyle(castNumDataToString(data[3]), "646464" if(data[3] <= 0) else "ffff64")
	text += " ]"
	addPushConsole(text)

func killedPrint(unit: String):
	var text := ""
	text += boldStr(getNameTag(unit))
	text += " has been "
	text += addStyle("Killed", "ff6464", true)
	text += "!"
	addPushConsole(text)

func staggeredPrint(unit: String):
	var text := ""
	text += boldStr(getNameTag(unit))
	text += " has been "
	text += addStyle("Staggered", "ffff64", true)
	text += "!"
	addPushConsole(text)

func displayClash(t1: String, r1: int, t2: String, r2: int):
	var text := ""
	text += addStyle("[lb]" + (str(r1) if r1 > 0 else "-") + "]", getTypeColor(t1), true)
	text += " "
	if(r1 > r2):
		if(r2 > 0): text += addStyle("->>", "64ff64")
		else: text += addStyle("-->", "ff6464")
	elif(r2 > r1):
		if(r1 > 0): text += addStyle("<<-", "64ff64")
		else: text += addStyle("<--", "ff6464")
	else:
		text += addStyle(">X<", "ffff64")
	text += " "
	text += addStyle("[lb]" + (str(r2) if r2 > 0 else "-") + "]", getTypeColor(t2), true)
	addPushConsole(text)


func clockGetCommand(_args: PackedStringArray) -> int:
	addLog(addStyle("Clock Printout : ", "ffffee", true, false, true))
	var clockScenes = GameManager.clockData.dget("sceneStats", [])
	for i in clockScenes.size():
		if(i == Functions.scene): GameManager.updateRates(clockScenes[i])
		var strIndex := str(i)
		if(strIndex.length() == 1): strIndex = " " + strIndex
		addLog("  " + strIndex + " | " + printClockString(clockScenes[i]))
	GameManager.compileSum()
	addLog(" SUM | " + printClockString(GameManager.clockData.dget("sumStats"), true))
	refreshConsole()
	return 0

func printClockString(dict: Dictionary, isSum := false) -> String:
	var text := ""
	text += boldStr(toClockTime(dict["deltaTime"]))
	text += " ("
	text += toClockTime(dict["startTime"])
	text += " -> "
	text += toClockTime(dict["endTime"])
	text += ") | "
	var sd := str(floori(dict["speedDice"]))
	sd = " ".repeat(max(2 - sd.length(), 0)) + sd
	text += addStyle(sd + " sd", "ffaa64", true)
	text += " | "
	var mpss := "%0.2f" % dict["mpss"]
	if(int(dict["mpss"]) < 0): mpss = "-.--"
	text += addStyle(mpss + ("mpss" if(isSum) else "smpss"), "ffcc64", true)
	text += " / "
	var sdph := "%0.2f" % dict["sdph"]
	if(int(dict["sdph"]) < 0): sdph = "-.--"
	text += addStyle(sdph + ("sdph" if(isSum) else "ssdph"), "64ccff", true)
	return text

func toClockTime(minCount: float) -> String:
	if(int(minCount) < 0): return "--:--:--"
	var seconds := str(floori(minCount * 60) % 60)
	seconds = "0".repeat(2 - seconds.length()) + seconds
	var minutes := str(floori(minCount) % 60)
	minutes = "0".repeat(2 - minutes.length()) + minutes
	var hours := str(floori(minCount / 60))
	hours = "0".repeat(2 - hours.length()) + hours
	return hours + ":" + minutes + ":" + seconds

func logLengthCommand(args: PackedStringArray) -> int:
	if(args.size() == 1): return 0
	if(!args[1].is_valid_int()): return 5
	logLength = args[1].to_int()
	return 0

func failedCommand(args: PackedStringArray) -> int:
	addLog(addStyle(" ".join(args), "aaaaaa", false))
	return -1

func errorCommand(code: int) -> void:
	var text := ""
	match code:
		-3: text = "Switch does not exist!"
		-2: text = "No Scan Operations!"
		-1: text = "No Command!"
		0: return
		1: text = "Missing Args!"
		2: text = "Skill does not exist!"
		3: text = "Unit does not exist!"
		4: text = "Dice does not exist!"
		5: text = "Wrong-Type Args!"
		_: text = "Unspecified Error!"
	addLog(addStyle(text, "ff6464", true))

func argPrint(args: PackedStringArray, ...colors: Array) -> void:
	if(!switches["visPrintStatement"]): return
	var text := ""
	for i in args.size():
		var a := args[i]
		var c = colors[i] if(i < colors.size() && colors[i] is String) else "aaaaaa"
		text += addStyle(a, c, i == 0)
		if(i + 1 < args.size()): text += " "
	addLog(text)

func castNumDataToInt(val) -> int:
	if(val is String && (str(val).is_valid_float() || str(val).is_valid_int())):
		return int(val)
	if(val is float || val is int):
		return int(val)
	return 0
	
func castNumDataToString(val) -> String:
	if(val is String && (str(val).is_valid_float() || str(val).is_valid_int())):
		return str(int(val))
	if(val is float || val is int):
		return str(int(val))
	return "N/A"

func getNameTag(unit: String) -> String:
	if(!Functions.unitList.has(unit)): return ""
	var unitData := Functions.unitList[unit].dataSet
	var unitName = unitData.dget("Name","")
	var unitColor = unitData.dget("Color","")
	if(!(unitColor is String)): unitColor = "aaaaaa"
	if(unitName is String):
		return addStyle("[lb]" + unit + "] " + unitName, unitColor, true)
	return ""

func displayHealth(unit: String, data) -> String:
	var displayValue := castNumDataToString(data)
	if(switches["censorHealth"] && Functions.getUnitData(unit).safeGet("Vars/CensorHealth", TYPE_BOOL)):
		displayValue = "?".repeat(displayValue.length())
	return addStyle(displayValue, "646464" if(float(data) <= 0) else "ff6464")

func addStyle(text: String, color := "ffffff", bold := false, italic := false, underline := false) -> String:
	var styleText := colorStr(text, color)
	if(bold): styleText = boldStr(styleText)
	if(italic): styleText = italicStr(styleText)
	if(underline): styleText = underlineStr(styleText)
	return styleText

func boldStr(text: String) -> String:
	return "[b]" + text + "[/b]"

func italicStr(text: String) -> String:
	return "[i]" + text + "[/i]"

func underlineStr(text: String) -> String:
	return "[u]" + text + "[/u]"

func urlStr(text: String, url: String) -> String:
	return "[url=" + url + "]" + text + "[/url]"

func colorStr(text: String, color: String) -> String:
	return "[color=" + color + "]" + text + "[/color]"

func unitCaps(unit: String) -> String:
	if(unitCase): return unit
	return unit.to_upper()

func consoleStore(dest: String, ref: String, ...args: Array):
	var fetch = get(ref)
	if(fetch is Callable): fetch = callv(ref, args)
	if(!dest.is_empty()): Functions.references.set(dest, fetch)

func addPushConsole(s: String) -> void:
	var lines: PackedStringArray = s.split("\n");
	for l in lines:
		addLog(l)
	refreshConsole()

func addLog(s: String) -> void:
	GameManager.consoleLog.append(s)

func renderLog(limit: int) -> void:
	logs.text = "";
	var arr = GameManager.consoleLog.duplicate()
	arr.reverse()
	arr.resize(min(limit,arr.size()))
	arr.reverse()
	for i in range(0,arr.size()):
		logs.text += arr[i] + "\n"

func refreshConsole() -> void:
	renderLog(logLength)
