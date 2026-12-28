#region ClassVars

extends Node

enum {UNOPPOSED = 0, CLASH_WIN = 1, CLASH_TIE = 2, CLASH_LOSE = 3}
enum {OVERRIDE = 0, CANCEL = 1, APPEND_FRONT = 2, APPEND_REAR = 3, APPEND_FOLLOWER = 4}

# Handling Game Processes
@export var unitList: Dictionary[String, Unit]
@export var unitReserve: Dictionary[String, Unit] 
@export var scene: int = 0
@export var diceList: Dictionary[String, int]
@export var saveList: Dictionary[String, int]
@export var usedList: Dictionary[String, int]
@export var fileTree := DataTree.new()
@export var actionID: int = 0
@export var switches: Dictionary[String, bool]

# Temporary Function Vars
@export var cache: Dictionary[String, Variant] = {}
@export var references: Dictionary[String, Variant] = {}
@export var stack: Array[String] = []

#endregion



#region JCalls

func callj(method: String, args: Array) -> Variant:
	#print(stack, " and ", references)
	#print("  ", method, " : ", args.map(func(element): return str(element).split("\n")[0]))
	for i in args.size():
		args[i] = await isNestedArg(args[i])
	#print("  ", method, " : ", args.map(func(element): return str(element).split("\n")[0]))
	#if(fileTree.dget("Functions", {}).keys().has(method + ".json")):
	if(!fileTree.dget("Functions/" + method.trim_prefix("/") + ".json", {}).is_empty()):
		return await jFunc(method, args)
	elif(has_method(method)):
		return await callv(method, args)
	else:
		var retVal = GlobalScopeRef.globalScopeCall(method, args)
		if(retVal is Dictionary && retVal.has("@") && retVal["@"] == null):
			addLog("[b][color=ff6464]/!\\ Function \"" + method + "\" does not exist! /!\\[/color][/b]")
		return retVal

func isNestedArg(arg, recheck := true) -> Variant:
	#print("    is nested : ", str(arg).split("\n")[0])
	if(arg is Dictionary && Dictionary(arg).size() == 1):
		var key = arg.keys()[0]
		var val = arg[key]
		if((key is String && val is Array)):
			var result = await callj(key, val)
			#print("    is nested = ", result)
			#return result
			if(recheck): return await isNestedArg(result)
			return result
	return arg

func jFunc(method: String, args: Array) -> Variant:
	var funcData := Dictionary(fileTree.dget("Functions/" + method, {})).duplicate_deep()
	var argPairs = {}
	var argNames = funcData["Args"]
	var defaults = funcData.get_or_add("Defaults", [])
	if(!argNames is Array): return null
	if(args.size() + defaults.size() < argNames.size()): return null
	for i in argNames.size():
		argPairs[argNames[i]] = args[i] if(i < args.size())else defaults[i - (argNames.size() - defaults.size())]
	if(argPairs.size() == 1): argPairs["_"] = "_"
	#print(argPairs)
	return await sequence(method, funcData["Sequence"], argPairs)

func propCall(property: String, method: String, ...args: Array) -> Variant:
	if(get(property) == null): return null
	return Callable.create(get(property), method).callv(args)

func propCallFrom(object: Object, property: String, method: String, ...args: Array) -> Variant:
	if(object.get(property) == null): return null
	return Callable.create(object.get(property), method).callv(args)

# Deprecated (Day 32)
func objCall(object: Object, method: String, ...args: Array) -> Variant:
	if(object == null): 
		printerr("ALERT ", method, " ", args)
		return null
	if(!object.has_method(method)): return null
	return object.callv(method, args)

func varCall(variant, method: String, ...args: Array) -> Variant:
	#print(variant, ".", method, args, " -> ", result)
	return Callable.create(variant, method).callv(args)

func refCall(ref: String, method: String, ...args: Array) -> Variant:
	var refval = getAnyVar(ref)
	if(refval == null): 
		printerr("ALERT ", ref, "." , method, " ", args)
		return null
	return Callable.create(refval, method).callv(args)

func dieCall(method: String, ...args: Array) -> Variant:
	var die = getAnyVar("DieData")
	if(die == null): return null
	return die.callv(method, args)

#endregion

func parseRef(varName: String) -> String:
	#if(references.has(varName)): return varName
	if(varName.begins_with("*")): return varName.substr(1)
	var stackName = "/".join(stack.slice(0, max(0, stack.size() - varName.count("."))))
	#addLog(concat("Stack is ", stack, " parsed to ", stackName, " for ", varName))
	varName = varName.replace(".", "")
	#print("parsing -> ", stackName, "/", varName)
	if(stackName.is_empty()): return varName
	return stackName + "/" + varName

func clearScope(stackName := ""):
	if(stackName.is_empty()): stackName = "/".join(stack)
	if(stackName.begins_with("*")): stackName = stackName.substr(1)
	if(stackName.is_empty()): return # Otherwise all entries will be voided
	#print("DELETE STACK : ", stackName)
	for k: String in references.keys():
		if(k.trim_prefix("*").begins_with(stackName)):
			#print("DELETION ", k)
			references.erase(k)

func sequence(stackName: String, calls := [], args := {}):
	#print("\n NEW SEQ ", stackName, " > ", calls.map(func(element): 
	#	return element if(!element is Dictionary)else element.keys()[0]))
	stack.push_back(stackName)
	for arg in args:
		setVar(arg, args[arg])
	var retval = ""
	var val = ""
	#print("/".join(stack))
	#print("  > ", calls.map(func(element): 
	#	return element if(!element is Dictionary)else element.keys()[0]))
	#print(references.keys())
	for method in calls:
		val = await isNestedArg(method)
		if(val is String && val == "return"): break
		retval = val
		if(retval is Dictionary && retval.has("*") && retval["*"] == null):
			if(retval["retStack"] == stackName): retval = retval["retVal"]
			break
	clearScope()
	stack.pop_back()
	#print("END SEQ ret -> ", retval)
	return retval

func ifelse(query: bool, trueCase: Array, falseCase := []):
	var retval = ""
	var val = ""
	if(query):
		for c in trueCase.duplicate_deep():
			val = await isNestedArg(c)
			if(val is String && val == "break"): break
			if(val is String && val == "return"): val = returnBlock(retval, stack.back())
			retval = val
			if(retval is Dictionary && val.has("*") && val["*"] == null): break
	else:
		for c in falseCase.duplicate_deep():
			val = await isNestedArg(c)
			if(val is String && val == "break"): break
			if(val is String && val == "return"): val = returnBlock(retval, stack.back())
			retval = val
			if(retval is Dictionary && val.has("*") && val["*"] == null): break
	return retval

func switch(value: String, cases: Dictionary):
	var retval = ""
	var val = ""
	var arr: Array = cases.get(value, cases.get("_", ["break"]))
	for c in arr.duplicate_deep():
		val = await isNestedArg(c)
		if(val is String && val == "break"): break
		if(val is String && val == "return"): val = returnBlock(retval, stack.back())
		retval = val
		if(retval is Dictionary && val.has("*") && val["*"] == null): break
	return retval

func loop(arr: Array, commands: Array, varName := ""):
	var retval = ""
	var val = ""
	var conBool := false
	for a in arr:
		conBool = false
		if(!varName.is_empty()): setVar(varName, a)
		for c in commands.duplicate_deep():
			val = await isNestedArg(c)
			if(val is String && val == "break"):
				return retval
			if(val is String && val == "continue"):
				conBool = true
				break
			if(val is String && val == "return"): val = returnBlock(retval, stack.back())
			retval = val
			if(retval is Dictionary && val.has("*") && val["*"] == null):
				return retval
		if(conBool): continue
	return retval

func whileLoop(query: Array, commands: Array):
	var retval = ""
	var val = ""
	var conBool := false
	while(await isNestedArg(Dictionary(query[0]).duplicate_deep())):
		for c in commands.duplicate_deep():
			val = await isNestedArg(c)
			if(val is String && val == "break"):
				return retval
			if(val is String && val == "continue"):
				conBool = true
				break
			if(val is String && val == "return"): val = returnBlock(retval, stack.back())
			retval = val
			if(retval is Dictionary && val.has("*") && val["*"] == null):
				return retval
		if(conBool): continue
	return retval

func returnBlock(val, stackName):
	return {
		"*": null,
		"retVal": val,
		"retStack": stackName
	}

func passUpArgs(argsArray: Array) -> Dictionary:
	var dict := {}
	for a in argsArray:
		dict.set(a, {"getAnyVar": [a]})
	return dict

func createJFunction(methodname: String, callseq: Array, args := [], defaults := [], collisionhandle := 0) -> bool:
	var completeName := "Functions/" + methodname + ".json"
	var collided := false
	if(fileTree.has(completeName)):
		var funcArgs: Array = fileTree.dget(completeName + "/Args", [])
		var funcSeq: Array = fileTree.dget(completeName + "/Sequence", [])
		collided = true
		match(collisionhandle):
			0: pass
			1: return true
			2: 
				funcSeq.assign(joinArr(callseq, funcSeq))
				return true
			3: 
				funcSeq.append_array(callseq)
				return true
			4: 
				funcSeq.assign(joinArr([{
					"sequence": [methodname, funcSeq, passUpArgs(funcArgs)]
				}], callseq))
				return true
			_: pass
	fileTree.dset(completeName, {
		"Args": args,
		"Defaults": defaults,
		"Sequence": callseq
	})
	return collided

func eraseFunctionInjection(methodname: String, injectionName: String, size: int):
	var completeName := "Functions/" + methodname + ".json"
	if(!fileTree.has(completeName)): return
	if(fileTree.dget(completeName + "/" + injectionName, false)):
		fileTree.erase(completeName)
	else:
		var callSeq: Array = fileTree.dget(completeName, [])
		var startPoint := callSeq.find(injectionName)
		if(startPoint == -1): return
		for i in range(size): callSeq.pop_at(startPoint)

func createFunctionStopper(methodname: String, returnval = null):
	if(!createJFunction(methodname, ["FunctionStopper", returnval, "return"], [], [], 2)):
		fileTree.dset("Functions/" + methodname + "/FunctionStopper", true)

func eraseFunctionStopper(methodname: String):
	eraseFunctionInjection(methodname, "FunctionStopper", 3)

func createFunctionRedirect(methodname: String, newMethod: String, argNames := []):
	if(!createJFunction(methodname, ["FunctionRedirect", {
			newMethod: passUpArgs(argNames).values()
		}, "return"], [], [], 2)):
		fileTree.dset("Functions/" + methodname + "/FunctionRedirect", true)

func eraseFunctionRedirect(methodname: String):
	eraseFunctionInjection(methodname, "FunctionRedirect", 3)

func addLog(text):
	GameManager.addPushConsole(str(text))

func setVar(varName: String, value, ref := "") -> Variant:
	#print("setVar : ", varName, " ", value, " ", ref)
	#print(stack, " and ", references)
	return rawSetVar(parseRef(appendRef(varName, ref)), value)

func getVar(varName: String, default = null, ref := "") -> Variant:
	return rawGetVar(parseRef(appendRef(varName, ref)), default)

func appendRef(varName: String, ref := "") -> String:
	if(!ref.is_empty()):
		var prefix = getAnyVar(ref, null)
		if(!prefix is String): return ""
		varName = "*" + prefix + "/" + varName
	return varName

func setAnyVar(varName: String, value, ref := "") -> Variant:
	return rawSetVar(getNearestVarName(parseRef(appendRef(varName, ref))), value)

func getAnyVar(varName: String, default = null, ref := "") -> Variant:
	return rawGetVar(getNearestVarName(parseRef(appendRef(varName, ref))), default)

func getNearestVarName(varName: String) -> String:
	if(references.has(varName)): return varName
	var nameSplit: Array;
	while(!references.has(varName)):
		nameSplit = varName.rsplit("/", true, 2)
		if(nameSplit.size() == 1): return nameSplit[0]
		if(nameSplit.size() == 2): varName = nameSplit[1]
		else: varName = nameSplit[0] + "/" + nameSplit[2]
	return varName

func rawSetVar(varName: String, value) -> Variant:
	#print("@@@ rSV : ", varName, " = ", value)
	#addLog(concat("@@@ rSV : ", varName, " = ", value))
	var oldVal = rawGetVar(varName)
	references[varName] = value
	return oldVal

func rawGetVar(varName: String, default = null) -> Variant:
	return references.get(varName, default)

func add(v1: int, v2: int) -> int: return v1 + v2
func addf(v1: float, v2: float) -> float: return v1 + v2

func sub(v1: int, v2: int) -> int: return v1 - v2
func subf(v1: float, v2: float) -> float: return v1 - v2

func mult(v1: int, v2: int) -> int: return v1 * v2
func multf(v1: float, v2: float) -> float: return v1 * v2

@warning_ignore("integer_division")
func div(v1: int, v2: int) -> int: return v1 / v2
func divf(v1: float, v2: float) -> float: return v1 / v2

func negate(v1: int) -> int: return -v1
func negatef(v1: float) -> float: return -v1

func mod(v1: int, v2: int) -> int: return v1 % v2
func pi() -> float: return PI
func concat(...args: Array) -> String: return "".join(args)

func equals(v1, v2) -> bool: return(v1 == v2)
func notEquals(v1, v2) -> bool: return(v1 != v2)
func greaterThan(v1, v2) -> bool: return(v1 > v2)
func lessThan(v1, v2) -> bool: return(v1 < v2)
func gte(v1, v2) -> bool: return(v1 >= v2)
func lte(v1, v2) -> bool: return(v1 <= v2)
func notBool(b: bool) -> bool: return !b

func andBool(b1: bool, b2: bool) -> bool: return b1 && b2
func andSafe(arr: Array) -> bool: 
	return await isNestedArg(arr[1]) if(await isNestedArg(arr[0]))else false
func andSet(...args: Array) -> bool:
	return args.all(func(element): return element if(element is bool)else false)

func orBool(b1: bool, b2: bool) -> bool: return b1 || b2
func orSafe(arr: Array) -> bool:
	return true if(await isNestedArg(arr[0]))else await isNestedArg(arr[1])
func orSet(...args: Array) -> bool:
	return args.any(func(element): return element if(element is bool)else false)

func union(arr1: Array, arr2: Array) -> Array:
	return joinArr(arr1, exclude(arr2, arr1))

func intersect(arr1: Array, arr2: Array) -> Array:
	return arr1.filter(func(element): return arr2.has(element))

func exclude(arr1: Array, arr2: Array) -> Array:
	return arr1.filter(func(element): return !arr2.has(element))

func nullDefault(val, default) -> Variant:
	return default if(val == null)else val

func safeDict(input: Array, returnIndex := 0) -> Dictionary:
	for d in input:
		if(d.size() == 1 && d.keys()[0] is String):
			d.set("_", null)
	if(abs(returnIndex) >= input.size()): return {}
	if(returnIndex < 0): return input[input.size() - 1 - returnIndex]
	return input[returnIndex]

func safeCallDict(input: Array, returnIndex := 0) -> Dictionary:
	for i in input.size():
		input[i] = await isNestedArg(input[i], false)
		input[i].set("_", null)
	if(abs(returnIndex) >= input.size()): return {}
	if(returnIndex < 0): return input[input.size() - 1 - returnIndex]
	return input[returnIndex]

func joinArr(arr1: Array, arr2: Array) -> Array:
	var arrSum := arr1.duplicate()
	arrSum.append_array(arr2)
	return arrSum

func passArr(...arr: Array) -> Array:
	return arr

func lambda(methodname: String, calls: Array, ...argnames: Array) -> Callable:
	return func(...args: Array): return await sequence(methodname, calls.duplicate_deep(), pairArrays(argnames, args))

func pairArrays(keys: Array, values: Array) -> Dictionary:
	var dict := {}
	for i in keys.size():
		dict.set(keys[i], null if(i >= values.size())else values[i])
	return dict

func getUnit(unit := "") -> String:
	return getSingleTarget(unit)

func getUnitData(unit := "") -> DataTree:
	unit = getSingleTarget(unit)
	var unitVar: Unit = unitList.get(unit)
	if(unitVar == null): return null
	return unitVar.dataSet

func getUnitDataElem(unit := "", path := "", default = null) -> Variant:
	var data := getUnitData(unit)
	if(data == null): return default
	return data.dget(path, default)

func setUnitDataElem(unit := "", path := "", value = null) -> Variant:
	var data := getUnitData(unit)
	if(data == null): return null
	return data.dset(path, value)

func getUnitProp(unit := "", prop := "") -> Variant:
	unit = getSingleTarget(unit)
	var unitVar: Unit = unitList.get(unit)
	if(unitVar == null): return null
	return unitVar.get(prop)

func setUnitProp(unit: String, prop: String, val: Variant):
	var unitVar: Unit = unitList.get(unit)
	if(unitVar == null): return null
	unitVar.set(prop, val)

func getSingleTarget(target := "") -> String:
	if(target.is_empty()): target = getAnyVar("Target", "")
	if(target == "@Target"): target = getAnyVar("Target", "")
	if(target == "@Self"): target = getAnyVar("Self", "")
	return target

func getSelf(target := "") -> String:
	if(target.is_empty()): target = getSingleTarget("@Self")
	return target

func toDataTree(dict := {}) -> DataTree:
	return DataTree.new(dict)

func consoleCommand(command: String, ...args: Array):
	args.push_front(command)
	EventBus.callv("emit_signal", args)

func dealDamage(amt, target := "", source = []) -> Array:
	target = getSingleTarget(target)
	if(target.is_empty()): return [-1, -1, -1, -1, ""]
	if(source is String): source = [source]
	return await dealCombinedDamage([int(amt), 0, source, await isDamage(amt), false], "", target)

func dealStagger(amt, target := "", source = []) -> Array:
	target = getSingleTarget(target)
	if(target.is_empty()): return [-1, -1, -1, -1, ""]
	if(source is String): source = [source]
	return await dealCombinedDamage([0, int(amt), source, false, await isDamage(amt)], "", target)

func dealMixed(hdmg, sdmg, target := "", source = []) -> Array:
	target = getSingleTarget(target)
	if(target.is_empty()): return [-1, -1, -1, -1, ""]
	if(source is String): source = [source]
	return await dealCombinedDamage([int(hdmg), int(sdmg), source, 
		await isDamage(hdmg), await isDamage(sdmg)], "", target)

func isDamage(amt) -> bool:
	return (int(amt) if (amt is int or amt is float) else await getComplexData(amt)) < 0

# dmgArr [dmgVal, stgVal, type, +/-, +/-]
func dealCombinedDamage(dmgArr: Array, caster := "", target := "") -> Array:
	var dataArr := [-1, -1, -1, -1, ""]
	caster = getSelf(caster)
	target = getSingleTarget(target)
	if(target.is_empty()): return dataArr
	if(!unitList.has(target)): return dataArr
	var unitdata := getUnitData(target)
	var damageTypes: Array = dmgArr[2]
	
	for type in ["Slash", "Blunt", "Pierce"]:
		if(damageTypes.has(type)): applyResistance(target, type, dmgArr)
	if(unitList.has(caster)): await readDieTag("ConfirmDamage", caster, {"dmgArr": dmgArr})
	await readDieTag("ValidateDamage", target, {"dmgArr": dmgArr})
	#printerr(dmgArr)
	
	var damage = await getDamage(dmgArr)
	var stagger = await getStagger(dmgArr)
	if(dmgArr.size() > 3): # Heal/Dmg Clamp
		damage = clampDamage(damage, dmgArr[3])
		stagger = clampDamage(stagger, dmgArr[4] if(dmgArr.size() > 4)else dmgArr[3])
		
	dataArr[0] = unitdata.safeGet("Attributes/CurrentHealth", -1)
	dataArr[1] = unitdata.safeGet("Attributes/CurrentStagger", -1)
	dataArr[2] = min(max(0, dataArr[0] - damage), unitdata.safeGet("Attributes/MaxHealth", -1))
	dataArr[3] = min(max(0, dataArr[1] - stagger), unitdata.safeGet("Attributes/MaxStagger", -1))
	dataArr[4] = dmgArr[2]
	unitdata.dset("Attributes/CurrentHealth", dataArr[2])
	unitdata.dset("Attributes/CurrentStagger", dataArr[3])
	consoleCommand("dmgDisplay", target, dataArr)
	
	if(dataArr[0] > 0 && dataArr[2] == 0): await statusInflict("Killed", 1, target)
	if(dataArr[1] > 0 && dataArr[3] == 0): await statusInflict("Staggered", 1, target)
	if(unitList.has(caster)): await readDieTag("DamageTaken", target, {"dmgArr": dmgArr})
	if(unitList.has(caster)): await readDieTag("DamageResponse", caster, {"dmgArr": dmgArr})
	await codeInjection("damageOccuredInjection", {"dmgArr": dataArr, "Target": target, "Caster": caster})
	return dataArr

func clampDamage(dmg, flag: bool):
	if(flag): return min(0, dmg)
	else: return max(0, dmg)

func getDmgArr(customArr := []) -> Array:
	return customArr if(customArr.size() == 5)else getAnyVar("dmgArr", customArr)

func getDmgArrComponent(index: int, customArr := []) -> Variant:
	return getDmgArr(customArr)[index]

func getDamage(customArr := []) -> int: return await getDmgArrGeneric(0, customArr)
func getStagger(customArr := []) -> int: return await getDmgArrGeneric(1, customArr)

func getDmgArrGeneric(index: int, customArr := []) -> int:
	var damage = getDmgArrComponent(index, customArr)
	if(damage is int): return damage
	return await getComplexData(damage, 0)
	
func setDamageModif(modif: String, source: String, value, customArr := []):
	setDmgArrModifGeneric(0, modif, source, value, customArr)
func setStaggerModif(modif: String, source: String, value, customArr := []):
	setDmgArrModifGeneric(1, modif, source, value, customArr)
	
func setDmgArrModifGeneric(index: int, modif: String, source: String, value, customArr := []):
	var dmgArr: Array = getDmgArr(customArr)
	var damage = dmgArr[index]
	if(damage is int): dmgArr[index] = {"Base": damage}
	setComplexData(dmgArr[index], modif, source, value)

func eraseDamageModif(modif: String, source: String, customArr := []):
	eraseDmgArrModifGeneric(0, modif, source, customArr)
func eraseStaggerModif(modif: String, source: String, customArr := []):
	eraseDmgArrModifGeneric(1, modif, source, customArr)

func eraseDmgArrModifGeneric(index: int, modif: String, source: String, customArr := []):
	var dmgArr: Array = getDmgArr(customArr)
	var damage = dmgArr[index]
	if(damage is int): return
	if(eraseComplexData(damage, modif, source)):
		dmgArr[index] = damage["Base"]




func changeLight(amt := 0, target := "@Self") -> Array:
	var dataArr := [-1, -1, -1]
	target = getSingleTarget(target)
	if(target.is_empty()): return dataArr
	var unitdata := getUnitData(target)
	if(unitdata == null || unitdata.isEmpty()): return dataArr
	dataArr[0] = unitdata.dget("Attributes/CurrentLight", "")
	dataArr[1] = unitdata.dget("Attributes/MaxLight", "")
	dataArr[2] = min(max(0, dataArr[0] + amt), dataArr[1])
	await codeInjection("changeLightInjection", {"dataArr": dataArr, "target": target})
	unitdata.dset("Attributes/CurrentLight", dataArr[2])
	consoleCommand("lightDisplay", target, dataArr)
	return dataArr

func changeEmotion(amt := 0, target := "@Self", display := true) -> Array:
	var dataArr := [-1, -1]
	target = getSingleTarget(target)
	if(target.is_empty()): return dataArr
	var unitdata := getUnitData(target)
	if(unitdata == null || unitdata.isEmpty()): return dataArr
	dataArr[0] = unitdata.safeGet("Attributes/EmotionPoints", -1)
	dataArr[1] = max(0, dataArr[0] + amt)
	await codeInjection("changeEmotionInjection", {"dataArr": dataArr, "target": target})
	unitdata.dset("Attributes/EmotionPoints", dataArr[1])
	if(display): consoleCommand("emotionDisplay", target, dataArr)
	return dataArr

func statusInflict(status: String, amt := 1, target := "", nextScene := false, caster := ""):
	await setStatus(status, getStatus(status, 0, target, nextScene) + amt, target, nextScene, true, caster)
	
func setStatus(status: String, amt := 1, target := "", nextScene := false, apply := true, caster := ""):
	if(status.is_empty()): return
	target = getSingleTarget(target)
	if(target.is_empty()): return
	var targetData := getUnitData(target)
	if(targetData == null): return
	caster = getSelf(caster)
	var oldVal = getStatus(status, 0, target, nextScene)
	var statusArr = [status, amt - oldVal, oldVal]
	if(nextScene == false && apply == true):
		if(unitList.has(caster)):
			await readDieTag("ConfirmStatus", caster,
				{"statusArr": statusArr, "Target": target})
			await readDieTag("ConfirmStatus-" + statusArr[0].replace("/", "_"), caster,
				{"statusArr": statusArr, "Target": target})
		await readDieTag("ValidateStatus", target, {"statusArr": statusArr, "Source": caster})
		await readDieTag("ValidateStatus-" + statusArr[0].replace("/", "_"), target, 
			{"statusArr": statusArr, "Source": caster})
		if(statusArr[0].is_empty()): return
		status = statusArr[0]
		amt = statusArr[1] + statusArr[2]
	
	var flatStatus := status.replace("/", "_")
	var statusPath := "Statuses/" + status
	var statusFlatPath := "Statuses/" + flatStatus
	var statConditionPath := statusPath + "/Conditions"
	if(fileTree.dget(statusPath) == null): return
	
	targetData.instantiate(statusFlatPath, {})
	var statusData = DataTree.new(targetData.dget(statusFlatPath, {}))
	var statusFile = DataTree.new(fileTree.dget(statusPath, {}))
	statusData.dset("File", statusPath)
	statusData.dset("Type", statusFile.dget("Type", "Status"))
	var stackName := "Stack" if(!nextScene) else "NextStack"
	statusData.dset(stackName, amt)
	
	statusData.instantiate("Conditions", [])
	var statusDataConditions := Array(statusData.safeGet("Conditions", TYPE_ARRAY))
	var targetConditions := DataTree.new(targetData.safeGet("Conditions", TYPE_DICTIONARY))
	for k in fileTree.safeGet(statConditionPath, TYPE_DICTIONARY).keys():
		if(!statusDataConditions.has(k)):
			statusDataConditions.append(k)
		targetConditions.instantiate(str(k), [])
		var targetConditionArr = targetConditions.safeGet(str(k), TYPE_ARRAY)
		if(!targetConditionArr.has(flatStatus)):
			targetConditionArr.append(flatStatus)
	
	await readUnitTag("StatusClamp", target, {}, [{"clampStatus": [statusData]}])
	if(apply):
		await readUnitTag("Applied", target, {"statusArr": statusArr, "Source": caster})
		await readUnitTag("Applied-" + flatStatus, target, {"statusArr": statusArr, "Source": caster})
		if(unitList.has(caster)):
			await readDieTag("Caused", caster, {"statusArr": statusArr, "Target": target})
			await readDieTag("Caused-" + flatStatus, caster, {"statusArr": statusArr, "Target": target})
	if(statusData.dget("Stack", 0) < statusFile.dget("MinStack", 1) && 
		statusData.dget("NextStack", 0) <= 0 &&
		(!statusData.dget("Presistent", false))):
		removeStatus(status, target)

func removeStatus(status: String, target := ""):
	target = getSingleTarget(target)
	if(target.is_empty()): return
	var targetData := getUnitData(target)
	if(targetData == null): return
	var flatStatus := status.replace("/", "_")
	await readUnitTag("Removed", target)
	await readUnitTag("Removed-" + flatStatus, target)
	var statusConditions: Array = targetData.safeGet("Statuses/" + 
		flatStatus + "/Conditions", TYPE_ARRAY)
	var unitConditions := DataTree.new(targetData.safeGet("Conditions", TYPE_DICTIONARY))
	for c in statusConditions:
		var conditionArr: Array = unitConditions.safeGet(c, TYPE_ARRAY)
		conditionArr.erase(status)
		if(conditionArr.is_empty()):
			unitConditions.erase(c)
	targetData.erase("Statuses/" + status.replace("/", "_"))

func getStatus(status: String, default := 0, target := "", nextScene := false) -> int:
	target = getSingleTarget(target)
	if(target.is_empty()): return default
	var targetData := getUnitData(target)
	if(targetData == null): return default
	var statusData = DataTree.new(targetData.dget("Statuses/" + status.replace("/", "_"), {}))
	var stackName := "Stack" if(!nextScene) else "NextStack"
	return statusData.dget(stackName, default)

func hasStatus(status: String, target := "", nextScene := false) -> bool:
	target = getSingleTarget(target)
	if(target.is_empty()): return false
	var targetData := getUnitData(target)
	if(targetData == null): return false
	var statusData = DataTree.new(targetData.dget("Statuses/" + status.replace("/", "_"), {}))
	var stackName := "Stack" if(!nextScene) else "NextStack"
	var amt = statusData.dget(stackName)
	if(amt == null): return false
	return (amt > statusData.dget("MinStack", 0))

func clampStatus(statusData: DataTree):
	var fileStatus = DataTree.new(fileTree.safeGet(statusData.dget("File", ""),
		TYPE_DICTIONARY).duplicate_deep())
	statusData.dset("Stack", clamp(
		statusData.dget("Stack", 0),
		await isNestedArg(fileStatus.dget("MinStack", 0)),
		await isNestedArg(fileStatus.dget("MaxStack", INF))
	))

func statusClearSelf(status := ""):
	if(status.is_empty()): status = str(getAnyVar("Status", ""))
	status = getUnitDataElem("@Self", "Statuses/" + status + "/File", "")
	status = status.trim_prefix("Statuses/")
	await setStatus(status, 0, "@Self", false, false)
	await readUnitTag("Removed-" + status, "@Self")

func statusNextStack():
	var statusName := str(getAnyVar("Status", ""))
	if(statusName.is_empty()): return
	var statusData := DataTree.new(getUnitData("@Self").dget("Statuses/" + getAnyVar("Status"), {}))
	if(statusData.has("NextStack")):
		await statusInflict(statusName, statusData.dget("NextStack", 0), getUnit("@Self"))
		statusData.erase("NextStack")





func changePower(amt: int, die := DataTree.new()):
	changeDieField("Base", add, 0, amt, die)

func changeDieField(field: String, method: Callable, default, value, die := DataTree.new()):
	if(die.isEmpty()): die = getAnyVar("DieData")
	die.dset(field, method.callv([die.dget(field, default), value]))

func roll(power: int, base := 0) -> int:
	if(power < 0): return base - randi_range(1, -power)
	if(power > 0): return randi_range(1, power) + base
	return base

func generateUniqueUID(prefix: String) -> String:
	var high := 0
	for u in unitList:
		var num = u.trim_prefix(prefix)
		if(num.is_valid_int() && int(num) > high): high = int(num)
	for u in unitReserve:
		var num = u.trim_prefix(prefix)
		if(num.is_valid_int() && int(num) > high): high = int(num)
	return prefix + str(high + 1)

func addUnit(code: String, data: Dictionary) -> Dictionary:
	var oldData := getUnitData(code)
	Unit.new(unitList, code, data)
	sequence("Initialize", getUnitData(code).safeGet("Initialize", TYPE_ARRAY), {"Self": code})
	return oldData.dataset if(oldData != null)else {}

func hideUnit(code: String) -> bool:
	if(unitReserve.has(code) || !unitList.has(code)): return false
	unitReserve.set(code, unitList.get(code))
	unitList.erase(code)
	return true

func showUnit(code: String) -> bool:
	if(unitList.has(code) || !unitReserve.has(code)): return false
	unitList.set(code, unitReserve.get(code))
	unitReserve.erase(code)
	return true

func remUnit(code: String) -> Dictionary:
	if(!unitList.has(code)): return {}
	sequence("Teardown", getUnitData(code).safeGet("Teardown", TYPE_ARRAY), {"Self": code})
	clearUnitSpeedDice(code)
	var oldData = getUnitData(code).dataset
	unitList.erase(code)
	return oldData

func prompt(query: String):
	EventBus.emit_signal("consoleInput", query)
	var x = EventBus.queryOutput
	return x

func queryYN(query: String) -> bool:
	while(true):
		var result = await prompt(query)
		match(result):
			"Y", "y", "1": return true
			"N", "n", "0": return false
		query = "[b][color=ff6464]ERROR : Invalid Selection[/color][/b]"
	return false

func queryUnit(query: String) -> String:
	while(true):
		var result = await prompt(query)
		if(unitList.has(result)): return result
		if(result == "skip"): return "*INVALID"
		query = "[b][color=ff6464]ERROR : Invalid Selection[/color][/b]"
	return ""

func queryInt(query: String, choices: Array, default := -1) -> int:
	var choicesCopy = choices.duplicate_deep()
	for i in choicesCopy.size():
		choicesCopy[i] = int(await isNestedArg(choicesCopy[i]))
	while(true):
		var result = await prompt(query)
		if(str(result).is_valid_int() && choicesCopy.has(int(result))): return int(result)
		if(result == "skip"): return default
		query = "[b][color=ff6464]ERROR : Invalid Selection[/color][/b]"
	return default

func queryQInt(query: String, choices: Array, default := -1, persistTitle := true) -> int:
	if(choices.size() <= 1):
		if(persistTitle): addLog(query)
		if(choices.is_empty()): return default
		return choices[0]
	return await queryInt(query, choices, default)

func codeInjection(method: String, argSet := {}):
	if(fileTree.has("Functions/" + method.trim_prefix("/") + ".json")): return await jFunc(method, [argSet])





func sceneStart():
	#print("< - - - SCENE - - - >")
	for u in unitList.keys().duplicate():
		await readUnitTag("SceneEnd", u)
	for u in unitList.keys().duplicate():
		await readUnitTag("SceneEndPost", u)
	scene += 1
	GameManager.newScene()
	GameManager.addPushConsole("[u][b][lb]Scene " + str(scene) + "][/b][/u]")
	for u in unitList.keys().duplicate():
		await readUnitTag("SceneStart", u)
	rollSpeed()
	regenLight()
	clearSaveDice()
	for u in unitList.keys().duplicate():
		await readUnitTag("SceneStartPost", u)
		await readUnitTag("StatusNextStack", u, {}, [{"statusNextStack": []}])
	consoleExecute("", "readCommand", "*dsp")
	nextTurnPrintout()

func clearSaveDice():
	for u in unitList:
		var unit = unitList[u]
		unit.savedDice.clear()

func regenLight():
	for u in unitList:
		var unitData := unitList[u].dataSet
		if(await isInactive(unitData)): continue
		var newLight = min(unitData.dget("Attributes/CurrentLight", 0) +
		unitData.dget("Attributes/LightRegen", 0),
		unitData.dget("Attributes/MaxLight", 0))
		unitData.dset("Attributes/CurrentLight", newLight)

func rollSpeed():
	diceList.clear()
	saveList.clear()
	usedList.clear()
	for u in unitList:
		var unitData = unitList[u].dataSet
		for i in int(await getAttribute(u, "SpeedDiceAmt")):
			var val = max(1, roll(
				await getAttribute(u, "SpeedDiceSize"),
				await getAttribute(u, "SpeedDiceBase"),
			))
			if(await isInactive(unitData)): usedList.set(u + "D" + str(i), val)
			else: diceList.set(u + "D" + str(i), val)

func nextTurnPrintout():
	if(diceList.is_empty() && saveList.is_empty()): 
		addLog(urlStr(boldStr(colorStr("No Speed Dice. Start next scene?", "ff6480")), "*s"))
	else: addLog(urlStr(boldStr(colorStr("Start next turn?", "64ffff")), "*nt") + 
		" " + urlStr(boldStr(colorStr("[Display List]", "50cccc")), "*dsp"))






func nextTurn(dice := "", isProactive := true) -> String:
	await newNextTurn(getUnitFromDice(getAnyNextSpeedDie()))
	nextTurnPrintout()
	return ""
	
	var isSavedDice := diceList.is_empty()
	var canDeploy := !isProactive
	if(dice.is_empty()): dice = getNextSpeedDie(!isSavedDice)
	if(dice.is_empty()): 
		if(isProactive): nextTurnPrintout()
		return "_"
	var unitName := getUnitFromDice(dice)
	if(!unitList.has(unitName)): return "_"
	var unitData := unitList[unitName].dataSet
	if(await isInactive(unitData)): 
		removeSpeedDice(dice)
		if(isProactive): nextTurnPrintout()
		return "_"
	var actionList := []
	if(!dice.contains("*")):
		actionList = Array(unitData.safeGet("Actions", TYPE_ARRAY)).duplicate_deep()
	var optionInts := [0]
	var defaultCount := 1
	if(isProactive):
		actionList.push_front(
			"*[b][color=ff6480]Void Speed Die[/color][/b]" if(isSavedDice)
			else "*[b][color=6480ff]Hold Speed Die[/color][/b]"
		)
		optionInts = [0]
	else:
		if(!unitList[unitName].savedDice.is_empty()):
			actionList.push_front("*[b][color=64ffff]Deploy Saved Dice[/color][/b]")
			optionInts.append(1)
		else: canDeploy = false
		actionList.push_front("*[b][color=ff6464]No Contest[/color][/b]")
	defaultCount = optionInts.size()
	for i in range(optionInts.size(),actionList.size()):
		if(isUsable(unitData, DataTree.new(fileTree.safeGet("Actions/" + actionList[i],
			TYPE_DICTIONARY)), actionList[i])): optionInts.append(i)
	var answer := 0
	if(actionList.size() > 1):
		addLog("[u]" + urlStr(getIDTag(unitName), "*dun " + unitName) + "[b]: Select Action:[/b][/u]")
		EventBus.emit_signal("skillListDisplay", unitName, actionList)
		answer = await queryInt("", optionInts, 0)
	
	if(answer == 0):
		if(isProactive):
			if(isSavedDice): removeSpeedDice(dice)
			else: saveSpeedDice(dice)
			nextTurnPrintout()
		return "_"
	
	if(canDeploy && answer == 1):
		var savediceList := Array(unitList[unitName].savedDice.duplicate())
		var savediceNums := range(savediceList.size())
		savediceList.push_front("*[b][color=64ff64]Deploy Dice[/color][/b]")
		var selectedInts := []
		answer = -1
		while(answer != 0 && savediceList.size() > 1):
			addLog("[u]" + getIDTag(unitName) + "[b]: Select Saved Dice:[/b][/u]")
			optionInts = range(savediceList.size())
			EventBus.emit_signal("savediceListDisplay", unitName, savediceList, optionInts)
			answer = await queryInt("", optionInts, 0)
			if(answer == 0): break
			selectedInts.append(savediceNums[answer - 1])
			savediceList.remove_at(answer)
			savediceNums.remove_at(answer - 1)
			if(savediceList.size() == 1): break
		return "SaveDice" + str(selectedInts)
	
	removeSpeedDice(dice)
	var actionChoice: String = actionList[answer]
	if(switches["skillUseDisp"]): EventBus.emit_signal("skillListDisplay", unitName, actionList, answer - defaultCount)
	var actionData := DataTree.new(fileTree.safeGet("Actions/" + actionChoice, TYPE_DICTIONARY))
	if(!isProactive): return actionChoice
	
	var targetList = unitList.keys().filter(func(x: String): return !x.contains("*"))
	var weight: int = actionData.dget("AttackWeight", 1)
	var skillTargets := {}
	for i in range(weight):
		addLog("[u]" + getIDTag(unitName) + "[b]: Select Target [color=ffff64](" +
			str(i + 1) + "/" + str(weight) + ")[/color]:[/b][/u]")
		EventBus.emit_signal("targetListDisplay", targetList)
		answer = await queryInt("", range(targetList.size()), 0)
		skillTargets.set(targetList[answer], "")
	var interceptCount := 0
	for u in unitList.keys():
		if(skillTargets.keys().has(u) || u == unitName): continue
		if(await isInactive(getUnitData(u))): continue
		var interceptArr := await interceptCheck(u, unitName, skillTargets.keys())
		if(interceptArr[0]):
			skillTargets.erase(interceptArr[1])
			skillTargets.set(u, "*")
			await readUnitTag("Protected", interceptArr[1], {
				"Self": interceptArr[1],
				"Target": unitName,
				"Interceptor": u
			})
			interceptCount += 1
		if(interceptCount >= weight): break
	for u in skillTargets:
		var targetDie := getNextUnitSpeedDie(u)
		if(targetDie.is_empty()): targetDie = getNextUnitSpeedDie(u, false)
		if(targetDie.is_empty()): targetDie = u + "D*"
		skillTargets[u] = skillTargets[u] + await nextTurn(targetDie, false)
	await executeAWSkill(unitName, skillTargets.keys(), actionChoice, skillTargets.values())
	if(isProactive): nextTurnPrintout()
	return ""

func interceptCheck(unit: String, proactive: String, reactives: Array) -> Array:
	var choiceDict := {"[b][color=ff6464]No Contest[/color][/b]": "No"}
	if(!(getNextUnitSpeedDie(unit, false).is_empty())):
		choiceDict.set("[b][color=64aaff]Use Held Die[/color][/b]", "HeldDie")
	await readUnitTag("InterceptCheck", unit, {
		"Self": unit,
		"Target": proactive,
		"choiceDict": choiceDict
	})
	if(choiceDict.size() <= 1): return [false, ""]
	addLog("[u]" + getIDTag(unit) + "[b]: Select Intercept Strategy:[/b][/u]")
	var optionInts := range(choiceDict.size())
	for o in optionInts:
		var strIndex := str(o)
		strIndex = urlStr(strIndex, strIndex)
		var text := ""
		text += "[b][color=cceeff] " + strIndex + " | [/color][/b]"
		text += choiceDict.keys()[o]
		addLog(text)
	var answer = choiceDict.values()[await queryInt("", optionInts, 0)]
	if(answer == "No"): return [false, "No"]
	
	var interceptUnit := ""
	if(reactives.size() == 1): interceptUnit = reactives[0]
	else:
		addLog("[u][b]Intercept For Whom?:[/b][/u]")
		EventBus.emit_signal("targetListDisplay", reactives)
		interceptUnit = reactives[await queryInt("", range(reactives.size()), 0)]
	
	var answerArr := [answer, choiceDict.values(), interceptUnit, reactives]
	await readUnitTag("ConfirmIntercept", unit, {
		"Self": unit,
		"Target": proactive,
		"answerArr": answerArr
	})
	await readUnitTag("ValidateIntercept", proactive, {
		"Self": proactive,
		"Target": unit,
		"answerArr": answerArr
	})
	return [answerArr[0] != "No", answerArr[2]]








func newNextTurn(unit := "", targetID := "") -> Variant:
	var isSavedDice := diceList.is_empty()
	var die := getAnyNextSpeedDie()
	if(unit.is_empty()): unit = getUnitFromDice(die)
	else: die = getAnyNextUnitSpeedDie(unit)
	if(unit.is_empty()): return "_"
	if(!unitList.has(unit)): return "_"
	if(await isInactive(unitList[unit].dataSet)): 
		removeSpeedDice(die)
		return "_"
	# Autochecks & Voids
	var side := getSide(unit)
	var targetDict: Dictionary[String, int] = {}
	if(!targetID.is_empty()): # TargetID exists, is a defer call
		targetDict.set(unit, -1)
		await runIntercepts(targetID, targetDict)
		unit = targetDict.keys()[0]
		die = getAnyNextUnitSpeedDie(unit)
		targetDict = {targetID: -1}
	else: # Target dosn't exist, make a selection
		if(await selectTarget(unit, targetDict, isSavedDice) == 0):
			if(isSavedDice): removeSpeedDice(die)
			else: saveSpeedDice(die)
			return unit # No Target , Hold/Void case
	var actID := await skillSelect(unit, true, isSavedDice, side == "A")
	if(side == "A" && actID == -1): # If Player is defering
		if(await newNextTurn(targetDict.keys()[0], unit) is int): return unit
		# Enemy is returning int actID, which means resolved, 
		# or String which means unopposed no contest
		actID = await skillSelect(unit, true, isSavedDice)
		# Cannot Defer, must act
	if(actID < 0): 
		if(isSavedDice): removeSpeedDice(die)
		else: saveSpeedDice(die)
		return unit # Hold/Void Speed Die
	#addLog("mainunit consume + " + die)
	removeSpeedDice(die)
	var atkWeight: int = getAction(actID, "data/AttackWeight", 1)
	for i in range(atkWeight - 1):
		selectTarget(unit, targetDict, i + 2, atkWeight)
	await runIntercepts(unit, targetDict, atkWeight)
	for u in targetDict:
		targetDict[u] = await skillSelect(u, false)
	await executeSkillsByID(unit, targetDict.keys(), actID, targetDict.values())
	return actID



func selectTarget(unit: String, targetDict: Dictionary[String, int], selNum := 0, selMax := 0) -> int:
	var targetList = []
	var atkweightAppend := ""
	if(selNum * selMax == 0): # First Target
		targetList.append("*v" if(selNum)else "*h")
	else: # Attackweight Case
		atkweightAppend = "[color=ffff64](" + str(selNum) + "/" + str(selMax) + ")[/color]"
	targetList.append_array(
		unitList.keys().filter(func(x: String): return !(x.contains("*") || targetDict.has(x))))
	if(targetList.is_empty()): return 0
	addLog("[u]" + getIDTag(unit) + "[b]: Select Target " + atkweightAppend + ":[/b][/u]")
	EventBus.emit_signal("targetListDisplay", targetList)
	var answer = await queryInt("", range(targetList.size()), 0)
	targetDict.set(targetList[answer], -1)
	return answer

func runIntercepts(unit: String, targetDict: Dictionary[String, int], weight := 1):
	var interceptCount := 0
	for u in unitList.keys():
		if(targetDict.keys().has(u) || u == unit): continue
		if(await isInactive(getUnitData(u))): continue
		var interceptArr := await interceptCheck(u, unit, targetDict.keys())
		if(interceptArr[0]):
			targetDict.erase(interceptArr[1])
			targetDict.set(u, -1)
			await readUnitTag("Protected", interceptArr[1], {
				"Self": interceptArr[1],
				"Target": unit,
				"Interceptor": u
			})
			interceptCount += 1
		if(interceptCount >= weight): break

func skillSelect(unit: String, isProactive: bool, isSavedDice := false, isPlayer := false) -> int:
	var actionList := []
	var unitData := getUnitData(unit)
	var optionInts := [0]
	var altOption := false
	if(isProactive):
		actionList.append(
			"*[b][color=ff6480]Void Speed Die[/color][/b]" if(isSavedDice)
			else "*[b][color=6480ff]Hold Speed Die[/color][/b]"
		)
		if(isPlayer):
			optionInts.append(1)
			altOption = true
			actionList.append("*[b][color=64ccff]Defer to Enemy[/color][/b]")
	else:
		actionList.append("*[b][color=ff6464]No Contest[/color][/b]")
		if(!unitList[unit].savedDice.is_empty()):
			optionInts.append(1)
			altOption = true
			actionList.append("*[b][color=64ffff]Deploy Saved Dice[/color][/b]")
	var defaultCount = optionInts.size()
	actionList.append_array(Array(unitData.safeGet("Actions", TYPE_ARRAY)).duplicate_deep())
	for i in range(optionInts.size(),actionList.size()):
		if(isUsable(unitData, DataTree.new(fileTree.safeGet("Actions/" + actionList[i],
			TYPE_DICTIONARY)), actionList[i])): optionInts.append(i)
	var answer := 0
	if(actionList.size() > 1):
		addLog("[u]" + urlStr(getIDTag(unit), "*dun " + unit) + "[b]: Select Action:[/b][/u]")
		EventBus.emit_signal("skillListDisplay", unit, actionList)
		answer = await queryInt("", optionInts, 0)
	if(answer == 0): return -2 # Hold / Void / No Contest
	if(answer == 1 && altOption):
		if(isProactive): return -1 # Defer
		else: return await instantiateAction(unit, await savedDieQueue(unit), isProactive) # Deploy
	#addLog("skillselect consume " + getAnyNextUnitSpeedDie(unit))
	if(getUnitProp(unit, "speedDie")[0] == ""): removeSpeedDice(getAnyNextUnitSpeedDie(unit))
	# TODO: Will Allow selection later
	if(switches["skillUseDisp"]): EventBus.emit_signal("skillListDisplay", unit, actionList, answer - defaultCount)
	return await instantiateAction(unit, actionList[answer], isProactive) # Regular


func savedDieQueue(unit: String):
	var savediceList := Array(unitList[unit].savedDice.duplicate())
	var savediceNums := range(savediceList.size())
	savediceList.push_front("*[b][color=64ff64]Deploy Dice[/color][/b]")
	var selectedInts := []
	var optionInts := []
	var answer = -1
	while(answer != 0 && savediceList.size() > 1):
		addLog("[u]" + getIDTag(unit) + "[b]: Select Saved Dice:[/b][/u]")
		optionInts = range(savediceList.size())
		EventBus.emit_signal("savediceListDisplay", unit, savediceList, optionInts)
		answer = await queryInt("", optionInts, 0)
		if(answer == 0): break
		selectedInts.append(savediceNums[answer - 1])
		savediceList.remove_at(answer)
		savediceNums.remove_at(answer - 1)
		if(savediceList.size() == 1): break
	return "SaveDice" + str(selectedInts)






func getNextUnitSpeedDie(unit: String, searchActiveOrSaved := true) -> String:
	unit = getSingleTarget(unit)
	if(!unitList.has(unit)): return ""
	
	var dict := diceList if(searchActiveOrSaved) else saveList
	var unitKeys := dict.keys().filter(func(key: String): return key.begins_with(unit))
	var unitDict := {}
	for k in unitKeys: unitDict.set(k, dict[k])
	var val = highestInDict(unitDict)
	return(val if(val != null) else "")

func getAnyNextUnitSpeedDie(unit: String) -> String:
	var die := getNextUnitSpeedDie(unit)
	return getNextUnitSpeedDie(unit, false) if(die.is_empty())else die

func getNextSpeedDie(searchActiveOrSaved := true) -> String:
	var dict = diceList if(searchActiveOrSaved) else saveList
	var val = highestInDict(dict)
	return(val if(val != null) else "")

func getAnyNextSpeedDie() -> String:
	var die := getNextSpeedDie()
	return getNextSpeedDie(false) if(die.is_empty())else die

func highestInDict(dict: Dictionary) -> Variant:
	var highVal := 0
	var highKey
	for k in dict:
		var val = dict[k]
		if(val > highVal):
			highVal = val
			highKey = k
	return highKey

func clearUnitSpeedDice(unit: String):
	if(!unitList.has(unit)): return
	for d in diceList.keys().duplicate(): if(getUnitFromDice(d) == unit): diceList.erase(d)
	for d in saveList.keys().duplicate(): if(getUnitFromDice(d) == unit): saveList.erase(d)
	for d in usedList.keys().duplicate(): if(getUnitFromDice(d) == unit): usedList.erase(d)

func remAllUnitSpeedDice(unit: String):
	if(!unitList.has(unit)): return
	for d in diceList.keys().duplicate(): if(getUnitFromDice(d) == unit): removeSpeedDice(d)
	for d in saveList.keys().duplicate(): if(getUnitFromDice(d) == unit): removeSpeedDice(d)

# Removes next die if unspecified
func removeSpeedDice(die := "") -> int:
	GameManager.recordSpeedDie()
	if(die.is_empty()): die = getNextSpeedDie(!diceList.is_empty())
	if(die.is_empty()): return -1 # No Dice to Remove
	var isHeld := saveList.has(die)
	if(!(diceList.has(die) || isHeld)): return 0
	if(isHeld):
		usedList.set(die, saveList[die])
		saveList.erase(die)
	else:
		usedList.set(die, diceList[die])
		diceList.erase(die)
	var unitName := getUnitFromDice(die)
	await readUnitTag("RemDie", unitName, {"SpeedDie": die, "wasHeld": isHeld})
	unitList[unitName].speedDie = [die, isHeld]
	return 2 if(isHeld)else 1 # Die not Found

# Saves next die if unspecified
func saveSpeedDice(die := "") -> int:
	if(die.is_empty()): die = getNextSpeedDie(!diceList.is_empty())
	if(die.is_empty()): return -1 # No Dice to Save
	if(saveList.has(die)): return 1 # Die already saved
	if(!diceList.has(die)): return 0 # Die not Found
	await readUnitTag("HoldDie", getUnitFromDice(die), {"SpeedDie": die})
	saveList.set(die, diceList[die])
	diceList.erase(die)
	return 2 # Saved

func sortSpeedDice(dice: Dictionary) -> Array:
	var diceCopy := dice.duplicate(true)
	var sorted = []
	while(diceCopy.size() > 0):
		var key = highestInDict(diceCopy)
		sorted.push_back(key)
		diceCopy.erase(key)
	return sorted

func getDieSpeed(dice: String) -> int:
	if(dice.is_empty()): return 0
	if(diceList.has(dice)): return diceList[dice]
	if(saveList.has(dice)): return saveList[dice]
	if(usedList.has(dice)): return usedList[dice]
	return 0

func getUnitFromDice(dice: String) -> String:
	return dice.rsplit("D", true, 1)[0]

func isInactive(unitData: DataTree) -> bool:
	return await unitData.getComplexSeqn("Attributes/Inactive", "orBool", false)

func isUsable(unitData: DataTree, actionData: DataTree, actionName: String) -> bool:
	if(unitData.dget("Attributes/CurrentLight", 0) < actionData.dget("Cost", 0)):
		return false
	if(unitData.dget("Attributes/EmotionPoints", 0) < actionData.dget("Emotion", 0)):
		return false
	if(actionData.has("Limit") && getSkillUses(unitData, actionName) >= actionData.dget("Limit", 0)):
		return false
	return true

func getSkillUses(unitData: DataTree, actionName: String):
	return unitData.dget("Vars/ActionUses/" + actionName, 0)

func isTargettable(_unitData: DataTree, _targetData: DataTree) -> bool:
	return true

func actionSaveDie(unit: String, die: DataTree, dieArr: Array):
	if(die.dget("RecycleCount", 0) > 0): 
		dieArr.pop_front()
		return
	unitList[unit].savedDice.push_back(dieArr.pop_front())

func instantiateAction(unit: String, action: String, isProactive: bool) -> int:
	var aid := await createAction(unit, action)
	changeLight(-getAction(aid, "data/Cost", 0) , unit)
	if(getAction(aid, "data/Emotion") != null): changeEmotion(-getAction(aid, "data/Emotion", 0), unit)
	setUnitProp(unit, "action", aid)
	await readActionTag("InitEminence", unit)
	if(isProactive): await readActionTag("InitProactive", unit)
	else: await readActionTag("InitReactive", unit)
	if(getAction(aid, "data/isExhaust", false)):
		await readActionTag("InitExhaust", unit)
	moveCounterDice(aid)
	await readActionTag("InitUse", unit)
	return aid





func executeAWSkill(u1: String, u2: Array, a1: String, a2: Array) -> void:
	#print("Execute AW Skill Call : ")
	#print(u1 , " v . ", u2)
	#print(a1 , " v . ", a2)
	if(!unitList.has(u1)): return
	if(u2.size() != a2.size() || u2.size() == 0): return
	for u in u2: if(!unitList.has(u)): return
	var u1id := await instantiateAction(u1, a1, true)
	var u2id: Array[int] = []
	for i in u2.size(): u2id.append(await instantiateAction(u2[i], a2[i], false))
	await executeSkillsByID(u1, u2, u1id, u2id)
	
func executeSkillsByID(u1: String, u2: Array, u1id: int, u2id: Array[int]):
	if(!unitList.has(u1)): return
	if(u2.size() != u2id.size() || u2.size() == 0): return
	for u in u2: if(!unitList.has(u)): return
	var u1dice := Array(getAction(u1id, "diceArr", []))
	var u2dice := []
	for id in u2id: u2dice.append(Array(getAction(id, "diceArr", [])))
	var u2oldHealth := []
	var u2oldStagger := []
	var u2oldEmotion := []
	var a2Finished := []
	for u in u2:
		u2oldHealth.append(getUnitData(u).safeGet("Attributes/CurrentHealth", -1))
		u2oldStagger.append(getUnitData(u).safeGet("Attributes/CurrentStagger", -1))
		u2oldEmotion.append(getUnitData(u).safeGet("Attributes/EmotionPoints", -1))
		a2Finished.append(false)
	var clashData := {
		"u1oldHealth": getUnitData(u1).safeGet("Attributes/CurrentHealth", -1),
		"u1oldStagger": getUnitData(u1).safeGet("Attributes/CurrentStagger", -1),
		"u1oldEmotion": getUnitData(u1).safeGet("Attributes/EmotionPoints", -1),
		"u2oldHealth": u2oldHealth,
		"u2oldStagger": u2oldStagger,
		"u2oldEmotion": u2oldEmotion,
		"a1Finished?": false,
		"a2Finished?": a2Finished
	}
	setUnitProp(u1, "target", u2[0])
	setUnitProp(u1, "action", u1id)
	for i in u2.size():
		if(u2[i] == u1): continue
		setUnitProp(u2[i], "target", u1)
		setUnitProp(u2[i], "action", u2id[i])
	await readActionTag("Eminence", u1)
	await readActionTag("Proactive", u1)
	await readActionTag("OnUse", u1, {"targetArr": u2, "_": null})
	if(getAction(u1id, "data/isExhaust", false)):
		await readActionTag("Exhaust", u1)
	moveCounterDice(u1id)
	for i in u2.size():
		if(u2[i] == u1): continue
		await readActionTag("Eminence", u2[i])
		await readActionTag("Reactive", u2[i])
		await readActionTag("OnUse", u2[i])
		if(getAction(u2id[i], "data/isExhaust", false)):
			await readActionTag("Exhaust", u2[i])
		moveCounterDice(u2id[i])
		
	while(!(u1dice.is_empty() && u2dice.all(isEmpty))):
		if(u1dice.is_empty()): await afterSkillAWProactive(u1, u2, clashData)
		var u1Recycle = true
		var u1Store = !u1dice.is_empty()
		var u1EmoState = true
		var d1 := DataTree.new({} if(u1dice.is_empty()) else
			getDiceData(u1dice.front(), u1id).duplicate_deep())
		if(u2dice.all(func(u): return u.is_empty()) && canStore(d1)):
			actionSaveDie(u1, d1, u1dice)
			continue
		setUnitProp(u1, "dieData", d1)
		if(!d1.isEmpty()): await readDieTag("BeforeDie", u1)
		for i in u2.size():
			setUnitProp(u1, "target", u2[i])
			if(u2dice[i].is_empty()): await afterSkill(u1, u2[i], clashData, false)
			var d2 := DataTree.new({} if(u2dice[i].is_empty()) else
				getDiceData(u2dice[i].front(), u2id[i]).duplicate_deep())
			if(d1.isEmpty() && canStore(d2)):
				actionSaveDie(u2[i], d2, u2dice[i])
				continue
			setUnitProp(u1, "dieData", d1)
			setUnitProp(u2[i], "dieData", d2)
			if(!d2.isEmpty()): await readDieTag("BeforeDie", u2[i])
			var result := await executeClash(
				u1, u2[i], d1, d2)
			if(result.is_empty()):
				if(!u2dice[i].is_empty()):
					actionSaveDie(u2[i], d2, u2dice[i])
				continue
			else:
				u1Store = false
			@warning_ignore("integer_division")
			if(result[0] != 0 && u1EmoState):
				changeEmotion(1, u1, false)
				u1EmoState = false
			if(result[1] != 0): changeEmotion(1, u2[i], false)
			if(result[2] == 0): u1Recycle = false
			if(result[3] == 0): u2dice[i].pop_front()
			elif(!u2dice[i].is_empty()):
				DataTree.new(getDiceData(u2dice[i].front(), u2id[i])).dset(
					"RecycleCount", d2.dget("RecycleCount", 0) + 1)
			if(u1dice.is_empty()): d1 = DataTree.new({})
		if(u1Store): 
			actionSaveDie(u1, d1, u1dice)
		elif(u1Recycle && !u1dice.is_empty()):
			DataTree.new(getDiceData(u1dice.front(), u1id)).dset(
				"RecycleCount", d1.dget("RecycleCount", 0) + 1)
		else: u1dice.pop_front()

	await afterSkillAW(u1, u2, clashData)
	var u1Emotion = getUnitData(u1).safeGet("Attributes/EmotionPoints", -1)
	consoleCommand("emotionDisplay", u1, [clashData["u1oldEmotion"], u1Emotion])
	for i in u2.size():
		var u2iEmotion = getUnitData(u2[i]).safeGet("Attributes/EmotionPoints", -1)
		consoleCommand("emotionDisplay", u2[i], [clashData["u2oldEmotion"][i], u2iEmotion])
	setUnitProp(u1, "target", "")
	setUnitProp(u1, "action", -1)
	if(u1id != -1): clearScope(getAction(u1id, "path", ""))
	unitList[u1].speedDie = ["", false]
	for i in u2.size():
		setUnitProp(u2[i], "target", "")
		setUnitProp(u2[i], "action", -1)
		if(u2id[i] != -1): clearScope(getAction(u2id[i], "path", ""))
		unitList[u2[i]].speedDie = ["", false]

func isEmpty(arr: Array):
	return arr.is_empty()

func afterSkillAWProactive(u1: String, u2: Array, data: Dictionary):
	if(data["a1Finished?"]): return
	for i in u2.size():
		var u2Health = getUnitData(u2[i]).safeGet("Attributes/CurrentHealth", -1)
		if(u2Health == 0 && data["u2oldHealth"][i] > 0):
			setUnitProp(u1, "target", u2[i])
			await readActionTag("OnKill", u1)
	for i in u2.size():
		var u2Stagger = getUnitData(u2[i]).safeGet("Attributes/CurrentStagger", -1)
		if(u2Stagger == 0 && data["u2oldStagger"][i] > 0):
			setUnitProp(u1, "target", u2[i])
			await readActionTag("OnStagger", u1)
	setUnitProp(u1, "target", u2[0])
	await readActionTag("AfterUse", u1)
	for d in getAction(getUnitProp(u1, "action"), "data/Autosave", []):
		unitList[u1].savedDice.push_back(d)
	data["a1Finished?"] = true

func afterSkillAW(u1: String, u2: Array, data: Dictionary):
	var subdata := data.duplicate_deep()
	await afterSkillAWProactive(u1, u2, data)
	for i in u2.size():
		subdata["u2oldHealth"] = data["u2oldHealth"][i]
		subdata["u2oldStagger"] = data["u2oldStagger"][i]
		subdata["a2Finished?"] = data["a2Finished?"][i]
		await afterSkill(u1, u2[i], subdata, false)
		data["a1Finished?"] = subdata["a1Finished?"]
		data["a2Finished?"][i] = subdata["a2Finished?"]

func executeSkills(u1: String, u2: String, a1: String, a2: String) -> void:
	executeAWSkill(u1, [u2], a1, [a2])

func afterSkill(u1: String, u2: String, data: Dictionary, isU1: bool):
	if(isU1):
		if(data["a1Finished?"]): return
		var u2Health = getUnitData(u2).safeGet("Attributes/CurrentHealth", -1)
		if(u2Health == 0 && data["u2oldHealth"] > 0): await readActionTag("OnKill", u1)
		var u2Stagger = getUnitData(u2).safeGet("Attributes/CurrentStagger", -1)
		if(u2Stagger == 0 && data["u2oldStagger"] > 0): await readActionTag("OnStagger", u1)
		await readActionTag("AfterUse", u1)
		for d in getAction(getUnitProp(u1, "action"), "data/Autosave", []):
			unitList[u1].savedDice.push_back(d)
		data["a1Finished?"] = true
	else:
		if(data["a2Finished?"]): return
		var u1Health = getUnitData(u1).safeGet("Attributes/CurrentHealth", -1)
		if(u1Health == 0 && data["u1oldHealth"] > 0): await readActionTag("OnKill", u2)
		var u1Stagger = getUnitData(u1).safeGet("Attributes/CurrentStagger", -1)
		if(u1Stagger == 0 && data["u1oldStagger"] > 0): await readActionTag("OnStagger", u2)
		await readActionTag("AfterUse", u2)
		for d in getAction(getUnitProp(u2, "action"), "data/Autosave", []):
			unitList[u2].savedDice.push_back(d)
		data["a2Finished?"] = true

func createAction(unit: String, action: String) -> int:
	var isIntercept = action.begins_with("*")
	if(isIntercept): action = action.substr(1)
	var diceArr = createDiceArr(unit, action)
	#if(diceArr.is_empty()): return -1
	actionID += 1
	var actionTree = DataTree.new()
	var path = "*Action" + str(actionID)
	setVar(path, actionTree)
	actionTree.dset("path", path)
	actionTree.dset("id", actionID)
	actionTree.dset("unit", unit)
	actionTree.dset("name", action)
	actionTree.dset("diceArr", diceArr)
	var data := DataTree.new(fileTree.safeGet("Actions/" + action, TYPE_DICTIONARY))
	setUnitDataElem(unit, "Vars/ActionUses/" + action, getUnitDataElem(unit, "Vars/ActionUses/" + action, 0) + 1)
	data.dset("Uses", data.dget("Uses", 0) + 1)
	var dataCopy = Dictionary(data.dataset).duplicate_deep()
	actionTree.dset("data", dataCopy)
	dataCopy.set("isExhaust", getUnitDataElem(unit, "Vars/ActionUses/" + action, 0) >= getAction(actionID, "data/Limit", 0)
		&& getAction(actionID, "data/Limit", 0) > 0)
	if(isIntercept):
		dataCopy.set("Intercept", true)
		await readActionTag("OnIntercept", unit)
	return actionID

func getAction(id: int, path := "", default = null) -> Variant:
	if(id < 0): id = getAnyVar("Action", -1)
	var data = getVar("*Action" + str(id))
	if(!(data is DataTree)): return default
	if(path.is_empty()): return data
	return data.dget(path, default)

func createDiceArr(unit: String, action: String) -> Array[String]:
	if(!unitList.has(unit)): return []
	if(action.is_empty()): return []
	var arr: Array[String]
	var saveCheck = action.replace("[lb]","[").split("SaveDice")
	var saveIndexes = null if(saveCheck.size() != 2) else JSON.parse_string(saveCheck[1])
	if(saveIndexes is Array):
		var unitSavedArr = unitList[unit].savedDice
		for i in saveIndexes:
			if(!(i is float)): continue
			var index = int(i)
			if(index >= unitSavedArr.size()): continue
			arr.append(unitSavedArr[index])
			unitSavedArr[index] = ""
		cleanSaveDice(unit)
	else:
		var actionData = fileTree.safeGet("Actions/" + action + "/Dice", TYPE_ARRAY)
		for i in Array(actionData).size():
			arr.append(action + "/" + str(i))
	return arr

func moveCounterDice(aid: int):
	if(aid < 0): return
	var aName = getAction(aid, "name", "")
	if(isSaveDiceArr(aName)): return
	var data := DataTree.new(getAction(aid, "data"))
	var fileDiceArr: Array = data.safeGet("Dice", TYPE_ARRAY)
	var refDiceArr: Array = getAction(aid, "diceArr")
	var index := fileDiceArr.size()
	while(index > 0):
		index -= 1
		if(getDieType(DataTree.new(fileDiceArr[index])).contains("Counter")):
			data.instantiate("Autosave", [])
			fileDiceArr.pop_at(index)
			refDiceArr.pop_at(index)
			Array(data.safeGet("Autosave", TYPE_ARRAY)).append(aName + "/" + str(index))

func isSaveDiceArr(action: String) -> bool:
	var nameArr = action.replace("[lb]","[").split("SaveDice")
	return nameArr.size() == 2 && JSON.parse_string(nameArr[1]) is Array

func executeClash(u1: String, u2: String, d1: DataTree, d2: DataTree) -> Array:
	var d1Data := d1.copy()
	var d2Data := d2.copy()
	setUnitProp(u1, "dieData", d1Data)
	setUnitProp(u2, "dieData", d2Data)
	var d1Roll := [0, 0, 0, false, false]
	var d2Roll := d1Roll.duplicate_deep()
	if(!d1Data.isEmpty()):
		await readDieTag("Check", u1)
		await readDieTag("OnDieUse", u1)
		d1Roll = await rollDieEmbed(u1, d1Data)
	if(!d2Data.isEmpty()):
		await readDieTag("Check", u2)
		await readDieTag("OnDieUse", u2)
		d2Roll = await rollDieEmbed(u2, d2Data)
	await codeInjection("executeClashPrePrintInjection", {"u1": u1, "u2": u2})
	EventBus.emit_signal("clashConsole", getDieType(d1Data), d1Roll[0], getDieType(d2Data), d2Roll[0])

	if(d1Roll[0] * d2Roll[0] != 0): # Not Unopposed
		await readDieTag("Clash", u1)
		await readDieTag("Clash", u2)
	var clashResults = clashEval(d1Data, d2Data)
	var d1Result: int = clashResults[0]
	var d2Result: int = clashResults[1]
	
	if(d1Roll[0] - d2Roll[0] == 0): # Tie or double Unopposed
		if(dmgType(d1Data) == "Evade" && isOffense(d2Data)):
			await readDieTag("Evade", u1)
		if(dmgType(d2Data) == "Evade" && isOffense(d1Data)):
			await readDieTag("Evade", u2)
		return [d1Result, d2Result, 0, 0]
	
	var prioritySwitch := bool((d1Result <= d2Result) && d1Roll[0] != 0)
	var atkUnit := u1 if(prioritySwitch) else u2
	var defUnit := u2 if(prioritySwitch) else u1
	var atkRoll := d1Roll if(prioritySwitch) else d2Roll
	var defRoll := d2Roll if(prioritySwitch) else d1Roll
	var atkDice := d1Data if(prioritySwitch) else d2Data
	var defDice := d2Data if(prioritySwitch) else d1Data
	var atkType := dmgType(atkDice)
	
	if((d1Result if(prioritySwitch) else d2Result) == CLASH_WIN):
		if(!(atkType == "Evade" && isOffense(defDice))):
			await readDieTag("ClashWin", atkUnit)
		await readDieTag("ClashLose", defUnit)
	
	if(canStore(atkDice) && defRoll[0] == 0): return [] # Unopposed Defense/Counter Recycle
	if(isOffense(atkDice)): # Offense win
		var dmg := int(atkRoll[0])
		if(dmgType(defDice) == "Block"): # Offense beats Block
			dmg -= defRoll[0]
		var stg := dmg
		if(dmgType(defDice) == "Evade"): # Offense beats Evade
			stg -= defRoll[0]
		var dmgArr := [dmg, stg, [atkType], dmg < 0, dmg < 0]
		await dealCombinedDamage(dmgArr, atkUnit, defUnit)
		await readDieTag("Hit", atkUnit)
		if(atkRoll[3]):
			await readDieTag("Crit", atkUnit)
		await readUnitTag("HitReceived", defUnit, {"isCrit": atkRoll[3]})

	elif(atkType == "Block"): # Block win
		var dmg := int(atkRoll[0] - defRoll[0])
		var dmgArr := [0, dmg, [atkType], dmg < 0, dmg < 0]
		await dealCombinedDamage(dmgArr, atkUnit, defUnit)
	
	else:
		if(isOffense(defDice)): # Evade evades Offense
			await readDieTag("Evade", atkUnit)
		else: # Evade beats Evade/Block
			var dmgArr := [0, -atkRoll[0], [atkType], true, true]
			await dealCombinedDamage(dmgArr, atkUnit, atkUnit)
	
	if(!d1Data.isEmpty()):
		await readUnitTag("UsedDie", u1)
		if(isOffense(d1Data)): await readUnitTag("UsedOffense", u1)
		else: await readUnitTag("UsedDefense", u1)
	if(!d2Data.isEmpty()):
		await readUnitTag("UsedDie", u2)
		if(isOffense(d2Data)): await readUnitTag("UsedOffense", u2)
		else: await readUnitTag("UsedDefense", u2)
	
	d1Data.dset("Recycle", recycleDieCheck(d1Data, d2Data, d1Result))
	d2Data.dset("Recycle", recycleDieCheck(d2Data, d1Data, d2Result))
	return [d1Result, d2Result, d1Data.dget("Recycle", 0), d2Data.dget("Recycle", 0)]








func readUnitTag(tag: String, unit: String, metadata := {}, defaultSeq := [], propDown := false):
	#print("\n\nUNT TAG = ", tag, " @ ", getUnit(unit), " (", unit, ")")
	var unitData = getUnitData(unit)
	if(unitData == null): return
	metadata.merge(composeConditionMetaData(getUnit(unit)))
	if(unit != "**"): readUnitTag(tag + "-Unit", "**", metadata, [])
	var conditionStatuses: Array = unitData.safeGet("Conditions/" + tag, TYPE_ARRAY)
	#print("TAG = ", tag, " -> ", conditionStatuses)
	if(!defaultSeq.is_empty()):
		conditionStatuses = unitData.safeGet("Statuses", TYPE_DICTIONARY).keys()
	#print("TAG = ", tag, " -> ", conditionStatuses)
	conditionStatuses = conditionStatuses.duplicate_deep()
	for status in conditionStatuses:
		var path = unitData.safeGet("Statuses/" + status + "/File", TYPE_STRING)
		var cond := DataTree.new(fileTree.safeGet(path + "/Conditions", TYPE_DICTIONARY))
		metadata.merge({"Status": status}, true)
		await executeCondition(tag, cond, metadata, defaultSeq)
		if(!unitList.has(unit)): return
	if(propDown):
		readActionTag(tag, unit, metadata, defaultSeq, false)
		readDieTag(tag, unit, metadata, defaultSeq, false)

func readActionTag(tag: String, unit: String, metadata := {}, defaultSeq := [], propUp := true):
	#print("\n\nACT TAG = ", tag, " @ ", getUnit(unit), " (", unit, ")")
	metadata.merge(composeConditionMetaData(getUnit(unit)))
	if(unit != "**"): readActionTag(tag + "-Action", "**", metadata, [], false)
	if(metadata.is_empty()): return
	var dataDict = getAction(metadata["Action"], "data")
	if(dataDict != null):
		await executeCondition(tag, DataTree.new(dataDict), metadata, defaultSeq)
	if(propUp): await readUnitTag(tag, unit, metadata, defaultSeq)

func readDieTag(tag: String, unit: String, metadata := {}, defaultSeq := [], propUp := true):
	#print("\n\nDIE TAG = ", tag, " @ ", getUnit(unit), " (", unit, ")")
	metadata.merge(composeConditionMetaData(getUnit(unit)))
	if(unit != "**"): readDieTag(tag + "-Die", "**", metadata, [], false)
	if(metadata.is_empty()): return
	var dieData = metadata["DieData"]
	if(dieData != null):
		await executeCondition(tag, dieData, metadata, defaultSeq)
	if(propUp): await readActionTag(tag, unit, metadata, defaultSeq)

func executeCondition(tag: String, source: DataTree, metadata := {}, defaultSeq := []):
	var tagSequence = source.copy().safeGet(tag, TYPE_ARRAY)
	if(tagSequence.is_empty()): tagSequence = defaultSeq
	if(await codeInjection("executeConditionInjection", {"tag": tag, "source": source, 
		"metadata": metadata, "tagSequence": tagSequence}) == "escape"): return 
	return await sequence(tag, tagSequence, metadata)

func composeConditionMetaData(unit: String) -> Dictionary:
	if(!unitList.has(unit)): return {}
	return {
		"Self": unit,
		"Target": getUnitProp(unit, "target"),
		"Action": getUnitProp(unit, "action"),
		"@Action": getAction(getUnitProp(unit, "action"), "path", "*INVALID"),
		"DieData": getUnitProp(unit, "dieData"),
	}








func clashEval(d1: DataTree, d2: DataTree) -> Array:
	var d1Result = d1.dget("Result/0", 0)
	var d2Result = d2.dget("Result/0", 0)
	var d1Clash := UNOPPOSED
	var d2Clash := UNOPPOSED
	if(d1Result * d2Result != 0):
		d1Clash = (sign(d2Result - d1Result) + 2)
		d2Clash = (sign(d1Result - d2Result) + 2)
	if!(d1.isEmpty()): d1.dset("ClashVal", d1Clash)
	if(!d2.isEmpty()): d2.dset("ClashVal", d2Clash)
	return [int(d1Clash), int(d2Clash)]

func rollDieEmbed(unit: String, die: DataTree) -> Array:
	var result = await rollDie(unit, die)
	var rawResult = die.dget("rawResult", 0)
	var arr = [
		result, # Final Val
		rawResult, # Raw Val
		rawResult - die.dget("Base", 0), # Baseless Roll
		rawResult == die.dget("Dice", 0) + die.dget("Base", 0), # isCrit
		rawResult == 1 + die.dget("Base", 0) # isNegativeCrit
	]
	die.dset("Result", arr)
	return arr

func rollDie(unit: String, die: DataTree) -> int:
	var minMax = die.dget("FixedMax", 0) - die.dget("FixedMin", 0)
	var size = die.dget("Dice", 0)
	var base = die.dget("Base", 0)
	if(minMax > 0): return max(1, await rollDieResult(unit, die, "add", [size, base], "*Max"))
	if(minMax < 0): return max(1, await rollDieResult(unit, die, "add", [sign(size), base], "*Min"))
	var adv = die.dget("Advantage", 0)
	var dis = die.dget("Disadvantage", 0)
	var advDis = adv - dis
	if(adv * dis == 0 && advDis != 0):
		return max(1, await rollDieResult(unit, die, "rollWeighted", [size, base, advDis], "Adv"))
	#if(advDis > 0): return max(1, await rollDieResult(unit, die, "rollAdv", [size, base, advDis], "Adv"))
	#if(advDis < 0): return max(1, await rollDieResult(unit, die, "rollDis", [size, base, advDis], "Dis"))
	return max(1, await rollDieResult(unit, die, "roll", [size, base]))

func rollDieResult(unit: String, die: DataTree, method: String, args: Array, type := "") -> int:
	die.dset("rawResult", await callj(method, args))
	if(!type.contains("*")): await readDieTag("RolledDie", unit, {"RollType": type})
	return die.dget("rawResult", 0)





func getDiceData(die: String, id := -1) -> Dictionary:
	var dieParse := die.rsplit("/", true, 1)
	if(dieParse.size() != 2): return {}
	if(!isSaveDiceArr(getAction(id, "name"))): return getAction(id, "data/Dice/" + dieParse[1], {})
	return fileTree.safeGet("Actions/" + dieParse[0] + "/Dice/" + dieParse[1], TYPE_DICTIONARY)

func recycleDieCheck(die: DataTree, opp: DataTree, clashResult: int) -> int:
	var recycles = die.dget("Recycle", 0)
	if(recycles != 0): return 1 if(recycles > 0) else 0
	if(clashResult > 1): return 0 # Lose or Unopposed
	var type := getDieType(die)
	if(type == "Evade" && isOffense(opp)): return 1
	if(type.contains("Counter")): return 1
	return 0

func recycleDie(die: DataTree, result: int) -> int:
	var type = getDieType(die)
	if(!(type.contains("Evade") || type.contains("Counter"))): return 0
	if(result > 1): return 0
	return 1

func cleanSaveDice(unit: String) -> bool:
	if(!unitList.has(unit)): return false
	var wasChanged := false
	var unitDice = unitList[unit].savedDice
	while(unitDice.has("")):
		wasChanged = true
		unitDice.erase("")
	return wasChanged

func isOffense(die: DataTree) -> bool:
	var type = getDieType(die)
	if(type.is_empty()): return false
	return !(type.contains("Block") || type.contains("Evade"))

func isDefense(die: DataTree) -> bool:
	var type = getDieType(die)
	if(type.is_empty()): return false
	return !isOffense(die)

func canStore(die: DataTree) -> bool:
	var type = getDieType(die)
	if(type.is_empty()): return false
	return !isOffense(die) || type.contains("Counter")

func dmgType(die: DataTree) -> String:
	var type = getDieType(die)
	if(type.is_empty()): return ""
	return (type.split("Offense")[0]).split("Counter")[0]

func getDieType(die: DataTree) -> String:
	return die.safeGet("Type", TYPE_STRING)






func applyResistance(unit: String, type: String, customArr := []):
	var dmgArr := getDmgArr(customArr)
	var resArr := await getResistance(unit, type)
	setDamageModif("+postModif", type + "Affinity", resArr[0], dmgArr)
	setStaggerModif("+postModif", type + "Affinity", resArr[1], dmgArr)

func getResistance(unit: String, type: String) -> Array[int]:
	if(!unitList.has(unit)): return [0, 0]
	var dmgPath = type + "Damage"
	var stgPath = type + "Stagger"
	var dmgRes = await getAttribute(unit, dmgPath)
	var stgRes = await getAttribute(unit, stgPath)
	return [dmgRes, stgRes]

func getAttribute(unit: String, attribute: String, default := 0) -> int:
	unit = getSingleTarget(unit)
	if(!unitList.has(unit)): return default
	var attributeData = unitList[unit].dataSet.dget("Attributes/" + attribute, default)
	if(!(attributeData is Dictionary)): return int(attributeData)
	return await getComplexData(attributeData, default)

func setAttributeModif(unit: String, attribute: String, modif: String, source: String, value):
	unit = getSingleTarget(unit)
	if(!unitList.has(unit)): return
	var unitData := unitList[unit].dataSet
	unitData.complexInstantiate("Attributes/" + attribute)
	setComplexData(unitData.dget("Attributes/" + attribute, {}), modif, source, value)

func eraseAttributeModif(unit: String, attribute: String, modif: String, source: String):
	unit = getSingleTarget(unit)
	if(!unitList.has(unit)): return
	var attributeData = unitList[unit].dataSet.dget("Attributes/" + attribute)
	if(eraseComplexData(attributeData, modif, source)):
		unitList[unit].dataSet.dset("Attributes/" + attribute, attributeData.get("Base"))





#region Generic Complex Data

func getComplexData(indata, default := 0) -> int:
	if(indata is Dictionary): indata = DataTree.new(indata)
	if(!indata is DataTree): return default
	var data: DataTree = indata
	var result = data.dget("Base", 0)
	if(result == null): return default
	var opArr: Array = data.dget("ops", [])
	for op in opArr:
		var opDict: Dictionary = getVar("*ComplexOp/" + op, {})
		var opResult = await Dictionary(data.dget(op, {})).values().reduce(opDict["reduce"], opDict["base"])
		result = await Callable(opDict["app"]).call(result, opResult)
	return int(result)

func setComplexData(indata, modif: String, source: String, value):
	if(indata is Dictionary): indata = DataTree.new(indata)
	if(!indata is DataTree): return
	var data: DataTree = indata
	var modifData := DataTree.new(getVar("*ComplexOp/" + modif, {}))
	if(modifData.isEmpty()): 
		addLog("[b][color=ff6464]/!\\ Modifier \"" + modif + "\" does not exist! /!\\[/color][/b]")
		return
	data.dset(modif + "/" + source, value)
	if(!data.has("ops")):
		data.dset("ops", [])
		data.dset("opsPrio", [])
	var opsArr: Array = data.dget("ops", [])
	var prioArr: Array = data.dget("opsPrio", [])
	if(opsArr.has(modif)): return
	var modifPrio: int = modifData.dget("priority", 0)
	var index := 0
	for prio in prioArr:
		if(prio < modifPrio): index += 1
		else: break
	opsArr.insert(index, modif)
	prioArr.insert(index, modifPrio)

func eraseComplexData(indata, modif: String, source: String) -> bool:
	if(indata is Dictionary): indata = DataTree.new(indata)
	if(!indata is DataTree): return false
	var data: DataTree = indata
	var sourcePath := modif + "/" + source
	if(!data.has(sourcePath)): return false
	data.erase(sourcePath)
	if(!Dictionary(data.dget(modif, {})).is_empty()): return false
	data.erase(modif)
	var opsArr := Array(data.dget("ops", []))
	var index := opsArr.find(modif)
	opsArr.pop_at(index)
	Array(data.dget("opsPrio", [])).pop_at(index)
	return opsArr.is_empty()

func createComplexModif(modif: String, appMethod: String, redMethod: String, base, priority := INT32_MAX):
	if(getVar("*ComplexOp/" + modif) != null): printerr("COLLISION -> Modif Name = ", modif)
	setVar("*ComplexOp/" + modif, {
		"app": func(input, factor): return await callj(appMethod, [input, factor]),
		"reduce": func(accum, elem): return await callj(redMethod, [accum, elem]),
		"base": base,
		"priority": priority
	})

#endregion



func getIDTag(unit: String) -> String:
	unit = getSingleTarget(unit)
	if(!unitList.has(unit)): return ""
	var unitData := unitList[unit].dataSet
	var unitColor = unitData.dget("Color","")
	if(!(unitColor is String)): unitColor = "aaaaaa"
	return boldStr(colorStr("[lb]" + unit + "]", unitColor))

func getSide(unit: String) -> String:
	unit = getSingleTarget(unit).to_upper()
	var counter = 0
	for c in unit:
		if(c.is_valid_int()): return unit.substr(0, counter)
		counter += 1
	return unit

func playSound(sound: String):
	if(!GameManager.soundDict.has(sound)): return
	EventBus.emit_signal("playSound", GameManager.soundDict[sound])

func graphicsExecute(method: String, ...args: Array):
	EventBus.callv("emit_signal", joinArr(["graphicsFunction", method], args))

func delay(time: int):
	var endTime := Time.get_ticks_msec() + time
	while(Time.get_ticks_msec() < endTime):
		pass



#region BBCode Strings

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

#endregion





#region MacroUtils

func consoleExecute(dest: String, ref: String, ...args: Array) -> Variant:
	EventBus.callv("emit_signal", joinArr(["consoleStore", dest, ref], args))
	if(dest.is_empty()): return null
	var temp = references.get(dest, 0)
	references.erase(dest)
	return temp

func runMacro(input: String) -> int:
	return consoleExecute("&rM_temp", "readCommand", input)

func addMacro(m: String):
	m = m.trim_prefix("Macros/").trim_suffix(".json")
	var aliases: Array = fileTree.dget("Macros/" + m + "/Aliases", [])
	aliases.append(m)
	var jcaliases: Dictionary = consoleExecute("&init_aliases", "jcaliases")
	for a in aliases:
		jcaliases.set(a, m)

#endregion





#region GameLoading

func loaderCommand(loadFunc) -> void:
	if(loadFunc == null): return
	if(loadFunc is String && !loadFunc.is_empty()): isNestedArg({loadFunc: []})
	if(loadFunc is Dictionary): isNestedArg(loadFunc)
	if(loadFunc is Array): for f in loadFunc: loaderCommand(f)

func runGameStat() -> void:
	fileTree = GameManager.filetree
	unitList.clear()
	var gameStat := DataTree.new(fileTree.dget("gamestat", {}))
	scene = gameStat.dget("Scene", 0)
	GameManager.consoleLog = gameStat.dget("Console", [])
	
	var macroNames: Array = fileTree.getAllFilesfromPath("Macros")
	for m: String in macroNames:
		addMacro(m)
			
	if(gameStat.dget("Loaded", false)): # TRUE CASE , Loaded before
		loaderCommand(gameStat.dget("OnImport"))
	else:								# FALSE CASE , New game
		gameStat.dset("Loaded", true)
		loaderCommand(gameStat.dget("Autoloader"))
		loaderCommand(gameStat.dget("OnImport"))
		var unitKeys = Dictionary(gameStat.dget("Units", {})).keys()
		for k in unitKeys:
			var unitName = gameStat.dget("Units/" + k + "/Unit", "")
			addUnit(k, fileTree.dget("Units/" + unitName, {}))
	
	GameManager.pushConsole()

#endregion
