import { lastValueFrom, of } from 'rxjs';
import { StreamableFile, type CallHandler, type ExecutionContext } from '@nestjs/common';
import { ResponseInterceptor } from './response.interceptor';

describe('ResponseInterceptor', () => {
  it('wraps data in the success envelope', async () => {
    const handler: CallHandler = { handle: () => of({ id: 1 }) };
    const result = await lastValueFrom(
      new ResponseInterceptor().intercept({} as ExecutionContext, handler),
    );
    expect(result).toEqual({ success: true, data: { id: 1 } });
  });

  it('leaves file downloads untouched', async () => {
    const file = new StreamableFile(Buffer.from('%PDF'));
    const handler: CallHandler = { handle: () => of(file) };
    const result = await lastValueFrom(
      new ResponseInterceptor().intercept({} as ExecutionContext, handler),
    );
    expect(result).toBe(file);
  });
});
