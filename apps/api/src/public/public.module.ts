import {
  BadRequestException,
  Body,
  ConflictException,
  Controller,
  Get,
  Header,
  Injectable,
  Module,
  NotFoundException,
  Param,
  Post,
  StreamableFile,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { IsEmail, IsInt, IsOptional, IsString, MaxLength, Min } from 'class-validator';
import { randomBytes } from 'node:crypto';
import type { PayInit, PublicInvoice } from '@invoicetrack/types';
import { detailInclude, toInvoice, toItems, type InvoiceFull } from '../invoices/invoice.mapper';
import { InvoicesModule, InvoicesService } from '../invoices/invoices.module';
import { pdfMoney } from '../pdf/pdf.module';
import { PaymentsModule, PaymentsService } from '../payments/payments.module';
import { PaystackModule, PaystackService } from '../paystack/paystack.module';
import { PrismaService } from '../prisma/prisma.module';
import { SettingsModule, SettingsService } from '../settings/settings.module';

// Smallest online payment, unless the balance itself is smaller (kobo)
const MIN_ONLINE = 10_000;

export class PayDto {
  @IsEmail() @MaxLength(254) email!: string;
  @IsOptional() @IsInt() @Min(1) amount?: number;
}

export class VerifyDto {
  @IsString() @MaxLength(100) reference!: string;
}

@Injectable()
export class PublicService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly settings: SettingsService,
    private readonly invoices: InvoicesService,
    private readonly payments: PaymentsService,
    private readonly paystack: PaystackService,
    private readonly config: ConfigService,
  ) {}

  async view(token: string): Promise<PublicInvoice> {
    return this.toPublic(await this.byToken(token));
  }

  async pdf(token: string): Promise<{ file: Buffer; name: string }> {
    const row = await this.byToken(token);
    const document = await this.invoices.document(row);
    return { file: await this.invoices.renderDocument(document), name: `${row.number}.pdf` };
  }

  async pay(token: string, dto: PayDto): Promise<PayInit> {
    const row = await this.byToken(token);
    const view = await this.toPublic(row);
    if (!this.paystack.enabled)
      throw new ConflictException('Online payment is not available for this invoice.');
    if (!view.canPay) throw new ConflictException('This invoice cannot be paid online.');

    const amount = dto.amount ?? view.balance;
    if (amount > view.balance) {
      throw new BadRequestException(
        `The most you can pay is ${pdfMoney(view.balance, row.currency)}.`,
      );
    }
    if (amount < Math.min(MIN_ONLINE, view.balance)) {
      throw new BadRequestException(
        `The smallest payment is ${pdfMoney(MIN_ONLINE, row.currency)}.`,
      );
    }

    const base = (this.config.get<string>('APP_URL') || 'http://localhost:3000').replace(
      /\/+$/,
      '',
    );
    return this.paystack.initialize({
      email: dto.email,
      amount,
      currency: row.currency,
      reference: `it_${randomBytes(9).toString('hex')}`,
      callbackUrl: `${base}/pay/${token}`,
      invoiceId: row.id,
    });
  }

  async verify(token: string, reference: string): Promise<PublicInvoice> {
    const row = await this.byToken(token);
    const charge = await this.paystack.verify(reference);
    if (charge.metadata?.invoiceId !== row.id) {
      throw new BadRequestException('That payment belongs to a different invoice.');
    }
    if (charge.status !== 'success') {
      throw new BadRequestException('The payment was not completed.');
    }
    if (charge.currency !== row.currency) {
      throw new BadRequestException('The payment currency does not match this invoice.');
    }
    await this.payments.recordOnline(row.id, charge.amount, charge.reference);
    return this.toPublic(await this.byToken(token));
  }

  private async byToken(token: string): Promise<InvoiceFull> {
    const row = await this.prisma.invoice.findUnique({
      where: { publicToken: token },
      include: detailInclude,
    });
    // Drafts are private until they are sent
    if (!row || row.status === 'DRAFT')
      throw new NotFoundException('This invoice link is not valid.');
    return row;
  }

  private async toPublic(row: InvoiceFull): Promise<PublicInvoice> {
    const profile = await this.settings.getRow(row.userId);
    const { status } = toInvoice(row);
    const balance = Math.max(0, row.amount - row.amountPaid);
    return {
      number: row.number,
      status,
      currency: row.currency,
      clientName: row.clientName,
      issuedAt: row.issuedAt.toISOString(),
      dueAt: row.dueAt.toISOString(),
      items: toItems(row),
      subtotal: row.subtotal,
      discountAmount: row.discountAmount,
      taxBps: row.taxBps,
      taxAmount: row.taxAmount,
      amount: row.amount,
      amountPaid: row.amountPaid,
      balance,
      notes: row.notes,
      business: {
        name: profile.businessName,
        email: profile.email,
        phone: profile.phone,
        address: profile.address,
        logo: profile.logo,
        bankDetails: profile.bankDetails,
      },
      payments: row.payments.map((p) => ({
        amount: p.amount,
        method: p.method,
        paidAt: p.paidAt.toISOString(),
      })),
      canPay:
        this.paystack.enabled &&
        balance > 0 &&
        (status === 'SENT' || status === 'PARTIALLY_PAID' || status === 'OVERDUE'),
    };
  }
}

@ApiTags('public')
@Throttle({ default: { limit: 30, ttl: 60_000 } })
@Controller('public/invoices')
export class PublicController {
  constructor(private readonly publicInvoices: PublicService) {}

  @Get(':token')
  view(@Param('token') token: string) {
    return this.publicInvoices.view(token);
  }

  @Get(':token/pdf')
  @Header('Content-Type', 'application/pdf')
  async pdf(@Param('token') token: string) {
    const { file, name } = await this.publicInvoices.pdf(token);
    return new StreamableFile(file, {
      type: 'application/pdf',
      disposition: `attachment; filename="${name}"`,
    });
  }

  @Throttle({ default: { limit: 8, ttl: 60_000 } })
  @Post(':token/pay')
  pay(@Param('token') token: string, @Body() dto: PayDto) {
    return this.publicInvoices.pay(token, dto);
  }

  @Throttle({ default: { limit: 15, ttl: 60_000 } })
  @Post(':token/verify')
  verify(@Param('token') token: string, @Body() dto: VerifyDto) {
    return this.publicInvoices.verify(token, dto.reference);
  }
}

@Module({
  imports: [InvoicesModule, PaymentsModule, PaystackModule, SettingsModule],
  controllers: [PublicController],
  providers: [PublicService],
})
export class PublicModule {}
