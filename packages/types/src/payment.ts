import type { PaymentMethod } from './invoice';
export interface Payment {
  id: string;
  invoiceId: string;
  invoiceNumber: string;
  clientName: string;
  currency: string;
  amount: number;
  method: PaymentMethod;
  reference: string | null;
  note: string | null;
  paidAt: string;
}
export interface RecordPaymentInput {
  amount: number;
  method: Exclude<PaymentMethod, 'PAYSTACK'>;
  paidAt?: string;
  note?: string;
}
export interface PaymentSummary {
  thisMonth: number;
  allTime: number;
  count: number;
  byMethod: Record<PaymentMethod, number>;
}
export interface PaymentListQuery {
  page?: number;
  pageSize?: number;
  method?: PaymentMethod;
}
