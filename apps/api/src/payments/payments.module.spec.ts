import { BadRequestException, ConflictException } from '@nestjs/common';
import type { PrismaService } from '../prisma/prisma.module';
import { PaymentsService } from './payments.module';

const invoice = {
  id: 'inv',
  userId: 'u1',
  number: 'INV-0001',
  clientName: 'Kora Labs',
  currency: 'NGN',
  amount: 100_000,
  amountPaid: 0,
  status: 'SENT' as const,
  sentAt: new Date(),
  paidAt: null,
};

function build(row: Record<string, unknown> = invoice) {
  const tx = {
    invoice: { updateMany: jest.fn().mockResolvedValue({ count: 1 }) },
    payment: {
      create: jest.fn().mockImplementation(({ data }) =>
        Promise.resolve({
          id: 'p1',
          createdAt: new Date(),
          reference: null,
          note: null,
          invoiceId: 'inv',
          invoice: { number: 'INV-0001', clientName: 'Kora Labs', currency: 'NGN' },
          ...data,
        }),
      ),
    },
  };
  const prisma = {
    invoice: {
      findFirst: jest.fn().mockResolvedValue(row),
      findUnique: jest.fn().mockResolvedValue(row),
    },
    payment: { findUnique: jest.fn().mockResolvedValue(null) },
    $transaction: jest.fn(async (fn: (t: typeof tx) => unknown) => fn(tx)),
  };
  return { service: new PaymentsService(prisma as unknown as PrismaService), prisma, tx };
}

describe('PaymentsService.record', () => {
  it('marks the invoice part paid', async () => {
    const { service, tx } = build();
    await service.record('u1', 'inv', { amount: 40_000, method: 'TRANSFER' });
    expect(tx.invoice.updateMany).toHaveBeenCalledWith({
      where: { id: 'inv', amountPaid: 0 },
      data: expect.objectContaining({ amountPaid: 40_000, status: 'PARTIALLY_PAID', paidAt: null }),
    });
  });

  it('marks the invoice paid when the balance is cleared', async () => {
    const { service, tx } = build();
    await service.record('u1', 'inv', { amount: 100_000, method: 'CASH' });
    expect(tx.invoice.updateMany.mock.calls[0]?.[0].data).toMatchObject({
      status: 'PAID',
      amountPaid: 100_000,
    });
  });

  it('refuses more than the balance', async () => {
    const { service } = build({ ...invoice, amountPaid: 70_000, status: 'PARTIALLY_PAID' });
    await expect(
      service.record('u1', 'inv', { amount: 40_000, method: 'CASH' }),
    ).rejects.toBeInstanceOf(BadRequestException);
  });

  it('refuses payments on void invoices', async () => {
    const { service } = build({ ...invoice, status: 'VOID' });
    await expect(
      service.record('u1', 'inv', { amount: 10, method: 'CASH' }),
    ).rejects.toBeInstanceOf(ConflictException);
  });

  it('fails cleanly when the invoice changed under it', async () => {
    const { service, tx } = build();
    tx.invoice.updateMany.mockResolvedValue({ count: 0 });
    await expect(service.record('u1', 'inv', { amount: 10, method: 'CASH' })).rejects.toThrow(
      'changed while saving',
    );
  });
});

describe('PaymentsService.recordOnline', () => {
  it('is idempotent for a reference it has already stored', async () => {
    const { service, prisma, tx } = build();
    prisma.payment.findUnique.mockResolvedValue({
      id: 'p9',
      invoiceId: 'inv',
      amount: 5,
      method: 'PAYSTACK',
      reference: 'ref',
      note: null,
      paidAt: new Date(),
      invoice: { number: 'INV-0001', clientName: 'Kora Labs', currency: 'NGN' },
    });
    const result = await service.recordOnline('inv', 5, 'ref');
    expect(result.id).toBe('p9');
    expect(tx.payment.create).not.toHaveBeenCalled();
  });

  it('records money that already moved even above the balance', async () => {
    const { service, tx } = build();
    await service.recordOnline('inv', 150_000, 'ref2');
    expect(tx.invoice.updateMany.mock.calls[0]?.[0].data).toMatchObject({
      status: 'PAID',
      amountPaid: 150_000,
    });
  });
});
