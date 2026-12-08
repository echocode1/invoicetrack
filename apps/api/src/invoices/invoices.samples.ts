import type { InvoiceStatus, PaymentMethod } from '@invoicetrack/types';

export interface SampleSpec {
  client: string;
  items: { description: string; quantity: number; unitPrice: number }[];
  taxBps: number;
  status: InvoiceStatus;
  issuedDaysAgo: number;
  termDays?: number;
  paidDaysAgo?: number;
  paidShare?: number;
  method?: PaymentMethod;
}

const line = (description: string, unitPrice: number, quantity = 1) => ({
  description,
  quantity,
  unitPrice,
});

// Amounts in kobo. Six months of history so the dashboard charts have something to show
export const SAMPLE_SET: SampleSpec[] = [
  {
    client: 'Kora Labs',
    items: [line('Mobile app UI design', 60_000_000), line('Design system', 12_500_000)],
    taxBps: 0,
    status: 'PAID',
    issuedDaysAgo: 160,
    paidDaysAgo: 150,
  },
  {
    client: 'Brightpath',
    items: [line('Brand identity', 31_000_000)],
    taxBps: 0,
    status: 'PAID',
    issuedDaysAgo: 130,
    paidDaysAgo: 120,
  },
  {
    client: 'Tallis & Co',
    items: [line('Website build', 40_000_000), line('Copywriting', 5_000_000)],
    taxBps: 0,
    status: 'PAID',
    issuedDaysAgo: 100,
    paidDaysAgo: 92,
    method: 'PAYSTACK',
  },
  {
    client: 'Northwind Ltd',
    items: [line('Dashboard prototype', 28_000_000)],
    taxBps: 0,
    status: 'PAID',
    issuedDaysAgo: 72,
    paidDaysAgo: 64,
  },
  {
    client: 'Adaeze Studio',
    items: [line('Landing page', 45_000_000), line('SEO setup', 7_000_000)],
    taxBps: 0,
    status: 'PAID',
    issuedDaysAgo: 42,
    paidDaysAgo: 34,
    method: 'PAYSTACK',
  },
  {
    client: 'Kora Labs',
    items: [line('Product illustrations', 4_000_000, 12), line('Revisions', 13_000_000)],
    taxBps: 0,
    status: 'PAID',
    issuedDaysAgo: 9,
    paidDaysAgo: 3,
    method: 'PAYSTACK',
  },
  {
    client: 'Adaeze Studio',
    items: [line('Brand refresh', 43_000_000)],
    taxBps: 750,
    status: 'PARTIALLY_PAID',
    issuedDaysAgo: 8,
    paidDaysAgo: 2,
    paidShare: 0.5,
    method: 'PAYSTACK',
  },
  {
    client: 'Northwind Ltd',
    items: [line('Maintenance retainer', 18_000_000)],
    taxBps: 0,
    status: 'OVERDUE',
    issuedDaysAgo: 30,
  },
  {
    client: 'Kora Labs',
    items: [line('Sprint design', 22_000_000)],
    taxBps: 0,
    status: 'SENT',
    issuedDaysAgo: 20,
    termDays: 30,
  },
  {
    client: 'Brightpath',
    items: [line('Social templates', 1_900_000, 5)],
    taxBps: 0,
    status: 'SENT',
    issuedDaysAgo: 3,
  },
  {
    client: 'Tallis & Co',
    items: [line('Pitch deck', 34_000_000)],
    taxBps: 0,
    status: 'DRAFT',
    issuedDaysAgo: 0,
  },
];
