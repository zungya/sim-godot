## The panel's end of a simulation link: listens on a free loopback port, accepts one simulation, answers its
## hello with the link line and then speaks as the v5 client. An in-process link is pumped through its public
## API the way the command-line runner drives it (receive the read, then advance once).
class_name SimulationPanelFixture extends RefCounted

var listener := TCPServer.new()
var stream: StreamPeerTCP
var port := 0
var hello: Dictionary
var records: Array[String] = []
var last_line := ""
## Clear to drive the in-process link by hand, e.g. to prove a send flushes without another poll.
var pumping := true
var _suite: VerifySuite
var _link: SimulationLink
var _buffer := PackedByteArray()

## port 0 picks a free port; a given port lets a test open the panel only after a refused attempt.
func _init(suite: VerifySuite, link_factory := Callable(), at_port := 0) -> void:
	_suite = suite
	assert(listener.listen(at_port, "127.0.0.1") == OK)
	port = listener.get_local_port()
	if link_factory.is_valid(): _link = link_factory.call(port)

func link() -> SimulationLink:
	return _link

## Waits for the simulation to connect, reads its hello and answers with the link result.
func accept(status := "accepted") -> Dictionary:
	var start := Time.get_ticks_msec()
	while not listener.is_connection_available() and Time.get_ticks_msec() - start < 5000: await pump()
	assert(listener.is_connection_available(), "No simulation connected to the panel fixture")
	stream = listener.take_connection()
	stream.set_no_delay(true)
	hello = await read()
	var line := {"type": "link", "status": "accepted"} if status == "accepted" else {"type": "link", "status": "busy", "message": "A simulation is already attached to the panel."}
	send_text(StrictJson.stringify(line) + "\n")
	if _link != null:
		start = Time.get_ticks_msec()
		while not (_link.accepted() if status == "accepted" else _link.ended()) and Time.get_ticks_msec() - start < 5000: await pump()
		assert(_link.accepted() if status == "accepted" else _link.ended(), "Simulation did not read the panel's link result")
	else:
		await pump()
	return hello

func pump() -> void:
	if _link != null and pumping:
		_link.poll()
		if _link.accepted() and not _link.protocol.closed: _link.send(_link.protocol.advance())
		_link.poll()
	if stream != null:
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
	send_bytes(text.to_utf8_buffer())

func send_bytes(bytes: PackedByteArray) -> void:
	assert(stream.put_data(bytes) == OK)

func read() -> Dictionary:
	var start := Time.get_ticks_msec()
	while _buffer.find(10) < 0 and Time.get_ticks_msec() - start < 5000: await pump()
	assert(_buffer.find(10) >= 0, "Timed out waiting for a protocol line")
	var newline := _buffer.find(10)
	last_line = _buffer.slice(0, newline).get_string_from_utf8() + "\n"
	_buffer = _buffer.slice(newline + 1)
	records.append(last_line)
	var parsed := StrictJson.parse(last_line)
	assert(parsed.ok and parsed.value is Dictionary, "Simulation sent invalid JSON")
	return parsed.value

## True once the simulation has closed its side and every line it sent was read.
func closed_by_simulation() -> bool:
	stream.poll()
	return stream.get_status() != StreamPeerTCP.STATUS_CONNECTED and _buffer.find(10) < 0

func close() -> void:
	if stream != null: stream.disconnect_from_host()
	listener.stop()
	if _link != null: _link.poll()
