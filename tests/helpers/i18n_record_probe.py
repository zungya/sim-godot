"""Write the real journal with fixed clock values; its bytes never contain UI projections."""
import sys
from pysim.gateway import recording

recording.timestamp = lambda: "2026-12-02T00:00:00.000000+00:00"
journal = recording.Journal(sys.argv[1])
journal.event("probe", "sim_attached")
raw = b'{"type":"error","code":"busy","message":"A simulation is already attached to the panel."}\n'
journal.line("probe", "kernel", "forwarded", raw, recording.parse_message(raw))
journal.close()
