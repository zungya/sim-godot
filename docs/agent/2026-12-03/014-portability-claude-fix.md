# portability：按用户要求修正 N1、N2 的文字并重建导出包

- 任务 ID：portability
- 日期：2026-12-03（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：修复者
- 状态：完成（只改文字，核对后关闭）
- 依据：[验收单](013-portability-review.md)（be9f780）中的 N1、N2；用户指令「那你删掉副本并修剪模板吧，然后修改n1n2描述，保留build，然后推送」
- Git 基线：be9f780
- 下一接手者：用户

## 对应问题与接手理由

- 用户直接要求修正 N1、N2。两项都只改文字，不改行为，按流程核对后关闭，不另交 Codex 复核。
- **更正验收单中 N2 的描述：** uv 示例路径不在包内说明里，而在设置窗口的 uv 提示（local_settings.gd）、它的中文条目、portability 测试和 packaging.md 中。
- N3（bundle ID）不改，需要用户自己的名称。

## 修改

- **N1：** development.md 的测试表增加 portability 套件和 test_gateway_signals 两行；面板测试的局部运行命令加入 test_gateway_signals.py。
- **N2：**
  - 包内说明（tools/package-readme.txt）去掉「supplied runtime DLLs」，改为在 exe 旁保留 sim-front.pck；
  - Windows 的 uv 示例路径改为 uv 安装脚本的默认位置 `C:/Users/<name>/.local/bin/uv.exe`（中文写作 `<用户名>`），同步 zh_CN.po、portability 测试和 packaging.md。

## 验证

- **相关套件：** `./tools/verify.sh portability i18n_contract i18n i18n_ui settings_ui` 全部 PASS，依次为 13、13、47、119、47 checks，0 failures。
- **重建导出包：** 用修剪后的模板运行 `python3 tools/package.py all`，两个包都生成成功：
  - 用 Codex 的审计脚本检查：两个 PCK 都是 473 项，清单相同，不含 tests/、tools/、docs/、pysim/、build/；
  - exe 为 PE32+ GUI x86-64；macOS app 为 x86_64 + arm64，codesign 验证通过（adhoc）；
  - 两个包的 README.txt 与新的说明相同，pysim 与仓库逐文件相同；
  - 从 Windows 包的 PCK 读到新的 uv 提示和中文条目，left_dock 的五个页面都在；
  - 以临时 HOME 启动重建的 macOS app，8 秒内没有错误，收到 SIGTERM 后退出；真实设置不变。
- git diff --check 通过。

## 本机清理（不入库）

- 删除 `.godot/portability/`：Codex 的日志、探针和 1.28 GB 的模板下载副本。
- 导出模板只保留打包用到的 5 个文件：version.txt、icudt_godot.dat、macos.zip、windows_release_x86_64.exe 及其 console 版，由 1.9 GB 降到 227 MB。需要其他平台时，可以在 Godot 的模板管理器中重新安装。
- build/ 保留，已按上述修改重建；它由 .gitignore 中的 `/build/` 排除，不入库。

## 交接

推送后，由用户决定是否把两个包发布为 GitHub Release。
