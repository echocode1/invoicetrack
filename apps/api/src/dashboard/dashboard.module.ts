import { Controller, Get, Injectable, Module, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import type { Invoice as InvoiceRow } from '@prisma/client';
import { INVOICE_STATUSES, type DashboardSummary, type InvoiceStatus } from '@invoicetrack/types';
import { CurrentUser, JwtAuthGuard, type RequestUser } from '../auth/jwt-auth.guard';
import { toInvoice } from '../invoices/invoices.module';
import { PrismaService } from '../prisma/prisma.module';

const OPEN: InvoiceStatus[] = ['SENT', 'PARTIALLY_PAID', 'OVERDUE'];
const MONTHS = 6;

const monthKey = (date: Date) =>
  `${date.getUTCFullYear()}-${String(date.getUTCMonth() + 1).padStart(2, '0')}`;

// A sent invoice past its due date counts as overdue even before its status says so
function isOverdue(row: InvoiceRow, now: Date): boolean {
  return (
    row.status === 'OVERDUE' ||
    ((row.status === 'SENT' || row.status === 'PARTIALLY_PAID') && row.dueAt < now)
  );
}

export function buildSummary(rows: InvoiceRow[], now = new Date()): DashboardSummary {
  const byStatus = Object.fromEntries(INVOICE_STATUSES.map((s) => [s, 0])) as Record<
    InvoiceStatus,
    number
  >;
  const labels = new Intl.DateTimeFormat('en', { month: 'short', timeZone: 'UTC' });
  const monthly = Array.from({ length: MONTHS }, (_, i) => {
    const date = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() - (MONTHS - 1 - i), 1));
    return { month: monthKey(date), label: labels.format(date), amount: 0 };
  });

  let outstanding = 0;
  let overdue = 0;
  let overdueCount = 0;
  let paidThisMonth = 0;

  for (const row of rows) {
    byStatus[row.status] += 1;
    const balance = row.amount - row.amountPaid;
    if (OPEN.includes(row.status)) outstanding += balance;
    if (isOverdue(row, now)) {
      overdue += balance;
      overdueCount += 1;
    }
    if (row.status === 'PAID' && row.paidAt) {
      const key = monthKey(row.paidAt);
      if (key === monthKey(now)) paidThisMonth += row.amount;
      const bucket = monthly.find((m) => m.month === key);
      if (bucket) bucket.amount += row.amount;
    }
  }

  const recent = [...rows]
    .sort(
      (a, b) =>
        b.issuedAt.getTime() - a.issuedAt.getTime() ||
        b.createdAt.getTime() - a.createdAt.getTime(),
    )
    .slice(0, 5)
    .map(toInvoice);

  return {
    currency: 'NGN',
    outstanding,
    overdue,
    overdueCount,
    paidThisMonth,
    invoiceCount: rows.length,
    byStatus,
    monthly,
    topClients: [],
    recent,
  };
}

@Injectable()
export class DashboardService {
  constructor(private readonly prisma: PrismaService) {}

  async summary(userId: string): Promise<DashboardSummary> {
    const rows = await this.prisma.invoice.findMany({ where: { userId } });
    return buildSummary(rows);
  }
}

@ApiTags('dashboard')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('dashboard')
export class DashboardController {
  constructor(private readonly dashboard: DashboardService) {}

  @Get('summary')
  summary(@CurrentUser() user: RequestUser) {
    return this.dashboard.summary(user.id);
  }
}

@Module({ controllers: [DashboardController], providers: [DashboardService] })
export class DashboardModule {}
