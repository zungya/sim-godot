# run-polish：草稿范围、CLI 吞吐与朝向指示执行汇报

- 任务 ID：run-polish
- 日期：2026-10-16（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：已实现并完成验证，待 Claude Code 验收
- 依据：用户授权执行[run-polish 计划](010-run-polish-plan.md)，计划提交 `c3710b5e3df34bbf42d301eda5a116dd4a755195`；三项范围为 D1、P1–P5
- Git 基线：`c3710b5e3df34bbf42d301eda5a116dd4a755195`
- 审查目标：实现、测试、正式文档、本汇报与索引同提交；真实 head 由本汇报的引入提交解析，不预填自身 SHA
- 下一接手者：Claude Code

## 完成与证据

| AC | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC1 | EditorContext.start_simulation 只对 active 应用草稿；当前地图仍需草稿合法、无 error 诊断；其他地图的合法 / 非法 / 冲突草稿均不动 | simulation_ui 真实 Run / End 按钮，检查当前合法草稿进入运行输入、当前非法草稿拒绝；另一地图同时保留合法文本、坏 JSON 与 SOURCE_CONFLICT，运行前后文本 / base、诊断身份、模型、历史、保存点、dirty、文件与磁盘指纹不变 | 已完成 |
| AC2 | poll 返回是否收到数据 / 新连接；send 同轮尝试非阻塞发送，部分写入继续排队；CLI 仅无输入且队列排空时休眠 1 ms | sim_protocol 76 项（含不再 poll 就能收到新 request、空闲返回值、busy、超过 1 MB 的分片 / 部分写入、确定性与关闭）；sim_runner 30 项；前后各 400 次往返测量及 CPU 采样见下方 | 已完成 |
| AC3 | 朝向三角变长 / 变宽并加深色描边，画在选中圆环之后；人形轮廓、颜色 / 透明度不变，同格缩小并受格宽限制 | 新 character_indicator：headless 5、native 17 项，覆盖四向未选中 / 选中、默认 17 像素格宽的至少 4×5 像素轮廓、边界、同格比例、预览、运行与结束恢复；既有 character 原生颜色 / 透明度检查通过。另人工截图核对 | 已完成 |
| AC4 | README、scene_format、architecture、development 同步；新套件已登记 verify.sh | 完整 --native：73 个套件、9481 项检查、0 失败；资源导入、本地 Markdown 链接与 git diff --check 通过 | 已完成 |

## 吞吐与空闲 CPU 实测

测量脚本 `.godot/run-polish/benchmark.py` 在修改 CLI / server 之前运行 before，修改后运行 after。两次使用同一 Python 标准库客户端、同一份 `.godot/run-polish/benchmark-project`（阶段 3a 手工有效项目的独立副本，含两个 formatInput 角色及 camera / 物品 / 门 / 事件等），同样的 world_state=false 与全 wait 动作序列。每次先预热 20 次，再统计 **400 次决策**，往返从发送完整 actions 到读完下一条 request；p90 为排序后第 360 个样本。

| 版本 | 往返中位数 | p90 | 测量数 |
| --- | --- | --- | --- |
| 修改前 | 13.778396 ms | 14.656583 ms | 400 |
| 修改后 | 6.873479 ms | 7.896166 ms | 400 |

中位数缩短 **50.114%**，吞吐约 **2.0046 倍**，达到至少减半目标。两次各收到 423 条协议消息（hello、初始 request、420 条后续 request、ended），消息记录逐字节相同，SHA-256 均为 `87b0e1467ea38a8ea1f85daea4187b7cce0bf31d651196882660716074b33e86`；每次实际端口不同的 ready 行另存，不参与协议消息比较。

通过 macOS `ps -o time=` 采样运行器进程 CPU 时间，分别在尚无客户端与连接后等 actions 的状态停留约 1.5 秒：

| 状态 | 修改前 CPU / 墙钟 | 修改后 CPU / 墙钟 | 修改后单核占用 |
| --- | --- | --- | --- |
| 等待客户端连接 | 0.040 / 1.505 s | 0.030 / 1.505 s | 约 1.99% |
| 等待 actions | 0.020 / 1.504 s | 0.020 / 1.505 s | 约 1.33% |

等待时未空转占满 CPU。原始 400 个样本、采样值、命令与消息哈希分别在 `before-measurement.json`、`after-measurement.json`；逐字节消息为 `before-transcript.jsonl`、`after-transcript.jsonl`，宿主日志和汇总为 `{before,after}-{host,summary}.log`，均位于 `.godot/run-polish/`。吞吐测量未加入自动测试。

## 朝向与人工核对

17 像素格宽时原半径为 5.95；三角长度 0.7r≈4.17、宽度 0.9r≈5.36 像素，深色描边宽 0.14r，透明度继续使用角色本身的 Alpha。三角最外端及描边约 1.37r；半径另受 0.35 格宽限制，单格不越界；同格半径不超过 0.17 格宽，放在左上角时仍留在该角落内。选中圆环先画，三角和描边后画，放置预览与运行均经过同一入口。

人工运行 `.godot/run-polish/manual_indicator.gd`，原生窗口中创建八名角色：一行四个方向单独一格，另一行四个方向与物品同格。保存并查看 17 像素格宽的未选中、分别选中四方向，以及 50 像素格宽的截图；确认四向朝向可辨、选中圆环未覆盖三角、同格时没有压到物品。原始截图为 `.godot/run-polish/indicator-17px-unselected.png`、`indicator-17px-selected-{up,down,left,right}.png`、`indicator-50px.png`；同名 `-zoom.png` 为 4 倍最近邻放大，仅便于检查原始像素。人工探针不进入 verify，自动测试不输出截图。

## 验证与偏差

最终命令：

```sh
./tools/verify.sh --native
```

Godot **4.7.2**，**45 个 headless、28 个 native 套件，共 9481 项检查、0 失败**；资源导入成功，逐套件日志没有 SCRIPT ERROR / ERROR。最终全量一次通过，聚合日志为 `.godot/run-polish/full-native.log`，逐套件日志为 `.godot/run-polish/verification-final/`，汇总为 `.godot/run-polish/verification-summary.json`。`git diff --check` 与本次修改 Markdown 的本地链接检查通过。

局部检查使用 `./tools/verify.sh --native simulation_ui character sim_protocol sim_runner` 与 `./tools/verify.sh --native character_indicator`。开发期发现旧朝向测试的非朝向取样点落到选中圆环上、预览取像素早于稳定绘制，以及 17 像素格宽下小图标的深色像素不足以稳定测量几何长度；已改用圆环外的反向点、等待完成绘制、同时核对实际角落边界与放大后等比例的三角。最终局部 character_indicator 为 5 / 17 项通过，character 74 / 77 项通过，simulation_ui 57 / 59 项通过。日志保存在 `.godot/run-polish/`。

协议版本仍为 v1，节点 / 项目 / 导出仍为 6 / 6 / 5；没有修改协议状态机、格式、编辑器每秒 4 tick 的节奏或其他图标。计划文件与前序验收记录冻结未改。新增脚本 uid 随资源导入生成；未修改窗口控制或显示设置，不需要 --display。

## 交接

请 Claude Code 以本报告基线到引入提交的真实范围独立验收 AC1–AC4，重点复核其他地图草稿 / 冲突完整保留、CLI 同轮收发与部分写入 / 关闭、前后测量和空闲 CPU，以及默认缩放下四向标记的尺寸、高亮顺序与同格边界。本次交付对应单阶段计划，完成后一次验收。
