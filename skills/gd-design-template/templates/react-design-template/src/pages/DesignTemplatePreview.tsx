import { useState } from "react";
import {
  Badge,
  Button,
  Card,
  FormField,
  Heading,
  Input,
  Modal,
  Navigation,
  Select,
  Table,
  Text,
  type BadgeVariant,
  type ModalSize,
  type NavLinkItem,
  type SelectOption,
  type TableColumn,
} from "../components";

interface ColorSwatch {
  name: string;
  variable: string;
  swatchClass: string;
}

interface ScaleItem {
  name: string;
  variable: string;
  value: string;
  previewClass: string;
}

interface BreakpointRow {
  token: string;
  variable: string;
  minWidth: string;
  typicalUse: string;
}

interface ReleaseRow {
  id: string;
  component: string;
  category: string;
  status: BadgeVariant;
  statusLabel: string;
  updated: string;
}

const NAV_LINKS: NavLinkItem[] = [
  { label: "Tokens", href: "#tokens", active: true },
  { label: "Typography", href: "#typography" },
  { label: "Controls", href: "#controls" },
  { label: "Forms", href: "#forms" },
  { label: "Surfaces", href: "#surfaces" },
  { label: "Data", href: "#data" },
  { label: "Modal", href: "#modal" },
];

const COLOR_SWATCHES: ColorSwatch[] = [
  { name: "Canvas", variable: "--color-canvas", swatchClass: "bg-canvas border border-line" },
  { name: "Surface", variable: "--color-surface", swatchClass: "bg-surface border border-line" },
  { name: "Surface Subtle", variable: "--color-surface-subtle", swatchClass: "bg-surface-subtle border border-line" },
  { name: "Ink", variable: "--color-ink", swatchClass: "bg-ink" },
  { name: "Muted", variable: "--color-muted", swatchClass: "bg-muted" },
  { name: "Brand", variable: "--color-brand", swatchClass: "bg-brand" },
  { name: "Brand Dark", variable: "--color-brand-dark", swatchClass: "bg-brand-dark" },
  { name: "Brand Subtle", variable: "--color-brand-subtle", swatchClass: "bg-brand-subtle border border-brand-ring" },
  { name: "Success", variable: "--color-status-success", swatchClass: "bg-status-success" },
  { name: "Warning", variable: "--color-status-warning", swatchClass: "bg-status-warning" },
  { name: "Danger", variable: "--color-status-danger", swatchClass: "bg-status-danger" },
  { name: "Fill Subtle", variable: "--color-fill-subtle", swatchClass: "bg-fill-subtle border border-line" },
];

const SPACING_TOKENS: ScaleItem[] = [
  { name: "Control Y", variable: "--spacing-control-y", value: "0.5rem (8px)", previewClass: "w-control-y" },
  { name: "Control X", variable: "--spacing-control-x", value: "0.875rem (14px)", previewClass: "w-control-x" },
  { name: "Card SM", variable: "--spacing-card-sm", value: "1rem (16px)", previewClass: "w-card-sm" },
  { name: "Card MD / Gutter", variable: "--spacing-card-md", value: "1.5rem (24px)", previewClass: "w-card-md" },
  { name: "Card LG", variable: "--spacing-card-lg", value: "2rem (32px)", previewClass: "w-card-lg" },
  { name: "Section", variable: "--spacing-section", value: "3.5rem (56px)", previewClass: "w-section" },
];

const RADIUS_TOKENS: ScaleItem[] = [
  { name: "XS", variable: "--radius-xs", value: "0.25rem", previewClass: "rounded-xs" },
  { name: "SM", variable: "--radius-sm", value: "0.375rem", previewClass: "rounded-sm" },
  { name: "Control", variable: "--radius-control", value: "0.5rem", previewClass: "rounded-control" },
  { name: "Card", variable: "--radius-card", value: "0.75rem", previewClass: "rounded-card" },
  { name: "Pill", variable: "--radius-pill", value: "9999px", previewClass: "rounded-pill" },
];

const SHADOW_TOKENS: ScaleItem[] = [
  { name: "None", variable: "--shadow-none", value: "Flat surface", previewClass: "shadow-none" },
  { name: "Card", variable: "--shadow-card", value: "Subtle elevation", previewClass: "shadow-card" },
  { name: "Popover", variable: "--shadow-popover", value: "Interactive lift", previewClass: "shadow-popover" },
  { name: "Modal", variable: "--shadow-modal", value: "Dialog layer", previewClass: "shadow-modal" },
];

const BREAKPOINT_ROWS: BreakpointRow[] = [
  { token: "sm", variable: "--breakpoint-sm", minWidth: "40rem (640px)", typicalUse: "Large phones and compact grids" },
  { token: "md", variable: "--breakpoint-md", minWidth: "48rem (768px)", typicalUse: "Tablets and desktop nav bar" },
  { token: "lg", variable: "--breakpoint-lg", minWidth: "64rem (1024px)", typicalUse: "Laptop multi-column layouts" },
  { token: "xl", variable: "--breakpoint-xl", minWidth: "80rem (1280px)", typicalUse: "Wide dashboards and previews" },
];

const ROLE_OPTIONS: SelectOption[] = [
  { value: "designer", label: "Product Designer" },
  { value: "engineer", label: "Frontend Engineer" },
  { value: "reviewer", label: "Design System Reviewer" },
];

const RELEASE_ROWS: ReleaseRow[] = [
  {
    id: "c-1",
    component: "Button",
    category: "Control",
    status: "success",
    statusLabel: "Ready",
    updated: "v1.0",
  },
  {
    id: "c-2",
    component: "Input & Select",
    category: "Form",
    status: "success",
    statusLabel: "Ready",
    updated: "v1.0",
  },
  {
    id: "c-3",
    component: "Card & Table",
    category: "Surface",
    status: "brand",
    statusLabel: "Core",
    updated: "v1.0",
  },
  {
    id: "c-4",
    component: "Modal",
    category: "Overlay",
    status: "warning",
    statusLabel: "Review",
    updated: "v1.0",
  },
];

const BREAKPOINT_COLUMNS: TableColumn<BreakpointRow>[] = [
  { key: "token", label: "Prefix", mono: true, render: (row) => row.token },
  { key: "variable", label: "CSS Variable", mono: true, render: (row) => row.variable },
  { key: "minWidth", label: "Min Width", mono: true, render: (row) => row.minWidth },
  { key: "typicalUse", label: "Usage", render: (row) => row.typicalUse },
];

const RELEASE_COLUMNS: TableColumn<ReleaseRow>[] = [
  { key: "component", label: "Component", render: (row) => row.component },
  { key: "category", label: "Category", render: (row) => row.category },
  {
    key: "status",
    label: "Status",
    render: (row) => (
      <Badge variant={row.status} dot>
        {row.statusLabel}
      </Badge>
    ),
  },
  { key: "updated", label: "Version", align: "right", mono: true, render: (row) => row.updated },
];

/**
 * Interactive mock application showcasing every design token and base React component.
 */
export function DesignTemplatePreview() {
  const [pressed, setPressed] = useState(false);
  const [compactTable, setCompactTable] = useState(false);
  const [projectName, setProjectName] = useState("Starter Workspace");
  const [role, setRole] = useState("engineer");
  const [modalSize, setModalSize] = useState<ModalSize>("md");
  const [modalOpen, setModalOpen] = useState(false);

  /**
   * Opens the demonstration modal at the selected width size.
   */
  function openModal(size: ModalSize) {
    setModalSize(size);
    setModalOpen(true);
  }

  return (
    <div className="min-h-screen bg-canvas text-ink">
      <Navigation
        brand="Design Template"
        links={NAV_LINKS}
        action={
          <Button size="sm" onClick={() => openModal("md")}>
            Open Modal
          </Button>
        }
      />

      <main className="mx-auto flex max-w-6xl flex-col gap-section px-4 py-10 sm:px-6">
        <section className="flex flex-col gap-4 border-b border-line-subtle pb-8">
          <div className="flex flex-wrap items-center gap-2">
            <Badge variant="brand" dot>
              Single Source of Truth
            </Badge>
            <Badge variant="neutral" mono>
              Tailwind CSS v4 @theme
            </Badge>
          </div>
          <Heading level="hero">React Design Template</Heading>
          <Text variant="lead" className="max-w-2xl">
            Every color, spacing step, radius, shadow, breakpoint, and interactive control on this
            page reads from one token stylesheet. Edit tokens first, agree on the preview, then
            build pages exclusively from these components.
          </Text>
        </section>

        <section id="tokens" className="flex flex-col gap-6">
          <div className="flex flex-col gap-1">
            <Heading level="panel" tone="muted">
              01 / Tokens
            </Heading>
            <Heading level="section">Colors, Spacing, Radius, Shadow & Breakpoints</Heading>
          </div>

          <Card>
            <Heading level="card" className="mb-4">
              Color Palette
            </Heading>
            <div className="grid grid-cols-2 gap-4 sm:grid-cols-3 lg:grid-cols-4">
              {COLOR_SWATCHES.map((swatch) => (
                <div key={swatch.variable} className="flex flex-col gap-1.5">
                  <div className={`h-12 w-full rounded-control ${swatch.swatchClass}`} />
                  <Text variant="body" as="span" className="text-sm font-medium">
                    {swatch.name}
                  </Text>
                  <Text variant="mono" as="code" className="text-muted">
                    {swatch.variable}
                  </Text>
                </div>
              ))}
            </div>
          </Card>

          <div className="grid grid-cols-1 gap-gutter lg:grid-cols-2">
            <Card>
              <Heading level="card" className="mb-4">
                Spacing Scale
              </Heading>
              <div className="flex flex-col gap-3">
                {SPACING_TOKENS.map((item) => (
                  <div key={item.variable} className="flex items-center justify-between gap-4">
                    <div className="flex flex-col">
                      <Text variant="body" as="span" className="text-sm font-medium">
                        {item.name}
                      </Text>
                      <Text variant="mono" as="code" className="text-muted">
                        {item.variable}
                      </Text>
                    </div>
                    <div className="flex items-center gap-3">
                      <div className={`h-4 rounded-xs bg-brand ${item.previewClass}`} />
                      <Text variant="mono" as="span" className="w-28 text-right text-muted">
                        {item.value}
                      </Text>
                    </div>
                  </div>
                ))}
              </div>
            </Card>

            <Card>
              <Heading level="card" className="mb-4">
                Border Radius & Shadows
              </Heading>
              <div className="grid grid-cols-2 gap-3 sm:grid-cols-3 mb-6">
                {RADIUS_TOKENS.map((item) => (
                  <div key={item.variable} className="flex flex-col items-start gap-1.5">
                    <div
                      className={`h-12 w-full border border-line-strong bg-surface-subtle ${item.previewClass}`}
                    />
                    <Text variant="caption" as="span">
                      {item.name} ({item.value})
                    </Text>
                  </div>
                ))}
              </div>
              <div className="grid grid-cols-2 gap-3">
                {SHADOW_TOKENS.map((item) => (
                  <div
                    key={item.variable}
                    className={`rounded-card border border-line bg-surface p-card-sm ${item.previewClass}`}
                  >
                    <Text variant="body" as="span" className="block text-sm font-medium">
                      {item.name}
                    </Text>
                    <Text variant="mono" as="code" className="text-muted">
                      {item.variable}
                    </Text>
                  </div>
                ))}
              </div>
            </Card>
          </div>

          <Table
            columns={BREAKPOINT_COLUMNS}
            rows={BREAKPOINT_ROWS}
            rowKey={(row) => row.token}
            caption="Responsive breakpoints defined in src/styles/tokens.css"
          />
        </section>

        <section id="typography" className="flex flex-col gap-6">
          <div className="flex flex-col gap-1">
            <Heading level="panel" tone="muted">
              02 / Typography
            </Heading>
            <Heading level="section">Headings & Text</Heading>
          </div>
          <Card className="flex flex-col gap-4">
            <Heading level="page" as="h2">
              Page Heading — Display Semibold
            </Heading>
            <Heading level="section" as="h3">
              Section Heading — Clear Hierarchy
            </Heading>
            <Heading level="card" as="h4">
              Card Heading — Compact Title
            </Heading>
            <Heading level="panel" as="h5" tone="muted">
              Panel Eyebrow — Uppercase Tracking
            </Heading>
            <div className="border-t border-line-subtle pt-4 flex flex-col gap-2">
              <Text variant="lead">Lead paragraph introducing a section or workflow.</Text>
              <Text variant="body">
                Body text uses the sans-serif token with comfortable line height for sustained reading.
              </Text>
              <Text variant="muted">Muted supporting text for secondary metadata and helper copy.</Text>
              <Text variant="caption">Caption text for timestamps, footnotes, and form hints.</Text>
              <Text variant="mono" as="code">
                const token = &quot;var(--color-brand)&quot;;
              </Text>
            </div>
          </Card>
        </section>

        <section id="controls" className="flex flex-col gap-6">
          <div className="flex flex-col gap-1">
            <Heading level="panel" tone="muted">
              03 / Interactive Controls
            </Heading>
            <Heading level="section">Buttons & Badges</Heading>
          </div>
          <div className="grid grid-cols-1 gap-gutter lg:grid-cols-2">
            <Card className="flex flex-col gap-5">
              <Heading level="card">Button Variants & States</Heading>
              <div className="flex flex-wrap gap-2">
                <Button variant="primary">Primary</Button>
                <Button variant="secondary">Secondary</Button>
                <Button variant="outline">Outline</Button>
                <Button variant="ghost">Ghost</Button>
                <Button variant="danger">Danger</Button>
              </div>
              <div className="flex flex-wrap items-center gap-2">
                <Button size="sm">Small</Button>
                <Button size="md">Medium</Button>
                <Button size="lg">Large</Button>
              </div>
              <div className="flex flex-wrap items-center gap-2">
                <Button variant="outline" pressed={pressed} onClick={() => setPressed((prev) => !prev)}>
                  {pressed ? "Pressed: On" : "Toggle Pressed"}
                </Button>
                <Button loading>Saving</Button>
                <Button disabled>Disabled</Button>
              </div>
            </Card>

            <Card className="flex flex-col gap-5">
              <Heading level="card">Badges</Heading>
              <div className="flex flex-wrap gap-2">
                <Badge variant="brand">Brand</Badge>
                <Badge variant="neutral">Neutral</Badge>
                <Badge variant="success">Success</Badge>
                <Badge variant="warning">Warning</Badge>
                <Badge variant="danger">Danger</Badge>
              </div>
              <div className="flex flex-wrap gap-2">
                <Badge variant="brand" dot>
                  Active
                </Badge>
                <Badge variant="success" dot>
                  Healthy
                </Badge>
                <Badge variant="warning" dot>
                  Degraded
                </Badge>
                <Badge variant="danger" dot>
                  Blocked
                </Badge>
                <Badge variant="neutral" mono>
                  v4.1.0
                </Badge>
              </div>
            </Card>
          </div>
        </section>

        <section id="forms" className="flex flex-col gap-6">
          <div className="flex flex-col gap-1">
            <Heading level="panel" tone="muted">
              04 / Forms
            </Heading>
            <Heading level="section">FormField, Input & Select</Heading>
          </div>
          <Card>
            <form
              className="grid grid-cols-1 gap-5 md:grid-cols-2"
              onSubmit={(event) => event.preventDefault()}
            >
              <FormField
                label="Project name"
                htmlFor="preview-project-name"
                required
                meta={`${projectName.length}/40`}
                hint="Shown in the header and navigation bar."
              >
                <Input
                  id="preview-project-name"
                  value={projectName}
                  maxLength={40}
                  onChange={(event) => setProjectName(event.target.value)}
                />
              </FormField>

              <FormField
                label="Primary role"
                htmlFor="preview-role"
                hint="Determines default dashboard views."
              >
                <Select
                  id="preview-role"
                  options={ROLE_OPTIONS}
                  value={role}
                  onChange={(event) => setRole(event.target.value)}
                />
              </FormField>

              <FormField
                label="Token prefix (inset + mono)"
                htmlFor="preview-token-prefix"
                hint="Read-only preview using inset surface."
              >
                <Input
                  id="preview-token-prefix"
                  surface="inset"
                  mono
                  defaultValue="--color-brand"
                />
              </FormField>

              <FormField
                label="Invalid input example"
                htmlFor="preview-error-input"
                error="Enter a valid email address."
              >
                <Input
                  id="preview-error-input"
                  type="email"
                  error
                  defaultValue="not-an-email"
                />
              </FormField>

              <FormField label="Disabled input" htmlFor="preview-disabled-input">
                <Input id="preview-disabled-input" disabled defaultValue="Locked value" />
              </FormField>

              <FormField
                label="Invalid select example"
                htmlFor="preview-error-select"
                error="Choose an active role."
              >
                <Select
                  id="preview-error-select"
                  size="lg"
                  options={ROLE_OPTIONS}
                  placeholder="Select a role..."
                  defaultValue=""
                  error
                />
              </FormField>

              <FormField label="Disabled select" htmlFor="preview-disabled-select">
                <Select
                  id="preview-disabled-select"
                  size="md"
                  options={ROLE_OPTIONS}
                  defaultValue="designer"
                  disabled
                />
              </FormField>
            </form>
          </Card>
        </section>

        <section id="surfaces" className="flex flex-col gap-6">
          <div className="flex flex-col gap-1">
            <Heading level="panel" tone="muted">
              05 / Surfaces
            </Heading>
            <Heading level="section">Card Variants</Heading>
          </div>
          <div className="grid grid-cols-1 gap-gutter sm:grid-cols-2 lg:grid-cols-3">
            <Card variant="surface">
              <Heading level="card">Surface</Heading>
              <Text variant="muted" className="mt-1">
                Default elevated container for forms, lists, and settings.
              </Text>
            </Card>
            <Card variant="inset">
              <Heading level="card">Inset</Heading>
              <Text variant="muted" className="mt-1">
                Recessed container for grouped metadata or nested panels.
              </Text>
            </Card>
            <Card variant="interactive">
              <Heading level="card">Interactive</Heading>
              <Text variant="muted" className="mt-1">
                Hover border and elevation lift for clickable cards.
              </Text>
            </Card>
            <Card variant="warning">
              <Heading level="card">Warning</Heading>
              <Text variant="muted" className="mt-1">
                Highlights cautions or pending design approvals.
              </Text>
            </Card>
            <Card variant="dashed">
              <Heading level="card">Dashed</Heading>
              <Text variant="muted" className="mt-1">
                Placeholder or empty-state drop zone.
              </Text>
            </Card>
            <Card variant="dark">
              <Heading level="card" tone="inverse">
                Dark
              </Heading>
              <Text variant="inverse" className="mt-1">
                High-contrast callout band using inverse ink tokens.
              </Text>
            </Card>
          </div>
        </section>

        <section id="data" className="flex flex-col gap-6">
          <div className="flex flex-wrap items-end justify-between gap-4">
            <div className="flex flex-col gap-1">
              <Heading level="panel" tone="muted">
                06 / Data Display
              </Heading>
              <Heading level="section">Table</Heading>
            </div>
            <Button
              variant="outline"
              size="sm"
              pressed={compactTable}
              onClick={() => setCompactTable((prev) => !prev)}
            >
              {compactTable ? "Density: Compact" : "Density: Comfortable"}
            </Button>
          </div>
          <Table
            columns={RELEASE_COLUMNS}
            rows={RELEASE_ROWS}
            rowKey={(row) => row.id}
            compact={compactTable}
            caption="Template component inventory rendered with the Table and Badge components"
          />
        </section>

        <section id="modal" className="flex flex-col gap-6 pb-8">
          <div className="flex flex-col gap-1">
            <Heading level="panel" tone="muted">
              07 / Overlay
            </Heading>
            <Heading level="section">Modal</Heading>
          </div>
          <Card className="flex flex-wrap items-center justify-between gap-4">
            <div className="flex flex-col gap-1">
              <Heading level="card">Native Dialog Preview</Heading>
              <Text variant="muted">
                Open the modal at small, medium, or large width. Press Escape or click the backdrop
                to dismiss.
              </Text>
            </div>
            <div className="flex flex-wrap gap-2">
              <Button variant="outline" onClick={() => openModal("sm")}>
                Small Modal
              </Button>
              <Button variant="primary" onClick={() => openModal("md")}>
                Medium Modal
              </Button>
              <Button variant="secondary" onClick={() => openModal("lg")}>
                Large Modal
              </Button>
            </div>
          </Card>
        </section>
      </main>

      <Modal
        open={modalOpen}
        onClose={() => setModalOpen(false)}
        title="Confirm template update"
        subtitle={`Previewing modal size: ${modalSize}`}
        size={modalSize}
        footer={
          <>
            <Button variant="outline" onClick={() => setModalOpen(false)}>
              Cancel
            </Button>
            <Button variant="primary" onClick={() => setModalOpen(false)}>
              Approve change
            </Button>
          </>
        }
      >
        <Text variant="body">
          Design changes are reviewed in this mock app first. Once agreed, update product pages
          using only the approved tokens and components.
        </Text>
      </Modal>
    </div>
  );
}
