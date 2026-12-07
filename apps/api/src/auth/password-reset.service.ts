import { BadRequestException, Injectable, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import * as bcrypt from 'bcryptjs';
import { createHash, randomBytes } from 'node:crypto';
import { MailService } from '../mail/mail.service';
import { passwordResetEmail } from '../mail/mail.templates';
import { PrismaService } from '../prisma/prisma.module';
import type { ResetPasswordDto } from './password-reset.dto';

export const INVALID_LINK_MESSAGE = 'This reset link is invalid or has expired. Request a new one.';
const hashToken = (token: string) => createHash('sha256').update(token).digest('hex');

@Injectable()
export class PasswordResetService {
  private readonly logger = new Logger(PasswordResetService.name);

  constructor(
    private readonly prisma: PrismaService,
    private readonly mail: MailService,
    private readonly config: ConfigService,
  ) {}

  async request(email: string): Promise<{ sent: true }> {
    const user = await this.prisma.user.findUnique({ where: { email } });
    if (!user) return { sent: true };

    const latest = await this.prisma.passwordResetToken.findFirst({
      where: { userId: user.id },
      orderBy: { createdAt: 'desc' },
    });
    if (latest && Date.now() - latest.createdAt.getTime() < 60_000) return { sent: true };

    const token = randomBytes(32).toString('base64url');
    const now = new Date();
    await this.prisma.$transaction([
      this.prisma.passwordResetToken.deleteMany({
        where: { OR: [{ userId: user.id }, { expiresAt: { lt: now } }] },
      }),
      this.prisma.passwordResetToken.create({
        data: {
          userId: user.id,
          tokenHash: hashToken(token),
          expiresAt: new Date(now.getTime() + 60 * 60_000),
        },
      }),
    ]);

    const appUrl = this.config.get<string>('APP_URL')?.trim();
    const origin = (this.config.get<string>('CORS_ORIGIN') ?? '').split(',')[0]?.trim();
    const base = (appUrl || origin || 'http://localhost:3000').replace(/\/+$/, '');
    const link = `${base}/reset-password?token=${token}`;

    // Response time and content never depend on the account existing or on SMTP latency
    void this.mail
      .send({ to: user.email, ...passwordResetEmail({ link, validForMinutes: 60 }) })
      .catch((error: unknown) =>
        this.logger.error(
          `Password reset email failed: ${error instanceof Error ? error.message : String(error)}`,
        ),
      );
    return { sent: true };
  }

  async reset(dto: ResetPasswordDto): Promise<{ reset: true }> {
    const record = await this.prisma.passwordResetToken.findUnique({
      where: { tokenHash: hashToken(dto.token) },
    });
    if (!record || record.expiresAt.getTime() <= Date.now()) {
      throw new BadRequestException(INVALID_LINK_MESSAGE);
    }

    const passwordHash = await bcrypt.hash(dto.password, 10);
    await this.prisma.$transaction(async (tx) => {
      const claimed = await tx.passwordResetToken.deleteMany({
        where: { id: record.id, expiresAt: { gt: new Date() } },
      });
      if (claimed.count !== 1) throw new BadRequestException(INVALID_LINK_MESSAGE);
      await tx.user.update({ where: { id: record.userId }, data: { passwordHash } });
      await tx.passwordResetToken.deleteMany({ where: { userId: record.userId } });
    });
    return { reset: true };
  }
}
