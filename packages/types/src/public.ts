import type { InvoiceItem, InvoicePayment, InvoiceStatus } from './invoice';
export interface PublicBusiness {
  name: string;
  email: string | null;
  phone: string | null;
  address: string | null;
  logo: string | null;
  bankDetails: string | null;
}
export interface PublicInvoice {
  number: string;
  status: InvoiceStatus;
  currency: string;
  clientName: string;
  issuedAt: string;
  dueAt: string;
  items: InvoiceItem[];
  subtotal: number;
  discountAmount: number;
  taxBps: number;
  taxAmount: number;
  amount: number;
  amountPaid: number;
  balance: number;
  notes: string | null;
  business: PublicBusiness;
  payments: Pick<InvoicePayment, 'amount' | 'method' | 'paidAt'>[];
  canPay: boolean;
}
export interface PayInput {
  email: string;
  amount?: number;
}
export interface PayInit {
  authorizationUrl: string;
  reference: string;
}
