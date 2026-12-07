import type { Invoice } from '@prisma/client';
import { buildSummary } from './dashboard.module';

const now = new Date('2026-12-06T12:00:00Z');
const day = 86_400_000;

function row(over: Partial<Invoice>): Invoice {
  return {
    id: 'i',
    userId: 'u1',
    number: 'INV-1',
    clientId: null,
    clientName: 'Kora Labs',
    currency: 'NGN',
    subtotal: 100_000,
    discountType: 'PERCENT',
    discountValue: 0,
    discountAmount: 0,
    taxBps: 0,
    taxAmount: 0,
    amount: 100_000,
    amountPaid: 0,
    status: 'SENT',
    issuedAt: new Date(now.getTime() - 3 * day),
    dueAt: new Date(now.getTime() + 10 * day),
    paidAt: null,
    notes: null,
    publicToken: 'sample-token',
    isSample: false,
    sentAt: null,
    lastReminderAt: null,
    reminderCount: 0,
    createdAt: new Date(now.getTime() - 3 * day),
    updatedAt: now,
    ...over,
  };
}

describe('buildSummary', () => {
  it('is empty for a new account', () => {
    const summary = buildSummary([], now);
    expect(summary.invoiceCount).toBe(0);
    expect(summary.outstanding).toBe(0);
    expect(summary.monthly).toHaveLength(6);
    expect(summary.monthly.at(-1)?.month).toBe('2026-12');
    expect(summary.monthly[0]?.month).toBe('2026-07');
  });

  it('counts open balances and overdue amounts', () => {
    const summary = buildSummary(
      [
        row({ id: 'a', status: 'SENT' }),
        row({ id: 'b', status: 'PARTIALLY_PAID', amountPaid: 40_000 }),
        row({ id: 'c', status: 'OVERDUE', amount: 50_000 }),
        row({ id: 'd', status: 'SENT', dueAt: new Date(now.getTime() - day) }),
        row({ id: 'e', status: 'DRAFT' }),
        row({ id: 'f', status: 'VOID' }),
      ],
      now,
    );
    expect(summary.outstanding).toBe(100_000 + 60_000 + 50_000 + 100_000);
    expect(summary.overdue).toBe(50_000 + 100_000);
    expect(summary.overdueCount).toBe(2);
    expect(summary.byStatus).toMatchObject({ SENT: 2, DRAFT: 1, VOID: 1, OVERDUE: 1 });
  });

  it('groups paid invoices by the month they were paid', () => {
    const summary = buildSummary(
      [
        row({
          id: 'a',
          status: 'PAID',
          amountPaid: 100_000,
          paidAt: new Date('2026-12-02T00:00:00Z'),
        }),
        row({
          id: 'b',
          status: 'PAID',
          amountPaid: 100_000,
          amount: 300_000,
          paidAt: new Date('2026-10-20T00:00:00Z'),
        }),
        row({ id: 'c', status: 'PAID', paidAt: new Date('2025-01-01T00:00:00Z') }),
      ],
      now,
    );
    expect(summary.paidThisMonth).toBe(100_000);
    expect(summary.monthly.find((m) => m.month === '2026-10')?.amount).toBe(300_000);
    expect(summary.monthly.reduce((sum, m) => sum + m.amount, 0)).toBe(400_000);
  });

  it('returns the five most recently issued invoices', () => {
    const rows = Array.from({ length: 7 }, (_, i) =>
      row({ id: `i${i}`, issuedAt: new Date(now.getTime() - i * day) }),
    );
    const summary = buildSummary(rows, now);
    expect(summary.recent.map((r) => r.id)).toEqual(['i0', 'i1', 'i2', 'i3', 'i4']);
  });
});
