import type { HTMLAttributes, ReactNode } from "react";
import { cn } from "../lib/cn";

export type HeadingLevel = "hero" | "page" | "section" | "card" | "panel";
export type HeadingTone = "default" | "muted" | "inverse";
export type HeadingTag = "h1" | "h2" | "h3" | "h4" | "h5" | "h6";

export interface HeadingProps extends HTMLAttributes<HTMLHeadingElement> {
  level?: HeadingLevel;
  as?: HeadingTag;
  tone?: HeadingTone;
  children: ReactNode;
}

const DEFAULT_TAG: Record<HeadingLevel, HeadingTag> = {
  hero: "h1",
  page: "h1",
  section: "h2",
  card: "h3",
  panel: "h4",
};

const LEVEL_CLASSES: Record<HeadingLevel, string> = {
  hero: "font-display font-semibold text-4xl sm:text-5xl lg:text-6xl leading-display tracking-tight",
  page: "font-display font-semibold text-3xl md:text-4xl leading-display tracking-tight",
  section: "font-display font-semibold text-2xl md:text-3xl leading-display tracking-tight",
  card: "font-display font-semibold text-xl leading-snug",
  panel: "font-display font-semibold text-xs uppercase tracking-widest",
};

const TONE_CLASSES: Record<HeadingTone, string> = {
  default: "text-ink",
  muted: "text-muted",
  inverse: "text-inverse",
};

/**
 * Renders a semantic heading styled with the display typography and color tokens.
 */
export function Heading({
  level = "section",
  as,
  tone = "default",
  className,
  children,
  ...rest
}: HeadingProps) {
  const Tag = as ?? DEFAULT_TAG[level];

  return (
    <Tag className={cn(LEVEL_CLASSES[level], TONE_CLASSES[tone], className)} {...rest}>
      {children}
    </Tag>
  );
}
