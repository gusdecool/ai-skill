import { useEffect, useId, useRef, type MouseEvent, type ReactNode } from "react";
import { cn } from "../lib/cn";
import { Button } from "./Button";
import { Heading } from "./Heading";
import { Text } from "./Text";

export type ModalSize = "sm" | "md" | "lg";

export interface ModalProps {
  open: boolean;
  onClose: () => void;
  title: string;
  subtitle?: string;
  size?: ModalSize;
  footer?: ReactNode;
  children: ReactNode;
}

const SIZE_CLASSES: Record<ModalSize, string> = {
  sm: "max-w-md",
  md: "max-w-lg",
  lg: "max-w-2xl",
};

/**
 * Accessible dialog built on native <dialog> with tokenized elevation, backdrop, and keyboard close.
 */
export function Modal({
  open,
  onClose,
  title,
  subtitle,
  size = "md",
  footer,
  children,
}: ModalProps) {
  const dialogRef = useRef<HTMLDialogElement>(null);
  const titleId = useId();

  useEffect(() => {
    const dialog = dialogRef.current;
    if (!dialog) {
      return;
    }

    // Open or close via native dialog APIs when supported, falling back to the open attribute in jsdom.
    if (open) {
      if (!dialog.open) {
        if (typeof dialog.showModal === "function") {
          dialog.showModal();
        } else {
          dialog.setAttribute("open", "");
        }
      }
    } else if (dialog.open || dialog.hasAttribute("open")) {
      if (typeof dialog.close === "function") {
        dialog.close();
      } else {
        dialog.removeAttribute("open");
      }
    }
  }, [open]);

  /**
   * Closes the dialog when the user clicks directly on the backdrop outside the modal panel.
   */
  function handleBackdropClick(event: MouseEvent<HTMLDialogElement>) {
    if (event.target === dialogRef.current) {
      onClose();
    }
  }

  return (
    <dialog
      ref={dialogRef}
      aria-labelledby={titleId}
      onCancel={(event) => {
        event.preventDefault();
        onClose();
      }}
      onClick={handleBackdropClick}
      className={cn(
        "m-auto w-11/12 rounded-card border border-line bg-surface p-0 text-ink shadow-modal",
        SIZE_CLASSES[size],
      )}
    >
      <div className="flex items-start justify-between gap-4 border-b border-line-subtle px-card-md py-4">
        <div className="flex flex-col gap-1">
          <Heading id={titleId} level="card" as="h2">
            {title}
          </Heading>
          {subtitle && <Text variant="muted">{subtitle}</Text>}
        </div>
        <Button variant="ghost" size="sm" aria-label="Close modal" onClick={onClose}>
          Close
        </Button>
      </div>
      <div className="px-card-md py-card-sm">{children}</div>
      {footer && (
        <div className="flex flex-wrap items-center justify-end gap-2 border-t border-line-subtle px-card-md py-4">
          {footer}
        </div>
      )}
    </dialog>
  );
}
