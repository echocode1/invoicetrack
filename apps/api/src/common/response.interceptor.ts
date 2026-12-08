import {
  Injectable,
  StreamableFile,
  type CallHandler,
  type ExecutionContext,
  type NestInterceptor,
} from '@nestjs/common';
import type { ApiResponse } from '@invoicetrack/types';
import { map, type Observable } from 'rxjs';

@Injectable()
export class ResponseInterceptor<T> implements NestInterceptor<T, ApiResponse<T>> {
  intercept(_context: ExecutionContext, next: CallHandler<T>): Observable<ApiResponse<T>> {
    // Files go out as they are, only JSON is wrapped
    return next
      .handle()
      .pipe(
        map((data) =>
          data instanceof StreamableFile ? (data as never) : { success: true as const, data },
        ),
      );
  }
}
