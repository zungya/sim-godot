## Native editor performance on disposable projects; run sequentially on an idle machine.
extends VerifySuite
const F = preload("res://tests/helpers/analysis_dynamic_fixture.gd")
class FrameMeter extends Node:
	var samples := PackedInt64Array()
	var active := false
	var started := 0
	var state: AnalysisState
	var phase_start := ""
	var longest := {"usec": 0}
	func _ready() -> void:
		process_priority = 1000000
		get_tree().process_frame.connect(_begin)
	func begin() -> void:
		active = true
		started = Time.get_ticks_usec()
	func _begin() -> void:
		if active:
			started = Time.get_ticks_usec()
			phase_start = state.phase
	func _process(_delta: float) -> void:
		if active: _record.call_deferred()
	func _record() -> void:
		if not active or started == 0: return
		var elapsed := Time.get_ticks_usec() - started
		samples.append(elapsed)
		if elapsed > longest.usec: longest = {"usec": elapsed, "phase_start": phase_start, "phase_end": state.phase, "running": state.running, "result_visible": not state.paths.is_empty()}

func _init(): call_deferred("measure")
func measure():
	var args = OS.get_cmdline_user_args()
	var rng=RandomNumberGenerator.new()
	rng.seed=20261126
	F.generate(40,30,8,3,3,rng,1,[1,2],false)
	var small=F.generate(40,30,8,3,3,rng,1,[1,2],true)
	var large=F.generate(100,100,10,9,8,rng,1,[1,2],true)
	var data=small if args[0]=="small" else large
	var f=UIFixture.new(self)
	await f.start(false)
	check(f.workspace.project_controller.create_map(data.doc,f.image_path),"Create measured map")
	f.workspace.viewport_workspace.show_analyse()
	var state=f.context.active.analysis
	state.options.goal=data.goal
	state.options.intruder=data.intruder
	state.options.strength=args[1]
	state.rules=F.rules()
	f.context.analysis_changed.emit()
	var meter := FrameMeter.new()
	meter.state = state
	root.add_child(meter)
	await frames(120)
	meter.begin()
	var start=Time.get_ticks_usec()
	f.workspace.analysis_controller.run()
	while state.running:
		await frames(1)

	var elapsed=Time.get_ticks_usec()-start
	meter.active = false
	var samples := meter.samples
	check(not state.paths.is_empty(),"Measured analysis succeeds")
	samples.sort()
	var result={"size":args[0],"strength":args[1],"wall_usec":elapsed,"frames":samples.size(),"longest_frame":meter.longest,"process_max_usec":samples[-1],"process_median_usec":samples[samples.size()/2],"process_p95_usec":samples[int(samples.size()*0.95)],"notice":state.notice,"paths":state.paths.map(func(p):return {"labels":p.labels,"ticks":p.ticks,"pd":p.pd})}
	var file=FileAccess.open(args[2],FileAccess.WRITE)
	file.store_string(JSON.stringify(result,"\t"));file.close()
	print(JSON.stringify(result))
	meter.queue_free()
	await f.finish("Analysis editor measurement")
