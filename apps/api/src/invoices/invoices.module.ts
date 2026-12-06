import { Controller, Delete, Get, Injectable, Module, Post, Query } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { Type } from 'class-transformer';
import { IsInt, IsOptional, Max, Min } from 'class-validator';
import type { Invoice as InvoiceRow } from '@prisma/client';
import type { Invoice, InvoiceStatus, PaginatedResult } from '@invoicetrack/types';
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

const CLIENTS = ['Adaeze Studio', 'Northwind Ltd', 'Kora Labs', 'Brightpath', 'Tallis & Co'];
const STATUSES: InvoiceStatus[] = ['DRAFT', 'SENT', 'PARTIALLY_PAID', 'PAID', 'OVERDUE'];
const DAY = 86_400_000;

function pick<T>(items: readonly T[]): T {
  return items[Math.floor(Math.random() * items.length)] as T;
}

function toInvoice(row: InvoiceRow): Invoice {
  return {
    id: row.id,
    number: row.number,
    clientName: row.clientName,
    currency: row.currency,
    amount: row.amount,
    status: row.status,
    issuedAt: row.issuedAt.toISOString(),
    dueAt: row.dueAt.toISOString(),
    createdAt: row.createdAt.toISOString(),
  };
}

@Injectable()
export class InvoicesService {
  constructor(private readonly prisma: PrismaService) {}

  async list(page: number, pageSize: number): Promise<PaginatedResult<Invoice>> {
    const [rows, total] = await Promise.all([
      this.prisma.invoice.findMany({
        orderBy: { createdAt: 'desc' },
        skip: (page - 1) * pageSize,
        take: pageSize,
      }),
      this.prisma.invoice.count(),
    ]);
    return { items: rows.map(toInvoice), total, page, pageSize };
  }

  async createSample(): Promise<Invoice> {
    const now = Date.now();
    const status = pick(STATUSES);
    const dueOffset = status === 'OVERDUE' ? -7 : 14;
    const row = await this.prisma.invoice.create({
      data: {
        number: `INV-${now.toString(36).slice(-5).toUpperCase()}`,
        clientName: pick(CLIENTS),
        amount: (50 + Math.floor(Math.random() * 450)) * 10_000,
        status,
        issuedAt: new Date(now - 3 * DAY),
        dueAt: new Date(now + dueOffset * DAY),
      },
    });
    return toInvoice(row);
  }

  async clearSamples(): Promise<{ deleted: number }> {
    const { count } = await this.prisma.invoice.deleteMany();
    return { deleted: count };
  }
}

@ApiTags('invoices')
@Controller('invoices')
export class InvoicesController {
  constructor(private readonly invoices: InvoicesService) {}

  @Get()
  list(@Query() query: ListInvoicesQuery) {
    return this.invoices.list(query.page, query.pageSize);
  }

  @Throttle({ default: { limit: 20, ttl: 60_000 } })
  @Post('sample')
  createSample() {
    return this.invoices.createSample();
  }

  @Throttle({ default: { limit: 10, ttl: 60_000 } })
  @Delete('samples')
  clearSamples() {
    return this.invoices.clearSamples();
  }
}

@Module({ controllers: [InvoicesController], providers: [InvoicesService] })
export class InvoicesModule {}
