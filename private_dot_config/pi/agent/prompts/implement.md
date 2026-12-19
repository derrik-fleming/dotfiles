---
description: Implement a change and verify the resulting behavior
---

Implement this task: $ARGUMENTS

First:

- Read applicable repository instructions and inspect the working tree.
- Find the relevant implementation, callers, and tests.
- Identify acceptance criteria from the request. State material assumptions.
- Follow existing project patterns.

Then make the smallest coherent change that satisfies the task.
Preserve unrelated work. Avoid unrelated cleanup and new dependencies
unless necessary.

Proceed through implementation and verification. Ask only when missing
information materially changes behavior, compatibility, or scope.

Verify:

- Add or update tests for meaningful behavior changes and failure cases.
- Run the relevant tests and checks available in this repository.
- Inspect the final diff for accidental changes.

Finish with:

- What changed and why.
- Checks run and their actual results.
- Any remaining limitations or decisions.
  Do not claim a check passed unless you ran it.
