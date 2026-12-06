import { InvoicesService } from './invoices.module';
import type { PrismaService } from '../prisma/prisma.module';

const row = {
  id: 'inv_1',
  number: 'INV-ABCDE',
  clientName: 'Kora Labs',
  currency: 'NGN',
  amount: 250_000_00,
  status: 'SENT' as const,
  issuedAt: new Date('2026-12-01T00:00:00Z'),
  dueAt: new Date('2026-12-15T00:00:00Z'),
  createdAt: new Date('2026-12-01T00:00:00Z'),
  updatedAt: new Date('2026-12-01T00:00:00Z'),
};

function build(overrides: Record<string, jest.Mock> = {}) {
  const invoice = {
    findMany: jest.fn().mockResolvedValue([row]),
    count: jest.fn().mockResolvedValue(1),
    create: jest.fn().mockResolvedValue(row),
    deleteMany: jest.fn().mockResolvedValue({ count: 3 }),
    ...overrides,
  };
  return { service: new InvoicesService({ invoice } as unknown as PrismaService), invoice };
}

describe('InvoicesService', () => {
  it('lists invoices with pagination info', async () => {
    const { service, invoice } = build();
    const result = await service.list(2, 5);
    expect(invoice.findMany).toHaveBeenCalledWith(
      expect.objectContaining({ skip: 5, take: 5, orderBy: { createdAt: 'desc' } }),
    );
    expect(result).toMatchObject({ total: 1, page: 2, pageSize: 5 });
    expect(result.items[0]?.issuedAt).toBe('2026-12-01T00:00:00.000Z');
  });

  it('creates a sample invoice', async () => {
    const { service, invoice } = build();
    const created = await service.createSample();
    const data = invoice.create.mock.calls[0]?.[0].data;
    expect(data.number).toMatch(/^INV-/);
    expect(data.amount).toBeGreaterThan(0);
    expect(created.id).toBe('inv_1');
  });

  it('clears samples and reports the count', async () => {
    const { service } = build();
    await expect(service.clearSamples()).resolves.toEqual({ deleted: 3 });
  });
});
