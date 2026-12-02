## Runtime presentation only; Workspace wires action requests to the controller.
class_name SimulationPanel extends VBoxContainer

signal action_requested(action: String)

var _context: EditorContext
var _actor := ""
var _gateway_notice := ""
@onready var connection_label: Label = $Connection
@onready var gateway_label: Label = $Gateway
@onready var status_label: Label = $Status
@onready var actor_label: Label = $Scroll/Content/Actor
@onready var health_label: Label = $Scroll/Content/Health
@onready var presence_label: Label = $Scroll/Content/Presence
@onready var result_label: Label = $Scroll/Content/Result
@onready var carried_label: Label = $Scroll/Content/Carried
@onready var behavior_label: Label = $Scroll/Content/Behavior
@onready var path_label: Label = $Scroll/Content/Path
@onready var logic_label: Label = $Scroll/Content/Logic
@onready var memory_label: Label = $Scroll/Content/Memory

func _ready() -> void:
	for button: Button in $Scroll/Content/Actions.get_children():
		button.pressed.connect(func() -> void: action_requested.emit(String(button.name)))

func bind(context: EditorContext) -> void:
	_context = context
	context.simulation_changed.connect(_refresh)
	context.simulation_updated.connect(_refresh)
	context.simulation_input_requested.connect(_refresh)
	context.selection_changed.connect(func(_id: String) -> void: _refresh())
	_refresh()

## Workspace forwards where the editor's panel is; a panel started elsewhere shows only the port hint.
func set_gateway_notice(text: String) -> void:
	_gateway_notice = text
	_refresh()

func action_button(action: String) -> Button:
	return $Scroll/Content/Actions.get_node(NodePath(action))

func _refresh() -> void:
	var session := _context.simulation
	if session == null:
		_actor = ""
		for label in [health_label, presence_label, gateway_label]:
			label.text = ""
			label.hide()
		return
	connection_label.text = session.link_status()
	connection_label.visible = not connection_label.text.is_empty()
	gateway_label.visible = session.link != null
	gateway_label.text = _gateway_notice if not _gateway_notice.is_empty() else UiText.t("See the panel for the external program port")
	status_label.text = session.status()
	status_label.tooltip_text = status_label.text
	var messages := PackedStringArray()
	for record: Dictionary in session.kernel.world_events:
		if record.kind in ["rule", "open", "close", "signal", "area_enter", "area_exit"]:
			messages.append("tick %s · %s" % [Simulation.format_time(record.time), UiText.core(record.message)])
	logic_label.text = UiText.t("Rule records:\n") + "\n".join(messages.slice(maxi(0, messages.size() - 12)))
	_refresh_behavior()
	var selected := _context.selected_node()
	_actor = selected.id if selected != null and selected.type == &"character" else session.focus_actor()
	actor_label.text = UiText.t("No input required") if _actor.is_empty() else ""
	health_label.hide()
	presence_label.visible = not _actor.is_empty()
	result_label.text = UiText.t("Last action: -")
	carried_label.text = UiText.t("Carried objects: none")
	for button: Button in $Scroll/Content/Actions.get_children(): button.hide()
	if _actor.is_empty(): return
	var kernel := session.kernel
	var props := kernel.properties(_actor)
	actor_label.text = UiText.t("%s\n%s - Quota %d actions / tick") % [props.name, UiText.t("Red") if props.faction == "red" else UiText.t("Blue"), props.quota]
	var fields := kernel.rule.character_fields(_actor, &"self")
	health_label.visible = fields.has("health")
	if health_label.visible: health_label.text = "health: %d" % fields.health
	var eliminated := kernel.elimination(_actor)
	presence_label.text = UiText.t("Present") if eliminated.is_empty() else "%s(tick %s)" % [UiText.core(eliminated.message), Simulation.format_time(eliminated.time)]
	var last := kernel.last_action(_actor)
	if not last.is_empty():
		result_label.text = UiText.t("Last action: %s - %s (tick %s)") % [last.action, UiText.core(last.message), Simulation.format_time(last.time)]
	var carried := kernel.carried(_actor)
	if not carried.is_empty(): carried_label.text = UiText.t("Carried objects: ") + ", ".join(carried.map(func(id: String) -> String: return kernel.properties(id).name))
	for action in kernel.available_actions(_actor):
		var button := action_button(action.name)
		button.show()
		button.text = "%s · %d quota(%s tick)" % [action.name, action.cost, Simulation.format_time(action.cost * (Simulation.UNITS_PER_TICK / props.quota))] if action.cost > 0 else action.name
		button.disabled = session.paused or session.current_actor() != _actor or not action.enabled
		button.tooltip_text = UiText.core(action.reason)

func _refresh_behavior() -> void:
	var node := _context.selected_node()
	var show_behavior: bool = node != null and node.type == &"character" and node.props.controller == "behaviorTree"
	for control in [behavior_label, path_label, memory_label]: control.visible = show_behavior
	if not show_behavior: return
	var kernel := _context.simulation.kernel
	var state := kernel.behavior_state(node.id)
	behavior_label.text = UiText.t("Behavior tree: ") + kernel.properties(node.props.behavior).name
	path_label.text = UiText.t("Running: ") + (" › ".join(state.path.map(func(type: String) -> String: return BehaviorTreePresentation.NAMES[type])) if not state.path.is_empty() else UiText.t("none"))
	var memories := PackedStringArray()
	for key: String in state.memory:
		var cell: Vector2i = state.memory[key]
		memories.append("%s = (%d, %d)" % [key, cell.x, cell.y])
	memory_label.text = UiText.t("Memory: ") + ("; ".join(memories) if not memories.is_empty() else UiText.t("none"))
