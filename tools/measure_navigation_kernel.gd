## Sequential kernel throughput on the exact scene exported by the AC4.13 benchmark.
extends SceneTree
var _watch := VerifySuite.ErrorWatch.new()
func _init() -> void:
	OS.add_logger(_watch)
	call_deferred("_run")
func _process(_delta: float) -> bool:
	if not _watch.error.is_empty():
		printerr(_watch.error)
		quit(1)
	return false
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	assert(args.size() == 3 and args[0].is_absolute_path() and args[2].is_absolute_path())
	var parsed := StrictJson.parse(FileAccess.get_file_as_string(args[0]))
	assert(parsed.ok)
	var start := Time.get_ticks_usec()
	var kernel := Simulation.new(parsed.value, ["formatInput"])
	var initialized := Time.get_ticks_usec() - start
	assert(kernel.waiting.is_empty())
	kernel.advance_to(10 * 60)
	var ticks := args[1].to_int()
	assert(ticks > 0)
	start = Time.get_ticks_usec()
	kernel.advance_to((10 + ticks) * 60)
	var elapsed := Time.get_ticks_usec() - start
	assert(_watch.error.is_empty(), _watch.error)
	var memory := int(Performance.get_monitor(Performance.MEMORY_STATIC_MAX))
	var events := JSON.stringify(kernel.world_events) + "\n"
	var file := FileAccess.open(args[2], FileAccess.WRITE)
	assert(file != null)
	file.store_string(events)
	file.close()
	var revision: Array = []
	OS.execute("git", ["rev-parse", "HEAD"], revision)
	print(JSON.stringify({"revision": String(revision[0]).strip_edges(), "ticks": ticks, "warmup_ticks": 10,
		"init_usec": initialized, "elapsed_usec": elapsed, "usec_per_tick": elapsed / float(ticks),
		"memory_peak_bytes": memory, "events": kernel.world_events.size(), "events_sha256": events.sha256_text()}))
	quit()
