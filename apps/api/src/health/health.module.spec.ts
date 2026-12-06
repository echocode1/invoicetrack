import { ServiceUnavailableException } from '@nestjs/common';
import { HealthService } from './health.module';
import type { PrismaService } from '../prisma/prisma.module';

function build(query: jest.Mock) {
  return new HealthService({ $queryRaw: query } as unknown as PrismaService);
}

describe('HealthService', () => {
  it('returns the demo service message', () => {
    const result = build(jest.fn()).check();
    expect(result.message).toBe('This is my service');
    expect(result.status).toBe('ok');
  });

  it('reports a connected database', async () => {
    const result = await build(jest.fn().mockResolvedValue([{ '?column?': 1 }])).checkDb();
    expect(result.database).toBe('connected');
    expect(result.latencyMs).toBeGreaterThanOrEqual(0);
  });

  it('answers 503 when the database is down', async () => {
    const service = build(jest.fn().mockRejectedValue(new Error('down')));
    await expect(service.checkDb()).rejects.toBeInstanceOf(ServiceUnavailableException);
  });
});
