# gd-dockerfile Implementation Plan

> **For agentic workers:** execute with `gd-load-balancer`. Steps use checkbox (`- [x]`) syntax.

**Goal:** A skill that makes agents write, verify and fix Dockerfiles for build speed, security and size.

**Architecture:** One short `SKILL.md` with the rules and the test procedure, examples in a reference file. Then
prove it on a bad sample and on a real app.

**Tech Stack:** Markdown, Docker with BuildKit.

**Spec:** `docs/superpowers/specs/2026-12-09-gd-dockerfile-design.md`

## Global Constraints

- This repository is public: never name the owner's private apps, repos or domains.
- Lines at most 120 characters. Every rule in the skill states why it exists.
- Credit: "Docker Image BEST Practices - From 1.1GB to 8MB" by Velum Theory,
  <https://www.youtube.com/watch?v=4EeDdXNdP-A>. Restate in own words; copy no transcript text.
- Base images use specific version tags, never `latest`; no digest pinning.
- Frontmatter: `name: gd-dockerfile`, no unquoted `: ` in `description`, `license: MIT`,
  `metadata.author: gusdecool`, `metadata.version: "1.0"`.

## Review Focus

- App needs a database to start: the test must not report success from a build alone.
- Node or Python native packages on an `alpine` (musl) base: switch to `slim` when they break.
- Verify-only request: the agent must not edit files.
- A smaller base drops something used at runtime (certificates, time zones, shell used by a health check).
- A `.env.local` style file slips past a `.dockerignore` that lists only `.env`.

### Task 1: The skill (judgment: Docker environment work, tier Mid)

**Files:** Create `skills/gd-dockerfile/SKILL.md`, `skills/gd-dockerfile/references/examples.md`; modify `README.md`
(table row and link reference).

**Interfaces:** Produces rules D1 to D9 and the five test steps from the spec; Task 2 applies them by id.

- [x] Write `SKILL.md`: modes create / verify / fix, rules D1 to D9, extras marked as not from the video, the test
  procedure with exact commands, report format, credit.
- [x] Write `references/examples.md`: `.dockerignore`, Go on scratch, Node and Python multi-stage, secret mount.
- [x] Add the README row; run `bash tests/check-structure.sh`, expect `Structure checks passed`.
- [x] In the scratch folder, build a deliberately bad Go server image, then apply the skill. Expect: much smaller,
  non-root, no `.env` inside, `docker stop` under 3 s, cached dependency layer after a source edit.
- [x] Build one Node example from `references/examples.md` and run it.
- [x] Commit, push, open the pull request.

### Task 1 review follow-up

- [x] Run the shipped examples and verification commands, including pnpm and a third-party Go module.
- [x] Audit the saved image layers with a disposable canary and write exports outside the build context.
- [x] Strengthen the description, explain ignore exceptions, and credit the video creator.
- [x] Commit and push the review fixes, with test results and limits in the pull request.

### Task 2: Apply it to a real app (judgment: production image, tier Mid)

**Files:** In the app repository: `Dockerfile`, `.dockerignore`.

**Interfaces:** Consumes Task 1's rules and test procedure.

- [ ] Audit in verify mode and build the original image; record size and rebuild time.
- [ ] Fix the findings; keep deliberate choices as accepted exceptions.
- [ ] Run the skill's test procedure against a local stand-in database and the repo's `make test lint build`.
- [ ] Commit, push, open the pull request with before and after numbers. Do not merge or release.
