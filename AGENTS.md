# statcheck Agent 协作规则（AGENTS.md）

## 1. 构建与测试命令

```bash
moon fmt && moon info
moon check --target all --deny-warn
moon test --target all --deny-warn
moon test --target all --release --deny-warn
moon build --target native --release --deny-warn
python3 scripts/oracle_scipy.py --bin ./_build/native/release/build/cmd/main/main.exe
```

## 2. 架构与编码硬约束（反屎山）

- 严格遵守 `TECH_DESIGN.md` 中的 **根门面 + 4 核心模块 + 1 薄 Native CLI** 划分：`src/`（根门面）/ `special` / `interval` / `parser` / `report` / `cmd/main`，不要拆出额外抽象层。
- **零外部 Mooncakes 依赖**：`moon.mod` 仅依赖 `moonbitlang/core`；`src/cmd/main` 声明 `supported_targets = "native"` 并使用极小 C 文件桩 `file_io.c`，保证核心库在 Native / JS / Wasm-GC / Wasm 四端零警告编译通过。
- **数值稳定性红线**：`beta_inc` 与 `gamma_q` 必须在对数域处理前因子并采用对称反射 + 修正 Lentz 连分数，确保极端尾部（$p \sim 10^{-12}$）和大自由度（$\nu = 10^4$）无溢出、无 `NaN`。
- **拒绝脆弱大正则**：APA 文本抽取用清晰的手写词法扫描器与有界状态机，不堆叠难以维护的特判正则。

## 3. 双对话分权与三闸门交接规则

- **本目录为独立 Git 仓库**：单独 `git init -b main` 并对接独立公开 GitHub 仓；规划与审查文档一并公开提交。
- **严格读写分权**：
  - **策划验收对话**：只写 `PROPOSAL.md`、`PRD.md`、`REVIEW.md`；对 `src/`、`scripts/`、`examples/` **严格只读**。
  - **实现落地对话（Codex 优先，额度耗尽由 Antigravity 接棒）**：写 `src/`、`scripts/`、`examples/`、`TECH_DESIGN.md`、`ROADMAP.md`、`README.md`；**严禁私自修改 `PRD.md`、`PROPOSAL.md` 与 `REVIEW.md`**。
- **3 个固定验收闸门**：`Gate 0`（立项前定稿 `PROPOSAL.md`/`PRD.md`）→ `Gate 1`（M3 核心算法+黄金用例交卷审查）→ `Gate 2`（M4 CLI+`scipy` 300 组对拍终验放行）。
- **每里程碑必做**：运行 `moon check && moon test`，把实测结果写入 `ROADMAP.md` 并提交聚焦 commit；接棒方只从首个未完成里程碑续做。
