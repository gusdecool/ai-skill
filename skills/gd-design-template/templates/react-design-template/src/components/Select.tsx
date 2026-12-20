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
  md: "px-control-x py-control-y text-sm",
  lg: "px-4 py-2.5 text-base",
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
    <select
      aria-invalid={error || undefined}
      className={cn(
        "w-full rounded-control border font-sans text-ink transition-colors",
        "focus:outline-none focus:ring-2",
        "disabled:opacity-50 disabled:cursor-not-allowed",
        SIZE_CLASSES[size],
        SURFACE_CLASSES[surface],
        error
          ? "border-status-danger focus:border-status-danger focus:ring-status-danger-ring"
          : "border-line hover:border-line-hover focus:border-brand focus:ring-brand-ring",
        className,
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
  );
}
