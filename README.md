# Antigravity 游戏开发与逆向拆解产物集合

本私人仓库汇总了在 Antigravity 中完成的所有游戏开发项目、架构设计文档、数值配置、美术/音频管线工具以及竞品深度逆向拆解报告，方便在 GitHub 与 Gemini 网页端直接导入与查阅。

## 仓库目录结构

| 目录 | 类型 | 说明 | 核心入口文档 |
| :--- | :--- | :--- | :--- |
| [`candy-bunny-tower/`](./candy-bunny-tower/) | Godot 4 游戏项目 | 糖果兔主题塔楼放置/经营游戏（含完整 GDScript 脚本、场景、JSON 数据表、美术/音频自动化管线与多份架构契约） | [ARCHITECTURE_CONTRACT.md](./candy-bunny-tower/docs/ARCHITECTURE_CONTRACT.md) · [MASTER_1TO1_PARITY_ROADMAP.md](./candy-bunny-tower/docs/MASTER_1TO1_PARITY_ROADMAP.md) · [V3_CATS_SOUP_PARITY_CONTRACT.md](./candy-bunny-tower/docs/V3_CATS_SOUP_PARITY_CONTRACT.md) |
| [`meow-soup-idle/`](./meow-soup-idle/) | Godot 4 游戏原型 | 猫咪喝汤放置经营游戏原型（含核心脚本、场景、配置表与设计文档） | [DESIGN_DOC.md](./meow-soup-idle/DESIGN_DOC.md) |
| [`cats-soup-teardown/`](./cats-soup-teardown/) | 竞品逆向拆解 | 《Cats & Soup》深度架构、数值公式、经济表与 CLR/Bundle 解析脚本及数据 | [REPORT.md](./cats-soup-teardown/REPORT.md) |
| [`potions-spells-teardown/`](./potions-spells-teardown/) | 竞品逆向拆解 | 《Potions & Spells: Witch Games》v0.10.0 全栈静态拆解（IL2CPP v39、Armoury 中台、LiveOps、RFM 商业化） | [REPORT.md](./potions-spells-teardown/REPORT.md) |
| [`brain-reports/`](./brain-reports/) | 对话报告归档 | Antigravity 各会话产出的独立 Markdown 拆解报告 | [54e31417_cats_and_soup_teardown.md](./brain-reports/54e31417_cats_and_soup_teardown.md) · [54e31417_potions_and_spells_teardown.md](./brain-reports/54e31417_potions_and_spells_teardown.md) · [700ecfa6_potions_spells_rea_teardown_report.md](./brain-reports/700ecfa6_potions_spells_rea_teardown_report.md) |

> 注：为保持仓库轻量与可读性，已通过 `.gitignore` 排除 `.godot/` 编辑器缓存及原安装包 `.apk` / `.xapk` / `.bin` / `.dll` 等超大二进制文件。
