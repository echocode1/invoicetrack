import {
  BadRequestException,
  Body,
  ConflictException,
  Controller,
  Delete,
  Get,
  Header,
  Injectable,
  Module,
  NotFoundException,
  Param,
  Post,
  Put,
  Query,
  StreamableFile,
  UseGuards,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { Prisma } from '@prisma/client';
import type {
  Invoice,
  InvoiceDetail,
  InvoiceStatus,
  PaginatedResult,
  SendResult,
} from '@invoicetrack/types';
import { MAX_INVOICE_AMOUNT, calculateTotals, formatInvoiceNumber } from '@invoicetrack/utils';
import { randomBytes } from 'node:crypto';
import { CurrentUser, JwtAuthGuard, type RequestUser } from '../auth/jwt-auth.guard';
import { isoDay, money, toCsv } from '../common/csv';
import { MailModule } from '../mail/mail.module';
import { MailService } from '../mail/mail.service';
import { invoiceEmail, reminderEmail } from '../mail/mail.templates';
import { PdfModule, PdfService, pdfMoney, type PdfInvoice } from '../pdf/pdf.module';
import { PrismaService } from '../prisma/prisma.module';
import { SettingsModule, SettingsService } from '../settings/settings.module';
import { InvoiceDto, ListInvoicesQuery } from './invoices.dto';
import {
  detailInclude,
  toInvoice,
  toInvoiceDetail,
  toItems,
  type InvoiceFull,
} from './invoice.mapper';
import { SAMPLE_SET } from './invoices.samples';

const DAY = 86_400_000;
const OPEN: InvoiceStatus[] = ['SENT', 'PARTIALLY_PAID', 'OVERDUE'];

// A status filter has to agree with what the list shows, so overdue is worked out from the date
export function statusFilter(status: InvoiceStatus, now: Date): Prisma.InvoiceWhereInput {
  if (status === 'OVERDUE') {
    return {
      OR: [
        { status: 'OVERDUE' },
        { status: { in: ['SENT', 'PARTIALLY_PAID'] }, dueAt: { lt: now } },
      ],
    };
  }
  if (status === 'SENT' || status === 'PARTIALLY_PAID') return { status, dueAt: { gte: now } };
  return { status };
}

const newToken = () => randomBytes(18).toString('base64url');

@Injectable()
export class InvoicesService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly settings: SettingsService,
    private readonly pdf: PdfService,
    private readonly mail: MailService,
    private readonly config: ConfigService,
  ) {}

  async list(userId: string, query: ListInvoicesQuery): Promise<PaginatedResult<Invoice>> {
    const now = new Date();
    const where = this.where(userId, query, now);
    const [rows, total] = await Promise.all([
      this.prisma.invoice.findMany({
        where,
        orderBy: [{ issuedAt: 'desc' }, { createdAt: 'desc' }],
        skip: (query.page - 1) * query.pageSize,
        take: query.pageSize,
      }),
      this.prisma.invoice.count({ where }),
    ]);
    return {
      items: rows.map((row) => toInvoice(row, now)),
      total,
      page: query.page,
      pageSize: query.pageSize,
    };
  }

  // Same filters as the list, every matching row
  async exportCsv(userId: string, query: ListInvoicesQuery): Promise<string> {
    const now = new Date();
    const rows = await this.prisma.invoice.findMany({
      where: this.where(userId, query, now),
      orderBy: [{ issuedAt: 'desc' }, { createdAt: 'desc' }],
    });
    return toCsv([
      [
        'Number',
        'Client',
        'Status',
        'Issued',
        'Due',
        'Currency',
        'Subtotal',
        'Discount',
        'Tax',
        'Total',
        'Paid',
        'Balance',
        'Sent',
        'Paid on',
      ],
      ...rows.map((row) => [
        row.number,
        row.clientName,
        toInvoice(row, now).status,
        isoDay(row.issuedAt),
        isoDay(row.dueAt),
        row.currency,
        money(row.subtotal),
        money(row.discountAmount),
        money(row.taxAmount),
        money(row.amount),
        money(row.amountPaid),
        money(Math.max(0, row.amount - row.amountPaid)),
        isoDay(row.sentAt),
        isoDay(row.paidAt),
      ]),
    ]);
  }

  private where(userId: string, query: ListInvoicesQuery, now: Date): Prisma.InvoiceWhereInput {
    const and: Prisma.InvoiceWhereInput[] = [{ userId }];
    if (query.status) and.push(statusFilter(query.status, now));
    if (query.clientId) and.push({ clientId: query.clientId });
    if (query.search) {
      and.push({
        OR: [
          { number: { contains: query.search, mode: 'insensitive' } },
          { clientName: { contains: query.search, mode: 'insensitive' } },
        ],
      });
    }
    return { AND: and };
  }

  async get(userId: string, id: string): Promise<InvoiceDetail> {
    return toInvoiceDetail(await this.require(userId, id));
  }

  async create(userId: string, dto: InvoiceDto): Promise<InvoiceDetail> {
    const client = await this.requireClient(userId, dto.clientId);
    const profile = await this.settings.getRow(userId);
    const totals = this.totals(dto);
    this.checkDates(dto);

    const id = await this.prisma.$transaction(async (tx) => {
      // The counter moves in the same transaction, so two invoices never share a number
      const counter = await tx.businessProfile.update({
        where: { userId },
        data: { nextNumber: { increment: 1 } },
      });
      const number = formatInvoiceNumber(counter.invoicePrefix, counter.nextNumber - 1);
      const row = await tx.invoice.create({
        data: {
          userId,
          clientId: client.id,
          clientName: client.name,
          number,
          currency: dto.currency ?? profile.currency,
          issuedAt: new Date(dto.issuedAt),
          dueAt: new Date(dto.dueAt),
          discountType: dto.discountType,
          discountValue: dto.discountValue,
          taxBps: dto.taxBps,
          subtotal: totals.subtotal,
          discountAmount: totals.discountAmount,
          taxAmount: totals.taxAmount,
          amount: totals.total,
          notes: dto.notes || null,
          publicToken: newToken(),
          items: { create: this.itemRows(dto) },
        },
        select: { id: true },
      });
      return row.id;
    });
    return this.get(userId, id);
  }

  async update(userId: string, id: string, dto: InvoiceDto): Promise<InvoiceDetail> {
    const current = await this.require(userId, id);
    if (current.status !== 'DRAFT') {
      throw new ConflictException(
        'Only drafts can be edited. Void this invoice and create a new one.',
      );
    }
    const client = await this.requireClient(userId, dto.clientId);
    const totals = this.totals(dto);
    this.checkDates(dto);

    await this.prisma.$transaction([
      this.prisma.invoiceItem.deleteMany({ where: { invoiceId: id } }),
      this.prisma.invoice.update({
        where: { id },
        data: {
          clientId: client.id,
          clientName: client.name,
          currency: dto.currency ?? current.currency,
          issuedAt: new Date(dto.issuedAt),
          dueAt: new Date(dto.dueAt),
          discountType: dto.discountType,
          discountValue: dto.discountValue,
          taxBps: dto.taxBps,
          subtotal: totals.subtotal,
          discountAmount: totals.discountAmount,
          taxAmount: totals.taxAmount,
          amount: totals.total,
          notes: dto.notes || null,
          items: { create: this.itemRows(dto) },
        },
      }),
    ]);
    return this.get(userId, id);
  }

  async remove(userId: string, id: string): Promise<{ deleted: true }> {
    const row = await this.require(userId, id);
    if (row.status !== 'DRAFT' || row.payments.length > 0) {
      throw new ConflictException('Only drafts can be deleted. Void a sent invoice instead.');
    }
    await this.prisma.invoice.delete({ where: { id } });
    return { deleted: true };
  }

  async void(userId: string, id: string): Promise<InvoiceDetail> {
    const row = await this.require(userId, id);
    if (row.status === 'VOID') return toInvoiceDetail(row);
    if (row.amountPaid > 0) {
      throw new ConflictException('This invoice has payments. Remove them before voiding it.');
    }
    await this.prisma.invoice.update({ where: { id }, data: { status: 'VOID' } });
    return this.get(userId, id);
  }

  // For invoices shared by link or message instead of email
  async markSent(userId: string, id: string): Promise<InvoiceDetail> {
    const row = await this.require(userId, id);
    this.assertOpen(row);
    await this.markAsSent(row);
    return this.get(userId, id);
  }

  async send(userId: string, id: string): Promise<SendResult> {
    const row = await this.require(userId, id);
    this.assertOpen(row);
    const to = row.client?.email;
    if (!to) throw new BadRequestException('Add an email address to this client first.');
    if (row.amount <= 0) throw new BadRequestException('An invoice with no amount cannot be sent.');

    const profile = await this.settings.getRow(userId);
    const business = profile.businessName || 'Your freelancer';
    const mail = invoiceEmail({
      business,
      number: row.number,
      clientName: row.clientName,
      total: pdfMoney(row.amount, row.currency),
      balance: pdfMoney(Math.max(0, row.amount - row.amountPaid), row.currency),
      dueDate: row.dueAt.toLocaleDateString('en-GB', {
        day: 'numeric',
        month: 'short',
        year: 'numeric',
      }),
      link: this.publicLink(row.publicToken),
      note: row.notes,
    });
    const delivered = await this.mail.send({
      to,
      ...mail,
      attachments: [
        {
          filename: `${row.number}.pdf`,
          content: await this.pdf.render(await this.document(row)),
          contentType: 'application/pdf',
        },
      ],
    });
    await this.markAsSent(row);
    return { invoice: await this.get(userId, id), delivered };
  }

  async remind(userId: string, id: string): Promise<SendResult> {
    const row = await this.require(userId, id);
    const delivered = await this.sendReminder(row);
    return { invoice: await this.get(userId, id), delivered };
  }

  // Shared with the scheduled reminder run
  async sendReminder(row: InvoiceFull): Promise<boolean> {
    if (!OPEN.includes(row.status) || row.amountPaid >= row.amount) {
      throw new ConflictException('Only invoices that are sent and unpaid can be reminded.');
    }
    const to = row.client?.email;
    if (!to) throw new BadRequestException('Add an email address to this client first.');

    const profile = await this.settings.getRow(row.userId);
    const daysLate = Math.floor((Date.now() - row.dueAt.getTime()) / DAY);
    const mail = reminderEmail({
      business: profile.businessName || 'Your freelancer',
      number: row.number,
      clientName: row.clientName,
      total: pdfMoney(row.amount, row.currency),
      balance: pdfMoney(row.amount - row.amountPaid, row.currency),
      dueDate: row.dueAt.toLocaleDateString('en-GB', {
        day: 'numeric',
        month: 'short',
        year: 'numeric',
      }),
      link: this.publicLink(row.publicToken),
      daysLate,
    });
    const delivered = await this.mail.send({ to, ...mail });
    await this.prisma.invoice.update({
      where: { id: row.id },
      data: { lastReminderAt: new Date(), reminderCount: { increment: 1 } },
    });
    return delivered;
  }

  renderDocument(document: PdfInvoice): Promise<Buffer> {
    return this.pdf.render(document);
  }

  async renderPdf(userId: string, id: string): Promise<{ file: Buffer; name: string }> {
    const row = await this.require(userId, id);
    return { file: await this.pdf.render(await this.document(row)), name: `${row.number}.pdf` };
  }

  // Builds the printable view for the owner or, with a token, for the client
  async document(row: InvoiceFull): Promise<PdfInvoice> {
    const profile = await this.settings.getRow(row.userId);
    const client = row.clientId
      ? await this.prisma.client.findUnique({ where: { id: row.clientId } })
      : null;
    return {
      number: row.number,
      status: toInvoice(row).status,
      currency: row.currency,
      issuedAt: row.issuedAt,
      dueAt: row.dueAt,
      client: {
        name: row.clientName,
        email: client?.email ?? null,
        address: client?.address ?? null,
      },
      items: toItems(row),
      subtotal: row.subtotal,
      discountAmount: row.discountAmount,
      taxBps: row.taxBps,
      taxAmount: row.taxAmount,
      amount: row.amount,
      amountPaid: row.amountPaid,
      notes: row.notes,
      business: {
        name: profile.businessName,
        email: profile.email,
        phone: profile.phone,
        address: profile.address,
        logo: profile.logo,
        bankDetails: profile.bankDetails,
      },
    };
  }

  async duplicate(userId: string, id: string): Promise<InvoiceDetail> {
    const row = await this.require(userId, id);
    if (!row.clientId) throw new BadRequestException('This invoice has no client to copy.');
    const profile = await this.settings.getRow(userId);
    const issued = new Date();
    return this.create(userId, {
      clientId: row.clientId,
      issuedAt: issued.toISOString(),
      dueAt: new Date(issued.getTime() + profile.defaultDueDays * DAY).toISOString(),
      currency: row.currency,
      items: row.items.map((i) => ({
        description: i.description,
        quantity: i.quantity,
        unitPrice: i.unitPrice,
      })),
      discountType: row.discountType,
      discountValue: row.discountValue,
      taxBps: row.taxBps,
      notes: row.notes ?? undefined,
    });
  }

  async createSampleSet(userId: string): Promise<{ created: number }> {
    const now = Date.now();
    const profile = await this.settings.getRow(userId);

    await this.prisma.$transaction(async (tx) => {
      const names = [...new Set(SAMPLE_SET.map((spec) => spec.client))];
      const clients = new Map<string, string>();
      for (const name of names) {
        const created = await tx.client.create({
          data: {
            userId,
            name,
            email: `accounts@${name.toLowerCase().replace(/[^a-z0-9]+/g, '')}.example`,
            isSample: true,
          },
        });
        clients.set(name, created.id);
      }

      const counter = await tx.businessProfile.update({
        where: { userId },
        data: { nextNumber: { increment: SAMPLE_SET.length } },
      });
      const first = counter.nextNumber - SAMPLE_SET.length;

      for (const [index, spec] of SAMPLE_SET.entries()) {
        const totals = calculateTotals(spec.items, 'PERCENT', 0, spec.taxBps);
        const issuedAt = new Date(now - spec.issuedDaysAgo * DAY);
        const paid =
          spec.status === 'PAID' ? totals.total : Math.round(totals.total * (spec.paidShare ?? 0));
        const stored: InvoiceStatus = spec.status === 'OVERDUE' ? 'SENT' : spec.status;
        await tx.invoice.create({
          data: {
            userId,
            clientId: clients.get(spec.client) ?? null,
            clientName: spec.client,
            number: formatInvoiceNumber(counter.invoicePrefix, first + index),
            currency: profile.currency,
            subtotal: totals.subtotal,
            taxBps: spec.taxBps,
            taxAmount: totals.taxAmount,
            amount: totals.total,
            amountPaid: paid,
            status: stored,
            publicToken: newToken(),
            isSample: true,
            issuedAt,
            dueAt: new Date(issuedAt.getTime() + (spec.termDays ?? 14) * DAY),
            sentAt: stored === 'DRAFT' ? null : issuedAt,
            paidAt: spec.status === 'PAID' ? new Date(now - (spec.paidDaysAgo ?? 0) * DAY) : null,
            items: {
              create: spec.items.map((item, position) => ({ ...item, position })),
            },
            payments:
              paid > 0
                ? {
                    create: {
                      userId,
                      amount: paid,
                      method: spec.method ?? 'TRANSFER',
                      paidAt: new Date(now - (spec.paidDaysAgo ?? 1) * DAY),
                    },
                  }
                : undefined,
          },
        });
      }
    });
    return { created: SAMPLE_SET.length };
  }

  async clearSamples(userId: string): Promise<{ deleted: number }> {
    const { count } = await this.prisma.invoice.deleteMany({ where: { userId, isSample: true } });
    await this.prisma.client.deleteMany({ where: { userId, isSample: true } });
    return { deleted: count };
  }

  private async require(userId: string, id: string): Promise<InvoiceFull> {
    const row = await this.prisma.invoice.findFirst({
      where: { id, userId },
      include: detailInclude,
    });
    if (!row) throw new NotFoundException('Invoice not found');
    return row;
  }

  private async requireClient(userId: string, id: string) {
    const client = await this.prisma.client.findFirst({ where: { id, userId } });
    if (!client) throw new BadRequestException('Choose a client for this invoice');
    return client;
  }

  private assertOpen(row: InvoiceFull) {
    if (row.status === 'VOID') throw new ConflictException('This invoice is void.');
    if (row.status === 'PAID') throw new ConflictException('This invoice is already paid.');
  }

  private async markAsSent(row: InvoiceFull) {
    await this.prisma.invoice.update({
      where: { id: row.id },
      data: {
        sentAt: row.sentAt ?? new Date(),
        status: row.status === 'DRAFT' ? 'SENT' : row.status,
      },
    });
  }

  private totals(dto: InvoiceDto) {
    const totals = calculateTotals(dto.items, dto.discountType, dto.discountValue, dto.taxBps);
    if (dto.discountType === 'PERCENT' && dto.discountValue > 10_000) {
      throw new BadRequestException('A discount cannot be more than 100%');
    }
    if (dto.discountType === 'FIXED' && dto.discountValue > totals.subtotal) {
      throw new BadRequestException('The discount is larger than the invoice');
    }
    if (totals.total > MAX_INVOICE_AMOUNT) {
      throw new BadRequestException('An invoice can be at most 20,000,000 in total');
    }
    return totals;
  }

  private checkDates(dto: InvoiceDto) {
    if (new Date(dto.dueAt).getTime() < new Date(dto.issuedAt).getTime() - DAY) {
      throw new BadRequestException('The due date cannot be before the issue date');
    }
  }

  private itemRows(dto: InvoiceDto) {
    return dto.items.map((item, position) => ({
      description: item.description,
      quantity: item.quantity,
      unitPrice: item.unitPrice,
      position,
    }));
  }

  private publicLink(token: string): string {
    const base = (this.config.get<string>('APP_URL') || 'http://localhost:3000').replace(
      /\/+$/,
      '',
    );
    return `${base}/pay/${token}`;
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
    return this.invoices.list(user.id, query);
  }

  @Get('export/csv')
  async exportCsv(@CurrentUser() user: RequestUser, @Query() query: ListInvoicesQuery) {
    const csv = await this.invoices.exportCsv(user.id, query);
    return new StreamableFile(Buffer.from(csv), {
      type: 'text/csv; charset=utf-8',
      disposition: 'attachment; filename="invoices.csv"',
    });
  }

  @Get(':id')
  get(@CurrentUser() user: RequestUser, @Param('id') id: string) {
    return this.invoices.get(user.id, id);
  }

  @Post()
  create(@CurrentUser() user: RequestUser, @Body() dto: InvoiceDto) {
    return this.invoices.create(user.id, dto);
  }

  @Put(':id')
  update(@CurrentUser() user: RequestUser, @Param('id') id: string, @Body() dto: InvoiceDto) {
    return this.invoices.update(user.id, id, dto);
  }

  @Delete(':id')
  remove(@CurrentUser() user: RequestUser, @Param('id') id: string) {
    return this.invoices.remove(user.id, id);
  }

  @Post(':id/void')
  void(@CurrentUser() user: RequestUser, @Param('id') id: string) {
    return this.invoices.void(user.id, id);
  }

  @Post(':id/mark-sent')
  markSent(@CurrentUser() user: RequestUser, @Param('id') id: string) {
    return this.invoices.markSent(user.id, id);
  }

  @Throttle({ default: { limit: 20, ttl: 60_000 } })
  @Post(':id/send')
  send(@CurrentUser() user: RequestUser, @Param('id') id: string) {
    return this.invoices.send(user.id, id);
  }

  @Throttle({ default: { limit: 20, ttl: 60_000 } })
  @Post(':id/remind')
  remind(@CurrentUser() user: RequestUser, @Param('id') id: string) {
    return this.invoices.remind(user.id, id);
  }

  @Post(':id/duplicate')
  duplicate(@CurrentUser() user: RequestUser, @Param('id') id: string) {
    return this.invoices.duplicate(user.id, id);
  }

  @Get(':id/pdf')
  @Header('Content-Type', 'application/pdf')
  async pdf(@CurrentUser() user: RequestUser, @Param('id') id: string) {
    const { file, name } = await this.invoices.renderPdf(user.id, id);
    return new StreamableFile(file, {
      type: 'application/pdf',
      disposition: `attachment; filename="${name}"`,
    });
  }

  @Throttle({ default: { limit: 10, ttl: 60_000 } })
  @Post('samples')
  createSampleSet(@CurrentUser() user: RequestUser) {
    return this.invoices.createSampleSet(user.id);
  }

  @Throttle({ default: { limit: 10, ttl: 60_000 } })
  @Delete('samples/all')
  clearSamples(@CurrentUser() user: RequestUser) {
    return this.invoices.clearSamples(user.id);
  }
}

@Module({
  imports: [SettingsModule, PdfModule, MailModule],
  controllers: [InvoicesController],
  providers: [InvoicesService],
  exports: [InvoicesService],
})
export class InvoicesModule {}
