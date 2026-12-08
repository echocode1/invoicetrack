import { Controller, Get, Injectable, Module, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import type { Invoice as InvoiceRow } from '@prisma/client';
import { INVOICE_STATUSES, type DashboardSummary, type InvoiceStatus } from '@invoicetrack/types';
import { displayStatus } from '@invoicetrack/utils';
import { CurrentUser, JwtAuthGuard, type RequestUser } from '../auth/jwt-auth.guard';
import { toInvoice } from '../invoices/invoice.mapper';
import { PrismaService } from '../prisma/prisma.module';

const OPEN: InvoiceStatus[] = ['SENT', 'PARTIALLY_PAID', 'OVERDUE'];
const MONTHS = 6;
const TOP_CLIENTS = 4;

export interface PaymentFact {
  amount: number;
  paidAt: Date;
  clientName: string;
}

const monthKey = (date: Date) =>
  `${date.getUTCFullYear()}-${String(date.getUTCMonth() + 1).padStart(2, '0')}`;

// Income comes from payments, so part payments count in the month the money arrived
export function buildSummary(
  rows: InvoiceRow[],
  payments: PaymentFact[],
  now = new Date(),
): DashboardSummary {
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

  for (const row of rows) {
    const status = displayStatus(row.status, row.dueAt, now);
    byStatus[status] += 1;
    if (!OPEN.includes(status)) continue;
    const balance = Math.max(0, row.amount - row.amountPaid);
    outstanding += balance;
    if (status === 'OVERDUE') {
      overdue += balance;
      overdueCount += 1;
    }
  }

  let paidThisMonth = 0;
  const perClient = new Map<string, number>();
  for (const payment of payments) {
    const key = monthKey(payment.paidAt);
    if (key === monthKey(now)) paidThisMonth += payment.amount;
    const bucket = monthly.find((m) => m.month === key);
    if (bucket) bucket.amount += payment.amount;
    perClient.set(payment.clientName, (perClient.get(payment.clientName) ?? 0) + payment.amount);
  }

  const topClients = [...perClient.entries()]
    .sort((a, b) => b[1] - a[1])
    .slice(0, TOP_CLIENTS)
    .map(([name, paid]) => ({ name, paid }));

  const recent = [...rows]
    .sort(
      (a, b) =>
        b.issuedAt.getTime() - a.issuedAt.getTime() ||
        b.createdAt.getTime() - a.createdAt.getTime(),
    )
    .slice(0, 5)
    .map((row) => toInvoice(row, now));

  return {
    currency: 'NGN',
    outstanding,
    overdue,
    overdueCount,
    paidThisMonth,
    invoiceCount: rows.length,
    byStatus,
    monthly,
    topClients,
    recent,
  };
}

@Injectable()
export class DashboardService {
  constructor(private readonly prisma: PrismaService) {}

  async summary(userId: string): Promise<DashboardSummary> {
    const [rows, payments] = await Promise.all([
      this.prisma.invoice.findMany({ where: { userId } }),
      this.prisma.payment.findMany({
        where: { userId },
        select: { amount: true, paidAt: true, invoice: { select: { clientName: true } } },
      }),
    ]);
    return buildSummary(
      rows,
      payments.map((p) => ({
        amount: p.amount,
        paidAt: p.paidAt,
        clientName: p.invoice.clientName,
      })),
    );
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
