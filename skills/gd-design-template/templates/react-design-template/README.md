# React Design Template Starter

A standalone React + TypeScript + Tailwind CSS v4 starter built around one token stylesheet,
reusable base components, and an interactive preview mock app. Copy this folder into a new
React project before building product pages so the UI never drifts from an agreed template.

## Design template rules

1. **Template first:** define theme tokens and base components in the project stack before
   building any product page. Why: retrofitting tokens onto existing pages causes drift and
   rework.
2. **Tokens and template components only:** product pages use only these components and the
   `@theme` tokens in `src/styles/tokens.css`, with no hardcoded hex values, raw Tailwind
   palette utilities, or one-off control markup. Why: ad hoc styles break visual consistency
   across screens.
3. **Preview before propagating:** when changing the design, edit `src/styles/tokens.css` or
   `src/components/*` first, review the clickable mock app (`DesignTemplatePreview`), get
   agreement, and then update pages. Why: reviewing changes in a live mock app prevents
   misaligned iterations.
4. **Add missing components to the template first:** if a new page needs a control that does
   not exist yet, add it to `src/components/` and showcase it on the preview page before
   using it on a product page. Why: keeping every reusable primitive in one place prevents
   duplicate implementations.

## What is included

- `src/styles/tokens.css` — single source of truth `@theme` block covering typography, color,
  spacing, border radius, shadow, and breakpoints.
- `src/styles/app.css` — Tailwind CSS v4 entry point importing `tokens.css` and base styles.
- `src/components/` — token-only React components with variants and states:
  - `Heading` (`hero`, `page`, `section`, `card`, `panel`; `default`, `muted`, `inverse`)
  - `Text` (`lead`, `body`, `muted`, `caption`, `mono`, `inverse`)
  - `Button` (`primary`, `secondary`, `outline`, `ghost`, `danger`; `sm`, `md`, `lg`;
    `loading`, `pressed`, `disabled`, `fullWidth`)
  - `Badge` (`brand`, `neutral`, `success`, `warning`, `danger`; `dot`, `mono`)
  - `Card` (`surface`, `inset`, `interactive`, `warning`, `dashed`, `dark`;
    padding `none`, `sm`, `md`, `lg`)
  - `Input` (`md`, `lg`; `surface`, `inset`; `mono`, `error`, `disabled`)
  - `Select` (`md`, `lg`; `surface`, `inset`; `placeholder`, `error`, `disabled`)
  - `FormField` (`label`, `htmlFor`, `required`, `meta`, `hint`, `error`)
  - `Table` (typed columns, alignment, monospace cells, `compact`, empty state)
  - `Modal` (native `<dialog>`, `sm`, `md`, `lg`, Escape and backdrop close)
  - `Navigation` (sticky header, active state, action slot, responsive mobile menu)
- `src/pages/DesignTemplatePreview.tsx` — interactive mock app rendering every token and
  component variant.
- `src/components/__tests__/components.test.tsx` — Vitest + Testing Library suite covering
  all base components and the preview page.

## Quick start

Copy this directory into your new project, install dependencies with `pnpm`, and run the
preview app:

```bash
cp -R skills/gd-design-template/templates/react-design-template ./my-app
cd my-app
pnpm install
pnpm dev
```

Open the local URL printed by Vite (default `http://localhost:5173`) to inspect the mock app.

## Verification commands

```bash
pnpm run check   # TypeScript strict type check
pnpm test        # Vitest component and preview tests
pnpm run build   # Type check + production Vite bundle
```

## Customizing for your product

1. Update the brand palette, typography, spacing, radius, shadow, and breakpoint values in
   `src/styles/tokens.css`.
2. Run `pnpm dev` and verify every swatch, state, and component on the preview page.
3. Keep `DesignTemplatePreview` mounted at a non-indexed route (such as `/template`) once
   you add product routes, so future design updates are always reviewed there first.
