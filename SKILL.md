---
name: shared-agent-memory
description: 给 Claude Code(cc)和 Codex 建一套共用的「记忆 + 技能库」(Obsidian vault + 私有 git),让两个 agent 跨会话、跨工具读写同一份持久记忆,完成需求后自动固化,不用每次重新解释做过什么。包含:发现现有记忆 → 建 vault → 双向 wiring(启动自动读)→ 技能 symlink 共享 → 用 symlink 迁移细粒度记忆而不破坏原生系统 → 密钥防护(gitignore + secrets/ + pre-commit 钩子)→ 完成即固化(Stop hook 兜底)。当用户说"cc 和 codex 共用记忆/技能"、"不想每次重复解释自己在做什么"、"搭个 AI/agent 记忆库"、"Obsidian 记忆 vault"、"跨终端/跨机器同步 agent 记忆"、"set up shared memory for my coding agents" 时使用。
---

# Shared Agent Memory — cc + codex 共用记忆 / 技能库

给两个(或多个)文件型记忆的 CLI agent —— 典型是 **Claude Code(cc)和 Codex** —— 建**一套**权威的共享记忆库,两边启动时自动读、完成实质工作后自动写回,从此换 agent / 换会话 / 换机器都不用重新解释上下文。

核心原则:**不合并两套原生记忆的格式(它们通常不兼容),而是在其上叠一个共享层;用 symlink 把细粒度记忆"挂"进共享库,既统一来源又不破坏任一 harness。**

---

## 何时用
- 用户有 cc 和 codex(或两个 file-memory agent),抱怨"每次开新会话都要重讲一遍"。
- 想要"一套记忆 + 一套技能"两个 agent 共用。
- 想用 Obsidian + git 管理 agent 记忆,跨机器同步。

## 前置
- `git`;建议 `gh`(建私有远端);可选 `obsidian`(`brew install --cask obsidian`,纯人看,agent 不需要)。
- 确认两个 agent 的记忆/启动文件位置(见步骤 0)。

---

## 架构(先理解再动手)

```
~/brain/                      ← 共享 vault(私有 git 仓库,唯一权威跨-agent 层)
├── INDEX.md                  ← 启动简报:两个 agent 开局先读这个
├── PROFILE.md                ← 用户身份 + 工作偏好(durable)
├── PRINCIPLES.md             ← 全局操作原则
├── projects/<name>.md        ← 各项目蒸馏记忆
├── skills/<skill>/           ← cc+codex 共用技能(SKILL.md);symlink 进两边
├── cc-memory/                ← cc 原生 memory 整目录移进来;原位留 symlink
└── secrets/                  ← 密钥本地区(整体 gitignore,Obsidian/agent 可读,绝不 push)

cc:  ~/.claude/CLAUDE.md            → 写一行"会话开始先读 ~/brain/INDEX.md"
codex: ~/.codex/AGENTS.md           → 同上
两边原生 auto-memory 保留作各自"草稿/细粒度层";跨 agent 的持久事实写 ~/brain。
```

要点:
- **共享层 vs 原生层**:vault 放"两个 agent 都该知道的"(用户、原则、项目核心、踩坑);各自一次性 / 细粒度的留原生记忆。
- **启动自动读**:靠两个 agent 的**全局启动文件**(cc=`~/.claude/CLAUDE.md`,codex=`~/.codex/AGENTS.md`)各加一行指针 → 每次会话自动加载,实现"不用提醒"。
- **统一不破坏的关键技巧**:把某个原生记忆目录**移进** vault,原位置换成 **symlink** → harness 透过 symlink 照常读写,文件实体却在 vault 里(被 git 版本化 + 另一个 agent 也能读)。

---

## 步骤

### 0. 发现现状(别假设,先看)
```bash
ls -la ~/.claude/projects/*/memory/ 2>/dev/null      # cc 原生记忆
ls -la ~/.codex/memories/ 2>/dev/null                # codex 原生记忆(可能已 git 化)
cat ~/.codex/AGENTS.md 2>/dev/null; wc -c ~/.claude/CLAUDE.md   # 两边全局启动文件
ls ~/.claude/skills/ ~/.codex/skills/ 2>/dev/null    # 两边技能(格式相同 = SKILL.md)
```
判断:两套记忆**格式是否兼容**(通常不)。**结论:不要 symlink 合成一个目录互相覆盖**——保留各自原生,叠共享层。

### 1. 建 vault
```bash
mkdir -p ~/brain/{projects,skills,secrets}
git -C ~/brain init -q
```
写四个核心文件(骨架见 `assets/` 或按上面结构 inline 写):
- `INDEX.md`:启动简报(谁 / 原则 / 在做什么 / 细粒度记忆在哪 / 共享技能)。**保持精简**,它每次启动都进上下文。
- `PROFILE.md`:用户身份 + 工作偏好(从两边原生记忆蒸馏)。
- `PRINCIPLES.md`:操作原则(可提炼成熟方法论,如 Karpathy 的"想清楚再写/最简实现/外科手术式改动/目标驱动")。
- `README.md`:给人看,解释这个 vault 是什么、怎么用。

### 2. 双向 wiring(让两个 agent 启动自动读)
- cc:把指针写进 `~/.claude/CLAUDE.md`(全局,每个会话加载)。
- codex:把同样的指针加进 `~/.codex/AGENTS.md`(全局)。

指针内容模板:
> 权威记忆库在 `~/brain`。**会话开始先读 `~/brain/INDEX.md`**,按需深入 `PROFILE`/`PRINCIPLES`/`projects/*`。跨 agent 持久事实写进 `~/brain` 并 commit;项目内细节用各自原生 memory。

### 3. 技能共用(symlink)
cc 和 codex 的 skill **格式相同**(`SKILL.md` + frontmatter)。把要共享的技能实体放进 `~/brain/skills/`,symlink 进两边:
```bash
for s in <skill1> <skill2>; do
  [ -d ~/.claude/skills/$s ] && [ ! -L ~/.claude/skills/$s ] && mv ~/.claude/skills/$s ~/brain/skills/$s
  ln -sfn ~/brain/skills/$s ~/.claude/skills/$s
  ln -sfn ~/brain/skills/$s ~/.codex/skills/$s
done
```
**写一次,两个 agent 都有。** 注意跳过 codex/cc 各自的内置/bundled 技能(只共享通用的)。

### 4. 迁移细粒度记忆(symlink 技巧,不破坏 harness)
把 cc 整个 memory 目录移进 vault,原位留 symlink:
```bash
src=~/.claude/projects/<project-hash>/memory; dst=~/brain/cc-memory
[ ! -L "$src" ] && [ ! -e "$dst" ] && mv "$src" "$dst" && ln -s "$dst" "$src"
head -1 "$src/MEMORY.md"   # 验证读穿透 OK
```
效果:cc 原生 auto-memory 照常工作 + codex 现在能读 cc 全部细粒度记忆 + cc 以后自动写的新记忆自动进 vault。

### 5. 密钥防护(local-yes / git-no,三层)
迁移前**必扫密钥**(原生记忆里常有明文密码 / API key):
```bash
grep -rinE 'sk-[A-Za-z0-9]{20,}|gh[posru]_[A-Za-z0-9]{30,}|password|密码|-----BEGIN .*PRIVATE KEY' ~/brain/cc-memory/ 2>/dev/null
```
处理:
1. 密钥**值**抽进 `~/brain/secrets/`(整体 gitignore,Obsidian/agent 本地可读,**永不 push**)。
2. 会同步的记忆里只留**指针/脱敏行**(把"明文在 secrets/xxx")。索引文件里内联的密码也要抹掉。
3. `.gitignore` 加:
   ```
   secrets/*
   !secrets/README.md
   ```
4. 装 **pre-commit 钩子**(见 `assets/pre-commit`)做兜底,扫到密钥模式就拦 commit:
   ```bash
   mkdir -p ~/brain/.githooks && cp assets/pre-commit ~/brain/.githooks/pre-commit
   chmod +x ~/brain/.githooks/pre-commit
   git -C ~/brain config core.hooksPath .githooks
   ```
   **务必测**:stage 一个含假 `sk-...` 的文件,确认被拦;干净内容放行。
- 策略一句话:**密钥可以留在本地 vault,但绝不进 git。**

### 6. 完成即固化(让"不用重复解释"真正落地)
两层:
- **协议**:在两个 agent 的 always-on 启动文件里都写:"完成实质需求(代码落地/修复/部署/重要决策)后,结束前总结 + 把跨 agent 持久事实写进 `~/brain` + git commit。纯问答/探索不写。"
- **cc Stop hook 兜底**(见 `assets/stop-memory-checkpoint.py`):本会话有真实文件改动却没更新 `~/brain` 时,提醒一次去固化。装法:
  ```bash
  cp assets/stop-memory-checkpoint.py ~/.claude/hooks/
  # 在 ~/.claude/settings.json 的 hooks.Stop 注册:
  #   {"hooks":[{"type":"command","command":"/usr/bin/python3 ~/.claude/hooks/stop-memory-checkpoint.py"}]}
  ```
  codex 无等价"回灌模型"钩子,只靠协议 + 它原生记忆习惯。

### 7. 建私有远端 + 验证
```bash
git -C ~/brain add -A && git -C ~/brain commit -m "init shared agent memory"
gh repo create brain --private --source ~/brain --remote origin --push   # 私有!
```
验证清单见下。

---

## 关键 gotcha(血泪)
- **别盲目复制**:坚持单一真相源,否则两份同事实会漂移。用 symlink,不要 cp。
- **别合并两套原生格式**:cc 的 MEMORY.md 是索引、codex 的是大档案 + 独有的 PROFILE/ACTIVE,symlink 合到一起会互相覆盖、损坏档案。保留原生、叠共享层。
- **私有库也要挡密钥**:私有库会被 clone、加协作者、token 会泄露。admin 密码 / `sk-` key 必须留在 gitignored `secrets/`,不进 git。
- **钩子必须 fail-open + 只拦一次 + 保守触发**:Stop hook 用 `stop_hook_active` 守卫防死循环;解析异常一律放行;只在"真有文件改动且没更新记忆"时才提醒,否则天天打断你。
- **蒸馏而非堆砌**:`INDEX.md` 要短(每次进上下文);细粒度沉到 `cc-memory/` / `projects/`。
- **先评估你已有的**:别被"网红工具"带着装一堆。很多 MCP / 记忆方案跟你现成的重叠甚至更简陋——只取真正补足的。
- **运行环境可能自带密钥防护**:有的 harness 会拦截含密钥字面量的命令/输出。核验时别在命令里硬写真密钥;靠 Read 文件 + pre-commit 钩子判断。

## 验证清单
```bash
git -C ~/brain ls-files | grep -iE 'password|secret|sk-' ; echo "↑应无密钥"
git -C ~/brain ls-files secrets/            # 应只有 README
head -1 ~/.claude/projects/*/memory/MEMORY.md  # cc 读穿透 OK
ls -l ~/.claude/skills/ ~/.codex/skills/ | grep brain   # 技能 symlink 指向 vault
gh repo view <owner>/brain --json isPrivate   # 必须 true
( cd ~/brain && .githooks/pre-commit </dev/null; echo "hook ok" )
```

## Bundled assets
- `assets/pre-commit` — 密钥扫描 pre-commit 钩子(repo 通用)。
- `assets/stop-memory-checkpoint.py` — cc Stop hook,记忆固化兜底(顶部 `VAULT` 变量可改)。
