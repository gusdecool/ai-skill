---
name: gd-spec-and-plan
description: Use when a task has more than one step, when you write or update a spec or plan, when you show a design (database schema, API, dashboard) before building it, or when a ticket spans several repos.
license: MIT
metadata:
  author: gusdecool
  version: "1.0"
---

# Specs, plans and designs

One spec and one plan per module, kept in the repo, ticked as the work lands, with the design reviewed as a file before
anything is built.

## Files

- Specs live in `docs/specs/<module>.md` and plans in `docs/plans/<module>.md`. A module is a feature area, such as
  `auth` or `billing`. Commit both with the work.
- No date in the filename. This wins over any skill that names files by date (`superpowers:brainstorming`,
  `superpowers:writing-plans`).
- Update the module's files in place: the spec describes the module as it is meant to be now, the plan holds only the
  current work. Git history keeps the earlier versions.
- A repo that already has a plans folder keeps using it only when its `AGENTS.md` says so.
- When work touches a module that still has dated files or files under `docs/superpowers/`, merge them into the
  module's two files and delete them in the same change. The newest decision wins and unfinished steps are kept. Leave
  other modules alone.

## Writing the plan

- Any task with more than one step gets a plan file, written with `superpowers:writing-plans` after
  `superpowers:brainstorming`, even when those skills would size it as a small change.
- Steps are `- [ ]` checkboxes under `### Task N` headings.
- From an issue (GitHub, Linear, Jira) that already reads as a specification (goal, expected behavior or acceptance
  criteria, constraints, no open choices): copy it into the spec file with the issue link on top and the text
  unchanged apart from formatting, then write the plan from it. When the module already has a spec, fold the issue in
  and add the link. If the issue is less clear, ask the one round of questions first (`gd-clarifying-questions`) and
  write the spec from the issue plus the answers.

## Executing and ticking

- Execute a plan of two or more tasks with `gd-load-balancer`. Every dispatch of a worker or subagent, even a single
  task, goes through `gd-load-balancer`: run its pick-provider script and launch the agent and model it prints, and
  never default to the orchestrator's own provider.
- A one-task plan with no worker dispatched uses `superpowers:executing-plans`. Never run
  `superpowers:subagent-driven-development` on its own for a plan of two or more tasks.
- Ticking is part of the step: the commit that finishes a task also ticks its boxes. Never batch ticks at the end.
- Before reporting a task done, run `grep -c '\- \[ \]'` on the plan file. Any unticked box means say which steps remain
  and why. Add a step when new work turns up; never leave one unticked silently.
- In a new session read the plan file first and continue from the first unticked box. A tool's built-in todo list
  mirrors the plan and does not replace it.
- When a subagent or another provider implements a task, the coordinator checks the boxes are ticked before accepting
  its report.

## A ticket spans several repos

- A ticket is finished across every repo it touches. Put the work for other repos (infrastructure, parameters, shared
  standards) in the same plan and do it under the same ticket.
- Do not create a follow-up ticket for another repo, and do not report the ticket as blocked on one.
- Do the owner-only steps (secrets, live changes the owner must approve) last and list them as a checklist.

## Show the design before building it

Write the design into the spec file (a dashboard mockup goes in an HTML file next to it). Give the owner only the full
file path and a one or two line summary in chat. Wait for the owner's OK before writing the migration, endpoint,
dashboard JSON or configs. Put the same content in the PR description. If the design changes during the build, update
the file and give the path again.

What the file holds:

- Database schema change: every table with each column's name, type, length, nullability and default, plus primary
  keys, unique constraints, indexes, foreign keys (with on-delete behavior) and how the tables relate, and a Mermaid
  `erDiagram` showing every table, its key columns and relationships with cardinality, so the owner reviews the schema
  visually. Why: an owner reviewed a schema with an ER diagram and found it much easier to approve; text-only column
  lists hide relationships.
- API endpoint (REST, GraphQL or other): method and path (or field), auth, exact request shape (params, query, body,
  headers), exact response shape for success and each error case (status codes, error codes, field names, types,
  nullability), and a concrete example request and response. See `gd-rest-api-design`.
- Dashboard, chart or monitoring panel: a visual mockup (interactive HTML artifact or layout) with the exact metric
  queries (PromQL, SQL), panel types, units and threshold rules. See `gd-dashboard-design`.

Exception: when a ticket passes `ticket-gate` (ready spec, no open questions), already specifies the schema, API
contract or mockup, and the owner's starting session prompt authorizes end-to-end execution, record that spec in
`docs/specs/<module>.md` and proceed without a second OK.
