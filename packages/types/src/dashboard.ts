import type { Invoice, InvoiceStatus } from './invoice';

export interface MonthlyIncome {
  month: string;
  label: string;
  amount: number;
}

export interface TopClient {
  name: string;
  paid: number;
}

// Money fields are in minor units (kobo)
export interface DashboardSummary {
  currency: string;
  outstanding: number;
  overdue: number;
  overdueCount: number;
  paidThisMonth: number;
  invoiceCount: number;
  byStatus: Record<InvoiceStatus, number>;
  monthly: MonthlyIncome[];
  topClients: TopClient[];
  recent: Invoice[];
}
