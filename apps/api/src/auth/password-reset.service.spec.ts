import { BadRequestException } from '@nestjs/common';
import { createHash } from 'node:crypto';
import type { ConfigService } from '@nestjs/config';
import type { MailService } from '../mail/mail.service';
import type { PrismaService } from '../prisma/prisma.module';
import { PasswordResetService } from './password-reset.service';

function setup({
  userValue = null,
  latest = null,
  record = null,
  claimed = 1,
}: { userValue?: unknown; latest?: unknown; record?: unknown; claimed?: number } = {}) {
  const tokens = {
    findFirst: jest.fn().mockResolvedValue(latest),
    findUnique: jest.fn().mockResolvedValue(record),
    deleteMany: jest.fn().mockResolvedValue({ count: claimed }),
    create: jest.fn().mockResolvedValue({}),
  };
  const user = { findUnique: jest.fn().mockResolvedValue(userValue), update: jest.fn() };
  const db = { user, passwordResetToken: tokens };
  const prisma = {
    ...db,
    $transaction: jest.fn(async (work: unknown) =>
      typeof work === 'function'
        ? (work as (tx: unknown) => Promise<unknown>)(db)
        : Promise.all(work as Promise<unknown>[]),
    ),
  };
  const send = jest.fn().mockResolvedValue(undefined);
  const config = {
    get: (key: string) => (key === 'CORS_ORIGIN' ? 'https://app.test/' : undefined),
  };
  return {
    service: new PasswordResetService(
      prisma as unknown as PrismaService,
      { send } as unknown as MailService,
      config as unknown as ConfigService,
    ),
    send,
    tokens,
    user,
  };
}
const account = { id: 'u1', email: 'a@b.com' };
const token = 'x'.repeat(43);

describe('PasswordResetService', () => {
  it('answers the same and sends nothing for an unknown email', async () => {
    const { service, send } = setup();
    await expect(service.request('no@b.com')).resolves.toEqual({ sent: true });
    expect(send).not.toHaveBeenCalled();
  });
  it('emails a link and stores only the hash of its token', async () => {
    const { service, send, tokens } = setup({ userValue: account });
    await service.request(account.email);
    const sent = /https:\/\/app\.test\/reset-password\?token=([\w-]+)/.exec(
      send.mock.calls[0][0].text,
    );
    expect(sent).not.toBeNull();
    expect(tokens.create.mock.calls[0][0].data.tokenHash).toBe(
      createHash('sha256').update(String(sent?.[1])).digest('hex'),
    );
  });
  it('does not send twice within a minute', async () => {
    const { service, send } = setup({ userValue: account, latest: { createdAt: new Date() } });
    await service.request(account.email);
    expect(send).not.toHaveBeenCalled();
  });
  it('rejects an expired link', async () => {
    const { service, user } = setup({ record: { id: 't', userId: 'u1', expiresAt: new Date(0) } });
    await expect(service.reset({ token, password: 'password123' })).rejects.toBeInstanceOf(
      BadRequestException,
    );
    expect(user.update).not.toHaveBeenCalled();
  });
  it('rejects a link that was already claimed', async () => {
    const { service, user } = setup({
      record: { id: 't', userId: 'u1', expiresAt: new Date(Date.now() + 60_000) },
      claimed: 0,
    });
    await expect(service.reset({ token, password: 'password123' })).rejects.toBeInstanceOf(
      BadRequestException,
    );
    expect(user.update).not.toHaveBeenCalled();
  });
});
