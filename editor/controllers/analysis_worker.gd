## Main-thread owner of dedicated analysis threads. Retired jobs never publish to a session.
class_name AnalysisWorker extends RefCounted

class Job extends RefCounted:
	var thread := Thread.new()
	var task: AnalysisTask
	var started := false
	var cancelled_at := 0
	func drive() -> void:
		while not task.done: task.step(1000000)
		task.release_workspace()

var last_cancel_usec := 0
var cancelled_count := 0
var _active: Job
var _retired: Array[Job] = []

func start(task: AnalysisTask) -> void:
	assert(_active == null)
	_active = Job.new()
	_active.task = task
	collect()
	_start_pending()

func poll() -> Dictionary:
	collect()
	_start_pending()
	if _active == null: return {}
	var state := _active.task.snapshot()
	# Transfer the result only after worker-owned buffers have been released.
	# This also keeps allocator-heavy teardown out of the result presentation frame.
	if state.done and _active.thread.is_alive(): state.done = false
	return state

func cancel() -> void:
	if _active == null: return
	_active.cancelled_at = Time.get_ticks_usec()
	_active.task.request_cancel()
	if _active.started: _retired.append(_active)
	_active = null

func complete() -> void:
	assert(_active != null)
	_retired.append(_active)
	_active = null
	collect()

func collect() -> void:
	for index in range(_retired.size() - 1, -1, -1):
		var job := _retired[index]
		if job.thread.is_alive(): continue
		job.thread.wait_to_finish()
		_record_join(job)
		_retired.remove_at(index)

func shutdown() -> void:
	cancel()
	for job: Job in _retired: job.task.request_cancel()
	for job: Job in _retired:
		job.thread.wait_to_finish()
		_record_join(job)
	_retired.clear()

func pending_count() -> int:
	return _retired.size() + (1 if _active != null else 0)

func _start_pending() -> void:
	# A cancelled predecessor must exit before the next dedicated thread starts.
	if _active == null or _active.started or not _retired.is_empty(): return
	_active.started = true
	var error := _active.thread.start(_active.drive)
	assert(error == OK, "Cannot start analysis worker: " + error_string(error))

func _record_join(job: Job) -> void:
	if job.cancelled_at == 0: return
	last_cancel_usec = Time.get_ticks_usec() - job.cancelled_at
	cancelled_count += 1
