---
version: 2
---

- Use pnpm, not npm.
- Install the version pinned in `packageManager`, without corepack (Node 25 and later do not ship it):
  `npm install -g "$(node -p 'require("./package.json").packageManager.split("+")[0]')"`.
- Install dependencies with `pnpm install --frozen-lockfile`.
- Never edit files inside `node_modules` (use `pnpm patch` instead).
- Pass script options straight after the script name: `pnpm run <script> --flag`.

Why: pnpm is faster and uses far less disk, because every worktree links its packages from one shared store
instead of copying them, which matters when several agents work in parallel worktrees.
