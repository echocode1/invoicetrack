export const MAX_INVOICE_AMOUNT = 2_000_000_000;
export type DiscountKind = 'PERCENT' | 'FIXED';
export interface LineLike {
  quantity: number;
  unitPrice: number;
}
export interface Totals {
  subtotal: number;
  discountAmount: number;
  taxAmount: number;
  total: number;
}
export function lineAmount(line: LineLike): number {
  return Math.round(line.quantity * line.unitPrice);
}
export function calculateTotals(
  lines: readonly LineLike[],
  discountType: DiscountKind,
  discountValue: number,
  taxBps: number,
): Totals {
  const subtotal = lines.reduce((sum, line) => sum + lineAmount(line), 0);
  const discountAmount =
    discountType === 'PERCENT'
      ? Math.round((subtotal * discountValue) / 10_000)
      : Math.min(discountValue, subtotal);
  const taxAmount = Math.round(((subtotal - discountAmount) * taxBps) / 10_000);
  return { subtotal, discountAmount, taxAmount, total: subtotal - discountAmount + taxAmount };
}
export function formatInvoiceNumber(prefix: string, sequence: number): string {
  return `${prefix}-${String(sequence).padStart(4, '0')}`;
}
type StoredStatus = 'DRAFT' | 'SENT' | 'PARTIALLY_PAID' | 'PAID' | 'OVERDUE' | 'VOID';
export function displayStatus(status: StoredStatus, dueAt: Date, now = new Date()): StoredStatus {
  return (status === 'SENT' || status === 'PARTIALLY_PAID') && dueAt.getTime() < now.getTime()
    ? 'OVERDUE'
    : status;
}
export function statusAfterPayment(
  current: StoredStatus,
  amount: number,
  amountPaid: number,
  wasSent: boolean,
): StoredStatus {
  if (current === 'VOID') return current;
  if (amountPaid >= amount && amount > 0) return 'PAID';
  if (amountPaid > 0) return 'PARTIALLY_PAID';
  return wasSent ? 'SENT' : 'DRAFT';
}
export function nairaToKobo(value: number): number {
  return Math.round(value * 100);
}
export function koboToNaira(value: number): number {
  return value / 100;
}
export function bpsToPercent(bps: number): number {
  return bps / 100;
}
export function percentToBps(percent: number): number {
  return Math.round(percent * 100);
}
