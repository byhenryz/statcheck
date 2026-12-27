# statcheck 实施路线图（ROADMAP）

> 执行规范：按里程碑顺序推进，每个里程碑先写对应验收测试（红）→ 最小实现（绿）→ 更新本表“状态与证据”→ `git commit`。接手方直接从首个非“已完成”行继续。

| 里程碑 | 前置依赖 | 任务与产出 | PRD 验收项 | 验证方式 | 状态与证据 |
| :--- | :--- | :--- | :---: | :--- | :--- |
| **M0 工程初始化** | Gate 0 通过；确认仓库命名 | `moon new` 初始化模块，独立 `git init -b main`，建立 `src/special`、`src/interval`、`src/parser`、`src/report`、`src/cmd/main` 骨架与公开 GitHub 仓 | — | `moon check && moon test` + `moon build --target native` | 已完成。独立 `git init -b main`、Apache-2.0 `LICENSE`、4 核心包与 Native CLI 骨架就绪，已同步 `README.md` 与 `TECH_DESIGN.md`；Native / JS / Wasm-GC `--deny-warn` 检查与测试（0/0 骨架）及 Native 骨架构建全部通过；已建公开 GitHub 仓 [`byhenryz/statcheck`](https://github.com/byhenryz/statcheck)。 |
| **M1 高精度特殊函数与 5 类分布** | M0 | 实现 `ln_gamma`、`beta_inc`、`gamma_q`、`erfc` 与 `t`/`F`/`chi2`/`z`/`r` 精确 $p$ 值计算；编写边界值与 200 组单调性/对称性性质测试 | R4 | `moon test`（覆盖小/大自由度、极端尾部、零 `NaN`/`Inf`、单双侧对称性） | 已完成（含 Gate 1 R4 返工）。Native / JS / Wasm-GC 各 `3/3` 通过（`--deny-warn` 零警告）；覆盖 5 类检验精确解析端点、`df=10000` 极端尾部、低自由度与补数贴近 `1` 回归（`t(1e11,1)`、`F(1e22,1,1)`、`t(1e-10,28)`、`F(1e-20,1,28)`、`F(1,1e-11,1/100)`、`chi2(0.5/2.0/5.0,1e-11)` 与边界连续性，对照 mpmath/SciPy 1.18.0 相对误差 `< 1e-11`）、受控不收敛/精度耗尽/非法域错误，以及 200 组固定种子性质测试（每类 40 组）。 |
| **M2 舍入区间算术与一致性判定** | M1 | 实现小数位提取、统计量与 $p$ 值舍入区间算术及 5 档判定引擎（`Consistent` / `ConsistentByRounding` / `Inconsistent` / `DecisionError` / `Incomplete`） | R1, R2, R3 | `moon test`（覆盖舍入边界、决策反转、`p < .001`、`ns` 与非法参数） | 已完成。Native / JS / Wasm-GC 各 `6/6` 通过（`--deny-warn` 零警告）；实现精确 `DecimalLiteral` 十进制舍入端点、零固定扩边开闭端点比较器 `classify_intervals` 与 5 档判定，覆盖 R1/R2 全部边界（双向决策反转、跨 α、`p=α`、空集 `p<0`/`p>1`、跨零、±1、精度塌缩与单双侧优先级）。 |
| **M3 APA 词法扫描器、CSV 解析与黄金用例** | M2 | 实现有界 APA 正文词法扫描器（支持 Unicode 与效应量跳过）、结构化 CSV 统计表解析器；编写 ≥ 12 个 R `statcheck` 黄金用例单测 | R1, R2, R3, R5 | `moon test` 全绿（Native / JS / Wasm-GC 三端全通过；黄金用例 100% 匹配） | 已完成（含 Gate 1 R3/R5 返工）。Native / JS / Wasm-GC 各 `10/10` 通过（`--deny-warn` 零警告），Native CLI 骨架构建通过；覆盖 R3 全部 APA/CSV 规则与 Gate 1 回归（保留千分位拒截断、`p=.018(one-tailed)` 无空格提示、`!`/`?` 句界、`p = <next>`/`stat = <next>` 错误恢复、CSV 单遍升序首个结构错误行号与原因），以及 R `statcheck` 1.6.1（`c4b90b10`）黄金基线（更正 `Result: Z = 1.96, p = .05` 与临界 `t(28) = 2.0484, p = .05`，并将 `Incomplete` 排除出 R 双标志映射）。 |
| **M4 报告器、Native CLI、`scipy` 对拍与文档** | M3 | 实现 `src/report`、`src/cmd/main`（`check`/`table` + `file_io.c`）、`examples/` 样例、`scripts/oracle_scipy.py`（300 组 `scipy.stats` 尾部对拍 + 30 组一致性与 CLI 端到端测试）与 `README.md` | R6 | `moon check && moon test`（三端）+ `moon build --target native` + `python3 scripts/oracle_scipy.py` 全通过 | 已完成（含 Gate 2 返工）。Native `14/14`、JS `12/12`、Wasm-GC `12/12` 全部 `--deny-warn` 零警告通过，Native CLI 构建通过；新增 `src/report`（文本与 RFC-8259 JSON 报告器）、`src/cmd/main`（`check`/`table` + 极小 `file_io.c` 忽略 `SIGPIPE` + 白盒测试）、4 组 `examples/` 样例与 `scripts/oracle_scipy.py`；同步修复 APA `ns.5` 截断并补齐句末 `ns.` 与分号后续恢复回归；固定种子 `20261130`（Python 3.14.6 + SciPy 1.18.0）实跑通过：300/300 数值对拍（五类最大绝对误差 `1.11e-16`–`4.998e-14`，`p >= 1e-12` 最大相对误差 `1.558e-14`–`5.551e-11`，五类 `[1e-12, 1e-11]` 极端尾共 36 组均为正、10 组解析端点精确相等）、30/30 独立区间一致性对拍（15 APA + 15 CSV，五档全覆盖，端点误差 `< 1e-10`）、44/44 Native CLI 端到端场景（含 `check`/`table` 断管 `SIGPIPE` 子进程回归、`ns.5` `--strict`、0/1/2 退出码、文本/JSON、空输入、无效 UTF-8、坏参数与 CSV 首错行）全通过；已同步更新 `README.md` 与 `TECH_DESIGN.md`。 |

## 下一步及阻塞项

- **2026-12-27 12 月验收标准升级（`moonc >= 1.0.0-rc3` & `mooncakes.io`）**：从旧版 `v0.10.4` / `moon.mod.json` 全面迁移至 `moonc v1.0.0-rc3+59b6157b9` 与 `moon.mod`，适配 `pkgtype(kind: "executable")`、`pub extend CheckConfig with Default::{default}`、`StringBuilder()` 与测试包限定符；新增根门面 `src/statcheck.mbt`、可执行文档 `README.mbt.md`（`README.md -> README.mbt.md`）、全包 `pkg.generated.mbti` 与 `.moonignore`（继续将 GPL-3.0-only 的 `src/parser/r_statcheck_golden_test.mbt` 排除出 `mooncakes.io` 发布归档，同时保留完整本地/CI 测试与第三方版权声明）。四端 debug & release 全绿（`wasm`/`wasm-gc`/`js` 15/15、`native` 17/17），SciPy 300/300 + 30/30 + CLI 44/44 全通过，CI 升级为 `ubuntu-24.04` + `macos-latest` 双平台工作流。
- **阻塞项**：无。`scripts/oracle_scipy.py` 仅在验收阶段需要带 `scipy` 的 Python 3 环境，不影响纯 MoonBit 核心库构建与 `moon test`。

## 最终交付物及复现入口

- 纯 MoonBit 核心库（`moon check && moon test` 在 Native / JS / Wasm-GC 零外部依赖一键验证）
- Native CLI 与 `examples/` 下的 APA 论文片段、舍入边界、决策错误与 CSV 批量统计表样例
- 外部 `scipy.stats` 高精度数值与一致性对拍脚本（`scripts/oracle_scipy.py`）
