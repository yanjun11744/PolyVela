@tool
extends Node

signal completed(generation: int, result: Dictionary)
const Preview = preload("preview_controller.gd")
const InteriorMesh = preload("../core/interior_mesh.gd")
const SkinWeights = preload("../core/skin_weights.gd")
var _thread: Thread
var _lock := Mutex.new()
var _pending := {}
var _finished := {}
var _stopping := false
var _epoch := 0
var _preview = Preview.new()
var _source_id := -1
var state := "IDLE"
var completed_count := 0
var stale_count := 0
var max_workers := 0

# Called on the main thread. Replaces the sole pending request.
func submit(request: Dictionary) -> void:
	_lock.lock()
	if not _pending.is_empty(): stale_count += 1
	_epoch += 1
	_pending = request.duplicate(true)
	_pending["_epoch"] = _epoch
	state = "QUEUED"
	_lock.unlock()
	_start_if_needed()

func cancel() -> void:
	_lock.lock()
	if not _pending.is_empty(): stale_count += 1
	_epoch += 1
	_pending = {}
	_finished = {}
	state = "CANCELLED"
	_lock.unlock()

# Never joins a running thread. The worker remains alive until its task exits.
func shutdown() -> void:
	_lock.lock()
	_stopping = true
	_pending = {}
	_finished = {}
	state = "CANCELLED"
	_lock.unlock()
	set_process(true)

func _start_if_needed() -> void:
	if _thread != null or _stopping: return
	_thread = Thread.new()
	var error := _thread.start(_run)
	if error != OK:
		_thread = null
		state = "FAILED"
		completed.emit(-1, {"valid": false, "errors": ["Unable to start preview worker."]})
	else:
		max_workers = maxi(max_workers, 1)
	set_process(true)

func _process(_delta: float) -> void:
	var completed_job := {}
	_lock.lock()
	if not _finished.is_empty():
		completed_job = _finished
		_finished = {}
	_lock.unlock()
	if not completed_job.is_empty() and not _stopping:
		completed_count += 1
		completed.emit(completed_job.generation, completed_job.result)
	if _thread != null and not _thread.is_alive():
		_thread.wait_to_finish() # Thread already exited; no computation waits here.
		_thread = null
		_lock.lock()
		var has_pending := not _pending.is_empty()
		_lock.unlock()
		if _stopping:
			queue_free()
		elif has_pending:
			_start_if_needed()
		else:
			set_process(false)
	elif _thread == null and _stopping:
		queue_free()

# Worker-only data and cache. No scene, editor, UI, or GPU texture access.
func _run() -> void:
	while true:
		_lock.lock()
		if _stopping or _pending.is_empty():
			_lock.unlock()
			return
		var request: Dictionary = _pending
		_pending = {}
		state = "PROCESSING"
		_lock.unlock()
		if _source_id != request.source_id:
			var image := Image.create_from_data(request.width, request.height, request.mipmaps, request.format, request.bytes)
			_preview.set_snapshot({"valid": true, "image": image})
			_source_id = request.source_id
		_preview.set_threshold(request.threshold)
		var result: Dictionary
		if request.get("kind", "preview") == "analysis":
			var analysis: Dictionary = _preview.cache.analysis()
			var components: Array[Dictionary] = []
			for c in analysis.get("components", []):
				# Masks are immutable after construction; the independent array and
				# dictionary containers are never modified by the worker afterward.
				components.append({"id": c.id, "pixel_count": c.pixel_count, "bounds": c.bounds, "centroid": c.centroid, "mask": c.mask, "pixels": c.pixels.duplicate()})
			result = {"valid": not analysis.has("error"), "kind": "analysis", "components": components, "error": analysis.get("error", "")}
		elif request.get("kind", "preview") == "match":
			_preview.snapshot["texture_contour"] = request.contour
			_preview.minimum_area = request.minimum_area
			result = _preview.choose_existing()
			result["kind"] = "match"
		else:
			_preview.component_id = request.component_id
			_preview.invalidate()
			result = _preview.generate(request.mode, request.padding, request.options, _preview.generation)
			if result.get("valid", false) and request.options.get("mesh_enabled", false):
				var mesh := InteriorMesh.generate(result.polygon, Vector2i(request.width, request.height), request.options.get("mesh_spacing", 30.0), Rect2(), 0.5, request.options.get("joints", PackedVector2Array()), request.options.get("joint_radius", 30.0))
				if not mesh.valid:
					result["valid"] = false
					result["errors"] = mesh.errors
				else:
					result["mesh"] = mesh
			if result.get("valid", false) and request.options.get("weights_enabled", false):
				var vertices: PackedVector2Array = result.get("mesh", {}).get("vertices", result.polygon)
				var skin := SkinWeights.generate(vertices, request.options.joint_snapshot.segments, int(request.options.get("max_influences", 4)), 2.0, request.options.get("influence_radius", 80.0))
				if not skin.valid:
					result["valid"] = false
					result["errors"] = skin.errors
				else:
					result["skin"] = skin
			result["request_node_id"] = request.get("node_id", 0)
			result["request_generation"] = request.generation
			result["request_component"] = request.component_id
			result["request_mode"] = request.mode
			result["request_padding"] = request.padding
			result["request_options"] = request.options.duplicate(true)
			result["worker_cache"] = {"analysis_runs": _preview.cache.analysis_runs, "reference_runs": _preview.cache.reference_runs, "simplification_runs": _preview.cache.simplification_runs}
		_lock.lock()
		if not _stopping:
			if request._epoch != _epoch or not _pending.is_empty():
				stale_count += 1
			else:
				_finished = {"generation": request.generation, "result": result}
				state = "COMPLETED" if result.get("valid", false) else "FAILED"
		_lock.unlock()

func _exit_tree() -> void:
	_lock.lock()
	_stopping = true
	_pending = {}
	_lock.unlock()
	# Only the editor's final scene-tree shutdown can remove an active orphan.
	# Join here to prevent Thread destruction while executing; normal close and
	# plugin disable leave this worker in the tree until the task exits.
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
