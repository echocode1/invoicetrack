export const INVOICE_STATUSES = [
  'DRAFT',
  'SENT',
  'PARTIALLY_PAID',
  'PAID',
  'OVERDUE',
  'VOID',
] as const;

export type InvoiceStatus = (typeof INVOICE_STATUSES)[number];
export type DiscountType = 'PERCENT' | 'FIXED';
export type PaymentMethod = 'PAYSTACK' | 'TRANSFER' | 'CASH' | 'OTHER';

// Amounts are stored in minor units (kobo, cents)
export interface Invoice {
  id: string;
  number: string;
  clientId: string | null;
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

export interface InvoiceItem {
  id: string;
  description: string;
  quantity: number;
  unitPrice: number;
  amount: number;
}
export interface InvoicePayment {
  id: string;
  amount: number;
  method: PaymentMethod;
  reference: string | null;
  note: string | null;
  paidAt: string;
}
export interface InvoiceDetail extends Invoice {
  subtotal: number;
  discountType: DiscountType;
  discountValue: number;
  discountAmount: number;
  taxBps: number;
  taxAmount: number;
  notes: string | null;
  publicToken: string;
  sentAt: string | null;
  lastReminderAt: string | null;
  reminderCount: number;
  clientEmail: string | null;
  items: InvoiceItem[];
  payments: InvoicePayment[];
}
export interface InvoiceItemInput {
  description: string;
  quantity: number;
  unitPrice: number;
}
export interface InvoiceInput {
  clientId: string;
  issuedAt: string;
  dueAt: string;
  currency?: string;
  items: InvoiceItemInput[];
  discountType: DiscountType;
  discountValue: number;
  taxBps: number;
  notes?: string;
}
export interface InvoiceListQuery {
  page?: number;
  pageSize?: number;
  status?: InvoiceStatus;
  search?: string;
  clientId?: string;
}
export interface SendResult {
  invoice: InvoiceDetail;
  delivered: boolean;
}
