export interface Env {
  PORT: number;
  CORS_ORIGIN: string;
  DATABASE_URL: string;
  DIRECT_URL?: string;
  JWT_SECRET?: string;
  JWT_EXPIRES_IN: string;
}

export function validateEnv(raw: Record<string, unknown>): Env {
  const port = Number(raw.PORT ?? 4000);
  if (!Number.isInteger(port) || port <= 0) {
    throw new Error('PORT must be a positive integer');
  }
  if (!raw.DATABASE_URL) {
    throw new Error('DATABASE_URL is required');
  }
  if (raw.JWT_SECRET && String(raw.JWT_SECRET).length < 16) {
    throw new Error('JWT_SECRET must be at least 16 characters');
  }
  return {
    PORT: port,
    CORS_ORIGIN: String(raw.CORS_ORIGIN ?? 'http://localhost:3000'),
    DATABASE_URL: String(raw.DATABASE_URL),
    DIRECT_URL: raw.DIRECT_URL ? String(raw.DIRECT_URL) : undefined,
    JWT_SECRET: raw.JWT_SECRET ? String(raw.JWT_SECRET) : undefined,
    JWT_EXPIRES_IN: String(raw.JWT_EXPIRES_IN ?? '7d'),
  };
}
