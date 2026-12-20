import type { ButtonHTMLAttributes, ReactNode } from "react";
import { cn } from "../lib/cn";

export type ButtonVariant = "primary" | "secondary" | "outline" | "ghost" | "danger";
export type ButtonSize = "sm" | "md" | "lg";

export interface ButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  variant?: ButtonVariant;
  size?: ButtonSize;
  loading?: boolean;
  pressed?: boolean;
  fullWidth?: boolean;
  children: ReactNode;
}

const BASE_CLASSES = [
  "inline-flex items-center justify-center gap-2 font-sans font-semibold",
  "rounded-control border transition-colors cursor-pointer",
  "focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-brand-ring",
  "disabled:opacity-50 disabled:cursor-not-allowed",
].join(" ");

const VARIANT_CLASSES: Record<ButtonVariant, string> = {
  primary: "bg-brand text-inverse border-brand hover:bg-brand-dark hover:border-brand-dark",
  secondary: "bg-fill-subtle text-ink border-line-strong hover:bg-fill-subtle-hover",
  outline: "bg-surface text-ink border-line hover:border-line-hover hover:bg-fill-subtle",
  ghost: "bg-transparent text-ink border-transparent hover:bg-fill-subtle",
  danger: [
    "bg-status-danger text-inverse border-status-danger",
    "hover:bg-status-danger-dark hover:border-status-danger-dark",
    "focus-visible:ring-status-danger-ring",
  ].join(" "),
};

const SIZE_CLASSES: Record<ButtonSize, string> = {
  sm: "px-3 py-1.5 text-xs",
  md: "px-control-x py-control-y text-sm",
  lg: "px-5 py-2.5 text-base",
};

/**
 * Interactive button supporting token-driven variants, sizes, loading, pressed, and disabled states.
 */
export function Button({
  variant = "primary",
  size = "md",
  loading = false,
  pressed,
  fullWidth = false,
  disabled = false,
  type = "button",
  className,
  children,
  ...rest
}: ButtonProps) {
  const isDisabled = disabled || loading;

  return (
    <button
      type={type}
      disabled={isDisabled}
      aria-busy={loading || undefined}
      aria-pressed={pressed}
      className={cn(
        BASE_CLASSES,
        VARIANT_CLASSES[variant],
        SIZE_CLASSES[size],
        pressed && "ring-2 ring-brand-ring border-brand",
        fullWidth && "w-full",
        className,
      )}
      {...rest}
    >
      {loading && (
        <span
          aria-hidden="true"
          className="inline-block size-3.5 rounded-pill border-2 border-current border-t-transparent animate-spin"
        />
      )}
      {children}
    </button>
  );
}
