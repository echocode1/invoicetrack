import { ConflictException, UnauthorizedException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import * as bcrypt from 'bcryptjs';
import type { PrismaService } from '../prisma/prisma.module';
import { AuthService } from './auth.service';

const jwt = new JwtService({ secret: 'test-secret-long-enough' });
const record = {
  id: 'u1',
  email: 'a@b.com',
  name: 'Ada',
  passwordHash: bcrypt.hashSync('password123', 4),
};

function service(user: Partial<Record<'create' | 'findUnique', jest.Mock>>) {
  return new AuthService({ user } as unknown as PrismaService, jwt);
}

describe('AuthService', () => {
  it('hashes passwords and omits the hash from responses', async () => {
    const create = jest.fn().mockResolvedValue(record);
    const result = await service({ create }).signUp({ email: 'a@b.com', password: 'password123' });
    expect(create.mock.calls[0][0].data.passwordHash).not.toBe('password123');
    expect(result.user).toEqual({ id: 'u1', email: 'a@b.com', name: 'Ada' });
    expect(jwt.verify(result.token).sub).toBe('u1');
  });

  it('reports a duplicate email as a conflict', async () => {
    const create = jest.fn().mockRejectedValue({ code: 'P2002' });
    await expect(
      service({ create }).signUp({ email: 'a@b.com', password: 'password123' }),
    ).rejects.toBeInstanceOf(ConflictException);
  });

  it('accepts the right password and rejects the wrong one', async () => {
    const auth = service({ findUnique: jest.fn().mockResolvedValue(record) });
    await expect(auth.login({ email: 'a@b.com', password: 'password123' })).resolves.toHaveProperty(
      'token',
    );
    await expect(auth.login({ email: 'a@b.com', password: 'wrong-pass' })).rejects.toBeInstanceOf(
      UnauthorizedException,
    );
  });

  it('rejects an unknown email', async () => {
    const auth = service({ findUnique: jest.fn().mockResolvedValue(null) });
    await expect(auth.login({ email: 'x@b.com', password: 'password123' })).rejects.toBeInstanceOf(
      UnauthorizedException,
    );
  });
});
