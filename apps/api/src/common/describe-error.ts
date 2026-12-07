import { HttpException, HttpStatus } from '@nestjs/common';

export interface ErrorDescription {
  statusCode: number;
  code: string;
  message: string;
  details?: unknown;
}

const UNREACHABLE = ['P1000', 'P1001', 'P1002', 'P1017', 'ECONNREFUSED', 'ETIMEDOUT', 'ENOTFOUND'];
const OUTDATED = ['P2021', 'P2022'];

// Turns anything thrown into a status, a stable code and a message that is safe to show
export function describeError(exception: unknown): ErrorDescription {
  if (exception instanceof HttpException) {
    const statusCode = exception.getStatus();
    const code = HttpStatus[statusCode] ?? 'HTTP_ERROR';
    if (statusCode === HttpStatus.TOO_MANY_REQUESTS) {
      return { statusCode, code, message: 'Too many attempts. Wait a minute, then try again.' };
    }
    const body = exception.getResponse();
    if (typeof body === 'string') return { statusCode, code, message: body };
    const { message } = body as { message?: string | string[] };
    return Array.isArray(message)
      ? { statusCode, code: 'VALIDATION_FAILED', message: 'Validation failed', details: message }
      : { statusCode, code, message: message ?? exception.message };
  }

  const dbCode = String((exception as { code?: unknown } | null)?.code ?? '');
  if (UNREACHABLE.includes(dbCode)) {
    return {
      statusCode: HttpStatus.SERVICE_UNAVAILABLE,
      code: 'DATABASE_UNREACHABLE',
      message: 'The server cannot reach its database right now. Try again shortly.',
    };
  }
  if (OUTDATED.includes(dbCode)) {
    return {
      statusCode: HttpStatus.INTERNAL_SERVER_ERROR,
      code: 'DATABASE_SCHEMA_OUTDATED',
      message: 'The database is missing a recent update (a migration has not been applied).',
    };
  }
  return {
    statusCode: HttpStatus.INTERNAL_SERVER_ERROR,
    code: 'INTERNAL_ERROR',
    message: 'Internal server error',
  };
}
