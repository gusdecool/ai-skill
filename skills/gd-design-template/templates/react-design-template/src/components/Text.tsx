import type { HTMLAttributes, ReactNode } from "react";
import { cn } from "../lib/cn";

export type TextVariant = "lead" | "body" | "muted" | "caption" | "mono" | "inverse";
export type TextTag = "p" | "span" | "div" | "code";

export interface TextProps extends HTMLAttributes<HTMLElement> {
  variant?: TextVariant;
  as?: TextTag;
  children: ReactNode;
}

const VARIANT_CLASSES: Record<TextVariant, string> = {
  lead: "font-sans text-lg leading-body text-muted",
  body: "font-sans text-base leading-body text-ink",
  muted: "font-sans text-sm leading-body text-muted",
  caption: "font-sans text-xs leading-normal text-muted",
  mono: "font-mono text-xs leading-normal text-ink",
  inverse: "font-sans text-base leading-body text-inverse",
};

/**
 * Renders body, muted, caption, lead, monospace, or inverse copy using typography tokens.
 */
export function Text({
  variant = "body",
  as = "p",
  className,
  children,
  ...rest
}: TextProps) {
  const Tag = as;

  return (
    <Tag className={cn(VARIANT_CLASSES[variant], className)} {...rest}>
      {children}
    </Tag>
  );
}
