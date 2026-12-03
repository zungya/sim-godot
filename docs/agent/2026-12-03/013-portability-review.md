# portability：审查与验收

- 任务 ID：portability
- 日期：2026-12-03（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过
- 依据：[计划](011-portability-plan.md)（95fb250）；[执行汇报](012-portability-execution.md)（2765353）
- Git 基线：95fb250
- 审查目标：95fb250..2765353（单个提交 2765353）
- 下一接手者：用户（任务结束；推送和本地产物清理由用户决定）

## 审查范围

按「不重跑长套件」的约定，读汇报和原始日志并复算，另做抽查。

- **代码：**
  - **RuntimePaths：**
    - 编辑器内运行（`OS.has_feature("editor")`）用 res://pysim；
    - 导出版本用程序旁的 pysim：Windows 为 exe 所在目录，macOS 从 `.app/Contents/MacOS/` 上溯到 .app 所在的目录；
    - 默认目录依次取文档目录、USERPROFILE、文档目录的上级、Godot 用户目录，不再读 HOME。
  - **ChildProcess：** stop_command 按平台给出停止命令。macOS / Linux 仍是 `kill -TERM`；Windows 为 `taskkill /PID … /T /F`。kill() 在 Windows 上也走这条路径，之后读取退出状态；`run()` 超时时的调用同样适用。
  - **pysim 面板入口：** shutdown_signals 先尝试 loop.add_signal_handler，不支持时改用 signal.signal，经 call_soon_threadsafe 通知事件循环；退出时移除或恢复处理器。macOS / Linux 的行为不变。
  - **面板启动命令：** 增加 `--no-dev --locked`。uv run 默认不删除多余的包，开发环境里已装的测试依赖和 torch 不受影响。
  - **uv 路径提示：** 按平台给出示例，新增的两条英文都有中文条目。
  - **导出预设：**
    - Windows：x86_64，PCK 外置，不签名，不改资源；
    - macOS：universal，临时签名（ad-hoc），不公证，bundle ID 为 org.simfront.editor；
    - 两者都排除 tests/、tools/、docs/、pysim/、build/、.agents/。
  - **project.godot：** 新增两项构建配置，理由属实（见下）。提交中的 project.godot 保留了 `locale/fallback="en"`，用户未提交的删除仍只在工作区。
- **两项构建配置：**
  - `textures/vram_compression/import_etc2_astc=true`：universal 导出需要这一项；提交没有改动任何 .import 文件。
  - `editor/export/convert_text_resources_to_binary=false`：Codex 的探针证据成立。从源码加载 left_dock.tscn 时五个页面都在；从二进制转换后的打包加载时 SceneTreePanel 为空，脚本报错。保留文本资源是合理的绕过办法，packaging.md 已写明原因。
- **导出包（我检查了 build/ 中的实际产物）：**
  - **Windows：** sim-front.exe（PE32+ GUI x86-64）、sim-front.pck、pysim/、README.txt。
  - **macOS：** sim-front.app、pysim/、README.txt。`lipo` 显示 x86_64 和 arm64；`codesign --verify --deep --strict` 通过，签名为 adhoc。
  - **PCK 内容：**
    - 两个 PCK 的文件清单相同，共 473 项：editor/ 433 项、.godot/ 导入资源 35 项，另有 project.binary、ICU 数据、图标和字体；
    - 没有 tests/、tools/、docs/、pysim/、build/ 的内容，也没有 .md 或 .py 文件。
  - **pysim 目录：** 两个包都只有 pyproject.toml、uv.lock 和 src，与仓库逐文件相同（比较时排除缓存）。
- **试运行（读日志与脚本）：**
  - **面板：** smoke_panel.py 用 uv `--no-dev --locked` 从 build/macos/pysim 启动面板，使用临时 venv（UV_PROJECT_ENVIRONMENT）、临时配置和三个空闲端口。ready 行正确，SIGTERM 后退出码为 0，端口释放，没有打开浏览器。
  - **macOS 包：** 以临时 HOME 启动实际的 universal app，进入项目管理页后正常退出。
- **原始日志：**
  - **完整验证：** verify-native.log 有 130 个 PASS，0 failed suites，pysim 755 passed；130 份套件日志中没有 SCRIPT ERROR / ERROR。
  - **验证覆盖提交的内容：** 这次没有源码哈希清单，我改为核对时间。native 验证从 19:15:09 开始、19:26:35 结束；改动的源码最后修改于 19:02:02。工作区与提交相同，project.godot 只差用户那一行。所以通过的验证覆盖了提交的内容。
  - **真实设置：** settings.cfg 的哈希、大小和修改时间前后相同，现在仍相同；~/.config/sim-front/ 不存在。
  - **改动边界：** git diff --check 通过。分析、仿真、场景模型、pysim 内核 / 协议 / 场景 / schema、pyproject 与 uv.lock、协议 schema 与格式文档都没有改动；sim-rl 未改。
- **我复跑：** portability 套件 13 checks，0 failures；test_gateway_signals 3 passed。

## 结论

| 项目 | 结论 |
| --- | --- |
| AC-P1 两个平台的导出包 | 通过 |
| AC-P2 包里的 pysim 直接运行面板 | 通过 |
| AC-P3 导出版本定位 pysim，macOS 包能启动 | 通过 |
| AC-W1 面板在 Windows 上的中断处理与进程树停止 | 通过（Mac 上模拟与命令核对；在 Windows 上实际运行按计划留到迁移时） |
| AC-W2 默认目录与 uv 提示 | 通过 |
| AC-D1 打包与平台说明 | 通过 |
| AC-G1 完整验证与 diff 检查 | 通过 |

**portability 验收通过。** Windows 上的实际运行按计划留到迁移时，待验证清单在 [打包与平台说明](../../packaging.md)。

## 需要用户注意

**请重新加载正在运行的 Godot 编辑器。**

- **原因：** 编辑器在 Codex 改动前就已打开，内存里没有新的导出预设和这两项构建配置。
- **风险：** 重新加载前，如果编辑器保存项目设置或打开 Export 对话框，可能用旧内容覆盖 project.godot 和 export_presets.cfg。工作区里 `locale/fallback="en"` 的删除很可能就是这样来的。
- **做法：** 用 Project > Reload Current Project，或重启编辑器。

## 留作以后（本任务未实现）

- **N1：** development.md 的测试表没有列出新增的 portability 套件和 test_gateway_signals.py。
- **N2：** 包内 README 的两处文字：
  - 写着 Windows 版附带「supplied runtime DLLs」，但这次的 Windows 包没有 DLL；
  - Windows 的 uv 示例路径 C:/tools/uv/uv.exe 不是 uv 安装器的默认位置（%USERPROFILE%\.local\bin\uv.exe）。
- **N3：** macOS 的 bundle ID org.simfront.editor 是占位名称，正式分发前可换成自己的反向域名。

## 交接

- 任务完成，未推送。
- 本地产物是否删除，由用户决定：
  - `.godot/portability/`：约 1.3 GB，几乎全是下载的导出模板压缩包（1.28 GB）。模板已经安装到 Godot 目录，这份副本可以删除；
  - `build/`：约 320 MB，是两个平台的包；
  - 安装好的导出模板在 Godot 目录，约 2 GB。以后再打包还需要它，建议保留。
