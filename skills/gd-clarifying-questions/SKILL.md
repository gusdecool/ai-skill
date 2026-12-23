---
name: gd-clarifying-questions
description: Use when requirements are ambiguous and a wrong guess is expensive, before you ask the user any clarifying question, or when another skill tells you to ask one question at a time.
license: MIT
metadata:
  author: gusdecool
  version: "1.0"
---

# Clarifying questions

The goal is that the user answers once and then leaves while the agent works alone. This skill wins over any skill
that asks one question at a time, `superpowers:brainstorming` included.

## Decide whether to ask

- If a wrong guess is cheap, pick a sensible default, state it, and go on.
- If a wrong guess is expensive, ask.
- Read the code and docs first, and think through the whole task, so you ask only what you cannot find out yourself and
  no question surfaces later.

## One round

1. List every open question before the first one is asked. Hold none back for a later round, even when the list fits a
   tool limit exactly.
2. Ask them all at once, with no cap on the number.
3. Frame each question as a choice: list the options, mark your recommended option first, and give each option's
   tradeoff (what it costs, what it gains) in one short line, so a skim-and-answer works.
4. Never ask an open question that has no options.

## Choosing the channel

- `AskUserQuestion` takes at most 4 questions per call. With 4 or fewer, one call is fine.
- With more than 4, make no tool call. Send one numbered chat message with all questions, in the same format
  (options, recommendation, tradeoffs). Do not split them over several calls or turns.

## Non-trivial new features

For a new tool, a schema or an architecture decision, present a concrete plan first (see `gd-spec-and-plan`), then ask
the questions on top of it.

## After the answers

Implement end to end without further check-ins. Come back only when an answer turns out to be wrong or a genuinely new
decision comes up. State the time estimate first when the work is long (see `gd-long-task-communication`).
