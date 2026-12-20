import type { HTMLAttributes, ReactNode } from "react";
import { cn } from "../lib/cn";

export type CardVariant = "surface" | "inset" | "interactive" | "warning" | "dashed" | "dark";
export type CardPadding = "none" | "sm" | "md" | "lg";

export interface CardProps extends HTMLAttributes<HTMLDivElement> {
  variant?: CardVariant;
  padding?: CardPadding;
  children: ReactNode;
}

const VARIANT_CLASSES: Record<CardVariant, string> = {
  surface: "bg-surface text-ink border border-line shadow-card",
  inset: "bg-surface-subtle text-ink border border-line-subtle",
  interactive: [
    "bg-surface text-ink border border-line shadow-card transition-colors",
    "hover:border-line-hover hover:shadow-popover",
  ].join(" "),
  warning: "bg-status-warning-subtle text-ink border border-status-warning-border",
  dashed: "bg-surface text-muted border border-dashed border-line-strong",
  dark: "bg-ink text-inverse border border-ink",
};

const PADDING_CLASSES: Record<CardPadding, string> = {
  none: "p-0",
  sm: "p-card-sm",
  md: "p-card-md",
  lg: "p-card-lg",
};

/**
 * Container surface with semantic variants and tokenized spacing, radius, and elevation.
 */
export function Card({
  variant = "surface",
  padding = "md",
  className,
  children,
  ...rest
}: CardProps) {
  return (
    <div
      className={cn("rounded-card", VARIANT_CLASSES[variant], PADDING_CLASSES[padding], className)}
      {...rest}
    >
      {children}
    </div>
  );
}
