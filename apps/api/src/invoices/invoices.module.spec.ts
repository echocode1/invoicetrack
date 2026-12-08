import { BadRequestException, ConflictException } from '@nestjs/common';
import type { ConfigService } from '@nestjs/config';
import type { MailService } from '../mail/mail.service';
import type { PdfService } from '../pdf/pdf.module';
import type { PrismaService } from '../prisma/prisma.module';
import type { SettingsService } from '../settings/settings.module';
import type { InvoiceDto } from './invoices.dto';
import { InvoicesService, statusFilter } from './invoices.module';

const profile = {
  userId: 'u1',
  currency: 'NGN',
  defaultDueDays: 14,
  invoicePrefix: 'INV',
  nextNumber: 5,
};

function build(overrides: Record<string, unknown> = {}) {
  const tx = {
    businessProfile: {
      update: jest.fn().mockResolvedValue({ invoicePrefix: 'INV', nextNumber: 6 }),
    },
    invoice: { create: jest.fn().mockResolvedValue({ id: 'inv_1' }) },
  };
  const prisma = {
    client: { findFirst: jest.fn().mockResolvedValue({ id: 'c1', name: 'Kora Labs' }) },
    invoice: { findFirst: jest.fn(), delete: jest.fn(), update: jest.fn() },
    $transaction: jest.fn(async (fn: (t: typeof tx) => unknown) => fn(tx)),
    ...overrides,
  };
  const settings = { getRow: jest.fn().mockResolvedValue(profile) };
  const service = new InvoicesService(
    prisma as unknown as PrismaService,
    settings as unknown as SettingsService,
    {} as PdfService,
    {} as MailService,
    { get: jest.fn() } as unknown as ConfigService,
  );
  return { service, prisma, tx };
}

const dto = (over: Partial<InvoiceDto> = {}): InvoiceDto => ({
  clientId: 'c1',
  issuedAt: '2026-12-01T00:00:00Z',
  dueAt: '2026-12-15T00:00:00Z',
  items: [{ description: 'Design', quantity: 2, unitPrice: 50_000 }],
  discountType: 'PERCENT',
  discountValue: 1000,
  taxBps: 750,
  ...over,
});

describe('InvoicesService.create', () => {
  it('numbers the invoice from the counter and stores computed totals', async () => {
    const { service, tx } = build();
    jest.spyOn(service, 'get').mockResolvedValue({} as never);
    await service.create('u1', dto());
    const data = tx.invoice.create.mock.calls[0]?.[0].data;
    expect(data.number).toBe('INV-0005');
    expect(data).toMatchObject({
      subtotal: 100_000,
      discountAmount: 10_000,
      taxAmount: 6_750,
      amount: 96_750,
      userId: 'u1',
      clientName: 'Kora Labs',
    });
    expect(data.publicToken).toHaveLength(24);
  });

  it('rejects a client that belongs to someone else', async () => {
    const { service } = build({ client: { findFirst: jest.fn().mockResolvedValue(null) } });
    await expect(service.create('u1', dto())).rejects.toBeInstanceOf(BadRequestException);
  });

  it('rejects a discount bigger than the invoice', async () => {
    const { service } = build();
    await expect(
      service.create('u1', dto({ discountType: 'FIXED', discountValue: 999_999 })),
    ).rejects.toThrow('discount is larger');
  });

  it('rejects a due date before the issue date', async () => {
    const { service } = build();
    await expect(service.create('u1', dto({ dueAt: '2026-11-01T00:00:00Z' }))).rejects.toThrow(
      'due date',
    );
  });

  it('rejects totals above the cap', async () => {
    const { service } = build();
    await expect(
      service.create(
        'u1',
        dto({ items: [{ description: 'x', quantity: 1000, unitPrice: 5_000_000 }] }),
      ),
    ).rejects.toThrow('at most');
  });
});

describe('InvoicesService edits', () => {
  it('only edits drafts', async () => {
    const { service, prisma } = build();
    prisma.invoice.findFirst.mockResolvedValue({
      id: 'i',
      status: 'SENT',
      items: [],
      payments: [],
    });
    await expect(service.update('u1', 'i', dto())).rejects.toBeInstanceOf(ConflictException);
  });

  it('will not void an invoice that has payments', async () => {
    const { service, prisma } = build();
    prisma.invoice.findFirst.mockResolvedValue({
      id: 'i',
      status: 'PARTIALLY_PAID',
      amountPaid: 100,
      items: [],
      payments: [],
    });
    await expect(service.void('u1', 'i')).rejects.toBeInstanceOf(ConflictException);
  });

  it('keeps sent invoices from being deleted', async () => {
    const { service, prisma } = build();
    prisma.invoice.findFirst.mockResolvedValue({
      id: 'i',
      status: 'SENT',
      items: [],
      payments: [],
    });
    await expect(service.remove('u1', 'i')).rejects.toBeInstanceOf(ConflictException);
    expect(prisma.invoice.delete).not.toHaveBeenCalled();
  });
});

describe('statusFilter', () => {
  const now = new Date('2026-12-06T00:00:00Z');

  it('treats a late sent invoice as overdue', () => {
    expect(statusFilter('OVERDUE', now)).toEqual({
      OR: [
        { status: 'OVERDUE' },
        { status: { in: ['SENT', 'PARTIALLY_PAID'] }, dueAt: { lt: now } },
      ],
    });
  });

  it('keeps sent invoices on time when filtering by sent', () => {
    expect(statusFilter('SENT', now)).toEqual({ status: 'SENT', dueAt: { gte: now } });
  });

  it('filters other statuses directly', () => {
    expect(statusFilter('PAID', now)).toEqual({ status: 'PAID' });
  });
});
