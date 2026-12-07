import { InvoicesService } from './invoices.module';
import type { PrismaService } from '../prisma/prisma.module';

const row = {
  id: 'inv_1',
  userId: 'u1',
  number: 'INV-ABCDE',
  clientName: 'Kora Labs',
  currency: 'NGN',
  amount: 250_000_00,
  amountPaid: 0,
  status: 'SENT' as const,
  issuedAt: new Date('2026-12-01T00:00:00Z'),
  dueAt: new Date('2026-12-15T00:00:00Z'),
  paidAt: null,
  createdAt: new Date('2026-12-01T00:00:00Z'),
  updatedAt: new Date('2026-12-01T00:00:00Z'),
};

function build() {
  const invoice = {
    findMany: jest.fn().mockResolvedValue([row]),
    count: jest.fn().mockResolvedValue(1),
    create: jest.fn().mockResolvedValue(row),
    createMany: jest.fn().mockResolvedValue({ count: 11 }),
    deleteMany: jest.fn().mockResolvedValue({ count: 3 }),
  };
  return { service: new InvoicesService({ invoice } as unknown as PrismaService), invoice };
}

describe('InvoicesService', () => {
  it('lists only the signed in user’s invoices', async () => {
    const { service, invoice } = build();
    const result = await service.list('u1', 2, 5);
    expect(invoice.findMany).toHaveBeenCalledWith(
      expect.objectContaining({ where: { userId: 'u1' }, skip: 5, take: 5 }),
    );
    expect(invoice.count).toHaveBeenCalledWith({ where: { userId: 'u1' } });
    expect(result).toMatchObject({ total: 1, page: 2, pageSize: 5 });
    expect(result.items[0]?.issuedAt).toBe('2026-12-01T00:00:00.000Z');
    expect(result.items[0]?.paidAt).toBeNull();
  });

  it('creates a sample invoice for the user', async () => {
    const { service, invoice } = build();
    const created = await service.createSample('u1');
    const data = invoice.create.mock.calls[0]?.[0].data;
    expect(data.userId).toBe('u1');
    expect(data.number).toMatch(/^INV-/);
    expect(created.id).toBe('inv_1');
  });

  it('creates the sample set with unique numbers', async () => {
    const { service, invoice } = build();
    await expect(service.createSampleSet('u1')).resolves.toEqual({ created: 11 });
    const rows = invoice.createMany.mock.calls[0]?.[0].data as { number: string; userId: string }[];
    expect(new Set(rows.map((r) => r.number)).size).toBe(rows.length);
    expect(rows.every((r) => r.userId === 'u1')).toBe(true);
  });

  it('clears only the user’s invoices', async () => {
    const { service, invoice } = build();
    await expect(service.clearSamples('u1')).resolves.toEqual({ deleted: 3 });
    expect(invoice.deleteMany).toHaveBeenCalledWith({ where: { userId: 'u1' } });
  });
});
