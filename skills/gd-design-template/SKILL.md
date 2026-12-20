---
name: gd-design-template
description: Use when designing, creating, or changing a web page, UI component, theme token, or design template.
license: MIT
metadata:
  author: gusdecool
  version: "1.0"
---

# Design template standard

Every web app keeps one agreed design template as the single source of truth for typography, colors, spacing, and UI
components, so pages never drift from the design over time.

## The five rules

1. **Template first.** Before building any page in a project that has no template, set up the template in the project's
   own stack: theme tokens (typography, colors, spacing, radius, shadow, breakpoints) plus real, working base
   components. The template is live code in the project's stack, not static images or a disconnected style guide.
   Why: pages built before a template invent competing styles that are expensive to unify later.
2. **Template-only pages.** Pages use only template components and theme tokens. Do not add ad hoc styles, hardcoded
   hex/rgb colors, raw framework palette classes (such as `rose-*`, `emerald-*`, `amber-*`, `red-*`, `purple-*`),
   arbitrary font sizes or dimensions (`text-[10px]`, `leading-[1.05]`, `h-[280px]`), inline `style=` attributes, or
   one-off copies of a component.
   Why: copy-pasted markup and raw utility values silently fork buttons, inputs, cards, and colors across pages.
3. **Template-first change flow.** To change the design, change the template first, show the owner a clickable mock app
   (preview page) that renders the real template, get explicit agreement, and only then update the pages that use it.
   Why: reviewing a live preview catches visual regressions while only one place needs to change, before touching pages.
4. **New pages use existing components.** Build new pages and features from the components already in the template.
   When a needed component or variant is missing, add it to the template, showcase it on the preview page, and get
   agreement first, then use it on the page.
   Why: adding missing pieces to the template keeps the component catalog complete and prevents one-off page widgets.
5. **Approved mockup is the contract.** After building a page from an approved mockup and before reporting done, run
   it locally and open it next to the mockup in the Orca browser at the same viewport sizes, screenshot both, compare
   region by region (layout, rows and columns, sizes, scroll areas, colors, states), list every deviation, fix, re-shoot,
   and repeat until none remain. Put the side-by-side screenshots, the deviation list and the reason for each
   intentional difference in the PR proof artifact.
   Why: a page shipped with filters stacked full width and an unscrolled list, unlike the approved mockup.

## Finding and using an existing template

Before writing or editing any UI in a repo, locate its template:

1. Read `docs/specs/design-template.md` (the project's template specification: stack, tokens, component catalog,
   variants, preview URL, and any documented exceptions).
2. Open the tokens file (for example `assets/styles/tokens.css`, `src/styles/tokens.css`, or a Tailwind `@theme` block)
   and the base components directory (for example `templates/components/` or `src/components/ui/`).
3. Check the standalone preview route (typically `GET /template`) to see how each component and variant renders.
4. Compose the page strictly from those components and semantic tokens. Do not reach for raw framework palette classes
   or classes from an unused UI plugin. If a required component or variant does not exist yet, follow "Proposing a
   template change" below instead of hand-rolling markup.

Why: reading the spec and catalog first prevents reinventing components or tokens that already exist under another
name.

## Setting up a template for a project with none

When a web project has no design template yet, build the template before building pages (or, for an existing app,
extract the template in its own PR before refactoring pages):

1. **Write the spec.** Document the visual language in `docs/specs/design-template.md`: stack, typography (font
   families, weights, line heights, type scale), color palette (core surfaces, ink, brand, lines, subtle fills,
   semantic status colors), spacing, radii, shadows, breakpoints, component list, governance rules, and how to run the
   preview locally.
2. **Create one tokens file.** Put every design token in a single file in the project's stack (for example CSS custom
   properties or Tailwind CSS v4 `@theme`). Prefix semantic status tokens (such as `--color-status-success`,
   `--color-status-warning`, `--color-status-danger`) when a third-party UI kit could collide with bare names.
   Why: one token file prevents duplicate color and typography definitions from diverging across stylesheets.
3. **Build real base components.** Implement the core components in the project's own stack using only those tokens:
   - Typography: `heading`, `text`, `eyebrow`, `link`
   - Controls: `button`, `input`, `textarea`, `select`, `checkbox`/`radio`, `form_field`
   - Surfaces and feedback: `card`, `stat_card`, `badge`, `alert`, `empty_state`
   - Layout and overlays: `table`, `breadcrumb`, `nav`, `footer`, `modal`
   Cover the variants and states the app needs (sizes, tones, hover/focus/disabled/error states).
   Why: real components in the project stack guarantee that what the owner approves is the exact code pages render.
4. **Add a clickable preview (mock app).** Expose a standalone preview page (typically `GET /template`, marked
   `noindex, nofollow` and excluded from main navigation) that renders every token swatch, type scale specimen,
   spacing/radius/shadow/breakpoint reference, and every component variant and interactive state (such as opening and
   closing a modal).
   Why: a live preview using the real components lets the owner inspect and click the actual UI rather than guessing
   from code diffs.
5. **Verify and get agreement.** Open the preview in a browser, confirm zero console errors and working interactive
   states, and get the owner's agreement before building or refactoring pages. For an existing app, include a drift
   report of existing pages in the PR description rather than mixing template creation with a full-app refactor.

## Proposing a template change

When a design tweak, new token, new variant, or new component is needed:

1. Update the tokens file and/or base components in the template first.
2. Update the clickable preview page (`/template`) and `docs/specs/design-template.md` so the new or changed token,
   component, or variant is visible and documented.
3. Open the preview in a browser to verify layout, states, and zero console errors, then show the preview to the owner
   and wait for explicit agreement.
4. Only after the owner agrees, update the pages that use the changed token or component.

Why: gating page edits on an agreed preview avoids redoing changes across dozens of pages if the design shifts.

## Drift check

Run the design drift check before finishing any UI change, and wire it into CI for every repo that has a template.
See the design drift check script in `agent-standards` (or the project's own configured drift-check command).

The drift check flags:

- Hardcoded hex/rgb colors and raw framework palette utilities (`rose-*`, `emerald-*`, `amber-*`, `red-*`, `purple-*`).
- Arbitrary font sizes, line heights, or dimensions (`text-[10px]`, `leading-[1.05]`, `h-[280px]`).
- Inline `style=` attributes in templates or page components.
- One-off copies of template components (hand-rolled buttons, inputs, cards, alerts, or empty states).

Fix every reported violation before finishing. Narrow, unavoidable exceptions (such as a physical print stylesheet that
requires `mm` units and `#fff`/`#000` ink) must be documented in `docs/specs/design-template.md` and listed in the
project's accepted-exceptions config. Never weaken or bypass the drift check to get CI green.

Why: automated checks catch ad hoc styles and copy-pasted components before they merge and silently erode the template.
