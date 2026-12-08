import type { Prisma } from '@prisma/client';
import type { Invoice, InvoiceDetail } from '@invoicetrack/types';
import { displayStatus, lineAmount } from '@invoicetrack/utils';

export const detailInclude = {
  items: { orderBy: { position: 'asc' } },
  payments: { orderBy: { paidAt: 'desc' } },
  client: { select: { email: true } },
} satisfies Prisma.InvoiceInclude;

export type InvoiceFull = Prisma.InvoiceGetPayload<{ include: typeof detailInclude }>;
type InvoiceRow = Prisma.InvoiceGetPayload<object>;

export function toInvoice(row: InvoiceRow, now = new Date()): Invoice {
  return {
    id: row.id,
    number: row.number,
    clientId: row.clientId,
    clientName: row.clientName,
    currency: row.currency,
    amount: row.amount,
    amountPaid: row.amountPaid,
    status: displayStatus(row.status, row.dueAt, now),
    issuedAt: row.issuedAt.toISOString(),
    dueAt: row.dueAt.toISOString(),
    paidAt: row.paidAt?.toISOString() ?? null,
    createdAt: row.createdAt.toISOString(),
  };
}

export function toItems(row: InvoiceFull) {
  return row.items.map((item) => ({
    id: item.id,
    description: item.description,
    quantity: item.quantity,
    unitPrice: item.unitPrice,
    amount: lineAmount(item),
  }));
}

export function toInvoiceDetail(row: InvoiceFull, now = new Date()): InvoiceDetail {
  return {
    ...toInvoice(row, now),
    subtotal: row.subtotal,
    discountType: row.discountType,
    discountValue: row.discountValue,
    discountAmount: row.discountAmount,
    taxBps: row.taxBps,
    taxAmount: row.taxAmount,
    notes: row.notes,
    publicToken: row.publicToken,
    sentAt: row.sentAt?.toISOString() ?? null,
    lastReminderAt: row.lastReminderAt?.toISOString() ?? null,
    reminderCount: row.reminderCount,
    clientEmail: row.client?.email ?? null,
    items: toItems(row),
    payments: row.payments.map((payment) => ({
      id: payment.id,
      amount: payment.amount,
      method: payment.method,
      reference: payment.reference,
      note: payment.note,
      paidAt: payment.paidAt.toISOString(),
    })),
  };
}
