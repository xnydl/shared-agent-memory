#!/usr/bin/python3
"""Claude Code Stop hook — 共享记忆固化兜底.

本会话有「实质文件改动」却没更新共享记忆库时,提醒主 agent 总结并固化跨-agent
记忆,避免下次重新解释做过的功能。

设计原则(照抄即可,改坏会很烦):
- 只拦一次:stop_hook_active=true 直接放行,绝不死循环。
- 保守触发:只数主 agent(非 subagent)对「非 VAULT」文件的 Edit/Write/NotebookEdit。
- 留逃生口:agent 可回一句「纯探索/琐碎,无需固化」后正常结束。
- Fail-open:任何异常一律放行(exit 0 无输出),绝不卡住正常结束。

安装:
  cp stop-memory-checkpoint.py ~/.claude/hooks/
  # 在 ~/.claude/settings.json 注册:
  #   "hooks": { "Stop": [ { "hooks": [
  #       { "type":"command",
  #         "command":"/usr/bin/python3 ~/.claude/hooks/stop-memory-checkpoint.py" } ] } ] }
"""
import json
import os
import sys

VAULT = os.path.expanduser("~/brain")   # ← 共享记忆库路径,按需改


def main():
    try:
        data = json.load(sys.stdin)
    except Exception:
        return
    if not isinstance(data, dict) or data.get("stop_hook_active"):
        return
    tpath = data.get("transcript_path") or ""
    if not tpath or not os.path.exists(tpath):
        return

    edits, vault_touched = 0, False
    try:
        with open(tpath, "r", encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if not line:
                    continue
                try:
                    ev = json.loads(line)
                except Exception:
                    continue
                if not isinstance(ev, dict) or ev.get("isSidechain"):
                    continue
                msg = ev.get("message")
                content = msg.get("content") if isinstance(msg, dict) else None
                if not isinstance(content, list):
                    continue
                for it in content:
                    if not isinstance(it, dict) or it.get("type") != "tool_use":
                        continue
                    name, inp = it.get("name", ""), (it.get("input") or {})
                    if name in ("Edit", "Write", "NotebookEdit"):
                        fp = str(inp.get("file_path", ""))
                        if fp == VAULT or fp.startswith(VAULT + os.sep):
                            vault_touched = True
                        else:
                            edits += 1
                    elif name == "Bash":
                        cmd = str(inp.get("command", ""))
                        if os.path.basename(VAULT) in cmd and "git" in cmd and ("commit" in cmd or "push" in cmd):
                            vault_touched = True
    except Exception:
        return

    if edits >= 1 and not vault_touched:
        reason = (
            "⏸ 本会话有 %d 处实质文件改动,但还没更新共享记忆库 %s。\n"
            "请判断哪些是跨 agent 该知道的持久事实(新功能/接口/约定/踩坑/架构决策),"
            "更新对应文件(routing 见 %s/INDEX.md)并 git commit & push。\n"
            "若本次纯属琐碎/探索/一次性、无需固化,回一句说明即可正常结束。"
        ) % (edits, VAULT, VAULT)
        print(json.dumps({"decision": "block", "reason": reason}, ensure_ascii=False))


if __name__ == "__main__":
    main()
