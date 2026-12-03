# portability：双平台导出包与 Windows 已知问题修复

- 任务 ID：portability
- 日期：2026-12-03（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：执行完成，待 Claude Code 验收
- 依据：[已确认计划](011-portability-plan.md)（95fb250）及用户执行指令
- Git 基线：95fb250（实现基线 0384c29）
- 审查目标：代码、文档与本报告同提交；实际 head 由本报告的引入提交确定
- 下一接手者：Claude Code

## 完成与证据

| AC | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC-P1 | 新增 Windows Desktop x86_64 / macOS universal release 预设、`tools/package.py` 与包内 README；pysim 外置，只复制 pyproject、锁文件与源码 | 在 Mac 实际运行 `python3 tools/package.py all`；解析两个 PCK 目录并列出全部文件；没有 tests / tools / docs / pysim / build 资源 | 已完成 |
| AC-P2 | 包内 pysim 可直接启动面板；不安装 dev 依赖，不启动浏览器 | 从 `build/macos/pysim` 用 uv `--no-dev --locked` 启动；临时配置、临时 venv 和三个空闲端口；ready 后 SIGTERM，退出 0，三个端口可重新绑定 | 已完成 |
| AC-P3 | `RuntimePaths` 统一定位：源码 res://pysim，Windows exe 旁，macOS .app 旁；缺失目录沿用原错误 | portability 套件覆盖三种路径及带空格的路径；实际 macOS .app 显示 `sim-front — Project Manager`，退出 0，无错误 | 已完成 |
| AC-W1 | 不支持 asyncio 信号接口时用 signal.signal + loop.call_soon_threadsafe；退出恢复处理器；Windows terminate / kill 使用 taskkill /PID … /T /F；Unix 仍用 SIGTERM | 新 pysim 测试在真实面板上模拟不支持的接口，分别触发 SIGINT / SIGTERM 并验证 ready、释放端口与恢复处理器；另测异常清理；现有 CLI SIGTERM 回归通过。GDScript 核对 Windows / macOS / Linux 停止命令，不执行 Windows 命令 | 已完成 |
| AC-W2 | 项目目录与 uv 文件选择器不依赖 HOME，优先 Documents，后备 USERPROFILE / 系统文档父目录 / Godot 用户目录；uv 提示按平台选择完整英文，补中文 PO | portability 套件检查目录优先级、缺失目录回退、当前目录存在，以及三平台提示和译文；现有 settings / project_manager / i18n 真实控件检查通过，settings / i18n 的 native 检查也通过 | 已完成 |
| AC-D1 | 新增 [打包与平台说明](../../packaging.md)，同步首页、文档导航、development 与 architecture 的路径和停止说明 | 包结构、Mac 脚本、Windows 手动导出与 Git Bash 示例、uv / Python、未验证清单、sips 与 torch / CUDA 限制均已说明 | 已完成 |
| AC-G1 | 完整 verify --native 与 diff 检查 | 130 个 PASS（含 47 个 native）；pysim 755 passed，177.99 秒；0 failed suites；工作区和暂存区 diff --check 均通过 | 已完成 |

## 导出包与构建环境

构建工具为本机 Godot `4.7.2.stable.official.ed1daf0bf`。从官方 release 安装对应模板至 `~/Library/Application Support/Godot/export_templates/4.7.2.stable/`。下载的模板 SHA-256 为 `f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011`，与官方发布元数据一致。模板、构建包、探针与日志均未入库。

实际交付目录（均在本机仓库根目录下）：

| 平台 | 顶层内容 | 文件数 / 总字节 | PCK |
| --- | --- | --- | --- |
| Windows | `build/windows/{sim-front.exe,sim-front.pck,pysim/,README.txt}` | 36 / 128,687,052 | 473 项，19,007,164 字节 |
| macOS | `build/macos/{sim-front.app/,pysim/,README.txt}` | 43 / 190,804,320 | 473 项，19,007,164 字节 |

- Windows exe 由 `file` 确认为 PE32+ GUI x86-64；没有运行它，也没有用 Wine 或 Windows VM。
- macOS 的 `lipo -archs` 为 `x86_64 arm64`；`codesign --verify --deep --strict` 通过，属于 ad-hoc，未公证。只在本机 Apple Silicon 上启动，没有验证 Intel Mac。
- 每份外置 pysim 共 33 个文件，逐文件与仓库的 pyproject、uv.lock、src 比较相同，无 .venv、缓存、测试或 torch。启动面板的临时 venv 放在临时目录，未污染分发目录。
- `build/.gdignore` 在构建前创建，`/build/` 加入 Git 忽略。脚本仅在构建完整目录后替换同平台旧包；失败保留旧包。

## 实现说明与范围核对

`project.godot` 的两项构建配置是实际导出所需的补充：

1. universal 模板要求开启 `textures/vram_compression/import_etc2_astc`，否则导出器直接拒绝 arm64 / universal。
2. 关闭 `editor/export/convert_text_resources_to_binary`，保留原始文本场景 / 资源。实际导出探针证明，默认二进制转换后 LeftDock 中嵌在 DockTabs 实例下的 SceneTreePanel、AnalysisTimelinePanel、FileSystemPanel、ResourceHint 消失，源码实例化有这些节点；改为保留文本资源后实际 app 无错误并进入项目管理页。GDScript 仍编译导出，未改变 UI 逻辑或用户 JSON 格式。

GatewayController 两处目录使用同一个定位器；uv 命令增加 `--no-dev --locked`，避免分发包启动面板时安装测试依赖或更新锁文件。相应启动器命令断言同步，其他行为不变。

用户原有未提交的 `locale/fallback="en"` 删除保持原样，未纳入提交；导出包按当前工作区构建，包含该本地配置差异。仿真内核、场景模型、分析代码、导出格式、协议、schema、pysim 锁文件与 CUDA 配置均未修改，也未修改 sim-rl。

## 验证与日志

所有产物集中在 `.godot/portability/`：

- `package.log`、`templates-sha256.txt`：实际导出与模板校验。
- `windows-pck-files.txt`、`macos-pck-files.txt`：PCK 完整目录；`*-bundle-files.json`：包内完整文件清单、大小与 SHA-256；`bundle-summary.json`：汇总。审计脚本为 `audit_packages.py`。
- `mac-smoke.log`、`mac-smoke-result.log`、`mac-smoke-windows.json`：实际 release app 窗口标题与退出结果；`smoke_mac.py` 只为该子进程使用临时 HOME，真实用户设置不变。
- `panel-smoke.json`、`panel-smoke-stderr.log`：包内面板 ready、退出码与端口释放。端口为 52166 / 52167 / 52168；配置与 venv 用临时目录。
- `verify-portability.log`：13 checks，0 failures。
- `signals.log`：新增信号测试与现有 CLI SIGTERM，4 passed。
- `verify-headless.log`：`SIM_FRONT_NODE=/Users/zungya/.nvm/versions/node/v25.9.0/bin/node ./tools/verify.sh` 全部通过；pysim 755 passed，181.39 秒，含真实 Godot 对拍。
- `verify-native.log`：用户解锁后实际运行 `SIM_FRONT_NODE=/Users/zungya/.nvm/versions/node/v25.9.0/bin/node ./tools/verify.sh --native`（用临时 caffeinate 防止休眠），130 个 PASS，含 47 个 native，pysim 755 passed / 177.99 秒，完整流程退出 0。各套件日志复制到 `verify-native-suite-logs/`；开始时屏幕状态记录在 `native-screen-state.txt`。完整 native 流程在确认解锁后启动。
- `settings-before.json`、`settings-after.json` 完全相同：真实 `user://settings.cfg` 的 SHA-256 为 `7111179c2fd0d27f3f7814e367025fc0e5269e3197a53c0189bbfc053153a170`，大小 69 字节，mtime_ns 为 `1796276420062641763`；`~/.config/sim-front/` 前后均不存在。
- `git diff --check` 与 `git diff --cached --check` 通过。核对基线以来 analysis、sim、scene、pysim kernel / protocol / schema、协议 schema、pysim pyproject / uv.lock 均无差异。

自动测试不打开真实浏览器；实际 app 仅打开项目管理页，没有启动其面板按钮。未关闭用户的 Godot 编辑器。Windows 执行、实际 Windows Ctrl+C / 进程树回收、D3D12、SmartScreen 和 Git Bash 验证留给后续迁移，已列入正式文档；本任务不把 Mac 上的分支模拟当作 Windows 运行通过。

## 交接

交 Claude Code 按 AC-P1–P3、AC-W1–W2、AC-D1、AC-G1 审查代码、包和日志。未推送；计划未改。
