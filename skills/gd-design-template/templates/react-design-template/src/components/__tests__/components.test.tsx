import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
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
} from "..";
import { App } from "../../App";

afterEach(() => {
  cleanup();
});

describe("Design template base components", () => {
  it("renders Heading with semantic level and tone", () => {
    render(
      <Heading level="hero" tone="inverse">
        Hero Title
      </Heading>,
    );
    const heading = screen.getByRole("heading", { level: 1, name: "Hero Title" });
    expect(heading).toHaveClass("font-display", "text-inverse");
  });

  it("renders Text variants with matching typography classes", () => {
    render(
      <Text variant="mono" as="code">
        --color-brand
      </Text>,
    );
    const text = screen.getByText("--color-brand");
    expect(text.tagName).toBe("CODE");
    expect(text).toHaveClass("font-mono");
  });

  it("handles Button variants, loading, pressed, and click events", () => {
    const onClick = vi.fn();
    render(
      <div>
        <Button variant="primary" pressed onClick={onClick}>
          Save
        </Button>
        <Button loading>Submitting</Button>
      </div>,
    );

    const saveButton = screen.getByRole("button", { name: "Save" });
    expect(saveButton).toHaveAttribute("aria-pressed", "true");
    fireEvent.click(saveButton);
    expect(onClick).toHaveBeenCalledTimes(1);

    const loadingButton = screen.getByRole("button", { name: "Submitting" });
    expect(loadingButton).toBeDisabled();
    expect(loadingButton).toHaveAttribute("aria-busy", "true");
  });

  it("renders Badge variants and optional dot indicator", () => {
    const { container } = render(
      <Badge variant="success" dot mono>
        Healthy
      </Badge>,
    );
    expect(screen.getByText("Healthy")).toHaveClass("font-mono", "text-status-success");
    expect(container.querySelector('[aria-hidden="true"]')).toBeInTheDocument();
  });

  it("renders Card variants with tokenized classes", () => {
    render(
      <Card variant="dark" padding="lg" data-testid="dark-card">
        Dark content
      </Card>,
    );
    expect(screen.getByTestId("dark-card")).toHaveClass("bg-ink", "text-inverse", "p-card-lg");
  });

  it("associates FormField label with Input and displays error state", () => {
    render(
      <FormField label="Email" htmlFor="user-email" required error="Email is required">
        <Input id="user-email" error />
      </FormField>,
    );

    const input = screen.getByLabelText(/Email/);
    expect(input).toHaveAttribute("aria-invalid", "true");
    expect(screen.getByRole("alert")).toHaveTextContent("Email is required");
  });

  it("renders Select options and placeholder", () => {
    render(
      <Select
        aria-label="Role"
        placeholder="Choose one"
        defaultValue=""
        options={[
          { value: "eng", label: "Engineer" },
          { value: "des", label: "Designer" },
        ]}
      />,
    );
    const select = screen.getByLabelText("Role");
    expect(select).toHaveDisplayValue("Choose one");
    fireEvent.change(select, { target: { value: "eng" } });
    expect(select).toHaveValue("eng");
  });

  it("reserves space for the Select chevron across sizes and caller padding", () => {
    const { container, rerender } = render(
      <Select aria-label="Role" size="md" options={[{ value: "eng", label: "Engineer" }]} />,
    );
    const select = screen.getByLabelText("Role");
    expect(select).toHaveClass("appearance-none", "pr-10", "!pr-10");

    const chevron = container.querySelector('svg[aria-hidden="true"]');
    expect(chevron).toBeInTheDocument();
    expect(chevron).toHaveAttribute("viewBox", "0 0 16 16");
    expect(chevron?.querySelector("path")).toHaveAttribute("d", "m4 6 4 4 4-4");
    expect(select.parentElement).toHaveClass("relative", "block", "w-full");

    rerender(
      <Select
        aria-label="Role"
        size="lg"
        className="px-2"
        options={[{ value: "eng", label: "Engineer" }]}
      />,
    );
    expect(select).toHaveClass("appearance-none", "pl-4", "pr-10", "px-2", "!pr-10");
  });

  it("renders Table rows and empty state", () => {
    const columns = [{ key: "name", label: "Name", render: (r: { name: string }) => r.name }];
    const { rerender } = render(
      <Table columns={columns} rows={[{ name: "Button" }]} rowKey={(r) => r.name} />,
    );
    expect(screen.getByText("Button")).toBeInTheDocument();

    rerender(<Table columns={columns} rows={[]} rowKey={(r) => r.name} emptyMessage="Empty" />);
    expect(screen.getByText("Empty")).toBeInTheDocument();
  });

  it("opens and closes Modal via close button", () => {
    const onClose = vi.fn();
    render(
      <Modal open onClose={onClose} title="Preview Dialog">
        <Text>Dialog body</Text>
      </Modal>,
    );

    expect(screen.getByRole("heading", { name: "Preview Dialog" })).toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: "Close modal" }));
    expect(onClose).toHaveBeenCalledTimes(1);
  });

  it("toggles mobile Navigation menu", () => {
    render(
      <Navigation
        brand="Starter"
        links={[
          { label: "Tokens", href: "#tokens", active: true },
          { label: "Forms", href: "#forms" },
        ]}
      />,
    );

    const menuButton = screen.getByRole("button", { name: "Menu" });
    fireEvent.click(menuButton);
    expect(screen.getByRole("navigation", { name: "Mobile" })).toBeInTheDocument();
  });

  it("renders the full DesignTemplatePreview mock app and opens its modal", () => {
    render(<App />);
    expect(screen.getByRole("heading", { name: "React Design Template" })).toBeInTheDocument();
    expect(screen.getByText("--color-brand")).toBeInTheDocument();

    fireEvent.click(screen.getByRole("button", { name: "Medium Modal" }));
    expect(screen.getByRole("heading", { name: "Confirm template update" })).toBeInTheDocument();
  });
});
