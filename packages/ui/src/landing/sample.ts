import type { InvoiceStatus } from '@invoicetrack/types';
export const sampleInvoice = {
  number: 'INV-0042',
  client: 'Adaeze Okafor Studio',
  due: '18 Dec 2026',
  items: [
    { name: 'Brand identity design', amount: 45_000_000 },
    { name: 'Landing page build', amount: 60_000_000 },
  ],
  taxRate: 7.5,
} as const;
const subtotal = sampleInvoice.items.reduce((sum, item) => sum + item.amount, 0);
const tax = Math.round((subtotal * sampleInvoice.taxRate) / 100);
export const sampleTotals = { subtotal, tax, total: subtotal + tax };
export interface Stage {
  status: InvoiceStatus;
  label: string;
  paid: number;
  note: string;
}
export const stages: readonly Stage[] = [
  { status: 'DRAFT', label: 'Draft', paid: 0, note: 'Saved, not sent yet' },
  { status: 'SENT', label: 'Sent', paid: 0, note: 'Emailed with a payment link' },
  {
    status: 'PARTIALLY_PAID',
    label: 'Part paid',
    paid: Math.round(sampleTotals.total / 2),
    note: 'Deposit received through Paystack',
  },
  {
    status: 'PAID',
    label: 'Paid',
    paid: sampleTotals.total,
    note: 'Balance cleared, receipt sent',
  },
];
