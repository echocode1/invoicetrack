import type { ConfigService } from '@nestjs/config';
import { createHmac } from 'node:crypto';
import { PaystackService } from './paystack.module';

const secret = 'sk_test_secret';
const service = (values: Record<string, string | undefined>) =>
  new PaystackService({ get: (key: string) => values[key] } as unknown as ConfigService);

describe('PaystackService', () => {
  const body = Buffer.from('{"event":"charge.success"}');
  const good = createHmac('sha512', secret).update(body).digest('hex');

  it('accepts a correctly signed body', () => {
    expect(service({ PAYSTACK_SECRET_KEY: secret }).isValidSignature(body, good)).toBe(true);
  });

  it('rejects a wrong or missing signature', () => {
    const paystack = service({ PAYSTACK_SECRET_KEY: secret });
    expect(paystack.isValidSignature(body, 'abc')).toBe(false);
    expect(paystack.isValidSignature(body, undefined)).toBe(false);
    expect(paystack.isValidSignature(Buffer.from('tampered'), good)).toBe(false);
  });

  it('rejects everything without a secret key', () => {
    const paystack = service({});
    expect(paystack.enabled).toBe(false);
    expect(paystack.isValidSignature(body, good)).toBe(false);
  });
});
