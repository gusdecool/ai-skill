import type { HTMLAttributes, ReactNode } from "react";
import { cn } from "../lib/cn";

export type BadgeVariant = "brand" | "neutral" | "success" | "warning" | "danger";

export interface BadgeProps extends HTMLAttributes<HTMLSpanElement> {
  variant?: BadgeVariant;
  dot?: boolean;
  mono?: boolean;
  children: ReactNode;
}

const VARIANT_CLASSES: Record<BadgeVariant, string> = {
  brand: "bg-brand-subtle text-brand border-brand-ring",
  neutral: "bg-fill-subtle text-muted border-line",
  success: "bg-status-success-subtle text-status-success border-status-success-border",
  warning: "bg-status-warning-subtle text-status-warning border-status-warning-border",
  danger: "bg-status-danger-subtle text-status-danger border-status-danger-border",
};

const DOT_CLASSES: Record<BadgeVariant, string> = {
  brand: "bg-brand",
  neutral: "bg-muted",
  success: "bg-status-success",
  warning: "bg-status-warning",
  danger: "bg-status-danger",
};

/**
 * Compact pill indicator for statuses, categories, and metadata tags.
 */
export function Badge({
  variant = "neutral",
  dot = false,
  mono = false,
  className,
  children,
  ...rest
}: BadgeProps) {
  return (
    <span
      className={cn(
        "inline-flex items-center gap-1.5 rounded-pill border px-2.5 py-0.5 text-xs font-medium",
        mono ? "font-mono" : "font-sans",
        VARIANT_CLASSES[variant],
        className,
      )}
      {...rest}
    >
      {dot && <span aria-hidden="true" className={cn("size-1.5 rounded-pill", DOT_CLASSES[variant])} />}
      {children}
    </span>
  );
}
