import type { ReactNode } from "react";
import { cn } from "../lib/cn";

export type TableAlign = "left" | "center" | "right";

export interface TableColumn<T> {
  key: string;
  label: string;
  align?: TableAlign;
  mono?: boolean;
  render: (row: T) => ReactNode;
}

export interface TableProps<T> {
  columns: TableColumn<T>[];
  rows: T[];
  rowKey: (row: T, index: number) => string;
  caption?: string;
  compact?: boolean;
  emptyMessage?: string;
  className?: string;
}

const ALIGN_CLASSES: Record<TableAlign, string> = {
  left: "text-left",
  center: "text-center",
  right: "text-right",
};

/**
 * Responsive data table using tokenized borders, surfaces, and typography with optional compact density.
 */
export function Table<T>({
  columns,
  rows,
  rowKey,
  caption,
  compact = false,
  emptyMessage = "No rows to display.",
  className,
}: TableProps<T>) {
  const cellPadding = compact ? "px-3 py-2" : "px-4 py-3";

  return (
    <div className={cn("w-full overflow-x-auto rounded-card border border-line bg-surface shadow-card", className)}>
      <table className="w-full border-collapse text-sm">
        {caption && (
          <caption className="px-4 py-2.5 text-left font-sans text-xs text-muted border-b border-line-subtle">
            {caption}
          </caption>
        )}
        <thead className="bg-surface-subtle border-b border-line">
          <tr>
            {columns.map((column) => (
              <th
                key={column.key}
                scope="col"
                className={cn(
                  cellPadding,
                  "font-display text-xs font-semibold uppercase tracking-wider text-muted",
                  ALIGN_CLASSES[column.align ?? "left"],
                )}
              >
                {column.label}
              </th>
            ))}
          </tr>
        </thead>
        <tbody className="divide-y divide-line-subtle">
          {rows.length === 0 ? (
            <tr>
              <td colSpan={columns.length} className="px-4 py-8 text-center font-sans text-sm text-muted">
                {emptyMessage}
              </td>
            </tr>
          ) : (
            rows.map((row, index) => (
              <tr key={rowKey(row, index)} className="hover:bg-fill-subtle transition-colors">
                {columns.map((column) => (
                  <td
                    key={column.key}
                    className={cn(
                      cellPadding,
                      "text-ink",
                      column.mono ? "font-mono text-xs" : "font-sans",
                      ALIGN_CLASSES[column.align ?? "left"],
                    )}
                  >
                    {column.render(row)}
                  </td>
                ))}
              </tr>
            ))
          )}
        </tbody>
      </table>
    </div>
  );
}
