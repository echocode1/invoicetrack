import {
  BadGatewayException,
  Controller,
  Headers,
  HttpCode,
  Injectable,
  Logger,
  Module,
  Post,
  Req,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { ApiTags } from '@nestjs/swagger';
import { SkipThrottle } from '@nestjs/throttler';
import type { Request } from 'express';
import { createHmac, timingSafeEqual } from 'node:crypto';
import { PaymentsModule, PaymentsService } from '../payments/payments.module';

export interface PaystackCharge {
  status: string;
  reference: string;
  amount: number;
  currency: string;
  metadata?: { invoiceId?: string } | null;
}

interface PaystackEnvelope<T> {
  status: boolean;
  message: string;
  data: T;
}

@Injectable()
export class PaystackService {
  private readonly logger = new Logger(PaystackService.name);

  constructor(private readonly config: ConfigService) {}

  get enabled(): boolean {
    return Boolean(this.config.get<string>('PAYSTACK_SECRET_KEY'));
  }

  async initialize(input: {
    email: string;
    amount: number;
    currency: string;
    reference: string;
    callbackUrl: string;
    invoiceId: string;
  }): Promise<{ authorizationUrl: string; reference: string }> {
    const data = await this.call<{ authorization_url: string; reference: string }>(
      'POST',
      '/transaction/initialize',
      {
        email: input.email,
        amount: input.amount,
        currency: input.currency,
        reference: input.reference,
        callback_url: input.callbackUrl,
        metadata: { invoiceId: input.invoiceId },
      },
    );
    return { authorizationUrl: data.authorization_url, reference: data.reference };
  }

  verify(reference: string): Promise<PaystackCharge> {
    return this.call<PaystackCharge>('GET', `/transaction/verify/${encodeURIComponent(reference)}`);
  }

  // Paystack signs the raw request body with the secret key
  isValidSignature(raw: Buffer | undefined, signature: string | undefined): boolean {
    const secret = this.config.get<string>('PAYSTACK_SECRET_KEY');
    if (!secret || !raw || !signature) return false;
    const expected = createHmac('sha512', secret).update(raw).digest('hex');
    const a = Buffer.from(expected);
    const b = Buffer.from(signature);
    return a.length === b.length && timingSafeEqual(a, b);
  }

  private async call<T>(method: 'GET' | 'POST', path: string, body?: unknown): Promise<T> {
    const secret = this.config.get<string>('PAYSTACK_SECRET_KEY');
    if (!secret) throw new ServiceUnavailableException('Online payments are not set up yet.');
    const base = this.config.get<string>('PAYSTACK_BASE_URL') || 'https://api.paystack.co';

    let response: Response;
    try {
      response = await fetch(`${base}${path}`, {
        method,
        headers: { Authorization: `Bearer ${secret}`, 'Content-Type': 'application/json' },
        body: body ? JSON.stringify(body) : undefined,
        signal: AbortSignal.timeout(15_000),
      });
    } catch (error) {
      this.logger.error(
        `Paystack ${path} unreachable: ${error instanceof Error ? error.message : error}`,
      );
      throw new BadGatewayException('Could not reach Paystack. Try again in a moment.');
    }
    const json = (await response.json().catch(() => null)) as PaystackEnvelope<T> | null;
    if (!response.ok || !json?.status) {
      this.logger.warn(
        `Paystack ${path} answered ${response.status}: ${json?.message ?? 'no body'}`,
      );
      throw new BadGatewayException(json?.message || 'Paystack did not accept the request.');
    }
    return json.data;
  }
}

@ApiTags('webhooks')
@SkipThrottle()
@Controller('webhooks')
export class PaystackWebhookController {
  private readonly logger = new Logger('PaystackWebhook');

  constructor(
    private readonly paystack: PaystackService,
    private readonly payments: PaymentsService,
  ) {}

  @HttpCode(200)
  @Post('paystack')
  async handle(
    @Req() req: Request & { rawBody?: Buffer },
    @Headers('x-paystack-signature') signature?: string,
  ) {
    if (!this.paystack.isValidSignature(req.rawBody, signature)) {
      this.logger.warn('Rejected a webhook with a bad signature');
      throw new UnauthorizedException('Invalid signature');
    }
    const event = req.body as { event?: string; data?: PaystackCharge };
    const charge = event.data;
    if (event.event === 'charge.success' && charge?.metadata?.invoiceId && charge.reference) {
      await this.payments.recordOnline(charge.metadata.invoiceId, charge.amount, charge.reference);
    }
    return { received: true };
  }
}

@Module({
  imports: [PaymentsModule],
  controllers: [PaystackWebhookController],
  providers: [PaystackService],
  exports: [PaystackService],
})
export class PaystackModule {}
