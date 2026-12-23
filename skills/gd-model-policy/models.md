# Model tiers

Last checked: 2026-12-15

One scale for every AI provider: Low, Mid, High, Ultra. Rules elsewhere speak only in tiers; this file is the only
place that names models. A cell holds model names separated by `, ` or the word `none`.
A model added by the weekly job is written `name (proposed)`.
After removing a `(proposed)` marker, add a row for the model to the Launch IDs table, because `resolve-model` skips
models with no launch id.

| Provider | Low | Mid | High | Ultra |
|---|---|---|---|---|
| Claude | Haiku 5.5 | Sonnet 5.6 | Opus 5.6 | Fable 5.2, Mythos 5.2 |
| Claude (via Antigravity) | none | Sonnet 5.5 | Opus 5.5 | none |
| Codex | Luna | Terra | Sol | Astra |
| Gemini | Hydrogen, 4 Live (proposed), 3.8 Flash (proposed), 3.6 Flash (proposed), 3.5 Flash-Lite (proposed) | Neon | Carbon, 4 Argon (proposed) | none |
| DeepSeek | V4.1 Flash | V4 Pro | none | none |
| Kimi | none | K3.1-pro | K3 | none |

## Tier definitions

Mid is anchored on Claude Sonnet 5.6. A tier is the owner's judgment of capability and cost; price is the guide.
Why: price alone misranks cheap models that do Sonnet-class work.

| Tier | Price guide (output price, relative to Sonnet 5.6) | Meaning |
|---|---|---|
| Low | up to 0.5x | easy or mechanical coding |
| Mid | 0.5x to 1.5x | default: planning, review, hard implementation |
| High | 1.5x to 3x | needs the user's OK in the conversation |
| Ultra | above 3x | extra caution: the user names the model and the cost is stated first |

Judgment overrides price. DeepSeek V4 Pro costs less than 0.5x but is Mid because the owner rates it as
Sonnet-class for the work. DeepSeek V4.1 Flash is Low.

## Token pricing and ratio vs Sonnet 5.6

Standard API list prices in USD per 1M tokens, checked 2026-12-01. Ratio is output price divided by Claude Sonnet 5.6
($10.00/1M). Subscription plans (Claude, Codex, Google AI Pro) have separate 5-hour session and weekly caps, so two
models with the same list price can burn session quota at very different rates.

| Provider | Model | Tier | Input | Output | Cache read | vs Sonnet 5.6 | Notes |
|---|---|---|---:|---:|---:|---:|---|
| Claude | Haiku 5.5 | Low | $0.10 | $0.50 | $0.005 | 0.05x | Cache write $0.125 |
| Claude | Sonnet 5.6 | Mid | $2.00 | $10.00 | $0.10 | 1.00x | Baseline anchor; cache write $2.50 |
| Claude | Opus 5.6 | High | $4.00 | $20.00 | $0.20 | 2.00x | Cache write $5.00 |
| Claude | Fable 5.2 | Ultra | $8.00 | $40.00 | $0.20 | 4.00x | Cache write $10.00 |
| Codex | Luna | Low | $0.10 | $0.50 | $0.01 | 0.05x | Short context (<=272K) |
| Codex | Terra | Mid | $1.00 | $5.00 | $0.05 | 0.50x | Half of Sol; Mid by session-quota judgment |
| Codex | Sol | High | $2.00 | $10.00 | $0.10 | 1.00x | High: tight 5h Codex cap (~$4-5 API-eq) |
| Codex | Astra | Ultra | $8.00 | $40.00 | $0.40 | 4.00x | Short context (<=272K) |
| Gemini | Hydrogen | Low | $1.50 | $7.50 | $0.075 | 0.75x | Low by owner judgment; thinking = output |
| Gemini | Neon | Mid | $3.00 | $15.00 | $0.15 | 1.50x | Thinking billed as output |
| Gemini | Carbon | High | $4.00 | $20.00 | $0.20 | 2.00x | Post-promo (Dec 2026); thinking = output |
| DeepSeek | V4.1 Flash | Low | $0.15-0.30 | $0.60-1.20 | $0.003-0.006 | 0.06-0.12x | Off-peak / peak (50% off) |
| DeepSeek | V4 Pro | Mid | $0.66-1.32 | $1.98-3.96 | $0.022-0.044 | 0.20-0.40x | Off-peak / peak; Mid by judgment |
| Kimi | K3.1-pro | Mid | $2.00 | $10.00 | $0.20 | 1.00x | Standard tier (Highspeed is 2x) |
| Kimi | K3 | High | $3.00 | $15.00 | $0.30 | 1.50x | Previous gen |

- Codex Sol is High and Terra is Mid by owner judgment: even though Sol's list token price ($2 in / $10 out) matches
  Sonnet 5.6, Codex's 5-hour session cap is much tighter (~$4-5 API-equivalent), so one multi-file task burns nearly
  the whole 5-hour window; Terra ($1 in / $5 out, 0.50x) doubles the work per session.
- Codex reasoning tokens and Gemini thinking tokens are billed as output tokens.
- OpenAI long context (>272K input in one request) carries an uplift (2x input/cache, 1.5x output).
- DeepSeek peak hours are 01:00-04:00 and 06:00-10:00 UTC Monday-Friday; off-peak is 50% off.
- `skills/gd-board-worker/model-prices.tsv` mirrors these numbers for run cost estimates.

## Providers

| Quota provider | Agent CLI | Table rows |
|---|---|---|
| claude | claude | Claude |
| codex | codex | Codex |
| antigravity | antigravity | Gemini |
| antigravity3p | antigravity | Claude (via Antigravity) |
| opencodeGo | opencode | DeepSeek, Kimi |

The middle column is the id Orca takes in `--agent`, not always the CLI name. Antigravity's CLI is `agy`, but Orca's id
is `antigravity`; `--agent agy` fails with `agent_unconfigured`. Why: a first worker launch failed that way.

`antigravity3p` is a virtual quota provider for Antigravity's separate "Claude and GPT models" bucket (`3p-5h` and
`3p-weekly`). It runs Claude models (Sonnet 5.5 for Mid, Opus 5.5 for High; 5.6 is not confirmed there), but usage is billed against the
Antigravity 3p bucket rather than the reserved Claude subscription, so the 50% reserved cutoff for `claude` does not
apply to it.

## Launch IDs

| Provider | Model | Launch id |
|---|---|---|
| Claude | Haiku 5.5 | `claude-haiku-5-5` |
| Claude | Sonnet 5.6 | `claude-sonnet-5-6` |
| Claude | Opus 5.6 | `claude-opus-5-6` |
| Claude | Fable 5.2 | `claude-fable-5-2` |
| Claude | Mythos 5.2 | none |
| Claude (via Antigravity) | Sonnet 5.5 | `claude-sonnet-5-5` |
| Claude (via Antigravity) | Opus 5.5 | `claude-opus-5-5` |
| Codex | Luna | `gpt-6-luna` |
| Codex | Terra | `gpt-6.1-terra` |
| Codex | Sol | `gpt-6.2-sol` |
| Codex | Astra | `gpt-6.2-astra` |
| Gemini | Neon | `gemini-4-neon-medium` |
| Gemini | Carbon | `gemini-4-carbon-medium` |
| Gemini | Hydrogen | `gemini-4-hydrogen-low` |
| DeepSeek | V4.1 Flash | `opencode-go/deepseek-v4.1-flash` |
| DeepSeek | V4 Pro | `opencode-go/deepseek-v4-pro` |
| Kimi | K3.1-pro | `opencode-go/kimi-k3.1-pro` |
| Kimi | K3 | `opencode-go/kimi-k3` |

The id to pass as `--model` to an agent CLI. Never pass the display name from the tier table. Why: in one run a worker
was started with `--model Sol`, Codex answered "The 'Sol' model is not supported when using Codex with a ChatGPT
account", and the dispatch was wrongly moved to another provider. The real id is `gpt-6.2-sol`.

Checked against each CLI on 2026-11-15. A cell says `none` when the CLI does not list the model.
Mythos 5.2 is unverified: it is not in the Claude Code docs or `claude --help`.
`agy models` (2026-11-15; Gemini 4 ids rechecked 2026-12-01) no longer lists Gemini 3.5 Flash-Lite, 3.6 Flash,
3.8 Flash or a standalone Argon; all four were removed from this table on 2026-12-01. Every Gemini 4
model has `-low`, `-medium` and `-high`; Neon and Hydrogen also have `-xhigh`. Prices are output per 1M tokens from the
2026-12-01 list price, against Sonnet 5.5 at $10: Hydrogen $7.50 (0.75x) is Low by the owner's judgment, launched at
`-low` so Low tasks can use the Google AI Pro quota; Neon $15 (1.5x) is Mid, launched at `-medium`; Carbon $20 (2x) is
High by the owner's decision (2026-12-01), launched at `-medium`, the default effort.
Carbon's thinking tokens are billed as output, so a run can cost more than the list price
suggests. Gemini has no Ultra model.

- Read the id from the CLI's own model list, not from memory: `agy models`, `opencode models`, and for Codex the
  `slug` field of `~/.codex/models_cache.json` (take entries with `visibility: list`). When the table is stale (a
  newer version is listed, or a launch is refused), use the CLI's list and update this table by pull request. Why: the
  CLIs change ids faster than this file, and a past run showed what a wrong id costs.
- A Claude id in this table is an id Claude Code accepts; check with `claude --help` if a launch is refused. Why: the
  Claude CLI has no model list command.

## API model IDs

Checked on the provider's official page, 2026-11-10.

| Name | API model ID | Source |
|---|---|---|
| DeepSeek V4.1 Flash | `deepseek-flash` | https://api-docs.deepseek.com/quick_start/pricing |
| DeepSeek V4 Pro | `deepseek-v4-pro` | https://api-docs.deepseek.com/quick_start/pricing |
| DeepSeek V4.1 Flash (OpenCode Go) | `opencode-go/deepseek-v4.1-flash` | `opencode models` |
| DeepSeek V4 Pro (OpenCode Go) | `opencode-go/deepseek-v4-pro` | `opencode models` |

The two OpenCode Go rows are the slugs for `orca agent launch --agent opencode --model <slug>`, checked with a
launch on 2026-11-10. They need the OpenCode account region set to Global, because the models are hosted outside the
EU and US.

The Kimi K2 models (K2.6, K2.7 Code) are no longer listed by `opencode models` and were removed on 2026-12-01.
The Kimi page lists `kimi-k3` and `kimi-k3.1-pro`.
