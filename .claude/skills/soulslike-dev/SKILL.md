---
name: soulslike-dev
description: Resume development of this original Roblox Souls-like, choose an efficient Claude workflow, and hand back a tested milestone.
---

At takeover, read CLAUDE-HANDOFF.md at the project root. For a continuing task, read its checkpoint and inspect only the affected files. CLAUDE.md already imports the shared AGENTS.md rules.

If invoked without a build request, give the owner a three-line readback of the goal, current blocker, and next milestone. Then wait for their story pitch or first task. When given a task, implement it through the relevant entry point and test the agreed outcome.

Use the Sonnet family for normal implementation. Use Haiku for small, well-specified edits or summaries when already working in that model. A local build, checksum, file search, or asset inventory can usually be done with a shell or Python command. Reserve Opus for a specific difficult decision or failure with evidence. If a different model would help, give the owner the exact question and suggested model switch. Avoid duplicate reviews and parallel agents by default. Keep verification and visual quality intact.

At a milestone or model change, replace the checkpoint at the bottom of CLAUDE-HANDOFF.md with what changed, tests and results, remaining uncertainty, and the exact next action. Keep it short enough for the next assistant to resume without the transcript.
