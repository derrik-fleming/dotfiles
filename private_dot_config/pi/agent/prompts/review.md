---
description: Review changes for concrete correctness and regression risks
---

Review target: $ARGUMENTS

If no target is supplied, review staged and unstaged tracked changes,
and inspect relevant untracked source files. State the scope reviewed.
For a branch review, identify the comparison base.

Read surrounding code and relevant callers before drawing conclusions.
Focus on correctness, security, data integrity, compatibility, concurrency,
and missing coverage that conceals a concrete bug.

Report only actionable issues introduced or exposed by these changes.
Skip style preferences and speculative concerns without a credible
failure path. Do not modify files.

For each finding provide:

- Severity and a concise title.
- File and line reference.
- The triggering condition.
- The resulting incorrect behavior.
- A focused correction or test suggestion.

Order findings by impact. Separate confirmed issues from questions
requiring more evidence. If none are found, say so and identify meaningful
coverage gaps. Do not invent findings to fill a quota.
