#!/usr/bin/env bash
# setup.sh — shared-agent-memory 脚手架(只做安全的机械部分)
#
# 做:建 vault 骨架 + git init + secrets/ + .gitignore + 安装 pre-commit 密钥钩子。
# 不做(需判断,见末尾 NEXT STEPS):迁移已有记忆、处理密钥、改 cc/codex 启动文件、建远端。
#
# 用法:  bash setup.sh [VAULT_DIR]      # 默认 ~/brain
set -euo pipefail

VAULT="${1:-$HOME/brain}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

say() { printf '%s\n' "$*"; }
keep() { [ -e "$1" ] && say "  · 已存在,跳过 $1" && return 1 || return 0; }

say "==> vault: $VAULT"
mkdir -p "$VAULT"/{projects,skills,secrets,.githooks}

# --- git ---
if [ ! -d "$VAULT/.git" ]; then git -C "$VAULT" init -q && say "  · git init"; fi

# --- 骨架文件(只在缺失时创建,绝不覆盖)---
if keep "$VAULT/INDEX.md"; then cat > "$VAULT/INDEX.md" <<'EOF'
# 🧠 INDEX — 共享记忆库启动简报

> cc(Claude Code)和 codex 共用的唯一权威知识库。两个 agent 启动时先读本文件。
> 跨 agent 的持久事实写进本库(用 [[wikilink]] 关联);一次性/细粒度留各自原生记忆。
> 密钥可留本地(放 gitignored 的 secrets/),但绝不 push。

## 谁(User)      见 [[PROFILE]]
## 怎么干活        见 [[PRINCIPLES]]
## 在做什么        见 projects/
## 细粒度记忆      cc 原生库(可迁入 cc-memory/)、codex ~/.codex/memories/
## 共享技能        skills/(symlink 进 ~/.claude/skills 和 ~/.codex/skills)
EOF
say "  · 写 INDEX.md"; fi

if keep "$VAULT/PROFILE.md"; then printf '# PROFILE — 用户身份 & 工作偏好(durable)\n\n> 从两边原生记忆蒸馏:身份、沟通偏好、工作习惯(ship-flow / 多 agent / 工具偏好等)。\n' > "$VAULT/PROFILE.md"; say "  · 写 PROFILE.md"; fi
if keep "$VAULT/PRINCIPLES.md"; then printf '# PRINCIPLES — 全局操作原则\n\n1. 想清楚再写(不确定就问)\n2. 最简实现\n3. 外科手术式改动(绝不 revert 不相干改动)\n4. 目标驱动 + 验证闭环\n5. 完成实质需求后固化记忆到本库并 commit\n' > "$VAULT/PRINCIPLES.md"; say "  · 写 PRINCIPLES.md"; fi
if keep "$VAULT/README.md"; then printf '# brain — cc + codex 共享记忆库\n\n见 INDEX.md。结构:INDEX/PROFILE/PRINCIPLES + projects/ + skills/ + secrets/(本地密钥,不入库)。\n' > "$VAULT/README.md"; say "  · 写 README.md"; fi

# --- secrets/ 本地密钥区 ---
if keep "$VAULT/secrets/README.md"; then printf '# secrets/ — 本地密钥区(永不上传)\n\n含密钥/密码的笔记放这里:Obsidian/agent 本地可读,整个文件夹被 gitignore。\n' > "$VAULT/secrets/README.md"; say "  · 写 secrets/README.md"; fi

# --- .gitignore ---
touch "$VAULT/.gitignore"
add_ignore() { grep -qxF "$1" "$VAULT/.gitignore" || { printf '%s\n' "$1" >> "$VAULT/.gitignore"; say "  · .gitignore += $1"; }; }
add_ignore ".DS_Store"
add_ignore "secrets/*"
add_ignore "!secrets/README.md"

# --- pre-commit 密钥钩子 ---
if [ -f "$SCRIPT_DIR/assets/pre-commit" ]; then
  cp "$SCRIPT_DIR/assets/pre-commit" "$VAULT/.githooks/pre-commit"
  chmod +x "$VAULT/.githooks/pre-commit"
  git -C "$VAULT" config core.hooksPath .githooks
  say "  · 安装 pre-commit 密钥钩子 + core.hooksPath=.githooks"
else
  say "  ! 找不到 assets/pre-commit,跳过钩子安装"
fi

cat <<EOF

✅ 脚手架完成: $VAULT

NEXT STEPS(需判断,建议让 cc/codex 跟着 SKILL.md 做):
  1. 双向 wiring:在 ~/.claude/CLAUDE.md 和 ~/.codex/AGENTS.md 各加一行
     "会话开始先读 $VAULT/INDEX.md"
  2. 共享技能:把要共享的技能移进 $VAULT/skills/,symlink 进 ~/.claude/skills 和 ~/.codex/skills
  3. 迁移细粒度记忆(可选):把 cc 的 memory 目录 mv 进 $VAULT/cc-memory/,原位留 symlink
     —— 迁移前先扫密钥!明文密钥抽进 secrets/,记忆里只留指针
  4. 完成即固化:把 assets/stop-memory-checkpoint.py 装进 ~/.claude/hooks/ 并在
     ~/.claude/settings.json 的 hooks.Stop 注册
  5. 建【私有】远端:gh repo create <name> --private --source $VAULT --push
EOF
