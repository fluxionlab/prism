# M-04.1 PR 三平台 CI 与合入 `main` 摘要

- **PR URL**：`https://github.com/fluxionlab/prism/pull/29`
- **PR 编号**：`#29`
- **分支**：`prism-perceus-array-retention-and-rc-gate-v2` -> `main`
- **分支最新提交 SHA（`headRefOid`）**：`b7474b364431fa7e2bc3d0da8dca902f7ffdf66b`
- **合前 `origin/main` SHA**：`4f683dca87fcaee5ce437eaa101bc04aaf5bdf50`（`git fetch origin && git merge --no-edit origin/main` 输出 `Already up to date.`）
- **合后 `origin/main` 合并提交 SHA**：`c838133734d0ba9b05d5d03760db394139a1c1a6`（`Merge pull request #29 from fluxionlab/prism-perceus-array-retention-and-rc-gate-v2`，`mergedAt: 2027-01-01T16:22:52Z`）
- **GitHub Actions Workflow Run**：`https://github.com/fluxionlab/prism/actions/runs/53162152076`
  - `check (ubuntu-latest)`：`SUCCESS`（`4m5s`，`https://github.com/fluxionlab/prism/actions/runs/53162152076/job/164631001690`）
  - `check (windows-latest)`：`SUCCESS`（`8m3s`，`https://github.com/fluxionlab/prism/actions/runs/53162152076/job/164631003186`）
  - `check (macos-latest)`：`SUCCESS`（`9m52s`，`https://github.com/fluxionlab/prism/actions/runs/53162152076/job/164631000575`；注：首次排队因 GitHub Actions macOS arm64 hosted runner 容量紧张在 15m0s 未获取到 runner 而 `CANCELLED`，0 步骤执行；经 `gh run rerun 53162152076 --failed` 重排后单次运行全绿通过）
- **流程文档隔离核对**：`git ls-tree -r --name-only origin/main | grep docs/prism-perceus-array-retention-and-rc-gate-v2` 为空（`CLEAN_MAIN`）；`.deps/{delta,layout,locus,headless}` 均 `dirty=0`。
