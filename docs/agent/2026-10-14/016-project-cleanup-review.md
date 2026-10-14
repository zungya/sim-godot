# project-cleanup：验收重构残留清理

- 任务 ID：project-cleanup
- 日期：2026-10-14（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过
- 依据：用户要求验收积压任务；[Codex 执行汇报](013-project-cleanup-execution.md)。本任务由用户直接交办，验收标准取汇报中的 AC1–AC5。
- Git 基线：fa034c7655f8fa3f2a351096662f8d05ff4f0814
- 审查目标：d26c8bf4e9da13ad77e133140e7da8aaa1a9788c
- 下一接手者：用户

## 审查范围

d26c8bf 的 11 个文件：删除 docs/refactor/README.md、editor/ui/components/terrain_preset_card.tscn、tools/icon_sheet.gd 及其 uid、EditorStyle 的两个颜色常量；修改 TerrainPresets 注释；更新文档导航、开发文档、交接索引和 012 汇报的链接；新增执行汇报。

## 结论

通过。

| AC | 核对结果 |
| --- | --- |
| AC1 | docs/refactor/ 已不存在；来源表并入清理汇报，忽略链接目标后 25 行与原索引逐行一致；所有指向旧索引的链接已改指新位置 |
| AC2 | 被删场景的路径和 uid://iotetm5vr0f5 在仓库中没有引用；它与 terrain/terrain_preset_card.tscn 内容重复，TerrainPanel 使用的是后者 |
| AC3 | icon_sheet.gd 能运行，但没有被应用、测试、runner 或当前文档调用，而且输出写到 user://previews，不符合 AGENTS.md「探针和人工截图放 .godot/」的约定；删除合理。需要人工截图时，development.md 记载的 shot_scene.gd 仍可用 |
| AC4 | ACCENT / BORDER 没有任何引用；TerrainPresets 的新注释与 SceneOps.set_terrain_kind 的实际行为一致 |
| AC5 | 独立扫描 editor/、tools/、tests/ 下 138 个脚本、场景和资源：editor/ 下每个文件都有路径、uid 或 class_name 引用；28 个测试套件都在 verify.sh 登记；dump_tree.gd、shot_scene.gd 是 development.md 记载的人工工具；.gd 与 .gd.uid 一一配对 |

## 验收证据

- `./tools/verify.sh`（Godot 4.7.2，d26c8bf）：资源导入通过，28 个 headless 套件 5481 项检查全部通过，日志中没有 SCRIPT ERROR / ERROR。总数与汇报一致。
- 没有重跑 `--native`：删除的场景和常量没有任何引用，运行中的 UI 不受影响。汇报记录 17 个 native 套件 1066 项检查通过。
- 41 份 Markdown、177 个本地链接（含锚点）全部有效。
