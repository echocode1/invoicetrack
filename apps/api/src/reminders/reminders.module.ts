import {
  Controller,
  Headers,
  HttpCode,
  Injectable,
  Logger,
  Module,
  NotFoundException,
  Post,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { timingSafeEqual } from 'node:crypto';
import { detailInclude } from '../invoices/invoice.mapper';
import { InvoicesModule, InvoicesService } from '../invoices/invoices.module';
import { PrismaService } from '../prisma/prisma.module';

const DAY = 86_400_000;
const MAX_REMINDERS = 3;
const GAP_DAYS = 3;
const BATCH = 50;

export interface ReminderRun {
  checked: number;
  sent: number;
  failed: number;
}

@Injectable()
export class RemindersService {
  private readonly logger = new Logger(RemindersService.name);

  constructor(
    private readonly prisma: PrismaService,
    private readonly invoices: InvoicesService,
  ) {}

  // Late invoices whose client has an email, spaced out and capped so nobody is nagged
  async run(now = new Date()): Promise<ReminderRun> {
    const due = await this.prisma.invoice.findMany({
      where: {
        status: { in: ['SENT', 'PARTIALLY_PAID', 'OVERDUE'] },
        dueAt: { lt: now },
        reminderCount: { lt: MAX_REMINDERS },
        client: { is: { email: { not: null } } },
        OR: [
          { lastReminderAt: null },
          { lastReminderAt: { lt: new Date(now.getTime() - GAP_DAYS * DAY) } },
        ],
      },
      include: detailInclude,
      orderBy: { dueAt: 'asc' },
      take: BATCH,
    });

    let sent = 0;
    let failed = 0;
    for (const row of due) {
      try {
        await this.invoices.sendReminder(row);
        sent += 1;
      } catch (error) {
        failed += 1;
        this.logger.error(
          `Reminder for ${row.number} failed: ${error instanceof Error ? error.message : String(error)}`,
        );
      }
    }
    return { checked: due.length, sent, failed };
  }
}

@ApiTags('reminders')
@Controller('reminders')
export class RemindersController {
  constructor(
    private readonly reminders: RemindersService,
    private readonly config: ConfigService,
  ) {}

  @Throttle({ default: { limit: 5, ttl: 60_000 } })
  @HttpCode(200)
  @Post('run')
  run(@Headers('x-cron-secret') provided?: string) {
    const secret = this.config.get<string>('CRON_SECRET');
    // Without a secret the endpoint does not exist
    if (!secret) throw new NotFoundException();
    const a = Buffer.from(secret);
    const b = Buffer.from(provided ?? '');
    if (a.length !== b.length || !timingSafeEqual(a, b)) throw new UnauthorizedException();
    return this.reminders.run();
  }
}

@Module({
  imports: [InvoicesModule],
  controllers: [RemindersController],
  providers: [RemindersService],
})
export class RemindersModule {}
