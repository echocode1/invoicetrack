import type { Invoice } from '@prisma/client';
import { buildSummary, type PaymentFact } from './dashboard.module';

const now = new Date('2026-12-06T12:00:00Z');
const day = 86_400_000;

function row(over: Partial<Invoice>): Invoice {
  return {
    id: 'i',
    userId: 'u1',
    clientId: 'c1',
    number: 'INV-0001',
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
    notes: null,
    publicToken: 'token',
    isSample: false,
    issuedAt: new Date(now.getTime() - 3 * day),
    dueAt: new Date(now.getTime() + 10 * day),
    sentAt: null,
    paidAt: null,
    lastReminderAt: null,
    reminderCount: 0,
    createdAt: new Date(now.getTime() - 3 * day),
    updatedAt: now,
    ...over,
  };
}

const pay = (amount: number, paidAt: string, clientName = 'Kora Labs'): PaymentFact => ({
  amount,
  paidAt: new Date(paidAt),
  clientName,
});

describe('buildSummary', () => {
  it('is empty for a new account', () => {
    const summary = buildSummary([], [], now);
    expect(summary.invoiceCount).toBe(0);
    expect(summary.outstanding).toBe(0);
    expect(summary.topClients).toEqual([]);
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
      [],
      now,
    );
    expect(summary.outstanding).toBe(100_000 + 60_000 + 50_000 + 100_000);
    expect(summary.overdue).toBe(50_000 + 100_000);
    expect(summary.overdueCount).toBe(2);
    expect(summary.byStatus).toMatchObject({
      SENT: 1,
      PARTIALLY_PAID: 1,
      DRAFT: 1,
      VOID: 1,
      OVERDUE: 2,
    });
  });

  it('counts a part payment in the month the money arrived', () => {
    const summary = buildSummary(
      [row({ status: 'PARTIALLY_PAID', amountPaid: 40_000 })],
      [pay(25_000, '2026-11-20T00:00:00Z'), pay(15_000, '2026-12-02T00:00:00Z')],
      now,
    );
    expect(summary.paidThisMonth).toBe(15_000);
    expect(summary.monthly.find((m) => m.month === '2026-11')?.amount).toBe(25_000);
  });

  it('ranks clients by what they have paid', () => {
    const summary = buildSummary(
      [],
      [
        pay(10_000, '2026-12-01T00:00:00Z', 'A'),
        pay(70_000, '2026-10-01T00:00:00Z', 'B'),
        pay(30_000, '2025-01-01T00:00:00Z', 'A'),
      ],
      now,
    );
    expect(summary.topClients).toEqual([
      { name: 'B', paid: 70_000 },
      { name: 'A', paid: 40_000 },
    ]);
  });

  it('returns the five most recently issued invoices', () => {
    const rows = Array.from({ length: 7 }, (_, i) =>
      row({ id: `i${i}`, issuedAt: new Date(now.getTime() - i * day) }),
    );
    const summary = buildSummary(rows, [], now);
    expect(summary.recent.map((r) => r.id)).toEqual(['i0', 'i1', 'i2', 'i3', 'i4']);
  });
});
