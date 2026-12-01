## Outbound loopback link to the panel's simulation port. The simulation sends hello at once and handles
## v5 client lines only after the panel's link line accepts it; a closed link is never reopened or replayed.
class_name SimulationLink extends RefCounted

enum State { CONNECTING, HANDSHAKE, ACCEPTED, REFUSED, BUSY, CLOSED }
const ACCEPTED := {"type": "link", "status": "accepted"}
var protocol: SimulationProtocol
var port := 0
var state := State.CONNECTING
## Why the link is not, or no longer, usable; empty after an orderly close.
var reason := ""
## Reads and successful writes, including partial flushes, reset the CLI's idle wait.
var last_activity_usec := Time.get_ticks_usec()
var _stream := StreamPeerTCP.new()
var _incoming := PackedByteArray()
var _outgoing := PackedByteArray()
var _closing := false

func _init(session: SimulationProtocol, panel_port: int) -> void:
	protocol = session
	port = panel_port
	connect_to_panel()

## A refused attempt may be repeated, for example once the panel has started; an accepted link is not.
func connect_to_panel() -> void:
	_stream = StreamPeerTCP.new()
	_incoming.clear()
	_outgoing.clear()
	state = State.CONNECTING
	reason = ""
	var result := _stream.connect_to_host("127.0.0.1", port)
	if result != OK: _fail(State.REFUSED, "Cannot connect to panel 127.0.0.1:%d (%s)." % [port, error_string(result)])

func accepted() -> bool:
	return state == State.ACCEPTED

func ended() -> bool:
	return state in [State.REFUSED, State.BUSY, State.CLOSED]

func drained() -> bool:
	return _outgoing.is_empty()

func send(messages: Array[Dictionary]) -> void:
	for message in messages: _outgoing.append_array(SimulationProtocol.encode(message).to_utf8_buffer())
	_flush()

## Queues the final messages, then closes once they are written.
func shutdown(messages: Array[Dictionary]) -> void:
	if state != State.ACCEPTED:
		close()
		return
	_closing = true
	send(messages)
	poll()

func close() -> void:
	_stream.disconnect_from_host()
	if not ended(): state = State.CLOSED

## Reports received traffic so the CLI only sleeps while idle.
func poll() -> bool:
	if ended(): return false
	_stream.poll()
	var status := _stream.get_status()
	if state == State.CONNECTING:
		if status == StreamPeerTCP.STATUS_CONNECTING: return false
		if status != StreamPeerTCP.STATUS_CONNECTED:
			_fail(State.REFUSED, "Cannot connect to panel 127.0.0.1:%d; the simulation port is not listening." % port)
			return true
		_stream.set_no_delay(true)
		state = State.HANDSHAKE
		send([protocol.hello()])
	if status != StreamPeerTCP.STATUS_CONNECTED:
		_fail(State.CLOSED, "The panel connection was closed." if state == State.ACCEPTED else "The panel closed the connection before attachment.")
		return true
	if _closing:
		_flush()
		if drained(): close()
		return false
	var received := false
	var available := _stream.get_available_bytes()
	if available > 0:
		var read := _stream.get_partial_data(available)
		if read[0] != OK:
			_fail(State.CLOSED, "The panel connection was closed.")
			return true
		received = true
		last_activity_usec = Time.get_ticks_usec()
		_incoming.append_array(read[1])
		var newline := _incoming.find(10)
		while newline >= 0 and not ended() and not protocol.closed:
			var bytes := _incoming.slice(0, newline)
			_incoming = _incoming.slice(newline + 1)
			if state == State.HANDSHAKE: _handshake(bytes)
			elif valid_utf8(bytes): _queue(protocol.receive(bytes.get_string_from_utf8()))
			else: _queue([SimulationProtocol.error("malformed_json", "Message must use valid UTF-8.")])
			newline = _incoming.find(10)
	_flush()
	return received

## Nothing but the panel's link result is read before acceptance.
func _handshake(bytes: PackedByteArray) -> void:
	var message: Variant = null
	if valid_utf8(bytes):
		var parsed := StrictJson.parse(bytes.get_string_from_utf8())
		if parsed.ok: message = parsed.value
	if message is Dictionary and message == ACCEPTED:
		state = State.ACCEPTED
	elif message is Dictionary and message.get("type") == "link" and message.get("status") == "busy":
		_fail(State.BUSY, str(message.get("message", "A simulation is already attached to the panel.")))
	else:
		_fail(State.CLOSED, "The panel returned an unrecognized attachment result.")

func _queue(messages: Array[Dictionary]) -> void:
	for message in messages: _outgoing.append_array(SimulationProtocol.encode(message).to_utf8_buffer())

func _flush() -> void:
	if _outgoing.is_empty() or _stream.get_status() != StreamPeerTCP.STATUS_CONNECTED: return
	var sent := _stream.put_partial_data(_outgoing)
	if sent[0] == OK:
		if sent[1] > 0: last_activity_usec = Time.get_ticks_usec()
		_outgoing = _outgoing.slice(sent[1])

func _fail(next: State, message: String) -> void:
	state = next
	reason = message
	_stream.disconnect_from_host()

## Validate at the byte/text boundary before Godot decodes (invalid UTF-8 logs an engine error).
static func valid_utf8(bytes: PackedByteArray) -> bool:
	var index := 0
	while index < bytes.size():
		var first := bytes[index]
		index += 1
		if first < 128: continue
		var count := 1 if first >= 194 and first <= 223 else (2 if first >= 224 and first <= 239 else (3 if first >= 240 and first <= 244 else -1))
		if count < 0 or index + count > bytes.size(): return false
		var point := first & (127 >> count)
		for offset in count:
			var next := bytes[index + offset]
			if next < 128 or next > 191: return false
			point = (point << 6) | (next & 63)
		if point < [0, 128, 2048, 65536][count] or point > 0x10ffff or (point >= 0xd800 and point <= 0xdfff): return false
		index += count
	return true
