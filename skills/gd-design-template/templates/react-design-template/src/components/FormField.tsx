import type { ReactNode } from "react";
import { cn } from "../lib/cn";

export interface FormFieldProps {
  label: string;
  htmlFor: string;
  required?: boolean;
  meta?: string;
  hint?: string;
  error?: string;
  className?: string;
  children: ReactNode;
}

/**
 * Wraps a form control with an associated label, optional metadata, hint text, and error alert.
 */
export function FormField({
  label,
  htmlFor,
  required = false,
  meta,
  hint,
  error,
  className,
  children,
}: FormFieldProps) {
  return (
    <div className={cn("flex flex-col gap-1.5", className)}>
      <div className="flex items-baseline justify-between gap-2">
        <label htmlFor={htmlFor} className="font-sans text-sm font-semibold text-ink">
          {label}
          {required && (
            <span aria-hidden="true" className="ml-1 text-status-danger">
              *
            </span>
          )}
        </label>
        {meta && <span className="font-mono text-xs text-muted">{meta}</span>}
      </div>
      {children}
      {error ? (
        <p role="alert" className="font-sans text-xs font-medium text-status-danger">
          {error}
        </p>
      ) : (
        hint && <p className="font-sans text-xs text-muted">{hint}</p>
      )}
    </div>
  );
}
