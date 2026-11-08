#!/usr/bin/env python3
"""Standard-library sim-protocol v5 client for the panel's external program port; --editor ends after one episode."""

import argparse
from fractions import Fraction
import json
import random
import socket


def send(stream, message):
    stream.write((json.dumps(message, ensure_ascii=False, separators=(",", ":")) + "\n").encode("utf-8"))
    stream.flush()


def receive(stream):
    line = stream.readline()
    if not line:
        raise ValueError("Server disconnected before the expected reply")
    message = json.loads(line)
    if message["type"] == "error":
        raise ValueError(f"{message['code']}: {message['message']}")
    return message


def play(stream, request, steps, seed, units):
    rng = random.Random(seed)
    decisions = 0
    while decisions < steps and request["type"] == "request":
        choices = {}
        for agent in request["agents"]:
            enabled = [row["name"] for row in agent["observation"]["actions"] if row["enabled"]]
            choices[agent["character"]] = rng.choice(enabled)
        send(stream, {"type": "actions", "actions": choices})
        request = receive(stream)
        decisions += 1
    if request["type"] == "ended":
        ended = request
    elif request["type"] == "request":
        send(stream, {"type": "end"})
        ended = receive(stream)
    else:
        raise ValueError(f"Expected request or ended, received {request['type']}")
    if ended["type"] != "ended":
        raise ValueError("Expected ended")
    print(f"episode {ended['episode']}: {decisions} decisions, tick {Fraction(ended['time'], units)}, reason={ended['reason']}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=5578, help="Panel external program port")
    parser.add_argument("--steps", type=int, default=10, help="Batched decisions per episode")
    parser.add_argument("--seed", type=int, default=0)
    parser.add_argument("--no-world-state", action="store_true")
    parser.add_argument("--editor", action="store_true", help="End one editor run; CLI defaults to two episodes with reset")
    args = parser.parse_args()
    if not 1 <= args.port <= 65535 or args.steps < 1:
        parser.error("port must be 1..65535 and steps must be positive")
    with socket.create_connection(("127.0.0.1", args.port)) as connection, connection.makefile("rwb") as stream:
        hello = receive(stream)
        if hello["type"] != "hello" or hello["protocol"] != "sim-protocol" or hello["version"] != 5:
            raise ValueError("Unsupported protocol")
        print(f"connected: {hello['scene']['name']}, controlled={','.join(hello['controlled'])}")
        send(stream, {"type": "start", "world_state": not args.no_world_state})
        play(stream, receive(stream), args.steps, args.seed, hello["units_per_tick"])
        if not args.editor:
            send(stream, {"type": "reset"})
            play(stream, receive(stream), args.steps, args.seed, hello["units_per_tick"])
            send(stream, {"type": "close"})
        if stream.readline():
            raise ValueError("Expected disconnect after ending the session")
        print("closed")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError) as exc:
        raise SystemExit(str(exc)) from exc
