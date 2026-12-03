sim-front
=========
Keep this directory together. On Windows run sim-front.exe (with sim-front.pck
and the supplied runtime DLLs). On macOS open sim-front.app. Keep pysim beside
the executable / .app, not inside the macOS application bundle.

The editor runs without Python. To use Monitoring Panel, install uv:
https://docs.astral.sh/uv/getting-started/installation/
Select the absolute uv executable path in Settings > Run. uv installs the
required Python automatically on first use if no compatible Python is present;
this needs network access and a writable bundle directory for pysim/.venv.

pysim contains both the monitoring panel and the Python simulation it can
launch. The editor uses it to start the panel. The panel uses only Python's
standard library; torch is optional and is not needed for the panel.

This macOS app is ad-hoc signed, not notarized. If Gatekeeper blocks it, after
checking the source use System Settings > Privacy & Security > Open Anyway.
The Windows app is unsigned. If SmartScreen blocks it, after checking the source
use More info > Run anyway (your organization's policy may prevent this).
The Windows package has not been run on Windows. Execution, interrupt and
process-tree shutdown must be checked on a Windows machine before deployment.

See docs/packaging.md in the source repository for build instructions and the
Windows checklist. Godot-unsupported image formats that need macOS sips cannot
be imported on Windows; use PNG/JPEG/WebP/SVG instead. CUDA is not configured.
