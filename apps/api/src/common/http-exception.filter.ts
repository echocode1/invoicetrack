import { Catch, Logger, type ArgumentsHost, type ExceptionFilter } from '@nestjs/common';
import type { ApiError } from '@invoicetrack/types';
import type { Request, Response } from 'express';
import { randomUUID } from 'node:crypto';
import { describeError } from './describe-error';

@Catch()
export class HttpExceptionFilter implements ExceptionFilter {
  private readonly logger = new Logger('ApiError');

  catch(exception: unknown, host: ArgumentsHost) {
    const http = host.switchToHttp();
    const req = http.getRequest<Request>();
    const { statusCode, code, message, details } = describeError(exception);
    const reference = statusCode >= 500 ? randomUUID().slice(0, 8) : undefined;
    // Path only, query strings and bodies can hold passwords or tokens
    const line = `${req.method} ${req.path} -> ${statusCode} ${code}`;

    if (reference) {
      const cause = exception instanceof Error ? exception.stack : String(exception);
      this.logger.error(`[ref ${reference}] ${line}`, cause);
    } else {
      const why = Array.isArray(details) ? details.join('; ') : message;
      this.logger.warn(`${line}: ${why}`);
    }

    const payload: ApiError = {
      success: false,
      statusCode,
      code,
      message: reference ? `${message} (ref ${reference})` : message,
      details,
    };
    http.getResponse<Response>().status(statusCode).json(payload);
  }
}
