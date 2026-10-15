# character：阶段 2 验收

- 任务 ID：character
- 日期：2026-10-15（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 2；character 两个阶段全部完成）
- 依据：[计划](014-character-plan.md)（交接时的提交 670e3b8）；[阶段 1 验收单](016-character-phase-1-review.md)；[Codex 阶段 2 执行汇报](017-character-phase-2-execution.md)
- Git 基线：c692d0d7845306001f3c0f99daa2db6e20dbcb72
- 审查目标：d20ea8d（character 阶段 2 执行提交）
- 下一接手者：用户

## 审查范围

c692d0d..d20ea8d 的 16 个文件：

- core：新增 `editor/core/cells/character_vision.gd`，包括遮挡集合、候选格与整数穿格的视线检查。
- UI：MapScene 的视野缓存、填充与轮廓绘制，以及轮廓绘制的复用。
- 测试：新增 character_vision（核心）与 character_vision_ui（界面，含 native 变体）两个套件；character 套件按新的视野底色调整像素期望；verify.sh 登记。
- 文档：scene_format 的「视野计算」、README、architecture、development、roadmap。

逐行阅读视野算法并对照计划的「视野规则」和 AC2.1–AC2.5。另做了三项独立核对：按 scene_format 的文字规则用 Python 重新实现视野计算，与编辑器的结果逐格比对；测量画布每次重绘时缓存检查的开销；在原生窗口截图并取样像素，核对高亮效果。

## 结论

通过。AC2.1–AC2.5 全部满足。character 计划的两个阶段都已验收，任务完成。

| AC | 核对结果 |
| --- | --- |
| AC2.1 | 候选格是自身格、扇形（格心直线距离用整数平方比较，夹角边界包含并留 1e-9 度余量，360° 跳过角度判断）和贴身感知（切比雪夫距离）的并集，范围限制在网格内，结果只读。角度边界只可能出现在 45° 的倍数上，这个余量足以让这些边界被包含 |
| AC2.2 | 遮挡集合只取 kind 非空、IndependentOccupy 为真、Layer 与角色有交集的 terrain 格子。视线检查用整数交叉乘积比较下一条竖线和横线的穿越时刻：相等即恰好穿过格点，此时只有两个旁格都遮挡才阻断；中途经过的遮挡格阻断；起点和终点不参与。线段与方向无关，所以结果对两个端点对称 |
| AC2.3 | 选中且可见的角色才绘制：填充为角色颜色、Alpha 0.16，轮廓 Alpha 0.65，画在选区和标记之下。像素取样确认：门格、墙格正好是原色叠加 16% 红色，门后格子保持底色；视野不受角色不透明度影响。探针点击高亮格时选中的是 Grid，历史不变 |
| AC2.4 | 缓存比较网格大小、角色的位置 / 朝向 / 三个视野参数 / Layer 和实际遮挡集合，相同则复用格集合与轮廓。缓存命中时每次重绘仍要重建一次遮挡集合用于比较：在 100 × 100、5000 个遮挡格的地图上实测约 0.5 毫秒，可以忽略。完整计算在 100 × 100、范围 30、全向时，我测得的中位数约 9.0 毫秒，与汇报一致 |
| AC2.5 | scene_format「视野计算」写明了坐标、候选、遮挡集合、格点规则与对称性。我只依据这段文字写出的 Python 实现，在 260 个随机场景、19,700 个可见格上与编辑器结果完全一致，说明外部程序能照着文档算出相同结果。新套件已登记 verify.sh |

### 独立核对：按文档重新实现

- 编辑器侧：`.godot/character-review/phase2/dump_vision.gd` 用固定种子生成 260 个随机场景，网格 3–30 格见方，用真实事务建立文档，再调用 `CharacterVision.cells`。场景包含 1–4 个地形（墙、门、草地、未加载；随机改 Layer 和 IndependentOccupy），角色的 Layer 有 1、2、4、6 和第 32 位几种，另放 0–2 个其他角色和 camera、object，并特意让 40% 的视野角度落在 45、90、135、180、270、359、360 这些值上。
- 外部侧：`.godot/character-review/phase2/check_vision.py` 只依据 scene_format 的文字，用加倍坐标和精确分数判断线段是否穿过遮挡格内部，并单独检查格点两侧的旁格。实现方式与编辑器的逐格推进不同。
- 结果：260 个场景全部一致，其中有 8,455 个候选格被遮挡、322 个候选格正好落在角度边界上。
- 有效性：分别故意做了三种改错，各自都出现不一致：去掉格点旁格规则（30 个场景不一致）、角度边界改为不含（31 个）、未加载地形也遮挡（15 个）。说明这项比对确实能发现规则上的差异。

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head d20ea8d）：58 个套件共 8476 项检查全部通过；日志中没有 SCRIPT ERROR / ERROR；运行结束后用户数据目录只有引擎目录和 workspace_preview_v5。总数与汇报一致。日志在 `.godot/character-review/phase2/full-native.log`。
- 探针与截图（不纳入 Git，均在 `.godot/character-review/phase2/`）：
  - `probe_vision_ui.gd`：红方角色朝右、范围 9、角度 90、贴身感知 1。门本身可见、门后不可见、两面墙斜角相接处看不过去、身后一格可见；蓝方角色朝左时草地不遮挡；点击高亮格不改变选择以外的任何状态。截图为 `vision_red.png`、`vision_blue.png`。
  - `bench_cache_check.gd`：缓存检查耗时。
- `git diff --check c692d0d..d20ea8d` 与本审查提交的 `git diff --check` 通过，本地 Markdown 链接全部有效。

## 非阻塞说明

1. 阶段 1 验收单提到的朝向三角偏小：选中角色时，视野高亮已经能直接看出朝向；未选中的角色仍然只靠那个小三角。以后如果需要一眼看清所有角色的朝向，可以再加大三角。
