"""Windows signal fallback is exercised on the host without sending it real interrupts."""
import asyncio
import json
import signal
import socket
from types import SimpleNamespace
import pytest
from pysim.gateway import __main__ as entry


@pytest.mark.parametrize('interrupt', [signal.SIGINT, signal.SIGTERM])
def test_panel_without_loop_signal_handlers_starts_and_stops(interrupt, monkeypatch, tmp_path, capsys):
    previous = {name: signal.getsignal(name) for name in (signal.SIGINT, signal.SIGTERM)}
    handlers = {}
    registrations = []

    def register(name, callback):
        registrations.append((name, callback))
        handlers[name] = callback

    async def check():
        started = asyncio.Event()
        gateways = []

        class Panel(entry.Gateway):
            async def start(self, *args):
                await super().start(*args)
                gateways.append(self)
                started.set()

        def unsupported(*_args):
            raise NotImplementedError

        current = {name: signal.getsignal(name) for name in previous}
        with monkeypatch.context() as patch:
            patch.setattr(entry.signal, 'signal', register)
            patch.setattr(entry, 'Gateway', Panel)
            patch.setattr(asyncio.get_running_loop(), 'add_signal_handler', unsupported)
            args = SimpleNamespace(mode='manual', record=None, config=tmp_path / 'gateway.json', language=None, sim_port=0, listen=0, panel=0)
            task = asyncio.create_task(entry.run(args))
            try:
                await asyncio.wait_for(started.wait(), 5)
                ready = json.loads(capsys.readouterr().out)
                assert ready == {'type': 'ready', 'host': '127.0.0.1', 'sim_port': gateways[0].sim_port, 'port': gateways[0].port, 'panel': gateways[0].panel_url(), 'mode': 'manual'}
                handlers[interrupt](interrupt, None)
                await asyncio.wait_for(task, 5)
                for port in (ready['sim_port'], ready['port'], int(ready['panel'].split(':')[-1].rstrip('/'))):
                    with socket.socket() as sock:
                        sock.bind(('127.0.0.1', port))
            finally:
                if not task.done():
                    task.cancel()
                    with pytest.raises(asyncio.CancelledError): await task

            assert len(registrations) == 4 and handlers == current

    asyncio.run(check())
    assert {name: signal.getsignal(name) for name in previous} == previous


def test_loop_signal_handlers_are_removed_on_failure():
    callbacks = {}
    removed = []

    class Loop:
        def add_signal_handler(self, name, callback): callbacks[name] = callback
        def remove_signal_handler(self, name): removed.append(name)

    stop = asyncio.Event()
    with pytest.raises(RuntimeError, match='startup failed'):
        with entry.shutdown_signals(Loop(), stop):
            callbacks[signal.SIGTERM]()
            assert stop.is_set()
            raise RuntimeError('startup failed')
    assert removed == [signal.SIGINT, signal.SIGTERM]
