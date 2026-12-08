export interface Env {
  PORT: number;
  CORS_ORIGIN: string;
  DATABASE_URL: string;
  DIRECT_URL?: string;
  JWT_SECRET: string;
  JWT_EXPIRES_IN: string;
  APP_URL?: string;
  MAIL_FROM?: string;
  SMTP_HOST?: string;
  SMTP_PORT: number;
  SMTP_SECURE: boolean;
  SMTP_USER?: string;
  SMTP_PASS?: string;
  PAYSTACK_SECRET_KEY?: string;
  PAYSTACK_BASE_URL?: string;
  CRON_SECRET?: string;
}

function optional(raw: Record<string, unknown>, key: string): string | undefined {
  const value = raw[key];
  return typeof value === 'string' && value.trim() ? value.trim() : undefined;
}

function required(raw: Record<string, unknown>, key: string): string {
  const value = raw[key];
  if (typeof value !== 'string' || value.trim() === '') {
    throw new Error(
      `${key} is required. Copy apps/api/.env.example to apps/api/.env and fill it in.`,
    );
  }
  return value;
}

export function validateEnv(raw: Record<string, unknown>): Env {
  const port = Number(raw.PORT ?? 4000);
  if (!Number.isInteger(port) || port <= 0) {
    throw new Error('PORT must be a positive integer');
  }
  const jwtSecret = required(raw, 'JWT_SECRET');
  if (jwtSecret.length < 16) {
    throw new Error('JWT_SECRET must be at least 16 characters');
  }
  const smtpPort = Number(raw.SMTP_PORT || 587);
  if (!Number.isInteger(smtpPort) || smtpPort <= 0) {
    throw new Error('SMTP_PORT must be a positive integer');
  }

  return {
    PORT: port,
    CORS_ORIGIN: String(raw.CORS_ORIGIN ?? 'http://localhost:3000'),
    DATABASE_URL: required(raw, 'DATABASE_URL'),
    DIRECT_URL: optional(raw, 'DIRECT_URL'),
    JWT_SECRET: jwtSecret,
    JWT_EXPIRES_IN: String(raw.JWT_EXPIRES_IN ?? '7d'),
    APP_URL: optional(raw, 'APP_URL'),
    MAIL_FROM: optional(raw, 'MAIL_FROM'),
    SMTP_HOST: optional(raw, 'SMTP_HOST'),
    SMTP_PORT: smtpPort,
    SMTP_SECURE: String(raw.SMTP_SECURE ?? '').toLowerCase() === 'true',
    SMTP_USER: optional(raw, 'SMTP_USER'),
    SMTP_PASS: optional(raw, 'SMTP_PASS'),
    PAYSTACK_SECRET_KEY: optional(raw, 'PAYSTACK_SECRET_KEY'),
    PAYSTACK_BASE_URL: optional(raw, 'PAYSTACK_BASE_URL'),
    CRON_SECRET: optional(raw, 'CRON_SECRET'),
  };
}
