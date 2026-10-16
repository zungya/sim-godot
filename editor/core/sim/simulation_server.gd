## Loopback transport only. No simulation pacing or editor lifecycle decisions here.
class_name SimulationServer extends RefCounted

class Connection extends RefCounted:
	var stream: StreamPeerTCP
	var incoming := PackedByteArray()
	var outgoing := PackedByteArray()
	func _init(peer: StreamPeerTCP) -> void:
		stream = peer
		stream.set_no_delay(true)
	func queue(messages: Array[Dictionary]) -> void:
		for message in messages: outgoing.append_array(SimulationProtocol.encode(message).to_utf8_buffer())
	func flush() -> void:
		if outgoing.is_empty(): return
		var sent := stream.put_partial_data(outgoing)
		if sent[0] == OK: outgoing = outgoing.slice(sent[1])

var protocol: SimulationProtocol
var disconnected := false
var _closing := false
var _listener := TCPServer.new()
var _client: Connection
var _rejected: Array[Connection] = []

func _init(session: SimulationProtocol) -> void:
	protocol = session

func listen(port: int) -> Error:
	return _listener.listen(port, "127.0.0.1")

func port() -> int:
	return _listener.get_local_port()

func connected() -> bool:
	return _client != null

func drained() -> bool:
	return (_client == null or _client.outgoing.is_empty()) and _rejected.is_empty()

func send(messages: Array[Dictionary]) -> void:
	_client.queue(messages)
	_client.flush()

func accept_reconnection() -> void:
	disconnected = false
	protocol.disconnect_client()

func shutdown(messages: Array[Dictionary]) -> void:
	_listener.stop()
	_closing = true
	if _client != null: _client.queue(messages)
	poll()

## Report received traffic so the CLI only sleeps while idle.
func poll() -> bool:
	var received := false
	while _listener.is_connection_available():
		received = true
		var peer := Connection.new(_listener.take_connection())
		if _client != null or protocol.closed or disconnected:
			peer.queue([SimulationProtocol.error("busy", "已有客户端连接。")])
			_rejected.append(peer)
		else:
			_client = peer
			_client.queue([protocol.hello()])
	for peer in _rejected.duplicate():
		peer.stream.poll()
		if peer.stream.get_status() == StreamPeerTCP.STATUS_CONNECTED: peer.flush()
		if peer.outgoing.is_empty() or peer.stream.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			peer.stream.disconnect_from_host()
			_rejected.erase(peer)
	if _client == null: return received
	_client.stream.poll()
	if _client.stream.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		disconnected = true
		_client.stream.disconnect_from_host()
		_client = null
		return true
	if _closing:
		_client.flush()
		if drained(): stop()
		return received
	var available := _client.stream.get_available_bytes()
	if available > 0:
		var read := _client.stream.get_partial_data(available)
		if read[0] != OK:
			disconnected = true
			_client.stream.disconnect_from_host()
			_client = null
			return true
		received = true
		_client.incoming.append_array(read[1])
		var newline := _client.incoming.find(10)
		while newline >= 0 and not protocol.closed:
			var bytes := _client.incoming.slice(0, newline)
			_client.incoming = _client.incoming.slice(newline + 1)
			if valid_utf8(bytes): _client.queue(protocol.receive(bytes.get_string_from_utf8()))
			else: _client.queue([SimulationProtocol.error("malformed_json", "消息必须使用有效 UTF-8。")])
			newline = _client.incoming.find(10)
	_client.flush()
	return received

func stop() -> void:
	_listener.stop()
	if _client != null:
		_client.stream.disconnect_from_host()
		_client = null
	for peer in _rejected: peer.stream.disconnect_from_host()
	_rejected.clear()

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
