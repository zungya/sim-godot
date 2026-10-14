# 阶段 0：基线与测试夹具

## 完成内容

- 初始化项目根目录 Git 仓库；提交 `chore: baseline before refactor`（`4d38321`），标记 `refactor-base`。基线包含源码、测试、文档、资源及完整 fixture；现有 `.gitignore` 已忽略 `.godot/`。
- 在 `AGENTS.md` 标题后逐字插入阶段 0 指定的「重构进行中」段落。
- 新增 `tests/helpers/verify_suite.gd` 及其 `.gd.uid`：提供 `check`、`frames`、`temp_dir`、`finish`。统一计数、失败输出和退出码；结束时递归清理临时目录，包括隐藏内容，符号链接只解除链接。`_finalize` 同时处理直接退出路径。
- 21 个 `tests/verify_*.gd` 全部继承 `VerifySuite`，移除重复计数、`_check`、`_frames`、递归清理和最终打印代码；断言参数及每次等待的实际帧数保持不变。
- `tests/helpers/workspace_fixture.gd` 通过显式传入的套件创建临时目录，移除全局目录列表及重复清理函数。所有预览调用同步传入 `self`；正常结束和提前失败都由套件负责清理。
- 没有修改 `editor/`、现有 `.gd.uid`、验证组列表或仓库 fixture。

## 偏差

- `project` 检查数为 **3107**，比规定基线的 **3105** 多 2。该套件递归扫描全部资源，新增 `verify_suite.gd` 自然增加「资源加载」和「脚本可实例化」两项检查。保留原扫描逻辑和覆盖范围，比为了保持数字而跳过新资源更符合本阶段的机械迁移要求；其余 20 组检查数完全一致。
- 通用规则要求测试只用公共 API，但阶段 0 明确要求只做机械迁移且不改检查内容。原有 15 组测试的私有成员访问保留，按阶段 4 的明确范围统一改写；本阶段没有新增此类访问。

## 验证

基线与迁移后均运行：

```sh
SIM_FRONT_GODOT=/Applications/Godot.app/Contents/MacOS/Godot ./tools/verify.sh
```

两次导入及 21 组检查全部 PASS；迁移后共 4413 项检查、0 失败，统一验证日志没有 `SCRIPT ERROR:` / `ERROR:`。

| 组 | 基线 | 阶段 0 | 结果 |
| --- | ---: | ---: | --- |
| headless | 38 | 38 | PASS |
| project | 3105 | 3107 | PASS（+2，新辅助脚本资源检查） |
| display | 129 | 129 | PASS |
| project_manager | 53 | 53 | PASS |
| basemap_loader | 30 | 30 | PASS |
| grid_calibration | 88 | 88 | PASS |
| grid_window_layout | 45 | 45 | PASS |
| map_tabs | 39 | 39 | PASS |
| workspace_preview | 27 | 27 | PASS |
| scene_layers | 44 | 44 | PASS |
| scene_context | 151 | 151 | PASS |
| terrain_panel | 35 | 35 | PASS |
| terrain_editing | 52 | 52 | PASS |
| terrain_shapes | 35 | 35 | PASS |
| terrain_inspector | 74 | 74 | PASS |
| terrain_occupancy | 42 | 42 | PASS |
| scene_codec | 272 | 272 | PASS |
| project_store | 36 | 36 | PASS |
| node_document_ui | 56 | 56 | PASS |
| scene_documents | 38 | 38 | PASS |
| document_edgecases | 22 | 22 | PASS |

- `verify.sh --native`：未运行。本阶段不修改应用、原生输入或布局，阶段 0 的验收范围仅要求 21 组 headless；原生模式参数及原有等待帧数均已静态核对保留。
- 独立静态复核：21 个套件的完整断言参数和实际等待帧序列与 `refactor-base` 一致；`AGENTS.md` 插入段落与阶段要求逐字一致；`git diff --check` 通过。
- 临时辅助脚本探针（位于 `.godot/refactor/`）：成功 `finish` 退出 0，记录失败后 `finish` 退出 1，直接 `quit` 也清理目录；三种路径均删除嵌套及隐藏文件，并保留链接指向的外部目录和哨兵文件。失败探针有意生成一条错误，日志独立于统一验证日志。
- 日志：`.godot/refactor-baseline.log`、`.godot/refactor-phase-0.log`；探针日志位于 `.godot/refactor/verify_suite_probe_*.log`。

## 验收自查

- [x] 仓库初始化；`refactor-base` 指向完整基线提交。
- [x] `AGENTS.md` 指定段落逐字一致。
- [x] `git diff refactor-base -- editor/` 为空。
- [x] 21 组 headless 全部通过。
- [ ] 每组检查数与基线表完全一致：20 组一致，`project` 增加 2 项，原因见「偏差」。
- [x] 21 个测试文件不再定义重复 `_check` / `_frames` / `_remove_tree`；递归清理仅保留在共享套件中。

## 遗留问题

- 需验收方确认上述资源扫描检查数偏差。没有已知运行失败。
- 本阶段以 `refactor-p0` 标记；审查范围为 `git diff refactor-base..refactor-p0`。按 `phases.md` 的协作流程，验收通过后再进入阶段 1。
