import { useState, type ReactNode } from "react";
import { cn } from "../lib/cn";
import { Button } from "./Button";

export interface NavLinkItem {
  label: string;
  href: string;
  active?: boolean;
}

export interface NavigationProps {
  brand: ReactNode;
  brandHref?: string;
  links: NavLinkItem[];
  sticky?: boolean;
  action?: ReactNode;
  className?: string;
}

/**
 * Top navigation bar with brand mark, active link states, optional action slot, and mobile menu toggle.
 */
export function Navigation({
  brand,
  brandHref = "#",
  links,
  sticky = true,
  action,
  className,
}: NavigationProps) {
  const [mobileOpen, setMobileOpen] = useState(false);

  return (
    <header
      className={cn(
        "w-full border-b border-line-subtle bg-surface/95 backdrop-blur-xs z-30",
        sticky && "sticky top-0",
        className,
      )}
    >
      <div className="mx-auto flex max-w-6xl items-center justify-between gap-4 px-4 py-3 sm:px-6">
        <a
          href={brandHref}
          className="font-display text-base font-semibold tracking-tight text-ink hover:text-brand transition-colors"
        >
          {brand}
        </a>

        <nav aria-label="Primary" className="hidden md:flex items-center gap-1">
          {links.map((link) => (
            <a
              key={link.href}
              href={link.href}
              aria-current={link.active ? "page" : undefined}
              className={cn(
                "rounded-control px-3 py-1.5 font-display text-sm font-medium transition-colors",
                link.active
                  ? "bg-brand-subtle text-brand"
                  : "text-muted hover:bg-fill-subtle hover:text-ink",
              )}
            >
              {link.label}
            </a>
          ))}
        </nav>

        <div className="flex items-center gap-2">
          {action && <div className="hidden sm:block">{action}</div>}
          <Button
            variant="outline"
            size="sm"
            aria-expanded={mobileOpen}
            aria-controls="primary-mobile-nav"
            className="md:hidden"
            onClick={() => setMobileOpen((prev) => !prev)}
          >
            {mobileOpen ? "Close" : "Menu"}
          </Button>
        </div>
      </div>

      {mobileOpen && (
        <nav
          id="primary-mobile-nav"
          aria-label="Mobile"
          className="border-t border-line-subtle bg-surface px-4 py-3 md:hidden"
        >
          <div className="flex flex-col gap-1">
            {links.map((link) => (
              <a
                key={link.href}
                href={link.href}
                aria-current={link.active ? "page" : undefined}
                onClick={() => setMobileOpen(false)}
                className={cn(
                  "rounded-control px-3 py-2 font-display text-sm font-medium transition-colors",
                  link.active
                    ? "bg-brand-subtle text-brand"
                    : "text-muted hover:bg-fill-subtle hover:text-ink",
                )}
              >
                {link.label}
              </a>
            ))}
            {action && <div className="pt-2 sm:hidden">{action}</div>}
          </div>
        </nav>
      )}
    </header>
  );
}
