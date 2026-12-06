import { BadRequestException, NotFoundException, type ArgumentsHost } from '@nestjs/common';
import { HttpExceptionFilter } from './http-exception.filter';

function run(error: unknown) {
  const json = jest.fn();
  const status = jest.fn().mockReturnValue({ json });
  const host = {
    switchToHttp: () => ({ getResponse: () => ({ status }) }),
  } as unknown as ArgumentsHost;
  new HttpExceptionFilter().catch(error, host);
  return { status, json };
}

describe('HttpExceptionFilter', () => {
  it('maps http exceptions', () => {
    const { status, json } = run(new NotFoundException('Invoice not found'));
    expect(status).toHaveBeenCalledWith(404);
    expect(json).toHaveBeenCalledWith(
      expect.objectContaining({ success: false, statusCode: 404, message: 'Invoice not found' }),
    );
  });

  it('collapses validation arrays into details', () => {
    const { json } = run(new BadRequestException(['page must be a number']));
    expect(json).toHaveBeenCalledWith(
      expect.objectContaining({ message: 'Validation failed', details: ['page must be a number'] }),
    );
  });

  it('hides unknown errors behind a 500', () => {
    const { status, json } = run(new Error('boom'));
    expect(status).toHaveBeenCalledWith(500);
    expect(json).toHaveBeenCalledWith(
      expect.objectContaining({ message: 'Internal server error' }),
    );
  });
});
