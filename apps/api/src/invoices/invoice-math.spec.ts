import {
  calculateTotals,
  displayStatus,
  formatInvoiceNumber,
  statusAfterPayment,
} from '@invoicetrack/utils';

describe('calculateTotals', () => {
  const lines = [
    { quantity: 2, unitPrice: 25_000_000 },
    { quantity: 1.5, unitPrice: 1_000_001 },
  ];

  it('sums lines, applies a percent discount, then tax on the discounted amount', () => {
    const totals = calculateTotals(lines, 'PERCENT', 1000, 750);
    expect(totals.subtotal).toBe(50_000_000 + 1_500_002);
    expect(totals.discountAmount).toBe(Math.round(51_500_002 * 0.1));
    expect(totals.taxAmount).toBe(Math.round((51_500_002 - totals.discountAmount) * 0.075));
    expect(totals.total).toBe(totals.subtotal - totals.discountAmount + totals.taxAmount);
  });

  it('caps a fixed discount at the subtotal', () => {
    const totals = calculateTotals([{ quantity: 1, unitPrice: 1_000 }], 'FIXED', 5_000, 0);
    expect(totals).toMatchObject({ discountAmount: 1_000, total: 0 });
  });

  it('keeps whole kobo for odd quantities', () => {
    expect(calculateTotals([{ quantity: 0.33, unitPrice: 1_000 }], 'PERCENT', 0, 0).total).toBe(
      330,
    );
  });
});

describe('invoice helpers', () => {
  it('pads invoice numbers', () => {
    expect(formatInvoiceNumber('INV', 7)).toBe('INV-0007');
    expect(formatInvoiceNumber('INV', 12345)).toBe('INV-12345');
  });

  it('shows late sent invoices as overdue', () => {
    const now = new Date('2026-12-06T00:00:00Z');
    const past = new Date('2026-12-01T00:00:00Z');
    expect(displayStatus('SENT', past, now)).toBe('OVERDUE');
    expect(displayStatus('PARTIALLY_PAID', past, now)).toBe('OVERDUE');
    expect(displayStatus('PAID', past, now)).toBe('PAID');
    expect(displayStatus('DRAFT', past, now)).toBe('DRAFT');
  });

  it('moves status with the money paid', () => {
    expect(statusAfterPayment('SENT', 100, 40, true)).toBe('PARTIALLY_PAID');
    expect(statusAfterPayment('PARTIALLY_PAID', 100, 100, true)).toBe('PAID');
    expect(statusAfterPayment('PAID', 100, 0, true)).toBe('SENT');
    expect(statusAfterPayment('PAID', 100, 0, false)).toBe('DRAFT');
    expect(statusAfterPayment('VOID', 100, 0, true)).toBe('VOID');
  });
});
