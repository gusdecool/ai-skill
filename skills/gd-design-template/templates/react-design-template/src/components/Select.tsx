import type { SelectHTMLAttributes } from "react";
import { cn } from "../lib/cn";

export type SelectSize = "md" | "lg";
export type SelectSurface = "surface" | "inset";

export interface SelectOption {
  value: string;
  label: string;
  disabled?: boolean;
}

export interface SelectProps extends Omit<SelectHTMLAttributes<HTMLSelectElement>, "size"> {
  options: SelectOption[];
  placeholder?: string;
  size?: SelectSize;
  surface?: SelectSurface;
  error?: boolean;
}

const SIZE_CLASSES: Record<SelectSize, string> = {
  md: "pl-control-x pr-10 py-control-y text-sm",
  lg: "pl-4 pr-10 py-2.5 text-base",
};

const SURFACE_CLASSES: Record<SelectSurface, string> = {
  surface: "bg-surface",
  inset: "bg-surface-subtle",
};

/**
 * Native select control styled with shared form tokens and explicit validation states.
 */
export function Select({
  options,
  placeholder,
  size = "md",
  surface = "surface",
  error = false,
  className,
  ...rest
}: SelectProps) {
  return (
    <span className="relative block w-full">
      <select
        aria-invalid={error || undefined}
        className={cn(
          "w-full appearance-none rounded-control border font-sans text-ink transition-colors",
          "focus:outline-none focus:ring-2",
          "disabled:opacity-50 disabled:cursor-not-allowed",
          SIZE_CLASSES[size],
          SURFACE_CLASSES[surface],
          error
            ? "border-status-danger focus:border-status-danger focus:ring-status-danger-ring"
            : "border-line hover:border-line-hover focus:border-brand focus:ring-brand-ring",
          className,
          "!pr-10",
        )}
        {...rest}
      >
        {placeholder && (
          <option value="" disabled>
            {placeholder}
          </option>
        )}
        {options.map((option) => (
          <option key={option.value} value={option.value} disabled={option.disabled}>
            {option.label}
          </option>
        ))}
      </select>
      <svg
        aria-hidden="true"
        viewBox="0 0 16 16"
        fill="none"
        stroke="currentColor"
        strokeWidth="1.5"
        strokeLinecap="round"
        className="pointer-events-none absolute top-1/2 right-3.5 h-4 w-4 -translate-y-1/2 text-muted"
      >
        <path d="m4 6 4 4 4-4" />
      </svg>
    </span>
  );
}
