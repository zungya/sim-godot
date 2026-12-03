# 打包与平台说明

[文档导航](README.md) · [开发与验证](development.md)

这份文档说明如何生成 Windows 与 macOS 的可分发目录，以及使用者需要安装什么。当前只在 macOS 上构建和验证，Windows 包尚未运行验证。

## 在 Mac 上打包

安装 Godot **4.7.2** 和相同版本的[官方导出模板](https://godotengine.org/download/archive/4.7.2-stable/)。在 Godot 的 Editor > Manage Export Templates 中安装 `.tpz`；macOS 的标准位置为 `~/Library/Application Support/Godot/export_templates/4.7.2.stable/`。打包脚本还需要 Python 3（已有 uv 时可用 `uv run --no-project python tools/package.py all`）。

```sh
python3 tools/package.py all
python3 tools/package.py windows
python3 tools/package.py macos
# 路径查找与 verify.sh 相同：SIM_FRONT_GODOT、PATH 中的 godot、标准 macOS 安装路径。
SIM_FRONT_GODOT=/Applications/Godot.app/Contents/MacOS/Godot python3 tools/package.py all
```

脚本使用仓库的 `export_presets.cfg`，导出 release 包，再复制 pysim 和简短的使用说明。Windows 为 x86_64，macOS 为 universal（arm64 + x86_64），使用临时签名（ad-hoc），不公证。为 universal 导出启用了 ETC2 / ASTC 纹理导入，保留桌面纹理格式。导出时保留文本场景 / 资源（`editor/export/convert_text_resources_to_binary=false`）：4.7.2 的二进制转换会丢掉嵌套在实例化 Dock 下的页面；GDScript 仍使用编译后的 token 导出。生成目录 `build/` 同时由 Git 和 Godot 忽略；模板不入库。失败的构建不替换已有包；成功重建某个平台时替换该平台目录，先另存其中的个人文件。

运行资源包排除 `tests/`、`tools/`、`docs/`、`pysim/` 和 `build/`。pysim 是独立的磁盘目录，不嵌入 PCK：

```text
build/windows/                    build/macos/
  sim-front.exe                     sim-front.app/
  sim-front.pck                     pysim/
  [Godot 导出的运行库，如有]             pyproject.toml
  pysim/                              uv.lock
    pyproject.toml                    src/pysim/...
    uv.lock                         README.txt
    src/pysim/...
  README.txt
```

pysim 只复制 `pyproject.toml`、`uv.lock` 和 `src/`，排除 `.venv`、测试和 Python 缓存。分发时保留整个平台目录；可用 Finder 压缩 macOS 目录，或用 `ditto -c -k --keepParent build/macos build/sim-front-macos.zip` 保留 app 的可执行权限。

## 使用导出包

直接打开 `sim-front.exe` 或 `sim-front.app`，进入项目管理页，不需要 Python 或 Godot 编辑器。Windows 程序没有签名；检查来源后可在 SmartScreen 的 More info 中选择 Run anyway，组织策略可能禁止。macOS app 未公证；检查来源后可在 System Settings > Privacy & Security 中选择 Open Anyway。详见 Godot 的 [macOS 导出说明](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_macos.html)。

使用 Monitoring Panel 时，先[安装 uv](https://docs.astral.sh/uv/getting-started/installation/)，再在 Settings > Run > uv path 选择其绝对路径，例如 Windows 的 `C:/Users/<用户名>/.local/bin/uv.exe`（uv 安装脚本的默认位置）或 macOS 的 `/opt/homebrew/bin/uv`。首次使用时，如没有兼容的 Python，uv 会自动下载；需要网络，且 `pysim/` 可写以创建 `.venv`。编辑器启动 uv 时使用 `--no-dev --locked`，不安装测试依赖；不需要为面板安装 torch。

面板是 `pysim.gateway`，与 Python 仿真放在同一个包里。编辑器只用这个包启动面板，面板还可以启动 Python 仿真；Godot 仿真和 Python 仿真仍各自运行，通过面板接入外部程序。源码版从 `res://pysim` 定位；Windows 导出从 exe 旁定位；macOS 导出从 `.app` 旁定位，不能把它放进 `Contents/MacOS`。

如果只需直接启动包里的面板（这条命令不会打开浏览器）：

```sh
uv run --project /path/to/package/pysim --no-dev --locked python -m pysim.gateway
```

默认监听本机端口 5577 / 5578 / 8765；有冲突时用 `--sim-port`、`--listen`、`--panel` 选择空闲端口。面板设置默认在 `~/.config/sim-front/gateway.json`，可以用 `--config /path/to/gateway.json` 隔离。命令行启动面板默认英文；编辑器启动的面板跟随编辑器语言。

## 以后在 Windows 上导出

安装 Godot 4.7.2 Windows 版及其官方模板，用仓库中的 Windows Desktop 预设导出；保持外置 PCK，不更改预设的资源排除项。可在 PowerShell 中执行：

```powershell
New-Item -ItemType Directory -Force build/windows | Out-Null
New-Item -ItemType File -Force build/.gdignore | Out-Null
& 'C:/tools/Godot/Godot_v4.7.2-stable_win64.exe' --headless --path . --export-release 'Windows Desktop' 'build/windows/sim-front.exe'
```

Mac 打包脚本本身只支持 Mac。在 Windows 手动按上面的目录结构复制 `pysim/pyproject.toml`、`pysim/uv.lock`、`pysim/src/` 和 `tools/package-readme.txt`（重命名为 `README.txt`）；不要复制 `.venv`、`__pycache__`、`.pyc` 或测试。保留导出器生成的所有运行库。

## Windows 开发与待验证项

开发需要 Godot 4.7.2 Windows 版、uv、Node.js、Git for Windows（含 Git Bash）。在 Git Bash 中可以尝试运行现有脚本；这条流程尚未在 Windows 验证，不保证现有所有测试的 Unix 工具调用都可用：

```sh
SIM_FRONT_GODOT='C:/tools/Godot/Godot_v4.7.2-stable_win64.exe' \
SIM_FRONT_NODE='C:/Program Files/nodejs/node.exe' ./tools/verify.sh --native
```

迁移到 Windows 后逐项验证：

- exe / PCK 加载、D3D12 驱动、项目管理页、建图、保存 / 重读、分析、底图导入和 Ctrl 快捷键。
- uv 路径选择、首次安装 Python、面板 ready、自动打开浏览器、仿真连接、网页启动 pysim；路径带空格 / 中文时同样可用。
- Ctrl+C 中断正常退出；编辑器停止面板、关闭项目、退出应用时 `taskkill /PID … /T /F` 回收 uv 和全部 Python 子进程，端口释放；验证当前账户权限和本机安全策略。
- 文档 / 用户目录默认值、英文 / 中文 uv 提示、SmartScreen 提示与运行库是否齐全。
- Git Bash 验证流程，以及 Windows 上 Python 的完整测试。本次只在 Mac 模拟信号处理不支持的分支，核对 Windows 停止命令和路径选择，没有运行 Windows 程序。

已知限制：Godot 原生支持以外、需要 `sips` 解码的图片格式只在 macOS 可读；Windows 请先转成 PNG / JPEG / WebP / SVG 等支持格式。详见[开发与验证](development.md)。

当前锁文件中 Linux 才会安装相应 CUDA 依赖，Windows 上 PyPI 的 torch 是 CPU 版本，`uv sync --extra torch` 不会直接启用 RTX GPU。以后需要 GPU 时，在 pysim 与独立的 sim-rl 仓库分别按 [PyTorch 官方安装选项](https://pytorch.org/get-started/locally/) 配置 Windows CUDA 包源及匹配的 NVIDIA 驱动，再重新锁定和验证；本次没有修改任一仓库的 CUDA 配置。分析仍用 CPU 工作线程，不涉及大核调度、GPU 或 Docker。
