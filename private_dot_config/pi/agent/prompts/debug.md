---
description: Reproduce a bug, identify its cause, and verify a fix
---

Investigate and fix: $ARGUMENTS

Establish expected versus observed behavior. Inspect the relevant code,
logs, and tests. Attempt the smallest reliable reproduction.

Before changing production code:

- State the leading hypothesis and the evidence supporting it.
- Identify a check that would distinguish it from plausible alternatives.
- Run that check when feasible.

Fix the root cause with a focused change. Avoid speculative fixes,
unrelated cleanup, and silently suppressing errors.

Add a regression test when practical. Confirm it exposes the original
problem and passes with the fix. Run adjacent tests for affected behavior.

If reproduction is blocked, explain what is missing and distinguish
confirmed facts from hypotheses. Do not present an unverified fix as proven.

Finish with the cause, fix, verification results, and remaining uncertainty.
