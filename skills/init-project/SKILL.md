---
name: init-project
description: Finish setting up a repo for coding agents after init_project.sh - bring AGENTS.md and CONTRIBUTING.md up to date, write the docs it needs (PRODUCT, DESIGN, SECURITY), and create a tested verify skill. Use when the user asks to set up, migrate or onboard a repo, or to create one of these files.
---

# Set up a repo for agents

**Goal:** an agent that has never seen this repo can change it correctly and prove that the change works. `init_project.sh` creates
and moves the files; this skill gives them the right content. If the user names one part, do only that part.

## Start

1. Run `validate_project.sh`. If it says that `init_project.sh` has something to do, run that first. If it isn't the user's repo, stop.
2. Start a branch from an up-to-date default branch. Changes that `init_project.sh` left uncommitted belong to this work. Ask
   about any others.
3. Read what is there: README, all agent files and docs, CI, package scripts, the last 30 commits, the main entry points.
   Leave what is already good, so that running this again changes nothing.
4. Tell the user in a few lines what you'll write, what you'll skip and why. Ask everything only they can know in one go, then
   continue with what you have.

**Never invent.** Take facts from the code and check them there. Purpose, users, plans, accepted risks and who decides come from the
user. Unanswered questions go under "Open questions" in the doc they belong to.

## 1. AGENTS.md and CONTRIBUTING.md

`AGENTS.md` holds only what an agent needs and can't see from the code, in under 150 lines: one sentence on what this is and what
deploys it, the docs to read, commands, conventions, what isn't obvious. Fill in every TODO or remove the line.

A file that comes from the old layout was written for a different way of working. Go through it line by line:

- **For people** (access, setup, how to propose a change, releases): move to `CONTRIBUTING.md`.
- **Long explanations** of product, design or security: move to the matching doc.
- **Contradicts the global instructions** (`~/dotfiles/agents/AGENTS.md`), such as pushing to `main`, a changelog entry per
  change, attribution lines, or links between agent files: usually outdated, remove. If it looks like a deliberate exception, ask.
- **Repeats the global instructions:** remove, unless other people work on this repo. They don't have the global file.
- **No longer true:** run each command and check each path. Fix or remove.
- An own `CLAUDE.md` or `GEMINI.md`: move its content into `AGENTS.md` and delete it, or keep only `@AGENTS.md` and what is
  specific to that agent.

There is one check command, and CI runs the same. If there is none, propose one.

## 2. Docs

Write only those the repo needs. Each has an outline in [docs.md](docs.md); read it before you write.

| File | Needed when |
|---|---|
| `docs/PRODUCT.md` | Other people use it, or it isn't clear what belongs in it |
| `docs/DESIGN.md` | It has a user interface |
| `docs/SECURITY.md` | It has users, stores other people's data, is reachable from a network, or holds secrets |

A small tool or library often needs none; a few lines in `AGENTS.md` are enough. If the repo already covers a topic elsewhere, keep
that file or move its content, but never have both. `AGENTS.md` lists each doc with what it covers, under the sentence "Read these before
you change what they cover, and update them in the same pull request".

## 3. The verify skill

`.claude/skills/verify/SKILL.md`: how to prove a change in the real thing. Work it out by doing it:

1. Start the app, or run the tool, the way a developer would. Note everything you needed that wasn't written down.
2. Try one normal case, then try to break it: wrong and missing input, the same thing twice, without access or as the wrong role.
3. Write down the steps that worked, with exact commands. Add failures that are expected locally, what costs money or reaches
   real users or data (ask first), and what can only be checked elsewhere.
4. On a machine with Claude's sandbox (WSL, VMs), run every command in it, the check command and the dependency install too. Look for
   blocked hosts, browsers, databases or servers on `localhost`, and files outside the repo. Write down which steps the user has to
   run with `! <command>`. In a container this can't be tested: say so in the skill.
   - What the repo always needs goes into its `.claude/settings.json`, as narrow as possible: a host in
     `sandbox.network.allowedDomains`, a command in `sandbox.excludedCommands`. **Ask first:** both weaken the sandbox for everyone
     who works on the repo, and an excluded command runs without it.
   - `.env.example` is the only env file agents can read. Suggest that name for a template that is called something else.
5. Follow the finished skill once from the top. **Never write a step that you didn't run,** or mark it as not tested.

The frontmatter has `name: verify` and a `description` that says when to use it. Put the skill in the command list of `AGENTS.md`
too, because not every agent finds it by itself. Leave it out if there is nothing to run, such as in a repo with only texts.

## Finish

- **Weaknesses you find don't go into the docs, commits or the pull request.** Tell the user, and write them to
  `.tmp/audit/findings.md`. Accepted risks go into `docs/SECURITY.md` only if the user agrees, and never in a public repo.
- Check that every link and command in the files works, then run the check command and `validate_project.sh`.
- Commit AGENTS.md with CONTRIBUTING.md, the docs, and the verify skill separately. Open one pull request. Besides the usual, it
  lists what you removed from the old files and why, and what the user should read most carefully.

**Done when** `AGENTS.md` has no TODOs, every doc is either written or skipped with a reason, and the verify skill has been
followed once.
