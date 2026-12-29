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
- `docs/SECURITY.md` is a short threat model on purpose. Work out the details yourself, in `.tmp/audit/scope.md`: every entry point
  (page, route, job, webhook, command) with who may call it and where that is checked, and what each principle and threat means for
  it. List them from the code, not from memory. Some repos have numbered requirements instead of principles: use those.
- Agree on the scope. Work part by part, the smallest first.

## What counts as a finding

- A concrete way to trigger it, with `file:line`. State how you know: **tested**, **read in the code**, or **not checked**.
- Try to disprove each finding before you keep it, preferably with a fresh agent that hasn't seen your reasoning.
- Include a control when you probe: an allowed action must succeed, or a broken probe looks like a refusal.
- For each principle, threat and entry point in scope: pass, fail or can't tell, and which test proves it. Reviews that only
  look for bugs miss requirements that nobody implemented.
- Skip accepted risks, known gaps and what the doc says we don't defend against, unless they are worse than described.
- Rate the harm by the threat model: what we protect, and from whom. If it is silent or wrong on something, that is a question for the
  owner, not a finding.

## Easily missed

- Do failing checks really stop a deployment, or do both start at the same time?
- What does a limit do when the check itself fails, or when requests come in parallel?
- Is generated content complete? Check exact counts, not minimums.

## Recording

- `.tmp/audit/findings.md`, with a permanent number per finding. Add new evidence to the existing entry. Git ignores this
  file, so remind the user that it may be the only copy.
- **Never put unfixed weaknesses in commits, issues or pull requests**, also not in private repos: they can become public.
- Then group findings by cause, one pull request per group, each starting with a failing test. Park the small ones.

**Done when** every part, principle, threat and entry point in scope has a result, and the report says what was not checked.
