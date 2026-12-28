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

What is protected, from whom, and the rules that follow. The `audit` skill measures the code against it.

- **Report a problem:** a private way to do it, never a public issue
- **What we protect:** a table of data, where it is stored, who can read it
- **Threats:** what would hurt most, who could do it, how far each role is trusted. For AI features also: untrusted text in
  prompts, what the output may trigger, cost
- **Requirements:** numbered, never renumbered, each one testable ("R3: only the owner can read a report")
- **What we trust,** and what we check ourselves
- **Entry points:** every page, route, job, webhook and command, with who may call it and where that is checked. List them from the
  code, not from memory
- **Sessions and sign-in**
- **Rules for code:** what every new entry point has to do
- **Limits against abuse,** and what happens when the limit check itself fails
- **Secrets:** names and where they are kept, never values. How to replace one
- **Dependencies and providers:** who receives which data
- **Keep and delete data,** including on request
- **When something is down; back up and restore; if something goes wrong:** steps that someone can follow under stress. Mark those that
  were never tried

In a public repo, leave out anything that helps an attacker more than a contributor.
