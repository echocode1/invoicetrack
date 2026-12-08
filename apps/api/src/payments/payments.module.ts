import {
  BadRequestException,
  Body,
  ConflictException,
  Controller,
  Delete,
  Get,
  Injectable,
  Module,
  NotFoundException,
  Param,
  Post,
  Query,
  StreamableFile,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsIn, IsInt, IsOptional, Max, Min } from 'class-validator';
import type { Invoice as InvoiceRow, Payment as PaymentRow } from '@prisma/client';
import type { PaginatedResult, Payment, PaymentMethod, PaymentSummary } from '@invoicetrack/types';
import { statusAfterPayment } from '@invoicetrack/utils';
import { CurrentUser, JwtAuthGuard, type RequestUser } from '../auth/jwt-auth.guard';
import { isoDay, money, toCsv } from '../common/csv';
import { RecordPaymentDto } from '../invoices/invoices.dto';
import { pdfMoney } from '../pdf/pdf.module';
import { PrismaService } from '../prisma/prisma.module';

const METHODS: PaymentMethod[] = ['PAYSTACK', 'TRANSFER', 'CASH', 'OTHER'];

export class ListPaymentsQuery {
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) page = 1;
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(50) pageSize = 15;
  @IsOptional() @IsIn(METHODS) method?: PaymentMethod;
}

interface NewPayment {
  amount: number;
  method: PaymentMethod;
  reference?: string;
  note?: string;
  paidAt?: Date;
}

type PaymentWithInvoice = PaymentRow & {
  invoice: Pick<InvoiceRow, 'number' | 'clientName' | 'currency'>;
};

export function toPayment(row: PaymentWithInvoice): Payment {
  return {
    id: row.id,
    invoiceId: row.invoiceId,
    invoiceNumber: row.invoice.number,
    clientName: row.invoice.clientName,
    currency: row.invoice.currency,
    amount: row.amount,
    method: row.method,
    reference: row.reference,
    note: row.note,
    paidAt: row.paidAt.toISOString(),
  };
}

const invoiceSelect = { select: { number: true, clientName: true, currency: true } } as const;

@Injectable()
export class PaymentsService {
  constructor(private readonly prisma: PrismaService) {}

  async list(userId: string, query: ListPaymentsQuery): Promise<PaginatedResult<Payment>> {
    const where = { userId, ...(query.method ? { method: query.method } : {}) };
    const [rows, total] = await Promise.all([
      this.prisma.payment.findMany({
        where,
        orderBy: [{ paidAt: 'desc' }, { createdAt: 'desc' }],
        skip: (query.page - 1) * query.pageSize,
        take: query.pageSize,
        include: { invoice: invoiceSelect },
      }),
      this.prisma.payment.count({ where }),
    ]);
    return { items: rows.map(toPayment), total, page: query.page, pageSize: query.pageSize };
  }

  async exportCsv(userId: string, method?: PaymentMethod): Promise<string> {
    const rows = await this.prisma.payment.findMany({
      where: { userId, ...(method ? { method } : {}) },
      orderBy: [{ paidAt: 'desc' }, { createdAt: 'desc' }],
      include: { invoice: invoiceSelect },
    });
    return toCsv([
      ['Date', 'Invoice', 'Client', 'Method', 'Amount', 'Currency', 'Reference', 'Note'],
      ...rows.map((row) => [
        isoDay(row.paidAt),
        row.invoice.number,
        row.invoice.clientName,
        row.method,
        money(row.amount),
        row.invoice.currency,
        row.reference,
        row.note,
      ]),
    ]);
  }

  async summary(userId: string): Promise<PaymentSummary> {
    const now = new Date();
    const monthStart = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1));
    const rows = await this.prisma.payment.findMany({
      where: { userId },
      select: { amount: true, method: true, paidAt: true },
    });
    const byMethod = Object.fromEntries(METHODS.map((m) => [m, 0])) as Record<
      PaymentMethod,
      number
    >;
    let thisMonth = 0;
    let allTime = 0;
    for (const row of rows) {
      allTime += row.amount;
      byMethod[row.method] += row.amount;
      if (row.paidAt >= monthStart) thisMonth += row.amount;
    }
    return { thisMonth, allTime, count: rows.length, byMethod };
  }

  async record(userId: string, invoiceId: string, dto: RecordPaymentDto): Promise<Payment> {
    const invoice = await this.prisma.invoice.findFirst({ where: { id: invoiceId, userId } });
    if (!invoice) throw new NotFoundException('Invoice not found');
    if (invoice.status === 'VOID') throw new ConflictException('This invoice is void.');
    const balance = invoice.amount - invoice.amountPaid;
    if (balance <= 0) throw new ConflictException('This invoice is already paid in full.');
    if (dto.amount > balance) {
      throw new BadRequestException(
        `The most you can record is ${pdfMoney(balance, invoice.currency)}, the balance left.`,
      );
    }
    return this.apply(invoice, {
      amount: dto.amount,
      method: dto.method,
      note: dto.note,
      paidAt: dto.paidAt ? new Date(dto.paidAt) : undefined,
    });
  }

  // Money that already moved through Paystack is recorded even if it overshoots the balance
  async recordOnline(invoiceId: string, amount: number, reference: string): Promise<Payment> {
    const known = await this.prisma.payment.findUnique({
      where: { reference },
      include: { invoice: invoiceSelect },
    });
    if (known) return toPayment(known);

    const invoice = await this.prisma.invoice.findUnique({ where: { id: invoiceId } });
    if (!invoice) throw new NotFoundException('Invoice not found');
    try {
      return await this.apply(invoice, { amount, method: 'PAYSTACK', reference });
    } catch (error) {
      if ((error as { code?: string }).code === 'P2002') {
        const again = await this.prisma.payment.findUniqueOrThrow({
          where: { reference },
          include: { invoice: invoiceSelect },
        });
        return toPayment(again);
      }
      throw error;
    }
  }

  async remove(userId: string, id: string): Promise<{ deleted: true }> {
    const payment = await this.prisma.payment.findFirst({
      where: { id, userId },
      include: { invoice: true },
    });
    if (!payment) throw new NotFoundException('Payment not found');
    if (payment.method === 'PAYSTACK') {
      throw new ConflictException(
        'Paystack payments cannot be removed here. Refund them in Paystack.',
      );
    }
    const { invoice } = payment;
    if (invoice.status === 'VOID') throw new ConflictException('This invoice is void.');

    const paid = Math.max(0, invoice.amountPaid - payment.amount);
    const status = statusAfterPayment(
      invoice.status,
      invoice.amount,
      paid,
      invoice.sentAt !== null,
    );
    await this.prisma.$transaction([
      this.prisma.payment.delete({ where: { id } }),
      this.prisma.invoice.update({
        where: { id: invoice.id },
        data: { amountPaid: paid, status, paidAt: status === 'PAID' ? invoice.paidAt : null },
      }),
    ]);
    return { deleted: true };
  }

  private apply(invoice: InvoiceRow, payment: NewPayment): Promise<Payment> {
    const paid = invoice.amountPaid + payment.amount;
    const status = statusAfterPayment(
      invoice.status,
      invoice.amount,
      paid,
      invoice.sentAt !== null || invoice.status !== 'DRAFT',
    );
    const paidAt = payment.paidAt ?? new Date();

    return this.prisma.$transaction(async (tx) => {
      // Matches on the balance we read, so two payments at once cannot both pass the check
      const claimed = await tx.invoice.updateMany({
        where: { id: invoice.id, amountPaid: invoice.amountPaid },
        data: { amountPaid: paid, status, paidAt: status === 'PAID' ? paidAt : null },
      });
      if (claimed.count !== 1) {
        throw new ConflictException('This invoice changed while saving. Try again.');
      }
      const row = await tx.payment.create({
        data: {
          userId: invoice.userId,
          invoiceId: invoice.id,
          amount: payment.amount,
          method: payment.method,
          reference: payment.reference ?? null,
          note: payment.note || null,
          paidAt,
        },
        include: { invoice: invoiceSelect },
      });
      return toPayment(row);
    });
  }
}

@ApiTags('payments')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller()
export class PaymentsController {
  constructor(private readonly payments: PaymentsService) {}

  @Get('payments')
  list(@CurrentUser() user: RequestUser, @Query() query: ListPaymentsQuery) {
    return this.payments.list(user.id, query);
  }

  @Get('payments/export/csv')
  async exportCsv(@CurrentUser() user: RequestUser, @Query() query: ListPaymentsQuery) {
    const csv = await this.payments.exportCsv(user.id, query.method);
    return new StreamableFile(Buffer.from(csv), {
      type: 'text/csv; charset=utf-8',
      disposition: 'attachment; filename="payments.csv"',
    });
  }

  @Get('payments/summary')
  summary(@CurrentUser() user: RequestUser) {
    return this.payments.summary(user.id);
  }

  @Post('invoices/:id/payments')
  record(@CurrentUser() user: RequestUser, @Param('id') id: string, @Body() dto: RecordPaymentDto) {
    return this.payments.record(user.id, id, dto);
  }

  @Delete('payments/:id')
  remove(@CurrentUser() user: RequestUser, @Param('id') id: string) {
    return this.payments.remove(user.id, id);
  }
}

@Module({
  controllers: [PaymentsController],
  providers: [PaymentsService],
  exports: [PaymentsService],
})
export class PaymentsModule {}
