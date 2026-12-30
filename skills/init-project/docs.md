# Outlines for the docs

Pick the headings that apply and leave out the rest: an empty section is worse than none. Write short sentences and tables, for people
and agents alike. State how it is now, not how it came to be. Say each thing in one file and link to it from the others. Plans and
tasks belong in the issue tracker.

## docs/PRODUCT.md

What it's for, who uses it and where it's going.

- **What it does:** the problem and the answer, in one paragraph
- **Who it's for,** and who it isn't for
- **What people do:** the main steps, from first contact to result
- **Who can do what:** a table of roles and rights, checked against the code
- **Limits:** quotas, sizes, costs per use
- **Business model**
- **What we don't build,** and why. This saves the most discussion with agents
- **Principles** that decide unclear cases
- **Open questions**

## docs/DESIGN.md

How it looks, behaves and sounds.

- **Where the look comes from,** and whether it may change
- **Colors, type, spacing:** the names used in the code, their values and when to use them
- **Building blocks:** existing components and classes, and where they are. Use these before adding new ones
- **Layout and behavior:** phone and desktop, loading, empty and error states
- **Accessibility:** contrast, keyboard, labels, reduced motion
- **Words:** tone, form of address, terms to use and to avoid, languages
- **Known gaps**

For a command line tool: output format, colors, exit codes, wording of errors.

## docs/SECURITY.md

A threat model in about one page: what matters, what could go wrong, and what we do about it. It gives agents the owner's judgement.
Without it they assume the worst and get overcautious, or miss what matters. It is no requirements spec and no list of findings.

- **Report a problem:** public repos only. A private way to do it, never a public issue
- **What we protect:** the few things that matter, who may access them, and the worst that could happen. Secrets by name and place, never
  the value
- **Who and what we trust:** roles, services and providers, and where untrusted input comes in. Name the kinds ("public API", "uploaded
  files", "web pages in a prompt"), not every route
- **Threats:** the 3-7 that matter, worst first. Each says who does what to what, and our answer: prevent, limit or accept. A threat
  stays true after a bug is fixed: "a customer reads another customer's data", not "the export lacks a check"
- **What we don't defend against,** and why. This is what stops overcautious work
- **Principles:** 3-7, numbered and never renumbered, so that findings can refer to them. Specific to this repo, and including the rules
  that must never break: "P2: a user can never read another user's data", not "least privilege"
- **Decisions:** only the major ones, which shape the principles or another section here. Numbered, with date, reason, and when to look
  at them again. The reasons for smaller choices belong in the commit message
- **Open questions** for the owner

**How to get there:**

1. Draft it from the code: what is stored, who can sign in, where input from outside arrives, who receives data.
2. For each place where untrusted input comes in, go through STRIDE: pretending to be someone else, changing data, denying an action,
   leaking data, making it unavailable or expensive, gaining rights. With AI features also: untrusted text in prompts, and what the
   output may trigger. This is a checklist for thinking: don't use it as headings, and don't write down what doesn't matter here.
3. Ask the owner, with your best guess for each: What is the worst that could happen? Whom do we trust, and how far? What do we accept?
   These answers are the most valuable part of the doc.

**What belongs elsewhere:**

- Every route with its check, and detailed test cases: the `audit` skill works them out from the code, where they can't go stale.
- Steps for backup, restore and emergencies: `docs/RUNBOOK.md`, only if someone will need them. Mark steps that were never tried.
- Concrete weaknesses that aren't fixed: `.tmp/audit/findings.md`. A deliberate limit belongs in the doc, in a public repo too ("we
  don't defend against someone with access to the laptop"). Ask the owner first, and leave out anything that shows how to attack.

**More detail** only if the owner wants it, or if the damage justifies it, such as with payments, health data or many customers. If a
repo already has a detailed doc, keep it, and suggest a shorter one instead of cutting it.
