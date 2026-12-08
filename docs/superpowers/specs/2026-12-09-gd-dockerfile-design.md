# gd-dockerfile design

## Intent

An agent that writes or reviews a Dockerfile loads one skill and gets an image that rebuilds fast, is safe and is
small, and proves it by building and running it.

Source: "Docker Image BEST Practices - From 1.1GB to 8MB" by Velum Theory,
<https://www.youtube.com/watch?v=4EeDdXNdP-A>. The skill credits it and restates the ideas in its own words.

## Goals

- Load when a Dockerfile, `.dockerignore` or image build is created, changed or reviewed.
- Three modes: **create** a new Dockerfile, **verify** an existing one (report only), **fix** it.
- Every create or fix ends with a build and run test, with before and after numbers.

## Non-goals

- Compose files, Kubernetes manifests, registries, CI release steps.
- Installing scanners or linters. The skill uses what the machine already has.

## Rules the skill checks

Each rule gets an id, a reason, how to check it and how to fix it.

| Id | Rule | From the video |
|---|---|---|
| D1 | `.dockerignore` excludes VCS data, env files, logs, dependency and build output | 2:06 |
| D2 | Copy dependency manifests and install before copying source | 3:14 |
| D3 | Install only runtime needs; update, install and cleanup in one `RUN` | 4:11 |
| D4 | Smallest base that runs the app (scratch, distroless, alpine, slim) | 5:21 |
| D5 | Multi-stage build; the final stage holds no compiler, source or dev dependencies | 6:13 |
| D6 | Build secrets use `RUN --mount=type=secret`, never `COPY`, `ARG` or `ENV` | 7:29 |
| D7 | Final stage runs as a non-root user with a numeric id | 8:16 |
| D8 | Exec-form `CMD`/`ENTRYPOINT`; the app handles SIGTERM | 8:58 |
| D9 | Specific version tags on base images (never `latest`), regular rebuild, image scan | 10:00 |

My additions, marked in the skill as not from the video: cache mounts for package managers, a `HEALTHCHECK` where
the platform uses it, and the trap that `alpine` (musl) can break native Node or Python packages.

A repo rule or a deliberate choice can override a rule. The verify report then says "accepted exception" and why.

## Test step

1. Build the original (fix mode) and the result; record size, and rebuild time after a one-line source change.
2. Run the container, call its health check or main command, and confirm it works.
3. Check the runtime user is not root, and that `docker stop` returns in a few seconds.
4. Check `docker history` and the file list for secrets and leftover build tools.
5. Scan with Trivy or Docker Scout if present; otherwise say the scan was skipped.

If the app needs a database or live credentials, the skill tests what it can with local stand-ins and lists the rest
as not verified. It never uses production values.

## Approaches

| Approach | Gains | Costs |
|---|---|---|
| A. `SKILL.md` plus one `references/examples.md` (recommended) | Short to load, works for any language | Agent runs checks by hand |
| B. A plus an audit script | Repeatable pass/fail | Dockerfile parsing in shell is brittle and needs tests |
| C. Wrap `hadolint` | Mature linter | Not installed; covers only part of D1 to D9 |

## Deliverables

- `skills/gd-dockerfile/SKILL.md`, `skills/gd-dockerfile/references/examples.md`, a README table row.
- Proof the skill works: apply it to one real Dockerfile and a deliberately bad sample.

## Owner decisions (2026-12-09)

- Approach A: `SKILL.md` plus `references/examples.md`.
- D9: version tags only, no digest pinning. The skill says the video also suggests digest pins with an updater.
- Auto load: the skill description only; no global trigger rule.
- Real test: apply to one private app's Dockerfile and open a PR with the fixes in that repo.
