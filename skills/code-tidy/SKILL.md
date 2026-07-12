---
name: code-tidy
description: Verify-stage quality-only cleanup pass (v0.6 S1.3). After all Phases are implemented and before the E2E/security gates, review the accumulated diff for reuse opportunities, over-complexity, and wrong abstraction levels, then apply ONLY safe, behavior-preserving cleanups. This is NOT a bug hunt — correctness stays with tests, E2E, and the security audit. Especially valuable under Pattern A (Opus reviewing GLM's output).
---

# code-tidy — quality-only cleanup pass

Mirrors the native `/code-review`'s tidy intent (the old `/simplify`): improve cleanliness, **not** correctness.

## When
Run-phase verify cluster: after all business Phases are implemented, before E2E. Under Pattern A this is best run in the Opus verify session, reviewing GLM's build.

## Scope — review the diff for:
1. **Reuse** — duplicated logic an existing util/service already covers; copy-pasted blocks.
2. **Simplicity** — needless complexity, dead code, over-engineered indirection, redundant state.
3. **Altitude** — wrong abstraction level (logic in the controller that belongs in the service; a one-off helper that should be inlined).
4. **Consistency** — drift from the conventions captured in RECON.md (naming, error handling, API wrapper, i18n).

## Apply
- Apply ONLY safe, behavior-preserving edits. If a cleanup would change behavior or is uncertain → do NOT apply; log it as a suggestion in `${TASK_DIR}/交付/实施决策.md`（TASK_DIR = 任务档案夹，由 dispatch prompt 提供）.
- After applying, re-run the affected module's build + unit tests. Green → keep. Red → revert that edit.

## Do NOT
- Do NOT hunt for correctness bugs or security issues — that's tests, E2E, and security-auditor. If you spot a real bug, write it to `${TASK_DIR}/交付/阻塞登记.md` (L1) for debugger; do not fix it here.
- Do NOT touch `docs/01-设计/*` contracts.

## Output
- Applied cleanups: short list (file + what changed).
- Deferred suggestions: appended to `${TASK_DIR}/交付/实施决策.md`.
