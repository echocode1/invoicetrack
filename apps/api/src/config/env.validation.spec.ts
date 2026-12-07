import { validateEnv } from './env.validation';

const base = {
  DATABASE_URL: 'postgresql://u:p@localhost:5432/db',
  JWT_SECRET: 'a-secret-that-is-long-enough',
};

describe('validateEnv', () => {
  it('applies defaults', () => {
    const env = validateEnv(base);
    expect(env.PORT).toBe(4000);
    expect(env.CORS_ORIGIN).toBe('http://localhost:3000');
    expect(env.JWT_EXPIRES_IN).toBe('7d');
    expect(env.SMTP_PORT).toBe(587);
    expect(env.SMTP_SECURE).toBe(false);
  });

  it('requires DATABASE_URL and JWT_SECRET', () => {
    expect(() => validateEnv({ JWT_SECRET: base.JWT_SECRET })).toThrow('DATABASE_URL');
    expect(() => validateEnv({ DATABASE_URL: base.DATABASE_URL })).toThrow('JWT_SECRET');
  });

  it('rejects a bad port', () => {
    expect(() => validateEnv({ ...base, PORT: 'abc' })).toThrow('PORT');
  });

  it('rejects a short JWT secret', () => {
    expect(() => validateEnv({ ...base, JWT_SECRET: 'short' })).toThrow('JWT_SECRET');
  });

  it('reads the mail settings', () => {
    const env = validateEnv({
      ...base,
      SMTP_HOST: 'smtp-relay.brevo.com',
      SMTP_PORT: '2525',
      SMTP_SECURE: 'true',
      MAIL_FROM: 'InvoiceTrack <hello@example.com>',
    });
    expect(env).toMatchObject({ SMTP_PORT: 2525, SMTP_SECURE: true });
    expect(env.SMTP_HOST).toBe('smtp-relay.brevo.com');
  });
});
