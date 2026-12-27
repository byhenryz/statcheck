# 第三方材料与改编声明

项目的核心库、Native CLI 和原创测试采用 [Apache-2.0](LICENSE)。公开源码中另附一组采用 [GPL-3.0-only](LICENSES/GPL-3.0-only.txt) 的 R5 改编测试，见 [src/parser/r_statcheck_golden_test.mbt](src/parser/r_statcheck_golden_test.mbt)。该文件带有 SPDX 标记、上游版权与无担保声明以及改编日期记录。它随 GitHub 源码分发，由 `moon test` 使用；`moon package` 的模块归档通过 `.moonignore` 排除该测试文件，归档保留本说明、上游版权声明与两份许可证文本。

## R statcheck 1.6.1 的测试材料

- **上游项目**：[R statcheck 1.6.1](https://cran.r-project.org/package=statcheck)（固定提交 [`c4b90b10b79e27707e9568a2a5ba5fb47d554af2`](https://github.com/cran/statcheck/tree/c4b90b10b79e27707e9568a2a5ba5fb47d554af2)）
- **上游许可证**：GNU General Public License v3（CRAN [DESCRIPTION](https://github.com/cran/statcheck/blob/c4b90b10b79e27707e9568a2a5ba5fb47d554af2/DESCRIPTION) 为 `GPL-3`，作者 Michele B. Nuijten、Sacha Epskamp 及贡献者；`inst/COPYRIGHT.txt` 为 GPLv3 or later）；本仓库中的改编测试按 `GPL-3.0-only` 分发，完整许可证文本见 [LICENSES/GPL-3.0-only.txt](LICENSES/GPL-3.0-only.txt)。
- **上游权利人与原样版权及无担保声明**（完整原样副本见 [LICENSES/R-statcheck-COPYRIGHT.txt](LICENSES/R-statcheck-COPYRIGHT.txt)，来源 [`inst/COPYRIGHT.txt`](https://github.com/cran/statcheck/blob/c4b90b10b79e27707e9568a2a5ba5fb47d554af2/inst/COPYRIGHT.txt)）：

```text
statcheck: Extract statistics from articles and recompute p-values

Copyright (C) <2020>  <Michèle B. Nuijten & Sacha Epskamp>

This program is free software: you can redistribute it and/or modify
it under the terms of the GNU General Public License as published by
the Free Software Foundation, either version 3 of the License, or
(at your option) any later version.

This program is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
GNU General Public License for more details.

You should have received a copy of the GNU General Public License
along with this program.  If not, see <https://www.gnu.org/licenses/>.
```

成组 APA 输入、显著性判定场景和多条同句抽取用例改编自以下上游测试文件：

- [test-error.R](https://github.com/cran/statcheck/blob/c4b90b10b79e27707e9568a2a5ba5fb47d554af2/tests/testthat/test-error.R)
- [test-decisionerror.R](https://github.com/cran/statcheck/blob/c4b90b10b79e27707e9568a2a5ba5fb47d554af2/tests/testthat/test-decisionerror.R)
- [test-extract-t-tests.R](https://github.com/cran/statcheck/blob/c4b90b10b79e27707e9568a2a5ba5fb47d554af2/tests/testthat/test-extract-t-tests.R)

### 改编记录（GPLv3 第 5 条）

- **2026-11-30**：MoonBit `statcheck` 项目（Hengrui Zhang / `byhenryz`）选取并调整部分 APA 输入，将预期结果改写为 MoonBit 断言，将上游 `error` 和 `decision_error` 标志映射到本项目的五档判定，并补充本项目边界用例。
- **2026-12-03**：将该组改编测试从 `src/parser/parser_test.mbt` 迁至带 `SPDX-License-Identifier: GPL-3.0-only` 头的独立测试文件，随附 [LICENSES/GPL-3.0-only.txt](LICENSES/GPL-3.0-only.txt)。
- **2026-12-04**：按 GPLv3 第 4、5 条随仓库保留上游 `inst/COPYRIGHT.txt` 原样版权与无担保声明（[LICENSES/R-statcheck-COPYRIGHT.txt](LICENSES/R-statcheck-COPYRIGHT.txt)），并在 `src/parser/r_statcheck_golden_test.mbt` 文件头及本文件中显式载明权利人 `Michèle B. Nuijten & Sacha Epskamp` 及版权原文。
- **2026-12-27**：随工具链升级至 MoonBit `1.0.0-rc3` 执行 `moon fmt` 格式化，并通过 `.moonignore` 继续将该测试文件排除出 `mooncakes.io` 发布归档。

## 其他独立验证工具

研发验收阶段在外部使用 R 与 Python SciPy 独立对拍行为和尾部精度，运行产品时仅依赖 MoonBit 标准库，不分发其源码。SciPy 1.18.0 采用 BSD-3-Clause，许可证见 [SciPy 1.18.0 LICENSE.txt](https://github.com/scipy/scipy/blob/v1.18.0/LICENSE.txt)。
