# statcheck

[![CI](https://github.com/byhenryz/statcheck/actions/workflows/ci.yml/badge.svg)](https://github.com/byhenryz/statcheck/actions/workflows/ci.yml)

**statcheck** 是一个纯 MoonBit 实现的**论文统计报告 $p$ 值一致性复核器**（含 Native CLI，对标 R `statcheck` 1.6.1 与 Python `scipy.stats`）。它结合自研高精度特殊函数尾部计算与精确十进制字面舍入区间算术，从 APA 正文或结构化 CSV 统计表提取检验条目，重算点估计与可行区间 `[p_lo, p_hi]`，输出 5 档诊断结果。

- **Package Registry**: [z2823253773-p/statcheck on mooncakes.io](https://mooncakes.io/docs/z2823253773-p/statcheck)
- **GitHub Repository**: [https://github.com/byhenryz/statcheck](https://github.com/byhenryz/statcheck)
- **Toolchain**: MoonBit `moonc >= 1.0.0-rc3` · 零外部 Mooncakes 依赖（仅依赖 `moonbitlang/core`）· `Apache-2.0`

## 安装方式

### 作为 MoonBit 库引入

```bash
moon add z2823253773-p/statcheck
```

在 `moon.pkg` 中引入根门面包 `"z2823253773-p/statcheck"`（或按需直接引入子包 `special` / `interval` / `parser` / `report`）。

### 从源码构建 Native CLI

安装 MoonBit 工具链（`moonc >= 1.0.0-rc3`，[下载说明](https://www.moonbitlang.com/download)）后构建：

```bash
git clone https://github.com/byhenryz/statcheck.git
cd statcheck
moon build --target native --release --deny-warn
```

构建产物位于 `_build/native/release/build/cmd/main/main.exe`（也可通过 `moon run --target native src/cmd/main -- <args>` 直接运行）。

## 功能矩阵

| 类别 | 能力范围 |
| :--- | :--- |
| **五档诊断引擎 (`interval`)** | 精确十进制字面解析 `DecimalLiteral`、无固定扩边开闭端点比较器，区分 `Consistent`、`ConsistentByRounding`、`Inconsistent`、`DecisionError`（$p = \alpha$ 归非显著）与 `Incomplete` |
| **高精度特殊函数 (`special`)** | 纯 MoonBit 实现 `ln_gamma`、Stirling 余项、`beta_inc_xy`、`gamma_q`、`erfc` 与 `t` / `F` / `chi2` / `z` / `r` 五类分布尾部，覆盖极小自由度、补数贴近 `1` 与 `df = 10,000` 极端尾 |
| **APA 词法与 CSV 解析 (`parser`)** | 手写有界 APA 扫描器（支持 Unicode `χ²` / `−` / `≤` / `≥`、至多 2 项效应量跳过、局部单侧作用域与错误恢复）+ 升序单遍首错行校验的无引号 CSV 解析器 |
| **报告与薄 CLI (`report` / `cmd/main`)** | 有序文本报告、RFC-8259 单文档 JSON 报告与退出码策略（`0`/`1`/`2`）；POSIX `file_io.c` 严格 UTF-8 校验、目录拒绝与 `SIGPIPE` 断管返回 `2` |

## MoonBit 库快速上手（可执行示例）

以下示例由 `moon test` 直接编译并执行验证：

```mbt check
///|
test "statcheck quickstart: check APA prose, CSV tables, and high-precision p-values" {
  // 1. 检查 APA 正文：区分一致、舍入一致、不一致与决策反转
  let apa =
    #|Study 1: t(28) = 2.15, p = .04.
    #|Study 2: t(28) = 2.10, p = .05.
    #|Study 3: F(2, 45) = 3.45, p = .01.
    #|Study 4: t(28) = 2.20, p = .40.
    #|
  let results = @statcheck.check_apa(apa)
  inspect(results.length(), content="4")
  inspect(@statcheck.verdict_name(results[0].verdict), content="Consistent")
  inspect(
    @statcheck.verdict_name(results[1].verdict),
    content="ConsistentByRounding",
  )
  inspect(@statcheck.verdict_name(results[2].verdict), content="Inconsistent")
  inspect(@statcheck.verdict_name(results[3].verdict), content="DecisionError")

  let summary = @statcheck.summarize(results)
  inspect(summary.decision_error, content="1")
  inspect(@statcheck.exit_code(summary), content="1")

  // 2. 批量核查 CSV 统计表
  let csv =
    #|test,df1,df2,stat,op,p
    #|z,,,1.96,=,.05
    #|chi2,3,,7.82,<=,.05
    #|
  let csv_results = @statcheck.check_csv(csv).unwrap()
  inspect(csv_results.length(), content="2")
  inspect(@statcheck.exit_code(@statcheck.summarize(csv_results)), content="0")

  // 3. 直接调用高精度分布尾部函数
  let p = @statcheck.t_pvalue(2.20, 28.0).unwrap()
  assert_true((p - 0.0362254837).abs() < 1.0e-8)
}
```

## CLI 使用与可复现样例

```text
statcheck check <input.txt> [--alpha 0.05] [--one-tailed] [--json] [--strict]
statcheck table <input.csv> [--alpha 0.05] [--one-tailed] [--json] [--strict]
statcheck --version
```

退出码约定：`0` = 无 `Inconsistent` / `DecisionError`（`--strict` 下同时无 `Incomplete`）；`1` = 命中不一致/决策反转（或 `--strict` 下命中 `Incomplete`）；`2` = 参数错误、非法 `--alpha`、读写/断管失败、无效 UTF-8 或 CSV 结构错误（诊断写到 stderr，stdout 为空）。

```bash
moon build --target native --release --deny-warn
STATCHECK=./_build/native/release/build/cmd/main/main.exe

"$STATCHECK" --version

# 1. 全一致 APA 样例（含舍入边界、Unicode χ²/−、单侧提示与 ns -> 退出码 0）
"$STATCHECK" check examples/apa_clean.txt

# 2. 五档诊断全覆盖 APA 样例（JSON 输出 -> 退出码 1）
"$STATCHECK" check examples/apa_mixed.txt --json || test "$?" -eq 1

# 3. 全一致 CSV 统计表样例（退出码 0）
"$STATCHECK" table examples/table_clean.csv

# 4. 含行级 one_tailed 覆盖、Unicode ≤ 与 Incomplete 续读的 CSV 样例（退出码 1）
"$STATCHECK" table examples/table_batch.csv --one-tailed --json || test "$?" -eq 1
```

## 架构概览

| 包路径 | 职责 | 目标后端 |
| :--- | :--- | :--- |
| `src/`（根门面 `z2823253773-p/statcheck`） | 面向 `moon add` 用户的统一高层 API、分布尾部入口与可执行文档示例 | Wasm / Wasm-GC / JS / Native |
| `src/special` | 高精度 `ln_gamma`、`beta_inc_xy`、`gamma_q`、`erfc` 与 5 类分布尾部计算 | Wasm / Wasm-GC / JS / Native |
| `src/interval` | `DecimalLiteral` 精确十进制解析、舍入区间构造与五档比较器 | Wasm / Wasm-GC / JS / Native |
| `src/parser` | 有界 APA 词法扫描器与升序首错行 CSV 统计表解析器 | Wasm / Wasm-GC / JS / Native |
| `src/report` | 有序文本与 RFC-8259 单文档 JSON 报告器及退出码策略 | Wasm / Wasm-GC / JS / Native |
| `src/cmd/main` | 薄 Native CLI（`check`/`table`/`--version`）与 POSIX `file_io.c` | Native |

## 完整验证与独立 SciPy 对拍

```bash
moon version --all
moon fmt && moon info && git diff --exit-code
moon check --target all --deny-warn
moon test --target all --deny-warn
moon test --target all --release --deny-warn
moon build --target native --release --deny-warn

# 外部独立 SciPy 对拍（300 组数值尾部 + 30 组区间一致性 + 44 项 CLI 端到端）
python3 scripts/oracle_scipy.py --bin ./_build/native/release/build/cmd/main/main.exe
```

实测结果（`moonc v1.0.0-rc3+59b6157b9` + SciPy `1.17.1`）：
- **全后端检查与单测（debug & `--release`，`--deny-warn`）**：`wasm`、`wasm-gc`、`js` 各 **15/15**，`native` **17/17** 全部零警告通过（含 200 组五类分布性质测试、24 条 R `statcheck` 1.6.1 黄金用例、APA/CSV 对抗边界回归及 `README.mbt.md` / 根门面可执行文档测试）。
- **外部独立 SciPy 对拍（固定种子 `20261130`）**：
  - **数值对拍 `300/300`**：覆盖 `t`/`F`/`chi2`/`z`/`r` 各 60 组（含 36 组 `[1e-12, 1e-11]` 极端尾与 10 组精确端点），最大绝对误差 `4.998e-14`，`p >= 1e-12` 最大相对误差 `5.551e-11`；
  - **区间一致性对拍 `30/30`**：15 条 APA + 15 条 CSV 全覆盖五档判定，与独立 Python `Decimal` + `scipy.stats` 误差 `< 1e-10`；
  - **Native CLI 端到端 `44/44`**：覆盖 `check`/`table` 全部 `0`/`1`/`2` 退出码、文本/JSON、`--strict`、`SIGPIPE` 断管、畸形 `ns.5` 与 CSV 首错行回归。

GitHub Actions 工作流（[.github/workflows/ci.yml](.github/workflows/ci.yml)）在 `ubuntu-24.04` 与 `macos-latest` 上自动校验 `moonc >= 1.0.0-rc3`、格式与 `.mbti` 接口一致性、全后端 debug/release 单测、Native release 构建、四组 CLI 样例与完整 SciPy 对拍。

## Native CLI 吞吐基准

```bash
moon build --target native --release --deny-warn
python3 scripts/benchmark.py --bin ./_build/native/release/build/cmd/main/main.exe
```

脚本仅用 Python 标准库，种子 `20261130` 生成覆盖五类检验的 APA 段落和对应 CSV 表（1 次预热 + 5 次端到端中位数，包含进程启动、读取、计算、格式化与 stdout 接收）。

实测环境为 macOS arm64、MoonBit `moonc v1.0.0-rc3+59b6157b9`、Native `--release` 构建：

| 输入 | 输出 | 条数 | 中位耗时（ms） | 吞吐（条/秒） |
| --- | --- | ---: | ---: | ---: |
| APA | 文本 | 1000 | 5.36 | 186,548 |
| APA | JSON | 1000 | 6.07 | 164,774 |
| CSV | 文本 | 1000 | 4.30 | 232,452 |
| CSV | JSON | 1000 | 5.03 | 198,634 |
| APA | 文本 | 5000 | 18.87 | 264,995 |
| APA | JSON | 5000 | 22.36 | 223,592 |
| CSV | 文本 | 5000 | 14.30 | 349,649 |
| CSV | JSON | 5000 | 17.48 | 286,041 |

## 许可证与第三方材料声明

- 本项目核心库、Native CLI 与原创测试采用 [Apache-2.0](LICENSE) 开源许可证（OSI 认可）。
- GitHub 源码仓库另附一组改编自 R `statcheck` 1.6.1 的 R5 黄金对照测试（[src/parser/r_statcheck_golden_test.mbt](src/parser/r_statcheck_golden_test.mbt)，采用 [GPL-3.0-only](LICENSES/GPL-3.0-only.txt)），并在 `.moonignore` 中将其排除出 `mooncakes.io` 发布归档以维持发布包的纯 `Apache-2.0` 许可；完整版权与改编记录见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) 与 [LICENSES/R-statcheck-COPYRIGHT.txt](LICENSES/R-statcheck-COPYRIGHT.txt)。
- 详细文档：[参赛项目说明](PROPOSAL.md) · [需求与验收标准](PRD.md) · [技术方案](TECH_DESIGN.md) · [实施路线图](ROADMAP.md) · [验收记录](REVIEW.md) · [协作规则](AGENTS.md)
