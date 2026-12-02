class_name FpsRule extends InteractionRule

const ID := "fps"
const TITLE := "fps"
const ACTIONS := ["attack"]
var _settings: Dictionary
var _health: Dictionary = {}
var _by: Dictionary = {}

static func map_settings() -> Array[PropertySpec]:
	var specs: Array[PropertySpec] = []
	for row in [["health", 4, "health", ""], ["attack_quota", 1, "attack cost (quota)", ""], ["attack_damage", 1, "attack damage (health)", ""]]:
		var spec := PropertySpec.new("fps_" + row[0], &"int", row[1])
		spec.min_value = 1
		spec.max_value = 100
		spec.label = row[2]
		spec.suffix = row[3]
		spec.editor = &"integer"
		spec.group = "fps"
		spec.rule = ID
		specs.append(spec)
	return specs

func _init(settings: Dictionary) -> void:
	_settings = settings.duplicate(true)

func setup(kernel) -> void:
	for actor in kernel.actors: _health[actor] = _settings.health

func actions(kernel, actor: String) -> Array[Dictionary]:
	var position: Vector2i = kernel.properties(actor).position
	var visible: Dictionary = kernel.vision_cells(actor)
	var target := ""
	var distance := 2147483647
	for node: Dictionary in kernel.nodes.values():
		if node.type != "character" or not kernel.exists(node.id) or node.properties.faction == kernel.properties(actor).faction or not visible.has(node.properties.position): continue
		var offset: Vector2i = node.properties.position - position
		var candidate := absi(offset.x) + absi(offset.y)
		if candidate < distance:
			distance = candidate
			target = node.id
	return [{"name": "attack", "cost": _settings.attack_quota, "enabled": not target.is_empty(),
		"reason": "No enemy character in sight" if target.is_empty() else "", "reason_code": "no_target" if target.is_empty() else "", "target": {} if target.is_empty() else {"id": target}}]

func complete_action(kernel, actor: String, _action: String, target: Dictionary) -> Dictionary:
	if not kernel.exists(target.id): return {"success": false, "reason": "target_missing", "message": "Target \"%s\" has been eliminated" % kernel.properties(target.id).name}
	var previous: int = _health[target.id]
	_health[target.id] = maxi(0, previous - _settings.attack_damage)
	if previous > 0 and _health[target.id] == 0: _by[target.id] = actor
	return {"success": true, "message": "Attack \"%s\", health %d -> %d" % [kernel.properties(target.id).name, previous, _health[target.id]]}

func after_time(kernel) -> void:
	for actor in kernel.actors:
		if kernel.exists(actor) and _health[actor] == 0: kernel.eliminate(actor, _by[actor], "health", "\"%s\" was defeated by \"%s\" and is eliminated" % [kernel.properties(actor).name, kernel.properties(_by[actor]).name], false)

func character_fields(actor: String, _scope: StringName) -> Dictionary:
	return {"health": _health[actor]}
