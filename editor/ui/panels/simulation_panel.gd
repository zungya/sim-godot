## Runtime presentation only; intentions go back through EditorContext.
class_name SimulationPanel extends VBoxContainer

var _context: EditorContext
var _actor := ""
@onready var connection_label: Label = $Connection
@onready var status_label: Label = $Status
@onready var actor_label: Label = $Scroll/Content/Actor
@onready var result_label: Label = $Scroll/Content/Result
@onready var carried_label: Label = $Scroll/Content/Carried

func _ready() -> void:
	for button: Button in $Scroll/Content/Actions.get_children():
		button.pressed.connect(func() -> void: _context.submit_simulation_action(String(button.name)))

func bind(context: EditorContext) -> void:
	_context = context
	context.simulation_changed.connect(_refresh)
	context.simulation_updated.connect(_refresh)
	context.simulation_input_requested.connect(_refresh)
	_refresh()

func action_button(action: String) -> Button:
	return $Scroll/Content/Actions.get_node(NodePath(action))

func _refresh() -> void:
	var session := _context.simulation
	if session == null:
		_actor = ""
		return
	connection_label.text = session.network_status()
	connection_label.visible = not connection_label.text.is_empty()
	status_label.text = session.status()
	status_label.tooltip_text = status_label.text
	if not session.focus_actor().is_empty(): _actor = session.focus_actor()
	actor_label.text = "当前无需输入" if _actor.is_empty() else ""
	result_label.text = "上一个动作：—"
	carried_label.text = "携带物品：无"
	for button: Button in $Scroll/Content/Actions.get_children(): button.hide()
	if _actor.is_empty(): return
	var kernel := session.kernel
	var props := kernel.properties(_actor)
	actor_label.text = "%s\n%s · Quota %d 次 / tick" % [props.name, "红方" if props.faction == "red" else "蓝方", props.quota]
	var last := kernel.last_action(_actor)
	if not last.is_empty():
		result_label.text = "上一个动作：%s · %s（tick %s）" % [last.action, last.message, Simulation.format_time(last.time)]
	var carried := kernel.carried(_actor)
	if not carried.is_empty(): carried_label.text = "携带物品：" + ", ".join(carried.map(func(id: String) -> String: return kernel.properties(id).name))
	for action in kernel.available_actions(_actor):
		var button := action_button(action.name)
		button.show()
		button.text = "%s · %d quota（%s tick）" % [action.name, action.cost, Simulation.format_time(action.cost * (Simulation.UNITS_PER_TICK / props.quota))] if action.cost > 0 else action.name
		button.disabled = session.paused or session.current_actor() != _actor or not action.enabled
		button.tooltip_text = action.reason
