import {
  Controller,
  Delete,
  Get,
  Injectable,
  Module,
  Post,
  Query,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { Type } from 'class-transformer';
import { IsInt, IsOptional, Max, Min } from 'class-validator';
import { randomBytes } from 'node:crypto';
import type { Invoice as InvoiceRow } from '@prisma/client';
import type { Invoice, InvoiceStatus, PaginatedResult } from '@invoicetrack/types';
import { CurrentUser, JwtAuthGuard, type RequestUser } from '../auth/jwt-auth.guard';
import { PrismaService } from '../prisma/prisma.module';

export class ListInvoicesQuery {
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  page = 1;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(50)
  pageSize = 10;
}

const DAY = 86_400_000;
const CLIENTS = ['Adaeze Studio', 'Northwind Ltd', 'Kora Labs', 'Brightpath', 'Tallis & Co'];
const STATUSES: InvoiceStatus[] = ['DRAFT', 'SENT', 'PARTIALLY_PAID', 'PAID', 'OVERDUE'];

interface SampleSpec {
  client: string;
  naira: number;
  status: InvoiceStatus;
  issuedDaysAgo: number;
  termDays?: number;
  paidDaysAgo?: number;
  paidNaira?: number;
}

const SAMPLE_SET: SampleSpec[] = [
  { client: 'Kora Labs', naira: 725_000, status: 'PAID', issuedDaysAgo: 160, paidDaysAgo: 150 },
  { client: 'Brightpath', naira: 310_000, status: 'PAID', issuedDaysAgo: 130, paidDaysAgo: 120 },
  { client: 'Tallis & Co', naira: 450_000, status: 'PAID', issuedDaysAgo: 100, paidDaysAgo: 92 },
  { client: 'Northwind Ltd', naira: 280_000, status: 'PAID', issuedDaysAgo: 72, paidDaysAgo: 64 },
  { client: 'Adaeze Studio', naira: 520_000, status: 'PAID', issuedDaysAgo: 42, paidDaysAgo: 34 },
  { client: 'Kora Labs', naira: 610_000, status: 'PAID', issuedDaysAgo: 9, paidDaysAgo: 3 },
  {
    client: 'Adaeze Studio',
    naira: 462_250,
    status: 'PARTIALLY_PAID',
    issuedDaysAgo: 8,
    paidNaira: 250_000,
  },
  { client: 'Northwind Ltd', naira: 180_000, status: 'OVERDUE', issuedDaysAgo: 30 },
  { client: 'Kora Labs', naira: 220_000, status: 'SENT', issuedDaysAgo: 20 },
  { client: 'Brightpath', naira: 95_000, status: 'SENT', issuedDaysAgo: 3 },
  { client: 'Tallis & Co', naira: 340_000, status: 'DRAFT', issuedDaysAgo: 0 },
];

function pick<T>(items: readonly T[]): T {
  return items[Math.floor(Math.random() * items.length)] as T;
}

function sampleNumber(seed: number): string {
  return `INV-${seed.toString(36).slice(-5).toUpperCase()}`;
}

export function toInvoice(row: InvoiceRow): Invoice {
  return {
    id: row.id,
    number: row.number,
    clientId: null,
    clientName: row.clientName,
    currency: row.currency,
    amount: row.amount,
    amountPaid: row.amountPaid,
    status: row.status,
    issuedAt: row.issuedAt.toISOString(),
    dueAt: row.dueAt.toISOString(),
    paidAt: row.paidAt?.toISOString() ?? null,
    createdAt: row.createdAt.toISOString(),
  };
}

@Injectable()
export class InvoicesService {
  constructor(private readonly prisma: PrismaService) {}

  async list(userId: string, page: number, pageSize: number): Promise<PaginatedResult<Invoice>> {
    const where = { userId };
    const [rows, total] = await Promise.all([
      this.prisma.invoice.findMany({
        where,
        orderBy: [{ issuedAt: 'desc' }, { createdAt: 'desc' }],
        skip: (page - 1) * pageSize,
        take: pageSize,
      }),
      this.prisma.invoice.count({ where }),
    ]);
    return { items: rows.map(toInvoice), total, page, pageSize };
  }

  async createSample(userId: string): Promise<Invoice> {
    const now = Date.now();
    const status = pick(STATUSES);
    const amount = (50 + Math.floor(Math.random() * 450)) * 10_000;
    const paid = status === 'PAID';
    const row = await this.prisma.invoice.create({
      data: {
        userId,
        number: sampleNumber(now),
        publicToken: randomBytes(18).toString('base64url'),
        clientName: pick(CLIENTS),
        amount,
        amountPaid: paid ? amount : status === 'PARTIALLY_PAID' ? Math.round(amount / 2) : 0,
        status,
        issuedAt: new Date(now - 3 * DAY),
        dueAt: new Date(now + (status === 'OVERDUE' ? -7 : 14) * DAY),
        paidAt: paid ? new Date(now - DAY) : null,
      },
    });
    return toInvoice(row);
  }

  async createSampleSet(userId: string): Promise<{ created: number }> {
    const now = Date.now();
    const { count } = await this.prisma.invoice.createMany({
      skipDuplicates: true,
      data: SAMPLE_SET.map((spec, index) => {
        const issuedAt = new Date(now - spec.issuedDaysAgo * DAY);
        const amount = spec.naira * 100;
        const paid = spec.status === 'PAID';
        return {
          userId,
          number: sampleNumber(now + index * 997),
          publicToken: randomBytes(18).toString('base64url'),
          clientName: spec.client,
          amount,
          amountPaid: paid ? amount : (spec.paidNaira ?? 0) * 100,
          status: spec.status,
          issuedAt,
          dueAt: new Date(issuedAt.getTime() + (spec.termDays ?? 14) * DAY),
          paidAt: paid ? new Date(now - (spec.paidDaysAgo ?? 0) * DAY) : null,
        };
      }),
    });
    return { created: count };
  }

  async clearSamples(userId: string): Promise<{ deleted: number }> {
    const { count } = await this.prisma.invoice.deleteMany({ where: { userId } });
    return { deleted: count };
  }
}

@ApiTags('invoices')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('invoices')
export class InvoicesController {
  constructor(private readonly invoices: InvoicesService) {}

  @Get()
  list(@CurrentUser() user: RequestUser, @Query() query: ListInvoicesQuery) {
    return this.invoices.list(user.id, query.page, query.pageSize);
  }

  @Throttle({ default: { limit: 20, ttl: 60_000 } })
  @Post('sample')
  createSample(@CurrentUser() user: RequestUser) {
    return this.invoices.createSample(user.id);
  }

  @Throttle({ default: { limit: 10, ttl: 60_000 } })
  @Post('samples')
  createSampleSet(@CurrentUser() user: RequestUser) {
    return this.invoices.createSampleSet(user.id);
  }

  @Throttle({ default: { limit: 10, ttl: 60_000 } })
  @Delete('samples')
  clearSamples(@CurrentUser() user: RequestUser) {
    return this.invoices.clearSamples(user.id);
  }
}

@Module({
  controllers: [InvoicesController],
  providers: [InvoicesService],
  exports: [InvoicesService],
})
export class InvoicesModule {}
