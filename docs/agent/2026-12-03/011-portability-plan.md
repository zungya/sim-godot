# portability：准备 Windows 与 macOS 导出包，面板与 pysim 适配 Windows

- 任务 ID：portability
- 日期：2026-12-03（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：已确认，待执行（单阶段）
- 依据：用户需求与四轮问答（见下）
- Git 基线：0384c29
- 下一接手者：Codex

## 用户需求

最初的需求：

> 当前有做过windows适配吗，比如godot打包成win版本是否可行，另外能否做到在win中申请cpu中的大核去跑分析。另外关于pysim和监控面板的部分，本项目最好也做一个docker环境便于它人使用，后续强化学习部分需要使用更好的gpu去进行

问答后确定的范围：

> 既然如此，那么分析任务还是按照原来的依赖cpu完成好了，pcore的加速并行构建暂时不做。然后simrl的cuda配置也不动，后续在win上可以自行调整为gpu的，目前构建能适配win的导出就可以了，当然mac的也要留着。也做出对应不同平台的方便后续打包。

问答中的其他要点：

- 用户有 Intel 12 代以上、带 RTX 4090 的 Windows 电脑，但**当前不在 Windows 上测试**：先在 Mac 上尽量完善并推送，以后再迁移到 Windows。
- 希望 Godot、监控面板、pysim 有适配 Windows 的版本，方便以后迁移。

## 现状（检查结果）

### Windows

- **可行性：** 编辑器是纯 GDScript，没有原生代码，可以在这台 Mac 上导出 Windows 和 macOS 版本。但仓库没有导出预设（export_presets.cfg），本机也没有安装 4.7.2 的导出模板。
- **已有的 Windows 处理：**
  - Ctrl 代替 Command（map_view.gd:178–185、editor_actions.gd:48–49）；
  - Windows 渲染驱动为 D3D12（project.godot:38）；
  - 停止子进程有 Windows 分支（child_process.gd:58）；
  - Windows 上跳过可执行权限检查（setting_spec.gd:50）；
  - .gitattributes 统一 LF 行尾。
- **发现的问题：**
  1. **面板在 Windows 上大概率无法启动：** pysim/src/pysim/gateway/__main__.py:25 用 `loop.add_signal_handler` 注册 SIGINT / SIGTERM。Windows 的 asyncio 不支持这个调用，会抛出 NotImplementedError。
  2. **导出版本找不到 pysim：** gateway_controller.gd:52、80 用 `ProjectSettings.globalize_path("res://pysim")` 定位 pysim。导出后 res:// 在打包文件里，磁盘上没有这个目录，面板会报「pysim directory not found」。
  3. **停止面板可能留下 Python 进程：** Windows 分支直接结束 uv 进程（child_process.gd:58、63），uv 启动的 Python 子进程是否随之退出未知。
  4. **默认目录依赖 HOME：** project_manager.gd:96、settings_window.gd:68 读取 HOME 环境变量，Windows 通常没有设置。
  5. **uv 路径提示只有 macOS 示例：** local_settings.gd:26 的提示写的是 /opt/homebrew/bin/uv。
  6. **部分图片格式只在 macOS 可读：** basemap_loader.gd:52 用 macOS 的 sips 解码 Godot 不支持的格式，Windows 上这些格式会被拒绝。本任务保持现状，写进文档。
- **开发工具：** tools/verify.sh 是 bash 脚本，默认的 Godot 路径是 macOS 的（verify.sh:37），可以用 SIM_FRONT_GODOT 指定。Windows 上也许能用 Git Bash 运行，未验证。

### 监控面板与 pysim 的关系

- **运行时彼此独立，各是一个进程：**
  - 仿真（Godot 编辑器、Godot 命令行运行器或 pysim）接入面板的仿真端口 5577；
  - 外部程序接入面板的外部程序端口 5578；
  - 仿真和外部程序不直接相连。pysim 是与 Godot 内核等价的仿真环境，面板对两者一视同仁。
- **代码在同一个 Python 包里：** 面板是 pysim 的子包 pysim.gateway。
  - 它复用 pysim 的协议模块，检查和记录消息；
  - 网页上可以上传场景、启动一个 pysim 仿真进程：先用 pysim 校验场景，再运行 `python -m pysim connect`（server.py:412–436）；
  - sim-rl 也用 `python -m pysim.gateway` 启动面板（sim-rl 的 launch.py:66）。
- **对本任务的影响：** 包里放在程序旁的 pysim 目录，实际是为了运行面板，Python 仿真随之一起放入。整个包约 356 KB 纯 Python，没有依赖，面板约占一半。

### 监控面板何时打开浏览器

面板进入就绪状态时，编辑器总会打开浏览器（gateway_controller.gd:159、180），只有测试会替换掉打开网页的函数。所以试运行导出包时，不从导出的编辑器启动面板，改为直接用 uv 运行包里的 pysim 面板（见 AC-P2）。

### CUDA（本任务不改，只写进文档）

- uv.lock 中 CUDA 相关的依赖都只在 Linux 上安装（`sys_platform == 'linux'`，CUDA 13）。
- Windows 的 torch 来自 PyPI，包大小 124 MB，是 CPU 版本。所以在 Windows 上运行 `uv sync --extra torch` 得到的 torch 用不了 RTX 4090。
- 同级仓库 sim-rl 自行声明 torch，由它自己的 uv.lock 解析。
- 以后需要 GPU 时，在 pysim 和 sim-rl 中把 Windows 上的 torch 改为 PyTorch 官方的 CUDA 包源，NVIDIA 驱动要支持所选的 CUDA 版本（CUDA 13 需要 580 或更新）。

## 需求与决策

| ID | 问题 | 决定 |
| --- | --- | --- |
| D1 | 两个平台的导出包 | 在 Mac 上用同一套导出预设和一个打包脚本，生成 Windows 与 macOS 两个包，pysim 放在包里、程序旁边，方便以后打包 |
| D2 | Windows 修改 | 只改上文已确认的问题；需要在 Windows 上运行的验证留到迁移时 |
| D3 | 分析与大核 | 保持现状：分析在 CPU 上，用一个工作线程；不做大核、多核或 GPU 加速 |
| D4 | CUDA | pysim 和 sim-rl 都不改；文档注明 Windows 上的 torch 是 CPU 版本，以后需要 GPU 时自行更换包源 |
| D5 | Docker | 本任务不做 |
| D6 | 面板与 pysim 是否拆成两个包 | 不拆，用户确认。理由：<br>① 不影响以后为强化学习在 pysim 内大量并行或复制仿真环境：训练只加载仿真模块，实测 `import pysim` 与 `pysim.rl.BatchEnv` 不会加载 pysim.gateway；面板只用 Python 标准库，不给训练环境增加依赖；<br>② 面板本来就是监控和调试用的中转站，每个实例只接一个仿真和一个外部程序，不在训练的数据通路上；需要观察某次运行时，按运行各开一个面板、各用一组端口，sim-rl 已经这样做；<br>③ 拆分要改测试、文档、编辑器的启动命令和 sim-rl 的启动器，却不改变使用者能做的事 |

## 范围与行为

- **导出预设：** export_presets.cfg 增加两个预设，都只导出运行需要的资源，排除 tests/、tools/、docs/ 等：
  - Windows Desktop：x86_64；
  - macOS：universal（Apple Silicon 和 Intel 都能运行），临时签名（ad-hoc），不公证。
- **打包脚本：** tools/ 下新增一个在 Mac 上运行的打包脚本，可以选择目标平台（Windows、macOS 或全部）。Godot 路径沿用 verify.sh 的 SIM_FRONT_GODOT 约定。输出到 build/<平台>/，内容包括：
  - 程序：Windows 为 exe 与打包文件，macOS 为 .app；
  - 程序旁的 pysim 目录：只放运行面板需要的内容（pyproject.toml、uv.lock、源码），不含 .venv、缓存和测试；
  - 给使用者的简短说明，包括：
    - pysim 目录里是监控面板和它可以启动的 Python 仿真，编辑器只用它运行面板；
    - 需要安装 uv；首次启动面板时 uv 会下载 Python；
    - macOS 未公证、Windows 未签名时，首次打开会被系统拦下，以及打开的方法。

  build/ 不入库，也不被 Godot 导入。导出模板按 Godot 官方方式安装到本机，不入库。
- **导出版本找到 pysim：** 编辑器内运行仍用 res://pysim。导出版本使用程序旁的 pysim 目录：Windows 为 exe 所在目录，macOS 为 .app 所在目录。找不到时沿用现有的失败提示。
- **面板在 Windows 上的启动与停止：**
  - 事件循环不支持 `add_signal_handler` 时，面板改用可用的方式响应中断，正常启动；
  - 在 Windows 上停止面板时，编辑器结束 uv 及其全部子进程（整个进程树），不留下 Python 进程；macOS / Linux 仍用 SIGTERM，行为不变。
- **默认目录与提示：** 默认目录不依赖 HOME（Windows 上用用户目录或文档目录）；uv 路径提示按平台给出示例，新增文字补 zh_CN 条目。
- **打包与平台说明：** 新增一份文档，位置由 Codex 按 docs/README.md 的分类决定。内容包括：
  - 如何打包：在 Mac 上运行脚本；以后在 Windows 上用同一套预设导出，再按脚本的规则放入 pysim；
  - 包的结构，以及使用者需要安装的软件；
  - 在 Windows 上开发和验证需要的软件：Godot 4.7.2 Windows 版、uv、Node.js、Git for Windows；如何运行 verify.sh，例如在 Git Bash 中设置 SIM_FRONT_GODOT；
  - 本任务没有在 Windows 上验证的项目清单；
  - 已知限制：sips 图片格式只在 macOS 可读；Windows 上 PyPI 的 torch 是 CPU 版本，需要 GPU 时在 pysim 与 sim-rl 中改用 PyTorch 的 CUDA 包源。
- **不做：** 代码签名与公证、修改 exe 图标、Windows 版验证脚本、Linux 包、Docker、CUDA 包源、大核与加速。

### Python 仿真

不涉及：不改仿真语义、导出格式、协议、观测和 schema，不需要扩展对拍。pysim 只改面板入口在 Windows 上的中断处理，同步 pysim 测试；命令行输出保持英文。

## 验收标准

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC-P1 | 在 Mac 上运行打包脚本，生成 Windows 与 macOS 两个包，内容符合「打包脚本」一项；打包文件中没有 tests/、tools/、docs/ | 实际运行，列出包内文件 |
| AC-P2 | 包里的 pysim 可以直接运行面板：在 Mac 上用 uv 从 macOS 包的 pysim 目录启动面板，输出 ready 行后正常停止 | 实际运行，使用临时设置文件，不打开浏览器 |
| AC-P3 | 导出版本从程序旁找 pysim（Windows 为 exe 所在目录，macOS 为 .app 所在目录），编辑器内运行仍用 res://pysim；macOS 包能在这台 Mac 上启动到项目管理页 | 自动测试；实际启动 macOS 包 |
| AC-W1 | 事件循环不支持信号处理时，面板仍能启动并正常停止；Windows 上停止面板会结束整个进程树；macOS / Linux 的行为不变 | pysim 测试（模拟不支持的情况）；GDScript 测试核对各平台使用的停止方式 |
| AC-W2 | 默认目录不依赖 HOME；uv 提示按平台给出示例，中文条目齐全 | 测试与审查 |
| AC-D1 | 打包与平台说明包含「打包与平台说明」一项列出的全部内容 | 审查 |
| AC-G1 | `./tools/verify.sh --native` 全部通过，`git diff --check` 通过 | 实际运行 |

## 交接

- 交 Codex 执行。单阶段，完成后写执行汇报，与代码一起以 `[Codex][execute] portability: …` 提交，交 Claude Code 验收。
- 测试与试运行不写真实的 settings.cfg 和 ~/.config/sim-front/，前后核对哈希与修改时间；不打开浏览器。
- 导出模板（约 1 GB）装到本机的 Godot 目录，生成的包放在 build/，都不入库。
- project.godot 中用户尚未提交的修改不纳入提交。
- 不推送。
