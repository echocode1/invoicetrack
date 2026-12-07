import { Logger } from '@nestjs/common';
import { BadRequestException, NotFoundException, type ArgumentsHost } from '@nestjs/common';
import { HttpExceptionFilter } from './http-exception.filter';

function run(exception: unknown) {
  const json = jest.fn();
  const status = jest.fn().mockReturnValue({ json });
  const host = {
    switchToHttp: () => ({
      getResponse: () => ({ status }),
      getRequest: () => ({ method: 'GET', path: '/api/test' }),
    }),
  } as unknown as ArgumentsHost;
  new HttpExceptionFilter().catch(exception, host);
  return { status, payload: json.mock.calls[0]?.[0] as Record<string, unknown> };
}

describe('HttpExceptionFilter', () => {
  beforeAll(() => {
    jest.spyOn(Logger.prototype, 'warn').mockImplementation(() => undefined);
    jest.spyOn(Logger.prototype, 'error').mockImplementation(() => undefined);
  });

  it('maps an HttpException to the shared error shape', () => {
    const { status, payload } = run(new NotFoundException('Nothing here'));
    expect(status).toHaveBeenCalledWith(404);
    expect(payload).toMatchObject({ success: false, statusCode: 404, message: 'Nothing here' });
  });

  it('puts validation messages in details', () => {
    const { payload } = run(new BadRequestException(['email must be an email']));
    expect(payload).toMatchObject({ statusCode: 400, message: 'Validation failed' });
    expect(payload.details).toEqual(['email must be an email']);
  });

  it('hides unknown errors behind a 500', () => {
    const { status, payload } = run(new Error('secret internals'));
    expect(status).toHaveBeenCalledWith(500);
    expect(payload.message).toMatch(/^Internal server error \(ref \w{8}\)$/);
    expect(JSON.stringify(payload)).not.toContain('secret internals');
  });

  it('names a missing migration and an unreachable database', () => {
    expect(run({ code: 'P2022' }).payload.code).toBe('DATABASE_SCHEMA_OUTDATED');
    expect(run({ code: 'ECONNREFUSED' }).payload).toMatchObject({
      statusCode: 503,
      code: 'DATABASE_UNREACHABLE',
    });
  });
});
