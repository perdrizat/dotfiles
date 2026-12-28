---
name: audit
description: Audit a repo's code or docs against what is intended - security, correctness, docs that disagree with the code. Use when asked for an audit, a security check of existing code, or a check that requirements are met. Not for reviewing a single change (use a code review for that).
---

# Audit

**Goal:** a list of proven problems, ordered by harm to users. Report only: fix nothing in the same session.

## Before you start

- You need something to measure against: who may do what, what is trusted, the worst thing that could happen. Look in
  `AGENTS.md` and `docs/`, above all `docs/SECURITY.md` (the `init-project` skill has an outline). If it's missing, draft it from
  the code, mark everything you can't know as a question for the owner, and settle that first. Otherwise you only compare the
  code with itself.
- Agree on the scope. Work part by part, the smallest first.

## What counts as a finding

- A concrete way to trigger it, with `file:line`. State how you know: **tested**, **read in the code**, or **not checked**.
- Try to disprove each finding before you keep it, preferably with a fresh agent that hasn't seen your reasoning.
- Include a control when you probe: an allowed action must succeed, or a broken probe looks like a refusal.
- For each stated requirement and each entry point: pass, fail or can't tell, and which test proves it. Reviews that only
  look for bugs miss requirements that nobody implemented.
- Skip accepted risks and known gaps, unless they are worse than described.

## Easily missed

- Do failing checks really stop a deployment, or do both start at the same time?
- What does a limit do when the check itself fails, or when requests come in parallel?
- Is generated content complete? Check exact counts, not minimums.

## Recording

- `.tmp/audit/findings.md`, with a permanent number per finding. Add new evidence to the existing entry. Git ignores this
  file, so remind the user that it may be the only copy.
- **Never put unfixed weaknesses in commits, issues or pull requests**, also not in private repos: they can become public.
- Then group findings by cause, one pull request per group, each starting with a failing test. Park the small ones.

**Done when** every part and requirement in scope has a result, and the report says what was not checked.
