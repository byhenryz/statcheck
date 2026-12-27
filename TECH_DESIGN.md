# statcheck 技术方案与架构（TECH_DESIGN）

冻结的 [PRD](PRD.md) 定义 R1–R6 和全部外部行为契约。

## 1. 包与数据流

| 包 | 职责 | 目标 |
| --- | --- | --- |
| `src/`（根门面 `z2823253773-p/statcheck`） | 面向 `moon add` 用户的统一高层 API、分布尾部入口与可执行文档示例 | Native、JS、Wasm-GC、Wasm |
| `src/special` | 高精度 `ln_gamma`、Stirling 余项、`beta_inc_xy`、`gamma_q`、`erfc` 与 5 类分布尾部 $p$ 值 | Native、JS、Wasm-GC、Wasm |
| `src/interval` | 精确十进制字面解析、舍入区间构造、字面不等式开闭端点比较与 5 档判定 | Native、JS、Wasm-GC、Wasm |
| `src/parser` | APA 有界词法扫描器与结构化 CSV 统计表解析器（区分文件结构错误与行语义 `Incomplete`） | Native、JS、Wasm-GC、Wasm |
| `src/report` | 文本与 JSON 诊断报告格式化及退出码策略 | Native、JS、Wasm-GC、Wasm |
| `src/cmd/main` | Native CLI 入口（`check` / `table` / `--version`）与极小 C I/O 桩 `file_io.c` | Native |

模块名为 `z2823253773-p/statcheck`（Apache-2.0），4 个核心包仅依赖 `moonbitlang/core`。

```text
APA 文本 / CSV 统计表
   │
   ▼
[parser] APA 词法扫描器 & CSV 解析器 ──► Array[StatEntry]
   │
   ▼
[interval] DecimalLiteral + 舍入区间 + 开闭端点比较 ──► [special] 5 类分布尾部 p 值
   │                                                          │
   ◄──────────────── 精确 p_point / [p_lo, p_hi] ◄────────────┘
   │
   ▼
[report] 文本 / JSON 报告 ──► [cmd/main] Native CLI check / table
```

## 2. 高精度特殊函数（`src/special`）

- **`ln_gamma(x)` 与 Stirling 修正项 `stirling_corr(x)`**：
  - $0 < x \le 0.5$ 使用去极点级数 $\ln\Gamma(1+x) = -\gamma x - (\ln(1+x)-x) + \sum_{k=2}^{26}(-1)^k \frac{\zeta(k)-1}{k} x^k$ 再减 $\ln x$（在 $(0, 0.5]$ 全区间相对误差 $< 4\times 10^{-16}$，避免小参数下减去 $\ln(9!)$ 的相消）；
  - $0.5 < x < 10$ 通过递推平移至 $y \ge 10$ 后减去 $\ln\prod(x+j)$；
  - $x \ge 10$ 使用精确 Stirling 展开 $\ln\Gamma(x) = (x - \frac12)\ln x - x + \frac12\ln(2\pi) + \Delta(x)$，其中 $\Delta(x)$ 由 Bernoulli 级数 8 项求值（截断误差 $< 10^{-16}$）。
- **无相消对数前因子的 `beta_inc_xy(a, b, x, y)`**（显式传入互补对 $x$ 与 $y = 1 - x$）：
  - 边界早返回仅检查 `x == 0.0` 与 `y == 0.0`，避免极小 $x$ 的补数 $y$ 舍入为 `1.0`（或极小 $y$ 的补数 $x$ 舍入为 `1.0`）时误返回边界值；
  - 当 $a, b \ge 10$ 时，在接近均值区域借助 `ln1p_minus_u` 消除大自由度（如 $\nu = 10{,}000$）下的大数相消，并在极小 $x$ 或 $y$（$x(a+b) \le 0.5 a$ 或 $y(a+b) \le 0.5 b$）时直接取对数，避免 `ln1p(-1)` 退化；
  - 当 $x \le \frac{a+1}{a+b+2}$ 时用修正 Lentz 连分数直接求 $I_x(a,b)$；否则反射求 $1 - I_y(b,a)$，其中 $b \le 0.1$ 分支经无相消 `ln_gamma_diff`、`stirling_corr_diff` 与 `-expm1(u)` 级数（`beta_inc_small_b_upper`）直接计算右尾，消除极小形状参数下的 $1 - I_y$ 相消（上限 `MAX_ITER = 2000`，收敛容差 $10^{-15}$，未收敛返回 `Err(DidNotConverge)`）。
- **无相消 `gamma_q(a, x)` 与 `erfc(x)`**：
  - 对 $0 < a \le 0.5$ 且 $x < a + 1$ 使用 Temme/Boost 无相消小形状公式 `gamma_q_small_a`（`-\operatorname{expm1}(a\ln x - \ln\Gamma(1+a))` 与交错级数），避免极小自由度下的 $1 - P(a,x)$ 大数相消；
  - 对 $a \ge 10$ 用 `ln1p_minus_u((x-a)/a)` 避免 $a\ln x - x - \ln\Gamma(a)$ 大数相消；
  - 其余 $x < a + 1$ 用正则化级数求 $P(a,x)$ 后取 $1 - P(a,x)$，$x \ge a + 1$ 用修正 Lentz 连分数直接求右尾 $Q(a,x)$；
  - `erfc(x)` 直接复用 $Q(\frac12, x^2)$（$x \ge 0$）与 $2 - \operatorname{erfc}(-x)$（$x < 0$）。
- **5 类分布尾部**：
  - `t_pvalue(t, df, one_tailed)`：$t=0 \Rightarrow 1.0/0.5$；其余以 $x = \frac{\nu}{\nu+t^2}, y = \frac{t^2}{\nu+t^2}$ 求 $I_x(\frac\nu2, \frac12)$（双侧；单侧乘 $0.5$）。
  - `f_pvalue(f, df1, df2)`：$f=0 \Rightarrow 1.0$；其余以 $x = \frac{\nu_2}{\nu_2+\nu_1 f}, y = \frac{\nu_1 f}{\nu_2+\nu_1 f}$ 求 $I_x(\frac{\nu_2}2, \frac{\nu_1}2)$（恒右尾）。
  - `chi2_pvalue(c, df)`：$c=0 \Rightarrow 1.0$；其余求 $Q(\frac\nu2, \frac c2)$（恒右尾）。
  - `z_pvalue(z, one_tailed)`：$z=0 \Rightarrow 1.0/0.5$；其余求 $\operatorname{erfc}(|z|/\sqrt{2})$（双侧；单侧乘 $0.5$）。
  - `r_pvalue(r, df, one_tailed)`：$|r|=1 \Rightarrow 0.0$，$r=0 \Rightarrow 1.0/0.5$；其余直接以 $x = (1-|r|)(1+|r|), y = r^2$ 求 $I_x(\frac\nu2, \frac12)$（与 `scipy.stats.beta.sf(|r|, df/2, df/2, loc=-1, scale=2)` 等价，避免近 $|r|=1$ 处开方与平方损失）。
  - 精度边界：数学上严格在 $(0, 1)$ 内的合法点若计算结果下溢为 `0.0` 或舍入为 `1.0`（或出现非有限/非有序），返回带原因的 `Err(PrecisionExhausted(_))`，上层转为 `Incomplete`。

## 3. 精确字面舍入区间与五档判定（`src/interval`）

- **十进制字面解析 `DecimalLiteral`**：
  - 接受可选 `+/-`（含 Unicode `−`、`–`）、整数、定点小数、无前导零小数（如 `.04`）；拒绝科学计数法、千分位、百分号、`NaN`/`Inf` 及尾随垃圾；
  - 保留原小数位数 $d$（保留尾零），在十进制域精确判断符号、是否整数（供 `r` 自由度校验）、是否落在 $[0, 1]$ / $[-1, 1]$，并在十进制串上精确构造 $s - h$ 与 $s + h$（$h = 0.5\times 10^{-d}$），再转为 `Double`；若两不同十进制端点在 IEEE-754 `Double` 中塌缩为同一点，返回 `Incomplete`。
- **开闭端点区间与零固定扩边**：
  - 按冻结 PRD，**不使用任何固定 `1e-12` 扩边**；
  - 重算区间为闭区间 `[p_lo, p_hi]`；报告集合按 `Eq`（闭区间 `[max(0, q-h_q), min(1, q+h_q)]`）、`Lt`（`[0, q)`，当 `q=0` 时为空集）、`Le`（`[0, q]`）、`Gt`（`(q, 1]`，当 `q=1` 时为空集）、`Ge`（`[q, 1]`）、`Ns`（`[alpha, 1]`）构造；
  - 独立公开比较器 `classify_intervals(p_point, p_lo, p_hi, reported, alpha)` 严格按 5 档优先级判定（`p = alpha` 属于非显著 `[alpha, 1]`，空报告集合归 `Inconsistent`）。

## 4. APA 词法扫描与 CSV 解析（`src/parser`）

- **APA 扫描器**：逐行扫描（支持 LF/CRLF，行号从 1 起），在词边界识别 `t`、`F`、`chi2`/`χ²`/`χ2`/`chi-square`/`X2`、`z`、`r`（大小写不敏感）；支持紧邻前置 `one-tailed`/`one-sided` 与紧随 p 子句的括号/逗号单侧提示（包含无空格紧邻如 `.018(one-tailed)`）；值扫描保留数字间千分位逗号（如 `1,000` 交由 `parse_decimal` 拒为 `Incomplete` 而不截断），并在 `(`、`[`、`!`、`?` 及句末 `.` 处断开；`p = ns` 与独立 `ns` 同样按完整值 token 校验（保住句末 `p = ns.`，拒绝畸形 `ns.5` 并恢复后续条目）；允许在逗号后的 p 子句前跳过至多 2 个 `name = value` 效应量短语；遇到句末、分号、换行、下一检验（含 `stat = <next>` 与 `p = <next>` 场景）或超 2 个可跳字段即终止；已绑定检验骨架但参数或 p 子句无效/缺失时产出 `Incomplete` 并恢复扫描后续条目。
- **CSV 解析器**：去除可选单 UTF-8 BOM，支持 LF/CRLF，按物理行号升序单遍校验非法引号/裸 CR、固定表头 `test,df1,df2,stat,op,p`（可选末列 `one_tailed`）与每行列数，保证多处结构错误时稳定返回首个错误行号与原因（`CsvStructureError`，CLI 退出 `2`）；跳过空白数据行并保留物理行号；字段语义错误（如未用自由度非空、非法数值/运算符/布尔值）产出该行 `Incomplete` 并继续解析。

## 5. 报告器与 Native CLI（`src/report`、`src/cmd/main`）

- **报告器 `src/report`**：`summarize` 汇总 `total` 与五档计数；`exit_code` 按冻结 PRD 规则返回 `0` 或 `1`（默认仅 `Inconsistent`/`DecisionError` 返回 `1`，`--strict` 同时纳入 `Incomplete`）；`format_text` 与 `format_json` 按序输出 `line`、`snippet`、检验字段、`p_point/p_lo/p_hi`（不可计算时为 `null`）、`verdict`、`reason` 与五档汇总，JSON 输出经标准库 `@json.parse` 在三端单测校验。
- **Native CLI `src/cmd/main`**：`parse_cli_args` 严格解析 `check`/`table`、位置参数及 `--alpha`/`--one-tailed`/`--json`/`--strict`，拒绝未知、重复、缺值或非严格 `(0, 1)` 定点十进制的 `--alpha`（含原十进制与 `Double` 双重边界校验）；`file_io.c` 仅提供 4 个极小 C 函数（读取文件并拒绝目录/NUL 字节、写 stdout/stderr 时忽略 `SIGPIPE` 以便断管返回 `EPIPE`、退出码），配合 `@utf8.decode` 执行严格 UTF-8 校验，任何 I/O（含断管写失败）、UTF-8、参数或 CSV 结构错误均向 stderr 输出诊断并退出 `2`（stdout 为空）。
