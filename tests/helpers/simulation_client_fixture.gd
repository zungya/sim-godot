## Real TCP client; an optional in-process host is pumped through public APIs.
class_name SimulationClientFixture extends RefCounted

var stream := StreamPeerTCP.new()
var records: Array[String] = []
var last_line := ""
var _suite: VerifySuite
var _server: SimulationServer
var _buffer := PackedByteArray()

func _init(suite: VerifySuite, server: SimulationServer = null) -> void:
	_suite = suite
	_server = server

func connect_to(port: int) -> void:
	assert(stream.connect_to_host("127.0.0.1", port) == OK)
	var start := Time.get_ticks_msec()
	while stream.get_status() == StreamPeerTCP.STATUS_CONNECTING and Time.get_ticks_msec() - start < 3000: await pump()
	assert(stream.get_status() == StreamPeerTCP.STATUS_CONNECTED)

func pump() -> void:
	if _server != null:
		_server.poll()
		if _server.connected(): _server.send(_server.protocol.advance())
		_server.poll()
	stream.poll()
	var available := stream.get_available_bytes() if stream.get_status() == StreamPeerTCP.STATUS_CONNECTED else 0
	if available > 0:
		var read := stream.get_partial_data(available)
		assert(read[0] == OK)
		_buffer.append_array(read[1])
	await _suite.frames(1)

func send(message: Dictionary) -> void:
	send_text(SimulationProtocol.encode(message))

func send_text(text: String) -> void:
	assert(stream.put_data(text.to_utf8_buffer()) == OK)

func read() -> Dictionary:
	var start := Time.get_ticks_msec()
	while _buffer.find(10) < 0 and Time.get_ticks_msec() - start < 5000: await pump()
	assert(_buffer.find(10) >= 0, "Timed out waiting for a protocol line")
	var newline := _buffer.find(10)
	last_line = _buffer.slice(0, newline).get_string_from_utf8() + "\n"
	_buffer = _buffer.slice(newline + 1)
	records.append(last_line)
	var parsed := StrictJson.parse(last_line)
	assert(parsed.ok and parsed.value is Dictionary, "Server sent invalid JSON")
	return parsed.value

func close() -> void:
	stream.disconnect_from_host()
	if _server != null: _server.poll()
