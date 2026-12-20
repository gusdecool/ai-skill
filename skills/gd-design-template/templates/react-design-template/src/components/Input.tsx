import type { InputHTMLAttributes } from "react";
import { cn } from "../lib/cn";

export type InputSize = "md" | "lg";
export type InputSurface = "surface" | "inset";

export interface InputProps extends Omit<InputHTMLAttributes<HTMLInputElement>, "size"> {
  size?: InputSize;
  surface?: InputSurface;
  mono?: boolean;
  error?: boolean;
}

const SIZE_CLASSES: Record<InputSize, string> = {
  md: "px-control-x py-control-y text-sm",
  lg: "px-4 py-2.5 text-base",
};

const SURFACE_CLASSES: Record<InputSurface, string> = {
  surface: "bg-surface",
  inset: "bg-surface-subtle",
};

/**
 * Single-line form input styled with surface, border, radius, and validation tokens.
 */
export function Input({
  size = "md",
  surface = "surface",
  mono = false,
  error = false,
  className,
  ...rest
}: InputProps) {
  return (
    <input
      aria-invalid={error || undefined}
      className={cn(
        "w-full rounded-control border text-ink placeholder:text-muted/70 transition-colors",
        "focus:outline-none focus:ring-2",
        "disabled:opacity-50 disabled:cursor-not-allowed",
        mono ? "font-mono" : "font-sans",
        SIZE_CLASSES[size],
        SURFACE_CLASSES[surface],
        error
          ? "border-status-danger focus:border-status-danger focus:ring-status-danger-ring"
          : "border-line hover:border-line-hover focus:border-brand focus:ring-brand-ring",
        className,
      )}
      {...rest}
    />
  );
}
