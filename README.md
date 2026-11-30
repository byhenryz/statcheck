# statcheck

**statcheck** 是一个纯 MoonBit 实现的**论文统计报告 $p$ 值一致性复核器**（含 Native CLI，对标 R `statcheck` 1.6.1 与 Python `scipy.stats`）。

## 目标与使用者

- **解决什么问题**：实证论文、课程报告与审稿稿件中常出现检验统计量、自由度与报告 $p$ 值相互矛盾的问题（甚至跨过显著性阈值 $\alpha$ 导致结论反转）。同时，原文对统计量和 $p$ 值只保留有限小数位，不能仅按点估计直接报错。`statcheck` 结合**自研高精度特殊函数尾部计算**与**精确字面舍入区间算术**，从 APA 正文或 CSV 统计表提取条目，重算点估计与可行区间 `[p_lo, p_hi]`，输出 5 档诊断（`Consistent` / `ConsistentByRounding` / `Inconsistent` / `DecisionError` / `Incomplete`）。
- **使用者**：读论文、写实验报告的研究者与审稿人，以及需要离线嵌入统计复核能力的 MoonBit 开发者。

## 本版交付物（v0.1）

1. **纯 MoonBit 核心库（零外部包依赖，Apache-2.0）**：自研高精度不完全 Beta / Gamma / erfc 尾部计算，覆盖 `t`、`F`、`χ²`、`z`、`r` 五类检验；精确十进制字面舍入区间与开闭端点比较引擎；APA 有界词法扫描器与无引号 CSV 统计表解析器；文本与 JSON 报告器。核心库支持 Native / JS / Wasm-GC 三端。
2. **Native CLI（M4）**：`check`（复核 APA 文本）与 `table`（复核 CSV 统计表），支持 `--alpha`、`--one-tailed`、`--json`、`--strict`；`t`/`z`/`r` 默认双侧，显式单侧采用较小尾约定（CSV 行级 `one_tailed` 优先于全局开关，APA 局部提示与全局开关任一生效即用单侧，`F`/`χ²` 恒为右尾）；退出码 `0` / `1` / `2`。
3. **验证套件**：200 组固定种子三端性质测试 + ≥ 12 条 R `statcheck` 1.6.1 黄金用例 + `scripts/oracle_scipy.py`（300 组 `scipy.stats` 尾部精度对拍与 30 组一致性/CLI 端到端测试）。

## 生态查重与当前状态

- Gate 0（2026-11-30）完成 Mooncakes 全量索引复查（4,146 个公开模块、4,159 个 Git 索引路径、27,630 条版本记录），未发现撞名或直接同类。模块名定为 `z2823253773-p/statcheck`，采用 Apache-2.0 许可证。
- 当前推进 M0–M3 核心库实现，CLI 与可复现命令将在 M4 补齐。

## 构建与测试

```bash
moon check --deny-warn
moon test --deny-warn
moon build --target native --deny-warn
```

## 文档入口

- 参赛项目说明：[PROPOSAL.md](PROPOSAL.md)
- 冻结需求与验收标准：[PRD.md](PRD.md)
- 技术方案与架构：[TECH_DESIGN.md](TECH_DESIGN.md)
- 实施路线图与状态：[ROADMAP.md](ROADMAP.md)
- 验收审查记录：[REVIEW.md](REVIEW.md)
- 协作者与 Agent 规则：[AGENTS.md](AGENTS.md)
