---
name: git-commit-staged
description: Commit only the currently staged git changes and write a summarized commit message. Use when the user asks to commit staged files or invokes /git-commit-staged.
---

# git-commit-staged

把**当前已暂存**的改动一次性提交，并为这次改动总结一条清晰的 commit message。

## 规则

- 只提交暂存区：只用 `git commit`（不带 `-a`、不先 `git add`、不动未暂存/未跟踪文件）。
- 不做 `--amend`、`--no-verify`、不 push，除非用户明确要求。
- 预提交钩子失败时：报告错误并停止，不要绕过。
- 如果调用时带了参数，把参数理解为本次提交的主题或 message 偏好。

## 步骤

1. **查看暂存内容**
   ```bash
   git diff --cached --stat
   git diff --cached
   ```
   - 若 `git diff --cached --name-only` 为空：告诉用户暂存区为空，列出 `git status --short` 里其他改动，结束。**不要自动 stage。**

2. **提交前检查**
   - 若暂存了疑似机密（`.env`、`credentials*`、`*.key`、`*.pem`、`.claude/settings.local.json` 等）：指出文件并停下，等用户确认。
   - 本项目特别注意：`assets/storage/account.data`、`assets/storage/actor.data` 是入库的样例存档，服务端运行时会改写；若它们在暂存区，先看 diff，确认不是运行时误改。

3. **写 commit message**
   - 基于 `git diff --cached` 的真实内容，按模块归纳改动，不要逐文件复读。
   - 格式：
     ```
     <subject：英文祈使句，一句话概括，≤ 50 字符，不加句号>

     - <中文要点 1>
     - <中文要点 2>

     Co-Authored-By: Claude Code <noreply@anthropic.com>
     ```
   - 改动很简单时可以不写正文。
   - 正文要点聚焦"改了什么、为什么"，不要罗列无信息量的文件名。

4. **提交**
   ```bash
   git commit -F - <<'EOF'
   ...message...
   EOF
   ```

5. **汇报**
   - 运行 `git log -1 --stat --oneline`。
   - 用中文告诉用户：commit hash、subject、改动的文件和 +/- 行数、是否还有未提交的改动。

## 输出示例

已提交 `35dba2b`：`Add staged commit skill and dist script`

- 4 files changed, 126 insertions(+), 2 deletions(-)
- 暂存区已清空，工作区仍有 2 个未跟踪文件
