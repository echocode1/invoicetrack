export const INVOICE_STATUSES = [
  'DRAFT',
  'SENT',
  'PARTIALLY_PAID',
  'PAID',
  'OVERDUE',
  'VOID',
] as const;

export type InvoiceStatus = (typeof INVOICE_STATUSES)[number];

// Amounts are stored in minor units (kobo, cents)
export interface Invoice {
  id: string;
  number: string;
  clientName: string;
  currency: string;
  amount: number;
  amountPaid: number;
  status: InvoiceStatus;
  issuedAt: string;
  dueAt: string;
  paidAt: string | null;
  createdAt: string;
}
