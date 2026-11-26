## Kernel snapshots with stable cell dictionaries. Sampling never advances the kernel.
class_name AnalysisTimeline extends RefCounted
var frames: Array = []
var times := PackedInt32Array()
var horizon := 0
var _previous := {}
var _world_cursor := 0
var _display_previous := {}
var _destroyed: Array = []

func capture(kernel: Simulation, intruder: String, checkpoint: Callable, display := false) -> Dictionary:
	var geometry_changed := frames.is_empty()
	for index in range(_world_cursor, kernel.world_events.size()):
		var event: Dictionary = kernel.world_events[index]
		if display and event.kind == "action" and event.action == "destroy" and event.success:
			_destroyed.append({"time": event.time, "source": event.target, "cell": event.cell if event.has("cell") else kernel.properties(event.target).position})
		if event.kind in ["open", "close"] or (event.kind == "action" and event.action == "destroy" and event.success): geometry_changed = true
	_world_cursor = kernel.world_events.size()
	var characters := {}
	var cameras := {}
	for id in kernel.actors:
		if not await checkpoint.call(): return {}
		if id == intruder or not kernel.exists(id): continue
		var props := kernel.properties(id)
		var record := {"position": props.position, "facing": props.facing, "vision": {}}
		if not geometry_changed and _previous.has(id) and _previous[id].position == props.position and _previous[id].facing == props.facing:
			record.vision = _previous[id].vision
		else:
			var cells := kernel.vision_cells(id)
			if _previous.has(id) and _previous[id].vision == cells: record.vision = _previous[id].vision
			else:
				record.vision = cells.duplicate()
				record.vision.make_read_only()
		characters[id] = record
		_previous[id] = record
	for id: String in kernel.nodes:
		if not await checkpoint.call(): return {}
		if kernel.nodes[id].type != "camera" or not kernel.exists(id): continue
		var cells := kernel.display_cells(id)
		var frame := kernel.camera_frame(id)
		if _previous.has(id) and _previous[id].frame == frame and _previous[id].cells == cells: cameras[id] = _previous[id]
		else:
			var saved := cells.duplicate()
			saved.make_read_only()
			cameras[id] = {"frame": frame, "cells": saved}
			_previous[id] = cameras[id]
	var result := {"time": kernel.time, "characters": characters, "cameras": cameras}
	if display:
		var present := {}
		var geometry := {}
		var opened := {}
		for id: String in kernel.nodes:
			if not await checkpoint.call(): return {}
			if not kernel.exists(id): continue
			present[id] = true
			var node: Dictionary = kernel.nodes[id]
			if node.type == "terrain": opened[id] = kernel.is_open_terrain(id)
			if node.type not in ["terrain", "camera", "detection", "area"]: continue
			var cells := kernel.display_cells(id)
			if not _display_previous.has(id) or _display_previous[id] != cells:
				var saved := cells.duplicate()
				saved.make_read_only()
				_display_previous[id] = saved
			geometry[id] = _display_previous[id]
		result.display = {"present": present, "cells": geometry, "open": opened,
			"destroyed": _destroyed.duplicate(), "intruder": {"position": kernel.properties(intruder).position, "facing": kernel.properties(intruder).facing}}
	frames.append(result)
	times.append(kernel.time)
	return result

func sample(time: int) -> Dictionary:
	var low := 0
	var high := times.size()
	while low + 1 < high:
		var mid := (low + high) / 2
		if times[mid] <= time: low = mid
		else: high = mid
	return frames[low]

func differs(frame: Dictionary) -> bool:
	var expected := sample(frame.time)
	return expected.characters != frame.characters or expected.cameras != frame.cameras

## Observed prefix with the original forecast beyond its last observation.
func corrected(observed: AnalysisTimeline) -> AnalysisTimeline:
	var result := AnalysisTimeline.new()
	result.horizon = horizon
	result.frames = observed.frames.duplicate()
	result.times = observed.times.duplicate()
	var end := observed.times[-1]
	for index in times.size():
		if times[index] > end:
			result.frames.append(frames[index])
			result.times.append(times[index])
	return result
