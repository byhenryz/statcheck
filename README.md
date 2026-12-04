# statcheck

**statcheck** 是一个纯 MoonBit 实现的**论文统计报告 $p$ 值一致性复核器**（含 Native CLI，对标 R `statcheck` 1.6.1 与 Python `scipy.stats`）。

## 目标与使用者

- **解决什么问题**：实证论文、课程报告与审稿稿件中常出现检验统计量、自由度与报告 $p$ 值相互矛盾的问题（甚至跨过显著性阈值 $\alpha$ 导致结论反转）。同时，原文对统计量和 $p$ 值只保留有限小数位，不能仅按点估计直接报错。`statcheck` 结合**自研高精度特殊函数尾部计算**与**精确字面舍入区间算术**，从 APA 正文或 CSV 统计表提取条目，重算点估计与可行区间 `[p_lo, p_hi]`，输出 5 档诊断：
  - `Consistent`：重算点落入报告集合；
  - `ConsistentByRounding`：重算点在报告集合外，但舍入可行区间与报告集合仍有交集；
  - `Inconsistent`：两者不相交且无法确定显著性反转（含同侧矛盾、区间跨 $\alpha$ 及空报告集合如 `p < 0` / `p > 1`）；
  - `DecisionError`：两者不相交，且一方全在 `[0, α)`、另一方全在 `[α, 1]`（`p = α` 归非显著）；
  - `Incomplete`：字段缺失、越界或数值精度不足，附原因，JSON 中不可计算字段为 `null`。
- **使用者**：读论文、写实验报告的研究者与审稿人，以及需要离线嵌入统计复核能力的 MoonBit 开发者。

## 架构与交付物（v0.1）

4 个零外部依赖的纯 MoonBit 核心包（支持 Native / JS / Wasm-GC）+ 1 个薄 Native CLI（Apache-2.0）。从 R statcheck 1.6.1 改编的 R5 黄金对照测试采用 GPL-3.0-only，详见[第三方材料说明](THIRD_PARTY_NOTICES.md)。

- `src/special`：自研高精度 `ln_gamma`、Stirling 余项、`beta_inc_xy`、`gamma_q`、`erfc` 与 `t`/`F`/`chi2`/`z`/`r` 五类分布尾部计算（含极小自由度、补数贴近 `1` 及 `df = 10,000` 无相消分支）。
- `src/interval`：精确十进制字面解析 `DecimalLiteral`、舍入区间构造、零固定扩边开闭端点比较器与 5 档诊断。
- `src/parser`：手写有界 APA 词法扫描器（Unicode `χ²`/`−`/`≤`/`≥`、至多 2 项效应量跳过、局部单侧作用域与错误恢复）与升序单遍校验的无引号 CSV 解析器。
- `src/report`：有序文本报告与 RFC-8259 单文档 JSON 报告器及退出码策略。
- `src/cmd/main`：Native CLI（`check` / `table`）与极小 C I/O 桩 `file_io.c`（严格 UTF-8 校验、目录/读取/stdout 写失败检测）。

## 快速构建与三端验证

```bash
# Native / JS / Wasm-GC 三端零警告检查与单测
moon check --target native --deny-warn && moon test --target native --deny-warn
moon check --target js --deny-warn && moon test --target js --deny-warn
moon check --target wasm-gc --deny-warn && moon test --target wasm-gc --deny-warn

# 构建 Native CLI
moon build --target native --deny-warn
```

实测结果：Native **14/14**（含 2 组 CLI 参数与运行白盒测试）、JS **12/12**、Wasm-GC **12/12** 全部零警告通过。

## MoonBit 核心库调用

将本仓库加入调用方模块的依赖。例如相邻检出时，在调用方的 `moon.mod.json` 中将 `deps` 下的 `byhenryz/statcheck` 配置为 `{ "path": "../statcheck" }`。

在调用方的 `moon.pkg` 引入：

```moonbit
import {
  "byhenryz/statcheck/parser",
  "byhenryz/statcheck/interval",
  "byhenryz/statcheck/report",
}
```

```moonbit
fn main {
  let config = @interval.CheckConfig::default()
  let results = @parser.parse_apa_text("t(28) = 2.20, p = .40").map(entry => {
    @interval.check_entry(entry, config)
  })
  println(@report.format_json(results, config, "check", false))
}
```

输出 JSON 中该条记录为 `DecisionError`。

## Native CLI 用法与样例

```text
statcheck check <input.txt> [--alpha 0.05] [--one-tailed] [--json] [--strict]
statcheck table <input.csv> [--alpha 0.05] [--one-tailed] [--json] [--strict]
```

退出码约定：`0` 表示无 `Inconsistent`/`DecisionError`（`--strict` 下同时无 `Incomplete`）；`1` 表示命中不一致/决策反转（或 `--strict` 下命中 `Incomplete`）；`2` 表示命令行参数错误（未知/重复/缺值/非法 `--alpha`）、读写失败、无效 UTF-8 或 CSV 结构错误（诊断输出到 stderr，stdout 为空）。

可直接复现仓库自带的 4 组样例（也可直接运行编译产物 `_build/native/debug/build/cmd/main/main.exe`）：

```bash
# 1. 全一致 APA 样例（含舍入边界、Unicode χ²/−、单侧提示与 ns；退出码 0）
moon run --target native src/cmd/main -- check examples/apa_clean.txt

# 2. 五档诊断全覆盖 APA 样例（JSON 输出；退出码 1）
moon run --target native src/cmd/main -- check examples/apa_mixed.txt --json

# 3. 全一致 CSV 统计表样例（退出码 0）
moon run --target native src/cmd/main -- table examples/table_clean.csv

# 4. 含行级 one_tailed 覆盖、Unicode ≤ 与 Incomplete 续读的 CSV 样例（退出码 1）
moon run --target native src/cmd/main -- table examples/table_batch.csv --one-tailed --json
```

## 独立 SciPy 对拍与端到端复现（R6）

在具备 `scipy` 的 Python 3 环境下先构建 Native 二进制，再运行独立对拍脚本（可通过 `--bin` 或 `STATCHECK_BIN` 指定二进制路径）：

```bash
moon build --target native --deny-warn
python3 scripts/oracle_scipy.py
```

固定种子 `20261130`、Python 3.14.6 + SciPy 1.18.0 实测摘要：

| 检验类别 | 数值样本数 | `[1e-12, 1e-11]` 极端尾 | 精确解析端点 | 最大绝对误差 | 最大相对误差（`p >= 1e-12`） |
| :--- | :---: | :---: | :---: | :---: | :---: |
| `t` | 60 | 5 | 2 | `6.335e-15` | `3.041e-13` |
| `F` | 60 | 7 | 1 | `6.078e-15` | `2.395e-13` |
| `chi2` | 60 | 11 | 1 | `3.886e-15` | `3.983e-14` |
| `z` | 60 | 7 | 2 | `1.110e-16` | `1.558e-14` |
| `r` | 60 | 6 | 4 | `4.998e-14` | `5.551e-11` |

- **数值对拍**：`300/300` 通过（全部满足绝对误差 `< 1e-10`、`p >= 1e-12` 相对误差 `< 1e-10`、精确端点严格相等、五类极端尾部均为正数）。
- **独立区间一致性对拍**：`30/30` 通过（15 条 APA + 15 条 CSV，五档在两类输入中均全覆盖，五档判定与独立 Python `Decimal` + `scipy.stats` 参考完全一致，且可计算区间的 `p_point`/`p_lo`/`p_hi` 端点误差均 `< 1e-10`）。
- **Native CLI 端到端**：`44/44` 场景通过（覆盖 `check`/`table` 的 `0`/`1`/`2` 退出码、文本与 JSON、默认与 `--strict`、4 组仓库样例、零匹配/仅表头、畸形 `ns.5` 与合法句末 `ns.`、读端关闭的 stdout 断管 `SIGPIPE`、非法 UTF-8、坏参数、越界 `--alpha` 与 CSV 首错行结构错误）。

## Native CLI 吞吐基准

```bash
moon build --release --target native --deny-warn
python3 scripts/benchmark.py
```

脚本只用 Python 标准库，可用 `--bin PATH` 指定已编译的 Native 二进制。种子 `20261130` 生成覆盖五类检验的 APA 段落和对应 CSV 表，APA 样例包含 Unicode 和效应量字段。每组先预热 1 次，再取 5 次端到端耗时的中位数，可用 `--repeats` 调整。计时包含进程启动、读取输入、计算、格式化及 stdout 接收。样例生成和报告校验在计时外完成。

本机实测环境为 Apple M5（arm64）、macOS 26.4、MoonBit `0.10.4`、Python `3.14.6`，使用 release 构建。吞吐为条数除以未舍入的中位耗时。

| 输入 | 输出 | 条数 | 中位耗时（ms） | 吞吐（条/秒） |
| --- | --- | ---: | ---: | ---: |
| APA | 文本 | 1000 | 10.31 | 96975 |
| APA | JSON | 1000 | 8.42 | 118712 |
| CSV | 文本 | 1000 | 5.34 | 187105 |
| CSV | JSON | 1000 | 6.24 | 160268 |
| APA | 文本 | 5000 | 27.68 | 180630 |
| APA | JSON | 5000 | 32.83 | 152309 |
| CSV | 文本 | 5000 | 18.84 | 265446 |
| CSV | JSON | 5000 | 23.45 | 213203 |

## 生态查重与文档入口

- Gate 0（2026-11-30）完成 Mooncakes 全量索引复查（4,146 个公开模块、4,159 个 Git 索引路径、27,630 条版本记录），未发现撞名或直接同类；Gate 1 复验已实跑 R `statcheck` 1.6.1 逐项匹配 24/24 条可比记录。
- 参赛项目说明：[PROPOSAL.md](PROPOSAL.md)
- 冻结需求与验收标准：[PRD.md](PRD.md)
- 技术方案与架构：[TECH_DESIGN.md](TECH_DESIGN.md)
- 实施路线图与状态：[ROADMAP.md](ROADMAP.md)
- 验收审查记录：[REVIEW.md](REVIEW.md)
- 第三方材料与许可声明：[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)（含 [LICENSES/R-statcheck-COPYRIGHT.txt](LICENSES/R-statcheck-COPYRIGHT.txt) 与 [LICENSES/GPL-3.0-only.txt](LICENSES/GPL-3.0-only.txt)）
- 协作者与 Agent 规则：[AGENTS.md](AGENTS.md)
