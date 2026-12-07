#!/usr/bin/env bash
# InvoiceTrack: authentication (sign up, log in, forgot and reset password with Brevo mail) and the dashboard home
set -euo pipefail

if [ ! -f package.json ] || [ ! -d apps/api ] || [ ! -d apps/web ]; then
  echo "Run this from the invoicetrack repo root." >&2
  exit 1
fi

w() {
  mkdir -p "$(dirname "$1")"
  cat > "$1"
  echo "write $1"
}

w 'README.md' <<'__IT_EOF__'
# InvoiceTrack

Invoicing and payment tracking for freelancers: clients, invoices, PDF export, payment status and Paystack checkout.

**Stack:** Next.js 15 (App Router) · NestJS 10 · MUI 6 · TanStack Query 5 · Axios · Prisma 6 + PostgreSQL (Neon) · strict TypeScript · Turborepo + pnpm

**Status:** landing page, authentication and the dashboard home are in. Invoices, clients, payments and settings are next.

## Build stages

1. Starter: health checks, theme, toast and shared UI (done)
2. Landing page (done)
3. Authentication and dashboard home (done)
4. Dashboard: invoices, clients, PDF, payments, Paystack, settings
5. Polish: tests, seed data, README screenshots

## Structure

```
apps/
  api/            NestJS API       one file per feature (controller, service, module)
  web/            Next.js app      features/ holds the pages, app/ only routes
packages/
  types/          Shared types and the API envelope      [compiled]
  utils/          Formatting helpers (money, dates)      [compiled]
  ui/             MUI theme and shared components        [TS source]
  api-client/     Axios, services, query keys, hooks     [TS source]
```

`types` and `utils` are compiled because the API imports them at runtime. `ui` and `api-client` are only used by the web app, so Next.js transpiles them from source.

## Run it locally

```bash
cp apps/api/.env.example apps/api/.env
cp apps/web/.env.example apps/web/.env.local
pnpm install
pnpm db:deploy
pnpm dev
```

Web on http://localhost:3000, API on http://localhost:4000/api, Swagger on http://localhost:4000/docs.

Point `DATABASE_URL` and `DIRECT_URL` at a Postgres. Use a separate Neon project or branch for development, or Docker:

```bash
docker run -d --name it-db -e POSTGRES_PASSWORD=postgres -p 5432:5432 postgres:16
```

Sign up, then press **Load sample data** on the dashboard to fill it with invoices. `/status` shows live checks for the API and the database.

## Commands

| Command                                      | What it does                 |
| -------------------------------------------- | ---------------------------- |
| `pnpm dev`                                   | API and web together         |
| `pnpm build`                                 | Build everything             |
| `pnpm lint` / `pnpm typecheck` / `pnpm test` | Checks, also run in CI       |
| `pnpm db:migrate`                            | New migration in development |
| `pnpm db:deploy`                             | Apply pending migrations     |
| `pnpm db:studio`                             | Prisma Studio                |

## API

| Method | Path                        | Auth | Notes                                   |
| ------ | --------------------------- | ---- | --------------------------------------- |
| GET    | `/api/health`               | no   | Liveness, no database, not rate limited |
| GET    | `/api/health/db`            | no   | `SELECT 1`, answers 503 if unreachable  |
| POST   | `/api/auth/signup`          | no   | Returns a token and the user            |
| POST   | `/api/auth/login`           | no   | Returns a token and the user            |
| GET    | `/api/auth/me`              | yes  | Current user                            |
| POST   | `/api/auth/forgot-password` | no   | Always answers the same                 |
| POST   | `/api/auth/reset-password`  | no   | Needs the emailed token                 |
| GET    | `/api/dashboard/summary`    | yes  | Totals, status counts, income, recent   |
| GET    | `/api/invoices`             | yes  | `page`, `pageSize` (max 50)             |
| POST   | `/api/invoices/sample`      | yes  | Adds one sample invoice                 |
| POST   | `/api/invoices/samples`     | yes  | Adds a set of 11 for the dashboard      |
| DELETE | `/api/invoices/samples`     | yes  | Removes your invoices (temporary)       |

The sample endpoints go away once invoice creation lands.

Every success is `{ success: true, data }`, every failure is `{ success: false, statusCode, message, details? }`. Rate limit is 100 requests a minute per IP, and `/health` is exempt so a keep-alive ping is never blocked.

## Authentication

Passwords are hashed with bcrypt and sessions are signed JWTs sent as a bearer token, kept in the browser's local storage. Every invoice belongs to a user and every query is scoped to the signed in user.

Password reset emails a one hour link. Only a hash of the token is stored, it works once, and requests are throttled. Mail goes out over SMTP, so any provider works. With Brevo use host `smtp-relay.brevo.com`, port `2525`, your SMTP login as `SMTP_USER`, an SMTP key as `SMTP_PASS`, and a verified sender as `MAIL_FROM`. Without `SMTP_HOST` the link is printed in the API console, which is enough for local work.

Money is stored in minor units (kobo, cents) as integers and formatted with `formatMoney`.

## Deploy

Everything runs on free tiers.

**Database (Neon):** pooled connection string for `DATABASE_URL`, direct one for `DIRECT_URL`.

**API (Render):** web service on the repo root.

- Build command: `pnpm install --frozen-lockfile && pnpm turbo run build --filter=@invoicetrack/api`
- Start command: `pnpm --filter @invoicetrack/api run start:prod`
- Env: `DATABASE_URL`, `DIRECT_URL`, `JWT_SECRET`, `CORS_ORIGIN` (your Vercel URL, comma separated if several), `APP_URL` (your Vercel URL, used in reset links), `NODE_ENV=production`
- Mail: `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASS`, `MAIL_FROM`

`start:prod` runs `prisma migrate deploy` before the server starts, so migrations apply on every deploy.

**Web (Vercel):** root directory `apps/web`, framework Next.js, with `NEXT_PUBLIC_API_URL` set to `https://<your-render-service>.onrender.com/api`. The value is baked in at build time, so redeploy after changing it.

**Keep awake:** point a monitor such as UptimeRobot at `/api/health` every 5 minutes.

## Conventions

- Strict TypeScript, no `any`.
- Conventional commits (commitlint). Pre-commit runs lint-staged. Pre-push checks the lockfile, regenerates the Prisma client, then runs typecheck and build.
- Styling lives in `packages/ui/src/theme/theme.ts`. Components are overridden there once, so usage stays free of one-off styles. Light and dark use CSS variables.
- Frontend data flow is service, then hook. Services call Axios, hooks wrap TanStack Query, components only use hooks.
- Toasts report the outcome of an action (saved, failed). Loading and empty states stay inline.
__IT_EOF__

w 'apps/api/.env.example' <<'__IT_EOF__'
PORT=4000
# One or more website origins, comma separated
CORS_ORIGIN=http://localhost:3000

# Neon: DATABASE_URL = pooled URL, DIRECT_URL = direct URL (no "-pooler").
# Local Postgres: both can be the same URL.
DATABASE_URL="postgresql://postgres:postgres@localhost:5432/invoicetrack"
DIRECT_URL="postgresql://postgres:postgres@localhost:5432/invoicetrack"

# At least 16 characters. Generate one with: openssl rand -base64 32
JWT_SECRET=change-me-to-a-long-random-string
JWT_EXPIRES_IN=7d

# Password reset email. Without SMTP the link is printed in the API console.
APP_URL=http://localhost:3000
# Brevo: smtp-relay.brevo.com, port 2525, SMTP login + SMTP key
SMTP_HOST=
SMTP_PORT=2525
SMTP_SECURE=false
SMTP_USER=
SMTP_PASS=
# Must be a sender verified with your mail provider
MAIL_FROM="InvoiceTrack <your-verified-sender@example.com>"
__IT_EOF__

w 'apps/api/prisma/migrations/20261207000000_add_auth/migration.sql' <<'__IT_EOF__'
-- Starter sample invoices have no owner, so they are cleared
DELETE FROM "Invoice";

-- DropIndex
DROP INDEX "Invoice_createdAt_idx";

-- DropIndex
DROP INDEX "Invoice_number_key";

-- AlterTable
ALTER TABLE "Invoice" ADD COLUMN     "amountPaid" INTEGER NOT NULL DEFAULT 0,
ADD COLUMN     "paidAt" TIMESTAMP(3),
ADD COLUMN     "userId" TEXT NOT NULL;

-- CreateTable
CREATE TABLE "User" (
    "id" TEXT NOT NULL,
    "email" TEXT NOT NULL,
    "name" TEXT,
    "passwordHash" TEXT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "User_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "PasswordResetToken" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "tokenHash" TEXT NOT NULL,
    "expiresAt" TIMESTAMP(3) NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "PasswordResetToken_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "User_email_key" ON "User"("email");

-- CreateIndex
CREATE UNIQUE INDEX "PasswordResetToken_tokenHash_key" ON "PasswordResetToken"("tokenHash");

-- CreateIndex
CREATE INDEX "PasswordResetToken_userId_idx" ON "PasswordResetToken"("userId");

-- CreateIndex
CREATE INDEX "PasswordResetToken_expiresAt_idx" ON "PasswordResetToken"("expiresAt");

-- CreateIndex
CREATE INDEX "Invoice_userId_createdAt_idx" ON "Invoice"("userId", "createdAt");

-- CreateIndex
CREATE INDEX "Invoice_userId_status_idx" ON "Invoice"("userId", "status");

-- CreateIndex
CREATE UNIQUE INDEX "Invoice_userId_number_key" ON "Invoice"("userId", "number");

-- AddForeignKey
ALTER TABLE "PasswordResetToken" ADD CONSTRAINT "PasswordResetToken_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "Invoice" ADD CONSTRAINT "Invoice_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;
__IT_EOF__

w 'apps/api/prisma/schema.prisma' <<'__IT_EOF__'
generator client {
  provider   = "prisma-client-js"
  engineType = "client"
}

datasource db {
  provider  = "postgresql"
  url       = env("DATABASE_URL")
  directUrl = env("DIRECT_URL")
}

enum InvoiceStatus {
  DRAFT
  SENT
  PARTIALLY_PAID
  PAID
  OVERDUE
  VOID
}

model User {
  id           String               @id @default(cuid())
  email        String               @unique
  name         String?
  passwordHash String
  resetTokens  PasswordResetToken[]
  invoices     Invoice[]
  createdAt    DateTime             @default(now())
  updatedAt    DateTime             @updatedAt
}

// One-time reset links, only a hash of each token is stored
model PasswordResetToken {
  id        String   @id @default(cuid())
  userId    String
  user      User     @relation(fields: [userId], references: [id], onDelete: Cascade)
  tokenHash String   @unique
  expiresAt DateTime
  createdAt DateTime @default(now())

  @@index([userId])
  @@index([expiresAt])
}

model Invoice {
  id         String        @id @default(cuid())
  userId     String
  user       User          @relation(fields: [userId], references: [id], onDelete: Cascade)
  number     String
  clientName String
  currency   String        @default("NGN")
  amount     Int
  amountPaid Int           @default(0)
  status     InvoiceStatus @default(DRAFT)
  issuedAt   DateTime      @default(now())
  dueAt      DateTime
  paidAt     DateTime?
  createdAt  DateTime      @default(now())
  updatedAt  DateTime      @updatedAt

  @@unique([userId, number])
  @@index([userId, createdAt])
  @@index([userId, status])
}
__IT_EOF__

w 'apps/api/src/app.module.ts' <<'__IT_EOF__'
import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { APP_GUARD } from '@nestjs/core';
import { ThrottlerGuard, ThrottlerModule } from '@nestjs/throttler';
import { AuthModule } from './auth/auth.module';
import { validateEnv } from './config/env.validation';
import { DashboardModule } from './dashboard/dashboard.module';
import { HealthModule } from './health/health.module';
import { InvoicesModule } from './invoices/invoices.module';
import { PrismaModule } from './prisma/prisma.module';

@Module({
  imports: [
    ConfigModule.forRoot({ isGlobal: true, validate: validateEnv }),
    ThrottlerModule.forRoot([{ ttl: 60_000, limit: 100 }]),
    PrismaModule,
    AuthModule,
    HealthModule,
    InvoicesModule,
    DashboardModule,
  ],
  providers: [{ provide: APP_GUARD, useClass: ThrottlerGuard }],
})
export class AppModule {}
__IT_EOF__

w 'apps/api/src/auth/auth.controller.ts' <<'__IT_EOF__'
import { Body, Controller, Get, HttpCode, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { LoginDto, SignUpDto } from './auth.dto';
import { AuthService } from './auth.service';
import { CurrentUser, JwtAuthGuard, type RequestUser } from './jwt-auth.guard';
import { ForgotPasswordDto, ResetPasswordDto } from './password-reset.dto';
import { PasswordResetService } from './password-reset.service';

const STRICT = { default: { limit: 10, ttl: 60_000 } };

@ApiTags('auth')
@Controller('auth')
export class AuthController {
  constructor(
    private readonly auth: AuthService,
    private readonly passwordReset: PasswordResetService,
  ) {}

  @Throttle(STRICT)
  @Post('signup')
  signUp(@Body() dto: SignUpDto) {
    return this.auth.signUp(dto);
  }

  @Throttle(STRICT)
  @HttpCode(200)
  @Post('login')
  login(@Body() dto: LoginDto) {
    return this.auth.login(dto);
  }

  @Throttle({ default: { limit: 5, ttl: 60_000 } })
  @HttpCode(200)
  @Post('forgot-password')
  forgotPassword(@Body() dto: ForgotPasswordDto) {
    return this.passwordReset.request(dto.email);
  }

  @Throttle(STRICT)
  @HttpCode(200)
  @Post('reset-password')
  resetPassword(@Body() dto: ResetPasswordDto) {
    return this.passwordReset.reset(dto);
  }

  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Get('me')
  me(@CurrentUser() user: RequestUser) {
    return this.auth.me(user.id);
  }
}
__IT_EOF__

w 'apps/api/src/auth/auth.dto.ts' <<'__IT_EOF__'
import type { LoginInput, SignUpInput } from '@invoicetrack/types';
import { Transform } from 'class-transformer';
import { IsEmail, IsOptional, IsString, MaxLength, MinLength } from 'class-validator';

const normalizeEmail = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.trim().toLowerCase() : value;

export class SignUpDto implements SignUpInput {
  @Transform(normalizeEmail) @IsEmail() @MaxLength(254) email!: string;
  @IsString() @MinLength(8) @MaxLength(72) password!: string;
  @IsOptional() @IsString() @MaxLength(80) name?: string;
}

export class LoginDto implements LoginInput {
  @Transform(normalizeEmail) @IsEmail() email!: string;
  @IsString() @MaxLength(72) password!: string;
}
__IT_EOF__

w 'apps/api/src/auth/auth.module.ts' <<'__IT_EOF__'
import { Global, Module } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { JwtModule, type JwtSignOptions } from '@nestjs/jwt';
import { MailModule } from '../mail/mail.module';
import { AuthController } from './auth.controller';
import { AuthService } from './auth.service';
import { JwtAuthGuard } from './jwt-auth.guard';
import { PasswordResetService } from './password-reset.service';

@Global()
@Module({
  imports: [
    MailModule,
    JwtModule.registerAsync({
      inject: [ConfigService],
      useFactory: (config: ConfigService) => ({
        secret: config.getOrThrow<string>('JWT_SECRET'),
        signOptions: {
          expiresIn: (config.get<string>('JWT_EXPIRES_IN') ?? '7d') as JwtSignOptions['expiresIn'],
        },
      }),
    }),
  ],
  controllers: [AuthController],
  providers: [AuthService, PasswordResetService, JwtAuthGuard],
  exports: [JwtModule, JwtAuthGuard],
})
export class AuthModule {}
__IT_EOF__

w 'apps/api/src/auth/auth.service.spec.ts' <<'__IT_EOF__'
import { ConflictException, UnauthorizedException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import * as bcrypt from 'bcryptjs';
import type { PrismaService } from '../prisma/prisma.module';
import { AuthService } from './auth.service';

const jwt = new JwtService({ secret: 'test-secret-long-enough' });
const record = {
  id: 'u1',
  email: 'a@b.com',
  name: 'Ada',
  passwordHash: bcrypt.hashSync('password123', 4),
};

function service(user: Partial<Record<'create' | 'findUnique', jest.Mock>>) {
  return new AuthService({ user } as unknown as PrismaService, jwt);
}

describe('AuthService', () => {
  it('hashes passwords and omits the hash from responses', async () => {
    const create = jest.fn().mockResolvedValue(record);
    const result = await service({ create }).signUp({ email: 'a@b.com', password: 'password123' });
    expect(create.mock.calls[0][0].data.passwordHash).not.toBe('password123');
    expect(result.user).toEqual({ id: 'u1', email: 'a@b.com', name: 'Ada' });
    expect(jwt.verify(result.token).sub).toBe('u1');
  });

  it('reports a duplicate email as a conflict', async () => {
    const create = jest.fn().mockRejectedValue({ code: 'P2002' });
    await expect(
      service({ create }).signUp({ email: 'a@b.com', password: 'password123' }),
    ).rejects.toBeInstanceOf(ConflictException);
  });

  it('accepts the right password and rejects the wrong one', async () => {
    const auth = service({ findUnique: jest.fn().mockResolvedValue(record) });
    await expect(auth.login({ email: 'a@b.com', password: 'password123' })).resolves.toHaveProperty(
      'token',
    );
    await expect(auth.login({ email: 'a@b.com', password: 'wrong-pass' })).rejects.toBeInstanceOf(
      UnauthorizedException,
    );
  });

  it('rejects an unknown email', async () => {
    const auth = service({ findUnique: jest.fn().mockResolvedValue(null) });
    await expect(auth.login({ email: 'x@b.com', password: 'password123' })).rejects.toBeInstanceOf(
      UnauthorizedException,
    );
  });
});
__IT_EOF__

w 'apps/api/src/auth/auth.service.ts' <<'__IT_EOF__'
import { ConflictException, Injectable, UnauthorizedException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import type { AuthResponse, AuthUser } from '@invoicetrack/types';
import * as bcrypt from 'bcryptjs';
import { PrismaService } from '../prisma/prisma.module';
import type { LoginDto, SignUpDto } from './auth.dto';

const ROUNDS = 10;
// Compared against when the email is unknown, so timing does not reveal which accounts exist
const DUMMY_HASH = bcrypt.hashSync('not-a-real-password', ROUNDS);

@Injectable()
export class AuthService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly jwt: JwtService,
  ) {}

  async signUp(dto: SignUpDto): Promise<AuthResponse> {
    try {
      const user = await this.prisma.user.create({
        data: {
          email: dto.email,
          name: dto.name?.trim() || null,
          passwordHash: await bcrypt.hash(dto.password, ROUNDS),
        },
      });
      return this.issue(user);
    } catch (error) {
      if ((error as { code?: string }).code === 'P2002') {
        throw new ConflictException('An account with this email already exists');
      }
      throw error;
    }
  }

  async login(dto: LoginDto): Promise<AuthResponse> {
    const user = await this.prisma.user.findUnique({ where: { email: dto.email } });
    const ok = await bcrypt.compare(dto.password, user?.passwordHash || DUMMY_HASH);
    if (!user || !ok) throw new UnauthorizedException('Invalid email or password');
    return this.issue(user);
  }

  async me(id: string): Promise<AuthUser> {
    const user = await this.prisma.user.findUnique({ where: { id } });
    if (!user) throw new UnauthorizedException('Account no longer exists');
    return this.toUser(user);
  }

  private issue(user: AuthUser): AuthResponse {
    return { token: this.jwt.sign({ sub: user.id, email: user.email }), user: this.toUser(user) };
  }

  private toUser({ id, email, name }: AuthUser): AuthUser {
    return { id, email, name };
  }
}
__IT_EOF__

w 'apps/api/src/auth/jwt-auth.guard.ts' <<'__IT_EOF__'
import {
  Injectable,
  UnauthorizedException,
  createParamDecorator,
  type CanActivate,
  type ExecutionContext,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import type { Request } from 'express';

export interface RequestUser {
  id: string;
  email: string;
}

type AuthedRequest = Request & { user?: RequestUser };

@Injectable()
export class JwtAuthGuard implements CanActivate {
  constructor(private readonly jwt: JwtService) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const req = context.switchToHttp().getRequest<AuthedRequest>();
    const [scheme, token] = (req.headers.authorization ?? '').split(' ');
    if (scheme !== 'Bearer' || !token) throw new UnauthorizedException('Sign in required');
    try {
      const payload = await this.jwt.verifyAsync<{ sub: string; email: string }>(token);
      req.user = { id: payload.sub, email: payload.email };
      return true;
    } catch {
      throw new UnauthorizedException('Your session has expired. Please sign in again.');
    }
  }
}

export const CurrentUser = createParamDecorator(
  (_data: unknown, context: ExecutionContext): RequestUser =>
    context.switchToHttp().getRequest<AuthedRequest>().user as RequestUser,
);
__IT_EOF__

w 'apps/api/src/auth/password-reset.dto.ts' <<'__IT_EOF__'
import type { ForgotPasswordInput, ResetPasswordInput } from '@invoicetrack/types';
import { Transform } from 'class-transformer';
import { IsEmail, IsString, MaxLength, MinLength } from 'class-validator';

const normalizeEmail = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.trim().toLowerCase() : value;

export class ForgotPasswordDto implements ForgotPasswordInput {
  @Transform(normalizeEmail) @IsEmail() @MaxLength(254) email!: string;
}

export class ResetPasswordDto implements ResetPasswordInput {
  @IsString() @MinLength(20) @MaxLength(200) token!: string;
  @IsString() @MinLength(8) @MaxLength(72) password!: string;
}
__IT_EOF__

w 'apps/api/src/auth/password-reset.service.spec.ts' <<'__IT_EOF__'
import { BadRequestException } from '@nestjs/common';
import { createHash } from 'node:crypto';
import type { ConfigService } from '@nestjs/config';
import type { MailService } from '../mail/mail.service';
import type { PrismaService } from '../prisma/prisma.module';
import { PasswordResetService } from './password-reset.service';

function setup({
  userValue = null,
  latest = null,
  record = null,
  claimed = 1,
}: { userValue?: unknown; latest?: unknown; record?: unknown; claimed?: number } = {}) {
  const tokens = {
    findFirst: jest.fn().mockResolvedValue(latest),
    findUnique: jest.fn().mockResolvedValue(record),
    deleteMany: jest.fn().mockResolvedValue({ count: claimed }),
    create: jest.fn().mockResolvedValue({}),
  };
  const user = { findUnique: jest.fn().mockResolvedValue(userValue), update: jest.fn() };
  const db = { user, passwordResetToken: tokens };
  const prisma = {
    ...db,
    $transaction: jest.fn(async (work: unknown) =>
      typeof work === 'function'
        ? (work as (tx: unknown) => Promise<unknown>)(db)
        : Promise.all(work as Promise<unknown>[]),
    ),
  };
  const send = jest.fn().mockResolvedValue(undefined);
  const config = {
    get: (key: string) => (key === 'CORS_ORIGIN' ? 'https://app.test/' : undefined),
  };
  return {
    service: new PasswordResetService(
      prisma as unknown as PrismaService,
      { send } as unknown as MailService,
      config as unknown as ConfigService,
    ),
    send,
    tokens,
    user,
  };
}
const account = { id: 'u1', email: 'a@b.com' };
const token = 'x'.repeat(43);

describe('PasswordResetService', () => {
  it('answers the same and sends nothing for an unknown email', async () => {
    const { service, send } = setup();
    await expect(service.request('no@b.com')).resolves.toEqual({ sent: true });
    expect(send).not.toHaveBeenCalled();
  });
  it('emails a link and stores only the hash of its token', async () => {
    const { service, send, tokens } = setup({ userValue: account });
    await service.request(account.email);
    const sent = /https:\/\/app\.test\/reset-password\?token=([\w-]+)/.exec(
      send.mock.calls[0][0].text,
    );
    expect(sent).not.toBeNull();
    expect(tokens.create.mock.calls[0][0].data.tokenHash).toBe(
      createHash('sha256').update(String(sent?.[1])).digest('hex'),
    );
  });
  it('does not send twice within a minute', async () => {
    const { service, send } = setup({ userValue: account, latest: { createdAt: new Date() } });
    await service.request(account.email);
    expect(send).not.toHaveBeenCalled();
  });
  it('rejects an expired link', async () => {
    const { service, user } = setup({ record: { id: 't', userId: 'u1', expiresAt: new Date(0) } });
    await expect(service.reset({ token, password: 'password123' })).rejects.toBeInstanceOf(
      BadRequestException,
    );
    expect(user.update).not.toHaveBeenCalled();
  });
  it('rejects a link that was already claimed', async () => {
    const { service, user } = setup({
      record: { id: 't', userId: 'u1', expiresAt: new Date(Date.now() + 60_000) },
      claimed: 0,
    });
    await expect(service.reset({ token, password: 'password123' })).rejects.toBeInstanceOf(
      BadRequestException,
    );
    expect(user.update).not.toHaveBeenCalled();
  });
});
__IT_EOF__

w 'apps/api/src/auth/password-reset.service.ts' <<'__IT_EOF__'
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
__IT_EOF__

w 'apps/api/src/common/describe-error.ts' <<'__IT_EOF__'
import { HttpException, HttpStatus } from '@nestjs/common';

export interface ErrorDescription {
  statusCode: number;
  code: string;
  message: string;
  details?: unknown;
}

const UNREACHABLE = ['P1000', 'P1001', 'P1002', 'P1017', 'ECONNREFUSED', 'ETIMEDOUT', 'ENOTFOUND'];
const OUTDATED = ['P2021', 'P2022'];

// Turns anything thrown into a status, a stable code and a message that is safe to show
export function describeError(exception: unknown): ErrorDescription {
  if (exception instanceof HttpException) {
    const statusCode = exception.getStatus();
    const code = HttpStatus[statusCode] ?? 'HTTP_ERROR';
    if (statusCode === HttpStatus.TOO_MANY_REQUESTS) {
      return { statusCode, code, message: 'Too many attempts. Wait a minute, then try again.' };
    }
    const body = exception.getResponse();
    if (typeof body === 'string') return { statusCode, code, message: body };
    const { message } = body as { message?: string | string[] };
    return Array.isArray(message)
      ? { statusCode, code: 'VALIDATION_FAILED', message: 'Validation failed', details: message }
      : { statusCode, code, message: message ?? exception.message };
  }

  const dbCode = String((exception as { code?: unknown } | null)?.code ?? '');
  if (UNREACHABLE.includes(dbCode)) {
    return {
      statusCode: HttpStatus.SERVICE_UNAVAILABLE,
      code: 'DATABASE_UNREACHABLE',
      message: 'The server cannot reach its database right now. Try again shortly.',
    };
  }
  if (OUTDATED.includes(dbCode)) {
    return {
      statusCode: HttpStatus.INTERNAL_SERVER_ERROR,
      code: 'DATABASE_SCHEMA_OUTDATED',
      message: 'The database is missing a recent update (a migration has not been applied).',
    };
  }
  return {
    statusCode: HttpStatus.INTERNAL_SERVER_ERROR,
    code: 'INTERNAL_ERROR',
    message: 'Internal server error',
  };
}
__IT_EOF__

w 'apps/api/src/common/http-exception.filter.spec.ts' <<'__IT_EOF__'
import { Logger } from '@nestjs/common';
import { BadRequestException, NotFoundException, type ArgumentsHost } from '@nestjs/common';
import { HttpExceptionFilter } from './http-exception.filter';

function run(exception: unknown) {
  const json = jest.fn();
  const status = jest.fn().mockReturnValue({ json });
  const host = {
    switchToHttp: () => ({
      getResponse: () => ({ status }),
      getRequest: () => ({ method: 'GET', path: '/api/test' }),
    }),
  } as unknown as ArgumentsHost;
  new HttpExceptionFilter().catch(exception, host);
  return { status, payload: json.mock.calls[0]?.[0] as Record<string, unknown> };
}

describe('HttpExceptionFilter', () => {
  beforeAll(() => {
    jest.spyOn(Logger.prototype, 'warn').mockImplementation(() => undefined);
    jest.spyOn(Logger.prototype, 'error').mockImplementation(() => undefined);
  });

  it('maps an HttpException to the shared error shape', () => {
    const { status, payload } = run(new NotFoundException('Nothing here'));
    expect(status).toHaveBeenCalledWith(404);
    expect(payload).toMatchObject({ success: false, statusCode: 404, message: 'Nothing here' });
  });

  it('puts validation messages in details', () => {
    const { payload } = run(new BadRequestException(['email must be an email']));
    expect(payload).toMatchObject({ statusCode: 400, message: 'Validation failed' });
    expect(payload.details).toEqual(['email must be an email']);
  });

  it('hides unknown errors behind a 500', () => {
    const { status, payload } = run(new Error('secret internals'));
    expect(status).toHaveBeenCalledWith(500);
    expect(payload.message).toMatch(/^Internal server error \(ref \w{8}\)$/);
    expect(JSON.stringify(payload)).not.toContain('secret internals');
  });

  it('names a missing migration and an unreachable database', () => {
    expect(run({ code: 'P2022' }).payload.code).toBe('DATABASE_SCHEMA_OUTDATED');
    expect(run({ code: 'ECONNREFUSED' }).payload).toMatchObject({
      statusCode: 503,
      code: 'DATABASE_UNREACHABLE',
    });
  });
});
__IT_EOF__

w 'apps/api/src/common/http-exception.filter.ts' <<'__IT_EOF__'
import { Catch, Logger, type ArgumentsHost, type ExceptionFilter } from '@nestjs/common';
import type { ApiError } from '@invoicetrack/types';
import type { Request, Response } from 'express';
import { randomUUID } from 'node:crypto';
import { describeError } from './describe-error';

@Catch()
export class HttpExceptionFilter implements ExceptionFilter {
  private readonly logger = new Logger('ApiError');

  catch(exception: unknown, host: ArgumentsHost) {
    const http = host.switchToHttp();
    const req = http.getRequest<Request>();
    const { statusCode, code, message, details } = describeError(exception);
    const reference = statusCode >= 500 ? randomUUID().slice(0, 8) : undefined;
    // Path only, query strings and bodies can hold passwords or tokens
    const line = `${req.method} ${req.path} -> ${statusCode} ${code}`;

    if (reference) {
      const cause = exception instanceof Error ? exception.stack : String(exception);
      this.logger.error(`[ref ${reference}] ${line}`, cause);
    } else {
      const why = Array.isArray(details) ? details.join('; ') : message;
      this.logger.warn(`${line}: ${why}`);
    }

    const payload: ApiError = {
      success: false,
      statusCode,
      code,
      message: reference ? `${message} (ref ${reference})` : message,
      details,
    };
    http.getResponse<Response>().status(statusCode).json(payload);
  }
}
__IT_EOF__

w 'apps/api/src/config/env.validation.spec.ts' <<'__IT_EOF__'
import { validateEnv } from './env.validation';

const base = {
  DATABASE_URL: 'postgresql://u:p@localhost:5432/db',
  JWT_SECRET: 'a-secret-that-is-long-enough',
};

describe('validateEnv', () => {
  it('applies defaults', () => {
    const env = validateEnv(base);
    expect(env.PORT).toBe(4000);
    expect(env.CORS_ORIGIN).toBe('http://localhost:3000');
    expect(env.JWT_EXPIRES_IN).toBe('7d');
    expect(env.SMTP_PORT).toBe(587);
    expect(env.SMTP_SECURE).toBe(false);
  });

  it('requires DATABASE_URL and JWT_SECRET', () => {
    expect(() => validateEnv({ JWT_SECRET: base.JWT_SECRET })).toThrow('DATABASE_URL');
    expect(() => validateEnv({ DATABASE_URL: base.DATABASE_URL })).toThrow('JWT_SECRET');
  });

  it('rejects a bad port', () => {
    expect(() => validateEnv({ ...base, PORT: 'abc' })).toThrow('PORT');
  });

  it('rejects a short JWT secret', () => {
    expect(() => validateEnv({ ...base, JWT_SECRET: 'short' })).toThrow('JWT_SECRET');
  });

  it('reads the mail settings', () => {
    const env = validateEnv({
      ...base,
      SMTP_HOST: 'smtp-relay.brevo.com',
      SMTP_PORT: '2525',
      SMTP_SECURE: 'true',
      MAIL_FROM: 'InvoiceTrack <hello@example.com>',
    });
    expect(env).toMatchObject({ SMTP_PORT: 2525, SMTP_SECURE: true });
    expect(env.SMTP_HOST).toBe('smtp-relay.brevo.com');
  });
});
__IT_EOF__

w 'apps/api/src/config/env.validation.ts' <<'__IT_EOF__'
export interface Env {
  PORT: number;
  CORS_ORIGIN: string;
  DATABASE_URL: string;
  DIRECT_URL?: string;
  JWT_SECRET: string;
  JWT_EXPIRES_IN: string;
  APP_URL?: string;
  MAIL_FROM?: string;
  SMTP_HOST?: string;
  SMTP_PORT: number;
  SMTP_SECURE: boolean;
  SMTP_USER?: string;
  SMTP_PASS?: string;
}

function optional(raw: Record<string, unknown>, key: string): string | undefined {
  const value = raw[key];
  return typeof value === 'string' && value.trim() ? value.trim() : undefined;
}

function required(raw: Record<string, unknown>, key: string): string {
  const value = raw[key];
  if (typeof value !== 'string' || value.trim() === '') {
    throw new Error(
      `${key} is required. Copy apps/api/.env.example to apps/api/.env and fill it in.`,
    );
  }
  return value;
}

export function validateEnv(raw: Record<string, unknown>): Env {
  const port = Number(raw.PORT ?? 4000);
  if (!Number.isInteger(port) || port <= 0) {
    throw new Error('PORT must be a positive integer');
  }
  const jwtSecret = required(raw, 'JWT_SECRET');
  if (jwtSecret.length < 16) {
    throw new Error('JWT_SECRET must be at least 16 characters');
  }
  const smtpPort = Number(raw.SMTP_PORT || 587);
  if (!Number.isInteger(smtpPort) || smtpPort <= 0) {
    throw new Error('SMTP_PORT must be a positive integer');
  }

  return {
    PORT: port,
    CORS_ORIGIN: String(raw.CORS_ORIGIN ?? 'http://localhost:3000'),
    DATABASE_URL: required(raw, 'DATABASE_URL'),
    DIRECT_URL: optional(raw, 'DIRECT_URL'),
    JWT_SECRET: jwtSecret,
    JWT_EXPIRES_IN: String(raw.JWT_EXPIRES_IN ?? '7d'),
    APP_URL: optional(raw, 'APP_URL'),
    MAIL_FROM: optional(raw, 'MAIL_FROM'),
    SMTP_HOST: optional(raw, 'SMTP_HOST'),
    SMTP_PORT: smtpPort,
    SMTP_SECURE: String(raw.SMTP_SECURE ?? '').toLowerCase() === 'true',
    SMTP_USER: optional(raw, 'SMTP_USER'),
    SMTP_PASS: optional(raw, 'SMTP_PASS'),
  };
}
__IT_EOF__

w 'apps/api/src/dashboard/dashboard.module.spec.ts' <<'__IT_EOF__'
import type { Invoice } from '@prisma/client';
import { buildSummary } from './dashboard.module';

const now = new Date('2026-12-06T12:00:00Z');
const day = 86_400_000;

function row(over: Partial<Invoice>): Invoice {
  return {
    id: 'i',
    userId: 'u1',
    number: 'INV-1',
    clientName: 'Kora Labs',
    currency: 'NGN',
    amount: 100_000,
    amountPaid: 0,
    status: 'SENT',
    issuedAt: new Date(now.getTime() - 3 * day),
    dueAt: new Date(now.getTime() + 10 * day),
    paidAt: null,
    createdAt: new Date(now.getTime() - 3 * day),
    updatedAt: now,
    ...over,
  };
}

describe('buildSummary', () => {
  it('is empty for a new account', () => {
    const summary = buildSummary([], now);
    expect(summary.invoiceCount).toBe(0);
    expect(summary.outstanding).toBe(0);
    expect(summary.monthly).toHaveLength(6);
    expect(summary.monthly.at(-1)?.month).toBe('2026-12');
    expect(summary.monthly[0]?.month).toBe('2026-07');
  });

  it('counts open balances and overdue amounts', () => {
    const summary = buildSummary(
      [
        row({ id: 'a', status: 'SENT' }),
        row({ id: 'b', status: 'PARTIALLY_PAID', amountPaid: 40_000 }),
        row({ id: 'c', status: 'OVERDUE', amount: 50_000 }),
        row({ id: 'd', status: 'SENT', dueAt: new Date(now.getTime() - day) }),
        row({ id: 'e', status: 'DRAFT' }),
        row({ id: 'f', status: 'VOID' }),
      ],
      now,
    );
    expect(summary.outstanding).toBe(100_000 + 60_000 + 50_000 + 100_000);
    expect(summary.overdue).toBe(50_000 + 100_000);
    expect(summary.overdueCount).toBe(2);
    expect(summary.byStatus).toMatchObject({ SENT: 2, DRAFT: 1, VOID: 1, OVERDUE: 1 });
  });

  it('groups paid invoices by the month they were paid', () => {
    const summary = buildSummary(
      [
        row({
          id: 'a',
          status: 'PAID',
          amountPaid: 100_000,
          paidAt: new Date('2026-12-02T00:00:00Z'),
        }),
        row({
          id: 'b',
          status: 'PAID',
          amountPaid: 100_000,
          amount: 300_000,
          paidAt: new Date('2026-10-20T00:00:00Z'),
        }),
        row({ id: 'c', status: 'PAID', paidAt: new Date('2025-01-01T00:00:00Z') }),
      ],
      now,
    );
    expect(summary.paidThisMonth).toBe(100_000);
    expect(summary.monthly.find((m) => m.month === '2026-10')?.amount).toBe(300_000);
    expect(summary.monthly.reduce((sum, m) => sum + m.amount, 0)).toBe(400_000);
  });

  it('returns the five most recently issued invoices', () => {
    const rows = Array.from({ length: 7 }, (_, i) =>
      row({ id: `i${i}`, issuedAt: new Date(now.getTime() - i * day) }),
    );
    const summary = buildSummary(rows, now);
    expect(summary.recent.map((r) => r.id)).toEqual(['i0', 'i1', 'i2', 'i3', 'i4']);
  });
});
__IT_EOF__

w 'apps/api/src/dashboard/dashboard.module.ts' <<'__IT_EOF__'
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
__IT_EOF__

w 'apps/api/src/invoices/invoices.module.spec.ts' <<'__IT_EOF__'
import { InvoicesService } from './invoices.module';
import type { PrismaService } from '../prisma/prisma.module';

const row = {
  id: 'inv_1',
  userId: 'u1',
  number: 'INV-ABCDE',
  clientName: 'Kora Labs',
  currency: 'NGN',
  amount: 250_000_00,
  amountPaid: 0,
  status: 'SENT' as const,
  issuedAt: new Date('2026-12-01T00:00:00Z'),
  dueAt: new Date('2026-12-15T00:00:00Z'),
  paidAt: null,
  createdAt: new Date('2026-12-01T00:00:00Z'),
  updatedAt: new Date('2026-12-01T00:00:00Z'),
};

function build() {
  const invoice = {
    findMany: jest.fn().mockResolvedValue([row]),
    count: jest.fn().mockResolvedValue(1),
    create: jest.fn().mockResolvedValue(row),
    createMany: jest.fn().mockResolvedValue({ count: 11 }),
    deleteMany: jest.fn().mockResolvedValue({ count: 3 }),
  };
  return { service: new InvoicesService({ invoice } as unknown as PrismaService), invoice };
}

describe('InvoicesService', () => {
  it('lists only the signed in user’s invoices', async () => {
    const { service, invoice } = build();
    const result = await service.list('u1', 2, 5);
    expect(invoice.findMany).toHaveBeenCalledWith(
      expect.objectContaining({ where: { userId: 'u1' }, skip: 5, take: 5 }),
    );
    expect(invoice.count).toHaveBeenCalledWith({ where: { userId: 'u1' } });
    expect(result).toMatchObject({ total: 1, page: 2, pageSize: 5 });
    expect(result.items[0]?.issuedAt).toBe('2026-12-01T00:00:00.000Z');
    expect(result.items[0]?.paidAt).toBeNull();
  });

  it('creates a sample invoice for the user', async () => {
    const { service, invoice } = build();
    const created = await service.createSample('u1');
    const data = invoice.create.mock.calls[0]?.[0].data;
    expect(data.userId).toBe('u1');
    expect(data.number).toMatch(/^INV-/);
    expect(created.id).toBe('inv_1');
  });

  it('creates the sample set with unique numbers', async () => {
    const { service, invoice } = build();
    await expect(service.createSampleSet('u1')).resolves.toEqual({ created: 11 });
    const rows = invoice.createMany.mock.calls[0]?.[0].data as { number: string; userId: string }[];
    expect(new Set(rows.map((r) => r.number)).size).toBe(rows.length);
    expect(rows.every((r) => r.userId === 'u1')).toBe(true);
  });

  it('clears only the user’s invoices', async () => {
    const { service, invoice } = build();
    await expect(service.clearSamples('u1')).resolves.toEqual({ deleted: 3 });
    expect(invoice.deleteMany).toHaveBeenCalledWith({ where: { userId: 'u1' } });
  });
});
__IT_EOF__

w 'apps/api/src/invoices/invoices.module.ts' <<'__IT_EOF__'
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
__IT_EOF__

w 'apps/api/src/mail/mail.module.ts' <<'__IT_EOF__'
import { Module } from '@nestjs/common';
import { MailService } from './mail.service';

@Module({ providers: [MailService], exports: [MailService] })
export class MailModule {}
__IT_EOF__

w 'apps/api/src/mail/mail.service.ts' <<'__IT_EOF__'
import { Injectable, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import * as nodemailer from 'nodemailer';

export interface MailMessage {
  to: string;
  subject: string;
  html: string;
  text: string;
}

const mask = (address: string) => {
  const at = address.lastIndexOf('@');
  return at <= 0 ? '***' : `${address[0]}***${address.slice(at)}`;
};

@Injectable()
export class MailService {
  private readonly logger = new Logger(MailService.name);

  constructor(private readonly config: ConfigService) {}

  async send(message: MailMessage): Promise<void> {
    const host = this.config.get<string>('SMTP_HOST');
    if (!host) {
      if (process.env.NODE_ENV === 'production') {
        this.logger.warn('No SMTP server configured (set SMTP_HOST). Email not sent.');
      } else {
        this.logger.log(
          `[dev mail] to=${message.to} subject="${message.subject}"\n${message.text}`,
        );
      }
      return;
    }

    const user = this.config.get<string>('SMTP_USER');
    const pass = this.config.get<string>('SMTP_PASS');
    if (!!user !== !!pass) {
      throw new Error('SMTP_USER and SMTP_PASS must either both be set or both be empty');
    }
    const port = this.config.get<number>('SMTP_PORT') ?? 587;
    const transport = nodemailer.createTransport({
      host,
      port,
      secure: this.config.get<boolean>('SMTP_SECURE') ?? false,
      connectionTimeout: 10_000,
      greetingTimeout: 10_000,
      socketTimeout: 20_000,
      ...(user && pass ? { auth: { user, pass } } : {}),
    });

    try {
      const info = await transport.sendMail({
        from: this.config.get<string>('MAIL_FROM') || 'InvoiceTrack <no-reply@localhost>',
        to: message.to,
        subject: message.subject,
        html: message.html,
        text: message.text,
      });
      if (info.rejected?.length) {
        throw new Error(`SMTP refused recipient: ${info.response ?? 'no reason given'}`);
      }
      this.logger.log(`Email to ${mask(message.to)} accepted by ${host}:${port}`);
    } catch (error) {
      const code = (error as { code?: string }).code ?? 'UNKNOWN';
      const reason = error instanceof Error ? error.message : String(error);
      const hint =
        code === 'EAUTH'
          ? 'Check SMTP_USER and SMTP_PASS (Brevo SMTP login and SMTP key).'
          : ['ETIMEDOUT', 'ECONNECTION', 'ECONNREFUSED', 'ESOCKET'].includes(code)
            ? 'Could not connect. On Render use SMTP_PORT=2525.'
            : 'Check that MAIL_FROM is a verified sender.';
      throw new Error(`SMTP ${host}:${port} failed (${code}). ${hint} Server said: ${reason}`);
    } finally {
      transport.close();
    }
  }
}
__IT_EOF__

w 'apps/api/src/mail/mail.templates.ts' <<'__IT_EOF__'
const escapeHtml = (value: string) =>
  value.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

export function passwordResetEmail({
  link,
  validForMinutes,
}: {
  link: string;
  validForMinutes: number;
}) {
  const href = escapeHtml(link);
  const validity = validForMinutes === 60 ? '1 hour' : `${validForMinutes} minutes`;
  const subject = 'Reset your InvoiceTrack password';
  const text = `We received a request to reset your InvoiceTrack password. This link works for ${validity}:\n\n${link}\n\nIf you did not ask for this, ignore this email. Your password stays the same.\n\nInvoiceTrack`;
  const html = `<!doctype html><html><body style="margin:0;padding:24px;background:#f6f7f9;font-family:Arial,Helvetica,sans-serif;color:#101828"><table role="presentation" width="100%"><tr><td align="center"><table role="presentation" width="100%" style="max-width:480px;background:#ffffff;border:1px solid #e4e7ec;border-radius:14px"><tr><td style="padding:32px 28px"><p style="font-size:20px;font-weight:700;margin:0 0 20px;color:#0f766e">InvoiceTrack</p><h1 style="font-size:20px;margin:0 0 12px">Reset your password</h1><p style="line-height:1.6">Choose a new password using the button below. The link works for ${validity}.</p><p style="margin:24px 0"><a href="${href}" style="display:inline-block;padding:12px 22px;background:#0f766e;color:#ffffff;text-decoration:none;border-radius:9px;font-weight:600">Reset password</a></p><p style="font-size:13px;color:#475467">If the button does not work, paste this link into your browser:</p><p style="font-size:13px;word-break:break-all"><a href="${href}" style="color:#0f766e">${href}</a></p><p style="font-size:13px;color:#475467">If you did not ask for this, ignore this email. Your password stays the same.</p></td></tr></table></td></tr></table></body></html>`;
  return { subject, html, text };
}
__IT_EOF__

w 'apps/web/src/app/(auth)/forgot-password/page.tsx' <<'__IT_EOF__'
import type { Metadata } from 'next';
import { ForgotPasswordPage } from '@/features/auth/ForgotPasswordPage';

export const metadata: Metadata = {
  title: 'Forgot password',
  robots: { index: false, follow: false },
};

export default function Page() {
  return <ForgotPasswordPage />;
}
__IT_EOF__

w 'apps/web/src/app/(auth)/login/page.tsx' <<'__IT_EOF__'
import type { Metadata } from 'next';
import { AuthPage } from '@/features/auth/AuthPage';

export const metadata: Metadata = {
  title: 'Log in',
  description: 'Log in to your InvoiceTrack account.',
  alternates: { canonical: '/login' },
};

export default function Page() {
  return <AuthPage mode="login" />;
}
__IT_EOF__

w 'apps/web/src/app/(auth)/reset-password/page.tsx' <<'__IT_EOF__'
import type { Metadata } from 'next';
import { Suspense } from 'react';
import { ResetPasswordPage } from '@/features/auth/ResetPasswordPage';

export const metadata: Metadata = {
  title: 'Reset password',
  robots: { index: false, follow: false },
  referrer: 'no-referrer',
};

export default function Page() {
  return (
    <Suspense fallback={null}>
      <ResetPasswordPage />
    </Suspense>
  );
}
__IT_EOF__

w 'apps/web/src/app/(auth)/signup/page.tsx' <<'__IT_EOF__'
import type { Metadata } from 'next';
import { AuthPage } from '@/features/auth/AuthPage';

export const metadata: Metadata = {
  title: 'Create your account',
  description: 'Create an InvoiceTrack account and send your first invoice.',
  alternates: { canonical: '/signup' },
};

export default function Page() {
  return <AuthPage mode="signup" />;
}
__IT_EOF__

w 'apps/web/src/app/dashboard/clients/page.tsx' <<'__IT_EOF__'
import type { Metadata } from 'next';
import { ComingNext } from '@/features/dashboard/ComingNext';

export const metadata: Metadata = { title: 'Clients' };

export default function Page() {
  return (
    <ComingNext
      title="Clients"
      description="Keep every client in one place with their balance and billing history. Arrives in the next release."
    />
  );
}
__IT_EOF__

w 'apps/web/src/app/dashboard/invoices/page.tsx' <<'__IT_EOF__'
import type { Metadata } from 'next';
import { ComingNext } from '@/features/dashboard/ComingNext';

export const metadata: Metadata = { title: 'Invoices' };

export default function Page() {
  return (
    <ComingNext
      title="Invoices"
      description="Create, send and track invoices. Line items, tax, PDF export and status changes arrive in the next release."
    />
  );
}
__IT_EOF__

w 'apps/web/src/app/dashboard/layout.tsx' <<'__IT_EOF__'
import type { Metadata } from 'next';
import type { ReactNode } from 'react';
import { RequireAuth } from '@/features/auth/RequireAuth';
import { DashboardShell } from '@/features/dashboard/DashboardShell';

export const metadata: Metadata = { robots: { index: false, follow: false } };

export default function Layout({ children }: { children: ReactNode }) {
  return (
    <RequireAuth>
      <DashboardShell>{children}</DashboardShell>
    </RequireAuth>
  );
}
__IT_EOF__

w 'apps/web/src/app/dashboard/page.tsx' <<'__IT_EOF__'
import type { Metadata } from 'next';
import { OverviewPage } from '@/features/dashboard/OverviewPage';

export const metadata: Metadata = { title: 'Dashboard' };

export default function Page() {
  return <OverviewPage />;
}
__IT_EOF__

w 'apps/web/src/app/dashboard/payments/page.tsx' <<'__IT_EOF__'
import type { Metadata } from 'next';
import { ComingNext } from '@/features/dashboard/ComingNext';

export const metadata: Metadata = { title: 'Payments' };

export default function Page() {
  return (
    <ComingNext
      title="Payments"
      description="Record payments and take them online with Paystack. Arrives in the next release."
    />
  );
}
__IT_EOF__

w 'apps/web/src/app/dashboard/settings/page.tsx' <<'__IT_EOF__'
import type { Metadata } from 'next';
import { ComingNext } from '@/features/dashboard/ComingNext';

export const metadata: Metadata = { title: 'Settings' };

export default function Page() {
  return (
    <ComingNext
      title="Settings"
      description="Business profile, default terms and password changes arrive in the next release."
    />
  );
}
__IT_EOF__

w 'apps/web/src/app/not-found.tsx' <<'__IT_EOF__'
import type { Metadata } from 'next';
import { NotFoundPage } from '@/components/NotFoundPage';

export const metadata: Metadata = { title: 'Page not found', robots: { index: false } };

export default function NotFound() {
  return <NotFoundPage />;
}
__IT_EOF__

w 'apps/web/src/app/providers.tsx' <<'__IT_EOF__'
'use client';

import type { ReactNode } from 'react';
import { AppRouterCacheProvider } from '@mui/material-nextjs/v15-appRouter';
import { MotionConfig } from 'framer-motion';
import { QueryProvider } from '@invoicetrack/api-client';
import { AppThemeProvider } from '@invoicetrack/ui';
import { AuthProvider } from '@/features/auth/AuthProvider';

export function Providers({ children }: { children: ReactNode }) {
  return (
    <AppRouterCacheProvider options={{ enableCssLayer: true }}>
      <AppThemeProvider>
        <MotionConfig reducedMotion="user">
          <QueryProvider>
            <AuthProvider>{children}</AuthProvider>
          </QueryProvider>
        </MotionConfig>
      </AppThemeProvider>
    </AppRouterCacheProvider>
  );
}
__IT_EOF__

w 'apps/web/src/components/ButtonLink.tsx' <<'__IT_EOF__'
'use client';

import Button, { type ButtonProps } from '@mui/material/Button';
import Link from 'next/link';

export function ButtonLink({ href, ...props }: ButtonProps & { href: string }) {
  return <Button component={Link} href={href} {...props} />;
}
__IT_EOF__

w 'apps/web/src/components/NotFoundPage.tsx' <<'__IT_EOF__'
'use client';

import Box from '@mui/material/Box';
import Typography from '@mui/material/Typography';
import { Logo } from '@invoicetrack/ui';
import { ButtonLink } from '@/components/ButtonLink';
import { ROUTES } from '@/lib/routes';

export function NotFoundPage() {
  return (
    <Box
      component="main"
      sx={{ minHeight: '100dvh', display: 'grid', placeItems: 'center', p: 3, textAlign: 'center' }}
    >
      <Box sx={{ display: 'grid', justifyItems: 'center', gap: 2, maxWidth: 420 }}>
        <Logo />
        <Typography variant="overline" color="primary" sx={{ mt: 2 }}>
          404
        </Typography>
        <Typography variant="h3" component="h1">
          Page not found
        </Typography>
        <Typography color="text.secondary">That page does not exist or has moved.</Typography>
        <ButtonLink href={ROUTES.home} variant="contained" sx={{ mt: 1 }}>
          Back to home
        </ButtonLink>
      </Box>
    </Box>
  );
}
__IT_EOF__

w 'apps/web/src/features/auth/AppHeader.tsx' <<'__IT_EOF__'
'use client';

import type { ReactNode } from 'react';
import Link from 'next/link';
import Box from '@mui/material/Box';
import Container from '@mui/material/Container';
import Paper from '@mui/material/Paper';
import Toolbar from '@mui/material/Toolbar';
import { Logo, ThemeModeToggle } from '@invoicetrack/ui';
import { ROUTES } from '@/lib/routes';
import { site } from '@/lib/site';

export function AppHeader({ action }: { action: ReactNode }) {
  return (
    <Box component="header" sx={{ pt: 2 }}>
      <Container>
        <Paper variant="panel" sx={{ px: 1.5 }}>
          <Toolbar variant="dense" disableGutters sx={{ gap: 1.5 }}>
            <Box sx={{ flexGrow: 1 }}>
              <Link
                href={ROUTES.home}
                aria-label={`${site.name} home`}
                style={{ display: 'inline-flex', color: 'inherit', textDecoration: 'none' }}
              >
                <Logo name={site.name} />
              </Link>
            </Box>
            <ThemeModeToggle />
            {action}
          </Toolbar>
        </Paper>
      </Container>
    </Box>
  );
}
__IT_EOF__

w 'apps/web/src/features/auth/AuthCard.tsx' <<'__IT_EOF__'
'use client';

import type { ReactNode } from 'react';
import Box from '@mui/material/Box';
import Container from '@mui/material/Container';
import Paper from '@mui/material/Paper';
import Typography from '@mui/material/Typography';
import { ButtonLink } from '@/components/ButtonLink';
import { ROUTES } from '@/lib/routes';
import { AppHeader } from './AppHeader';

export interface AuthCardProps {
  title: string;
  description: string;
  children: ReactNode;
}

export function AuthCard({ title, description, children }: AuthCardProps) {
  return (
    <Box sx={{ minHeight: '100dvh', display: 'flex', flexDirection: 'column' }}>
      <AppHeader
        action={
          <ButtonLink href={ROUTES.login} variant="outlined" size="small">
            Log in
          </ButtonLink>
        }
      />
      <Container
        component="main"
        maxWidth="xs"
        sx={{ flex: 1, display: 'grid', alignContent: 'center', py: 4 }}
      >
        <Paper variant="sheet" sx={{ p: { xs: 2.5, sm: 4 }, display: 'grid', gap: 2 }}>
          <Box>
            <Typography variant="h3" component="h1">
              {title}
            </Typography>
            <Typography color="text.secondary" sx={{ mt: 0.75 }}>
              {description}
            </Typography>
          </Box>
          {children}
        </Paper>
      </Container>
    </Box>
  );
}
__IT_EOF__

w 'apps/web/src/features/auth/AuthPage.tsx' <<'__IT_EOF__'
'use client';

import { useEffect, useState, type FormEvent } from 'react';
import NextLink from 'next/link';
import { useRouter } from 'next/navigation';
import CheckCircleRounded from '@mui/icons-material/CheckCircleRounded';
import VisibilityOffOutlined from '@mui/icons-material/VisibilityOffOutlined';
import VisibilityOutlined from '@mui/icons-material/VisibilityOutlined';
import Alert from '@mui/material/Alert';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Container from '@mui/material/Container';
import IconButton from '@mui/material/IconButton';
import InputAdornment from '@mui/material/InputAdornment';
import Link from '@mui/material/Link';
import Paper from '@mui/material/Paper';
import Stack from '@mui/material/Stack';
import TextField from '@mui/material/TextField';
import Typography from '@mui/material/Typography';
import { ButtonLink } from '@/components/ButtonLink';
import { ROUTES } from '@/lib/routes';
import { site } from '@/lib/site';
import { AppHeader } from './AppHeader';
import { useAuth } from './AuthProvider';
import { SlowServerHint } from './SlowServerHint';

const copy = {
  login: {
    title: 'Welcome back',
    body: 'Log in to see what you are owed.',
    submit: 'Log in',
    switchText: `New to ${site.name}?`,
    switchLabel: 'Create an account',
    switchHref: ROUTES.signUp,
    headerLabel: 'Sign up',
  },
  signup: {
    title: 'Create your account',
    body: 'Start sending invoices in a few minutes.',
    submit: 'Create account',
    switchText: 'Already have an account?',
    switchLabel: 'Log in',
    switchHref: ROUTES.login,
    headerLabel: 'Log in',
  },
} as const;

const points = [
  'Invoices your clients can pay in one tap',
  'See who owes what at a glance',
  'Reminders that do the awkward part for you',
];

export function AuthPage({ mode }: { mode: keyof typeof copy }) {
  const text = copy[mode];
  const signup = mode === 'signup';
  const { status, login, signUp } = useAuth();
  const router = useRouter();
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [visible, setVisible] = useState(false);

  useEffect(() => {
    if (status === 'authenticated') router.replace(ROUTES.dashboard);
  }, [status, router]);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    setError(null);
    setBusy(true);
    try {
      const email = String(form.get('email'));
      const password = String(form.get('password'));
      if (signup) await signUp({ email, password, name: String(form.get('name') ?? '') });
      else await login({ email, password });
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Something went wrong. Try again.');
      setBusy(false);
    }
  }

  return (
    <Box sx={{ minHeight: '100dvh', display: 'flex', flexDirection: 'column' }}>
      <AppHeader
        action={
          <ButtonLink href={text.switchHref} variant="outlined" size="small">
            {text.headerLabel}
          </ButtonLink>
        }
      />
      <Container
        component="main"
        sx={{
          flex: 1,
          display: 'grid',
          gap: 3,
          alignContent: 'center',
          gridTemplateColumns: { xs: 'minmax(0,440px)', md: 'minmax(0,440px) minmax(0,520px)' },
          justifyContent: 'center',
          py: 4,
        }}
      >
        <Paper variant="sheet" sx={{ p: { xs: 2.5, sm: 4 } }}>
          <Typography variant="h3" component="h1">
            {text.title}
          </Typography>
          <Typography color="text.secondary" sx={{ mt: 0.75, mb: 3 }}>
            {text.body}
          </Typography>
          <Stack component="form" method="post" onSubmit={submit} spacing={2}>
            {signup && (
              <TextField
                name="name"
                label="Name (optional)"
                autoComplete="name"
                slotProps={{ htmlInput: { maxLength: 80 } }}
              />
            )}
            <TextField name="email" type="email" label="Email" autoComplete="email" required />
            <TextField
              name="password"
              type={visible ? 'text' : 'password'}
              label="Password"
              autoComplete={signup ? 'new-password' : 'current-password'}
              helperText={signup ? 'At least 8 characters' : undefined}
              required
              slotProps={{
                htmlInput: { minLength: signup ? 8 : undefined, maxLength: 72 },
                input: {
                  endAdornment: (
                    <InputAdornment position="end">
                      <IconButton
                        size="small"
                        aria-label={visible ? 'Hide password' : 'Show password'}
                        onClick={() => setVisible((v) => !v)}
                      >
                        {visible ? (
                          <VisibilityOffOutlined fontSize="small" />
                        ) : (
                          <VisibilityOutlined fontSize="small" />
                        )}
                      </IconButton>
                    </InputAdornment>
                  ),
                },
              }}
            />
            {!signup && (
              <Link
                component={NextLink}
                href={ROUTES.forgotPassword}
                variant="body2"
                sx={{ alignSelf: 'flex-end' }}
              >
                Forgot password?
              </Link>
            )}
            {error && <Alert severity="error">{error}</Alert>}
            <SlowServerHint active={busy} />
            <Button
              type="submit"
              variant="contained"
              size="large"
              disabled={busy || status === 'loading'}
            >
              {busy ? 'Please wait...' : text.submit}
            </Button>
          </Stack>
          <Typography variant="body2" color="text.secondary" sx={{ mt: 2.5, textAlign: 'center' }}>
            {text.switchText}{' '}
            <Link component={NextLink} href={text.switchHref}>
              {text.switchLabel}
            </Link>
          </Typography>
        </Paper>

        <Paper
          variant="ink"
          sx={{
            p: 5,
            display: { xs: 'none', md: 'flex' },
            flexDirection: 'column',
            justifyContent: 'center',
            gap: 3,
          }}
        >
          <Typography variant="h2" component="p">
            Send invoices. Get paid on time.
          </Typography>
          <Stack spacing={1.5}>
            {points.map((point) => (
              <Stack key={point} direction="row" spacing={1.5} sx={{ alignItems: 'center' }}>
                <CheckCircleRounded fontSize="small" />
                <Typography>{point}</Typography>
              </Stack>
            ))}
          </Stack>
        </Paper>
      </Container>
    </Box>
  );
}
__IT_EOF__

w 'apps/web/src/features/auth/AuthProvider.tsx' <<'__IT_EOF__'
'use client';

import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useState,
  type ReactNode,
} from 'react';
import { useQueryClient } from '@tanstack/react-query';
import { ApiRequestError, authService, configureHttp } from '@invoicetrack/api-client';
import type { AuthResponse, AuthUser, LoginInput, SignUpInput } from '@invoicetrack/types';
import { clearToken, getToken, setToken } from '@/lib/token';

type Status = 'loading' | 'authenticated' | 'anonymous' | 'unreachable';

interface AuthState {
  user: AuthUser | null;
  status: Status;
  login: (input: LoginInput) => Promise<void>;
  signUp: (input: SignUpInput) => Promise<void>;
  logout: () => void;
  updateUser: (user: AuthUser) => void;
  retry: () => void;
}

const AuthContext = createContext<AuthState | null>(null);

export function AuthProvider({ children }: { children: ReactNode }) {
  const queryClient = useQueryClient();
  const [user, setUser] = useState<AuthUser | null>(null);
  const [status, setStatus] = useState<Status>('loading');
  const [attempt, setAttempt] = useState(0);

  const logout = useCallback(() => {
    clearToken();
    queryClient.clear();
    setUser(null);
    setStatus('anonymous');
  }, [queryClient]);

  useEffect(() => {
    configureHttp({ getToken, onUnauthorized: logout });
    if (!getToken()) {
      setStatus('anonymous');
      return;
    }

    let cancelled = false;
    setStatus('loading');
    authService
      .me()
      .then((me) => {
        if (cancelled) return;
        setUser(me);
        setStatus('authenticated');
      })
      .catch((error: unknown) => {
        if (cancelled) return;
        if (error instanceof ApiRequestError && error.statusCode === 401) logout();
        else setStatus('unreachable');
      });
    return () => {
      cancelled = true;
    };
  }, [attempt, logout]);

  const complete = useCallback(
    (response: AuthResponse) => {
      setToken(response.token);
      queryClient.clear();
      setUser(response.user);
      setStatus('authenticated');
    },
    [queryClient],
  );

  const value = useMemo<AuthState>(
    () => ({
      user,
      status,
      logout,
      updateUser: setUser,
      login: async (input) => complete(await authService.login(input)),
      signUp: async (input) => complete(await authService.signUp(input)),
      retry: () => setAttempt((n) => n + 1),
    }),
    [user, status, logout, complete],
  );

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth(): AuthState {
  const context = useContext(AuthContext);
  if (!context) throw new Error('useAuth must be used inside AuthProvider');
  return context;
}
__IT_EOF__

w 'apps/web/src/features/auth/ForgotPasswordPage.tsx' <<'__IT_EOF__'
'use client';

import { useState, type FormEvent } from 'react';
import Alert from '@mui/material/Alert';
import Button from '@mui/material/Button';
import Stack from '@mui/material/Stack';
import TextField from '@mui/material/TextField';
import { useForgotPassword } from '@invoicetrack/api-client';
import { ButtonLink } from '@/components/ButtonLink';
import { ROUTES } from '@/lib/routes';
import { AuthCard } from './AuthCard';
import { SlowServerHint } from './SlowServerHint';

export function ForgotPasswordPage() {
  const forgot = useForgotPassword();
  const [email, setEmail] = useState('');

  if (forgot.isSuccess) {
    return (
      <AuthCard
        title="Check your email"
        description={`If an account exists for ${email}, a reset link is on its way. It works for 1 hour.`}
      >
        <Alert severity="info">Nothing after a few minutes? Look in your spam folder.</Alert>
        <ButtonLink href={ROUTES.login} variant="contained" size="large">
          Back to log in
        </ButtonLink>
        <Button onClick={() => forgot.reset()}>Use a different email</Button>
      </AuthCard>
    );
  }

  function submit(event: FormEvent) {
    event.preventDefault();
    forgot.mutate({ email: email.trim() });
  }

  return (
    <AuthCard
      title="Forgot your password?"
      description="Enter your email and we will send you a reset link."
    >
      <Stack component="form" method="post" onSubmit={submit} spacing={2}>
        <TextField
          type="email"
          label="Email"
          autoComplete="email"
          value={email}
          onChange={(e) => setEmail(e.target.value)}
          required
        />
        {forgot.error && <Alert severity="error">{forgot.error.message}</Alert>}
        <SlowServerHint active={forgot.isPending} />
        <Button type="submit" variant="contained" size="large" disabled={forgot.isPending}>
          {forgot.isPending ? 'Sending...' : 'Send reset link'}
        </Button>
      </Stack>
    </AuthCard>
  );
}
__IT_EOF__

w 'apps/web/src/features/auth/RequireAuth.tsx' <<'__IT_EOF__'
'use client';

import { useEffect, type ReactNode } from 'react';
import { useRouter } from 'next/navigation';
import Alert from '@mui/material/Alert';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import CircularProgress from '@mui/material/CircularProgress';
import Stack from '@mui/material/Stack';
import { ROUTES } from '@/lib/routes';
import { useAuth } from './AuthProvider';
import { SlowServerHint } from './SlowServerHint';

export function RequireAuth({ children }: { children: ReactNode }) {
  const { status, retry } = useAuth();
  const router = useRouter();

  useEffect(() => {
    if (status === 'anonymous') router.replace(ROUTES.login);
  }, [status, router]);

  if (status === 'authenticated') return <>{children}</>;

  return (
    <Box sx={{ minHeight: '100dvh', display: 'grid', placeItems: 'center', p: 3 }}>
      {status === 'unreachable' ? (
        <Stack spacing={2} sx={{ maxWidth: 420 }}>
          <Alert severity="warning">
            We could not reach the server. You are still signed in. Try again in a moment.
          </Alert>
          <Button variant="contained" onClick={retry}>
            Try again
          </Button>
        </Stack>
      ) : (
        <Stack spacing={2} sx={{ alignItems: 'center' }}>
          <CircularProgress aria-label="Loading your account" />
          <SlowServerHint active={status === 'loading'} />
        </Stack>
      )}
    </Box>
  );
}
__IT_EOF__

w 'apps/web/src/features/auth/ResetPasswordPage.tsx' <<'__IT_EOF__'
'use client';

import { useState, type FormEvent } from 'react';
import { useSearchParams } from 'next/navigation';
import Alert from '@mui/material/Alert';
import Button from '@mui/material/Button';
import Stack from '@mui/material/Stack';
import TextField from '@mui/material/TextField';
import { useResetPassword } from '@invoicetrack/api-client';
import { ButtonLink } from '@/components/ButtonLink';
import { ROUTES } from '@/lib/routes';
import { AuthCard } from './AuthCard';
import { useAuth } from './AuthProvider';
import { SlowServerHint } from './SlowServerHint';

const field = { htmlInput: { minLength: 8, maxLength: 72 } };

export function ResetPasswordPage() {
  const token = useSearchParams().get('token') ?? '';
  const reset = useResetPassword();
  const { logout } = useAuth();
  const [password, setPassword] = useState('');
  const [confirm, setConfirm] = useState('');
  const [mismatch, setMismatch] = useState(false);

  if (!token) {
    return (
      <AuthCard
        title="This link is not valid"
        description="The reset link is missing or incomplete."
      >
        <ButtonLink href={ROUTES.forgotPassword} variant="contained" size="large">
          Request a new link
        </ButtonLink>
      </AuthCard>
    );
  }

  if (reset.isSuccess) {
    return (
      <AuthCard title="Password updated" description="You can now log in with your new password.">
        <ButtonLink href={ROUTES.login} variant="contained" size="large">
          Log in
        </ButtonLink>
      </AuthCard>
    );
  }

  function submit(event: FormEvent) {
    event.preventDefault();
    const differs = password !== confirm;
    setMismatch(differs);
    if (!differs) reset.mutate({ token, password }, { onSuccess: logout });
  }

  return (
    <AuthCard title="Choose a new password" description="Pick something you have not used before.">
      <Stack component="form" method="post" onSubmit={submit} spacing={2}>
        <TextField
          type="password"
          label="New password"
          autoComplete="new-password"
          helperText="At least 8 characters"
          slotProps={field}
          value={password}
          onChange={(e) => setPassword(e.target.value)}
          required
        />
        <TextField
          type="password"
          label="Confirm new password"
          autoComplete="new-password"
          slotProps={field}
          value={confirm}
          onChange={(e) => setConfirm(e.target.value)}
          error={mismatch}
          helperText={mismatch ? 'The passwords do not match' : undefined}
          required
        />
        {reset.error && <Alert severity="error">{reset.error.message}</Alert>}
        <SlowServerHint active={reset.isPending} />
        <Button type="submit" variant="contained" size="large" disabled={reset.isPending}>
          {reset.isPending ? 'Saving...' : 'Reset password'}
        </Button>
        {reset.error && <ButtonLink href={ROUTES.forgotPassword}>Request a new link</ButtonLink>}
      </Stack>
    </AuthCard>
  );
}
__IT_EOF__

w 'apps/web/src/features/auth/SlowServerHint.tsx' <<'__IT_EOF__'
'use client';

import { useEffect, useState } from 'react';
import Alert from '@mui/material/Alert';

export function SlowServerHint({ active }: { active: boolean }) {
  const [slow, setSlow] = useState(false);

  useEffect(() => {
    if (!active) {
      setSlow(false);
      return;
    }
    const timer = window.setTimeout(() => setSlow(true), 4000);
    return () => window.clearTimeout(timer);
  }, [active]);

  return slow ? (
    <Alert severity="info">Waking up the server. The first request can take about a minute.</Alert>
  ) : null;
}
__IT_EOF__

w 'apps/web/src/features/dashboard/ComingNext.tsx' <<'__IT_EOF__'
'use client';

import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import { EmptyState } from '@invoicetrack/ui';
import { ButtonLink } from '@/components/ButtonLink';
import { ROUTES } from '@/lib/routes';
import { PageHeader } from './parts';

export function ComingNext({ title, description }: { title: string; description: string }) {
  return (
    <>
      <PageHeader title={title} />
      <Card>
        <CardContent>
          <EmptyState
            title="Coming in the next release"
            description={description}
            action={
              <ButtonLink href={ROUTES.dashboard} variant="outlined">
                Back to overview
              </ButtonLink>
            }
          />
        </CardContent>
      </Card>
    </>
  );
}
__IT_EOF__

w 'apps/web/src/features/dashboard/DashboardShell.tsx' <<'__IT_EOF__'
'use client';

import { useState, type ReactNode } from 'react';
import Link from 'next/link';
import { usePathname, useRouter } from 'next/navigation';
import DashboardOutlined from '@mui/icons-material/DashboardOutlined';
import LogoutRounded from '@mui/icons-material/LogoutRounded';
import MenuRounded from '@mui/icons-material/MenuRounded';
import PaymentsOutlined from '@mui/icons-material/PaymentsOutlined';
import PeopleAltOutlined from '@mui/icons-material/PeopleAltOutlined';
import ReceiptLongOutlined from '@mui/icons-material/ReceiptLongOutlined';
import SettingsOutlined from '@mui/icons-material/SettingsOutlined';
import Box from '@mui/material/Box';
import Drawer from '@mui/material/Drawer';
import IconButton from '@mui/material/IconButton';
import List from '@mui/material/List';
import ListItemButton from '@mui/material/ListItemButton';
import ListItemIcon from '@mui/material/ListItemIcon';
import ListItemText from '@mui/material/ListItemText';
import Paper from '@mui/material/Paper';
import Stack from '@mui/material/Stack';
import Typography from '@mui/material/Typography';
import { Logo, ThemeModeToggle } from '@invoicetrack/ui';
import { useAuth } from '@/features/auth/AuthProvider';
import { ROUTES } from '@/lib/routes';
import { clearToken } from '@/lib/token';
import { site } from '@/lib/site';

const links = [
  { label: 'Overview', href: ROUTES.dashboard, Icon: DashboardOutlined },
  { label: 'Invoices', href: ROUTES.invoices, Icon: ReceiptLongOutlined },
  { label: 'Clients', href: ROUTES.clients, Icon: PeopleAltOutlined },
  { label: 'Payments', href: ROUTES.payments, Icon: PaymentsOutlined },
  { label: 'Settings', href: ROUTES.settings, Icon: SettingsOutlined },
];

export function DashboardShell({ children }: { children: ReactNode }) {
  const { user, logout } = useAuth();
  const router = useRouter();
  const path = usePathname();
  const [open, setOpen] = useState(false);

  const isActive = (href: string) =>
    href === ROUTES.dashboard ? path === href : path.startsWith(href);
  const title = links.find((link) => isActive(link.href))?.label ?? 'Overview';

  function signOut() {
    // Drop the token now, then leave before the state resets so the guard does not bounce to login
    clearToken();
    router.push(ROUTES.home);
    window.setTimeout(logout, 300);
  }

  const sidebar = (
    <Box sx={{ height: '100%', display: 'flex', flexDirection: 'column', p: 1.5, gap: 2.5 }}>
      <Box sx={{ px: 0.5, pt: 0.5 }}>
        <Link href={ROUTES.dashboard} style={{ color: 'inherit', textDecoration: 'none' }}>
          <Logo name={site.name} />
        </Link>
      </Box>
      <List component="nav" aria-label="Dashboard" disablePadding>
        {links.map(({ label, href, Icon }) => (
          <ListItemButton
            key={href}
            component={Link}
            href={href}
            selected={isActive(href)}
            aria-current={isActive(href) ? 'page' : undefined}
            onClick={() => setOpen(false)}
          >
            <ListItemIcon>
              <Icon fontSize="small" />
            </ListItemIcon>
            <ListItemText primary={label} />
          </ListItemButton>
        ))}
      </List>
      <Box sx={{ mt: 'auto' }}>
        <Paper variant="panel" sx={{ p: 1.5, mb: 1 }}>
          <Typography variant="subtitle2" noWrap>
            {user?.name || 'Your account'}
          </Typography>
          <Typography variant="caption" color="text.secondary" noWrap component="p">
            {user?.email}
          </Typography>
        </Paper>
        <ListItemButton onClick={signOut}>
          <ListItemIcon>
            <LogoutRounded fontSize="small" />
          </ListItemIcon>
          <ListItemText primary="Log out" />
        </ListItemButton>
      </Box>
    </Box>
  );

  return (
    <Box
      sx={{
        display: 'grid',
        gridTemplateColumns: { xs: 'minmax(0, 1fr)', md: '248px minmax(0, 1fr)' },
        minHeight: '100dvh',
      }}
    >
      <Paper
        square
        component="aside"
        sx={{
          display: { xs: 'none', md: 'block' },
          position: 'sticky',
          top: 0,
          height: '100dvh',
          overflowY: 'auto',
          borderRight: 1,
          borderColor: 'divider',
        }}
      >
        {sidebar}
      </Paper>
      <Drawer
        open={open}
        onClose={() => setOpen(false)}
        slotProps={{ paper: { sx: { width: 264 } } }}
      >
        {sidebar}
      </Drawer>
      <Box sx={{ minWidth: 0 }}>
        <Stack
          direction="row"
          spacing={1}
          sx={{
            alignItems: 'center',
            px: { xs: 2, md: 3 },
            py: 1,
            minHeight: 56,
            borderBottom: 1,
            borderColor: 'divider',
            position: 'sticky',
            top: 0,
            zIndex: 10,
            bgcolor: 'background.default',
          }}
        >
          <IconButton
            aria-label="Open menu"
            onClick={() => setOpen(true)}
            sx={{ display: { md: 'none' } }}
          >
            <MenuRounded />
          </IconButton>
          <Typography variant="subtitle2" sx={{ flexGrow: 1 }}>
            {title}
          </Typography>
          <ThemeModeToggle />
        </Stack>
        <Box
          component="main"
          sx={{
            p: { xs: 2, md: 3 },
            display: 'grid',
            gridTemplateColumns: 'minmax(0, 1fr)',
            gap: 3,
            maxWidth: 1280,
            alignContent: 'start',
          }}
        >
          {children}
        </Box>
      </Box>
    </Box>
  );
}
__IT_EOF__

w 'apps/web/src/features/dashboard/IncomeChart.tsx' <<'__IT_EOF__'
'use client';

import Box from '@mui/material/Box';
import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import CardHeader from '@mui/material/CardHeader';
import Typography from '@mui/material/Typography';
import { motion } from 'framer-motion';
import type { MonthlyIncome } from '@invoicetrack/types';
import { tint, vars } from '@invoicetrack/ui';

const thousands = (amount: number) => Math.round(amount / 100 / 1000);

export function IncomeChart({ months }: { months: MonthlyIncome[] }) {
  const peak = Math.max(1, ...months.map((m) => m.amount));
  const total = months.reduce((sum, m) => sum + m.amount, 0);

  return (
    <Card sx={{ height: '100%' }}>
      <CardHeader title="Income by month" subheader="Paid invoices, in thousands of naira" />
      <CardContent>
        {total === 0 ? (
          <Typography color="text.secondary" variant="body2" sx={{ py: 6, textAlign: 'center' }}>
            Paid invoices will show up here.
          </Typography>
        ) : (
          <Box sx={{ display: 'flex', alignItems: 'flex-end', gap: { xs: 1, sm: 2 }, height: 190 }}>
            {months.map((month, i) => {
              const last = i === months.length - 1;
              return (
                <Box
                  key={month.month}
                  sx={{
                    flex: 1,
                    height: '100%',
                    display: 'flex',
                    flexDirection: 'column',
                    justifyContent: 'flex-end',
                    gap: 0.75,
                  }}
                >
                  <Typography
                    variant="caption"
                    color="text.secondary"
                    className="tabular"
                    sx={{ textAlign: 'center' }}
                  >
                    {month.amount ? thousands(month.amount) : '–'}
                  </Typography>
                  <Box
                    component={motion.div}
                    initial={{ scaleY: 0 }}
                    animate={{ scaleY: 1 }}
                    transition={{ duration: 0.7, delay: 0.15 + i * 0.06, ease: [0.22, 1, 0.36, 1] }}
                    sx={(theme) => ({
                      height: `${(month.amount / peak) * 78}%`,
                      minHeight: 6,
                      transformOrigin: 'bottom',
                      borderRadius: '8px 8px 4px 4px',
                      bgcolor: last ? 'primary.main' : tint(vars(theme).palette.primary.main, 28),
                    })}
                  />
                  <Typography variant="caption" color="text.secondary" sx={{ textAlign: 'center' }}>
                    {month.label}
                  </Typography>
                </Box>
              );
            })}
          </Box>
        )}
      </CardContent>
    </Card>
  );
}
__IT_EOF__

w 'apps/web/src/features/dashboard/OverviewPage.tsx' <<'__IT_EOF__'
'use client';

import AccountBalanceWalletOutlined from '@mui/icons-material/AccountBalanceWalletOutlined';
import AddRounded from '@mui/icons-material/AddRounded';
import CheckCircleOutline from '@mui/icons-material/CheckCircleOutline';
import DeleteOutlineRounded from '@mui/icons-material/DeleteOutlineRounded';
import ReceiptLongOutlined from '@mui/icons-material/ReceiptLongOutlined';
import ScheduleRounded from '@mui/icons-material/ScheduleRounded';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import Skeleton from '@mui/material/Skeleton';
import {
  getErrorMessage,
  useClearSampleInvoices,
  useCreateSampleSet,
  useDashboardSummary,
} from '@invoicetrack/api-client';
import { EmptyState, useToast } from '@invoicetrack/ui';
import { formatMoneyWhole } from '@invoicetrack/utils';
import { ButtonLink } from '@/components/ButtonLink';
import { useAuth } from '@/features/auth/AuthProvider';
import { ROUTES } from '@/lib/routes';
import { IncomeChart } from './IncomeChart';
import { PageHeader, QueryError } from './parts';
import { RecentInvoices } from './RecentInvoices';
import { StatCard } from './StatCard';
import { StatusBreakdown } from './StatusBreakdown';

function greeting(name?: string | null): string {
  const hour = new Date().getHours();
  const part = hour < 12 ? 'Good morning' : hour < 18 ? 'Good afternoon' : 'Good evening';
  const first = name?.trim().split(/\s+/)[0];
  return first ? `${part}, ${first}` : part;
}

function LoadingState() {
  return (
    <>
      <Box
        sx={{
          display: 'grid',
          gap: 2,
          gridTemplateColumns: { xs: 'repeat(2, minmax(0, 1fr))', lg: 'repeat(4, minmax(0, 1fr))' },
        }}
      >
        {[0, 1, 2, 3].map((i) => (
          <Skeleton key={i} variant="rounded" height={104} />
        ))}
      </Box>
      <Box sx={{ display: 'grid', gap: 2, gridTemplateColumns: { xs: '1fr', lg: '1.5fr 1fr' } }}>
        <Skeleton variant="rounded" height={290} />
        <Skeleton variant="rounded" height={290} />
      </Box>
      <Skeleton variant="rounded" height={260} />
    </>
  );
}

export function OverviewPage() {
  const { user } = useAuth();
  const toast = useToast();
  const summary = useDashboardSummary();
  const load = useCreateSampleSet();
  const clear = useClearSampleInvoices();

  const loadSamples = () =>
    load.mutate(undefined, {
      onSuccess: ({ created }) => toast.success(`Added ${created} sample invoices`),
      onError: (error) => toast.error(getErrorMessage(error)),
    });

  const clearSamples = () =>
    clear.mutate(undefined, {
      onSuccess: ({ deleted }) => toast.info(`Removed ${deleted} invoices`),
      onError: (error) => toast.error(getErrorMessage(error)),
    });

  const data = summary.data;
  const empty = data?.invoiceCount === 0;
  const money = (amount: number) => formatMoneyWhole(amount, data?.currency);

  return (
    <>
      <PageHeader
        title={greeting(user?.name)}
        subtitle="Here is where your invoices and payments stand."
        action={
          <>
            {data && !empty && (
              <Button
                variant="outlined"
                startIcon={<DeleteOutlineRounded />}
                onClick={clearSamples}
                disabled={clear.isPending}
              >
                Clear sample data
              </Button>
            )}
            <ButtonLink href={ROUTES.invoices} variant="contained" startIcon={<AddRounded />}>
              New invoice
            </ButtonLink>
          </>
        }
      />

      {summary.isPending && <LoadingState />}

      {summary.isError && (
        <QueryError
          message={getErrorMessage(summary.error, 'Could not load your dashboard')}
          onRetry={() => void summary.refetch()}
        />
      )}

      {data && (
        <>
          <Box
            sx={{
              display: 'grid',
              gap: 2,
              gridTemplateColumns: {
                xs: 'repeat(2, minmax(0, 1fr))',
                lg: 'repeat(4, minmax(0, 1fr))',
              },
            }}
          >
            <StatCard
              index={0}
              label="Outstanding"
              value={money(data.outstanding)}
              hint="Still to be paid"
              icon={<AccountBalanceWalletOutlined fontSize="small" />}
            />
            <StatCard
              index={1}
              tone="error"
              label="Overdue"
              value={money(data.overdue)}
              hint={`${data.overdueCount} invoice${data.overdueCount === 1 ? '' : 's'} late`}
              icon={<ScheduleRounded fontSize="small" />}
            />
            <StatCard
              index={2}
              tone="success"
              label="Paid this month"
              value={money(data.paidThisMonth)}
              hint="Collected so far"
              icon={<CheckCircleOutline fontSize="small" />}
            />
            <StatCard
              index={3}
              tone="info"
              label="Invoices"
              value={String(data.invoiceCount)}
              hint="All time"
              icon={<ReceiptLongOutlined fontSize="small" />}
            />
          </Box>

          {empty ? (
            <Card>
              <CardContent>
                <EmptyState
                  title="No invoices yet"
                  description="Invoice creation arrives in the next release. Until then, load sample invoices to see the dashboard with data."
                  action={
                    <Button variant="contained" onClick={loadSamples} disabled={load.isPending}>
                      {load.isPending ? 'Loading...' : 'Load sample data'}
                    </Button>
                  }
                />
              </CardContent>
            </Card>
          ) : (
            <>
              <Box
                sx={{
                  display: 'grid',
                  gap: 2,
                  gridTemplateColumns: { xs: 'minmax(0, 1fr)', lg: '1.5fr 1fr' },
                }}
              >
                <IncomeChart months={data.monthly} />
                <StatusBreakdown counts={data.byStatus} />
              </Box>
              <RecentInvoices invoices={data.recent} />
            </>
          )}
        </>
      )}
    </>
  );
}
__IT_EOF__

w 'apps/web/src/features/dashboard/RecentInvoices.tsx' <<'__IT_EOF__'
'use client';

import Link from 'next/link';
import Button from '@mui/material/Button';
import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import CardHeader from '@mui/material/CardHeader';
import Table from '@mui/material/Table';
import TableBody from '@mui/material/TableBody';
import TableCell from '@mui/material/TableCell';
import TableContainer from '@mui/material/TableContainer';
import TableHead from '@mui/material/TableHead';
import TableRow from '@mui/material/TableRow';
import Typography from '@mui/material/Typography';
import type { Invoice } from '@invoicetrack/types';
import { StatusChip } from '@invoicetrack/ui';
import { formatDate, formatMoney } from '@invoicetrack/utils';
import { ROUTES } from '@/lib/routes';

export function RecentInvoices({ invoices }: { invoices: Invoice[] }) {
  return (
    <Card>
      <CardHeader
        title="Recent invoices"
        subheader="Your five newest"
        action={
          <Button component={Link} href={ROUTES.invoices} size="small" variant="outlined">
            View all
          </Button>
        }
      />
      <CardContent>
        {invoices.length === 0 ? (
          <Typography color="text.secondary" variant="body2">
            Nothing here yet.
          </Typography>
        ) : (
          <TableContainer>
            <Table size="small">
              <TableHead>
                <TableRow>
                  <TableCell>Number</TableCell>
                  <TableCell>Client</TableCell>
                  <TableCell>Due</TableCell>
                  <TableCell>Status</TableCell>
                  <TableCell align="right">Amount</TableCell>
                </TableRow>
              </TableHead>
              <TableBody>
                {invoices.map((invoice) => (
                  <TableRow key={invoice.id} hover>
                    <TableCell sx={{ fontWeight: 600 }}>{invoice.number}</TableCell>
                    <TableCell>{invoice.clientName}</TableCell>
                    <TableCell>{formatDate(invoice.dueAt)}</TableCell>
                    <TableCell>
                      <StatusChip status={invoice.status} />
                    </TableCell>
                    <TableCell align="right" className="tabular">
                      {formatMoney(invoice.amount, invoice.currency)}
                    </TableCell>
                  </TableRow>
                ))}
              </TableBody>
            </Table>
          </TableContainer>
        )}
      </CardContent>
    </Card>
  );
}
__IT_EOF__

w 'apps/web/src/features/dashboard/StatCard.tsx' <<'__IT_EOF__'
'use client';

import type { ReactNode } from 'react';
import Box from '@mui/material/Box';
import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import Typography from '@mui/material/Typography';
import { motion } from 'framer-motion';
import { tint, vars } from '@invoicetrack/ui';

export interface StatCardProps {
  label: string;
  value: string;
  hint: string;
  icon: ReactNode;
  tone?: 'primary' | 'error' | 'success' | 'info';
  index?: number;
}

export function StatCard({ label, value, hint, icon, tone = 'primary', index = 0 }: StatCardProps) {
  return (
    <motion.div
      initial={{ opacity: 0, y: 14 }}
      animate={{ opacity: 1, y: 0 }}
      transition={{ duration: 0.45, delay: index * 0.07, ease: [0.22, 1, 0.36, 1] }}
    >
      <Card sx={{ height: '100%' }}>
        <CardContent
          sx={{
            display: 'flex',
            gap: 2,
            alignItems: 'flex-start',
            justifyContent: 'space-between',
          }}
        >
          <Box sx={{ minWidth: 0 }}>
            <Typography variant="body2" color="text.secondary">
              {label}
            </Typography>
            <Typography
              variant="h3"
              component="p"
              className="tabular"
              noWrap
              sx={{ mt: 0.75, fontSize: { xs: '1.25rem', sm: '1.5rem' } }}
            >
              {value}
            </Typography>
            <Typography variant="caption" color="text.secondary">
              {hint}
            </Typography>
          </Box>
          <Box
            sx={(theme) => ({
              flexShrink: 0,
              display: { xs: 'none', sm: 'grid' },
              placeItems: 'center',
              width: 40,
              height: 40,
              borderRadius: 2.5,
              color: `${tone}.main`,
              bgcolor: tint(vars(theme).palette[tone].main, 13),
            })}
          >
            {icon}
          </Box>
        </CardContent>
      </Card>
    </motion.div>
  );
}
__IT_EOF__

w 'apps/web/src/features/dashboard/StatusBreakdown.tsx' <<'__IT_EOF__'
'use client';

import Box from '@mui/material/Box';
import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import CardHeader from '@mui/material/CardHeader';
import Stack from '@mui/material/Stack';
import Typography from '@mui/material/Typography';
import { motion } from 'framer-motion';
import { INVOICE_STATUSES, type InvoiceStatus } from '@invoicetrack/types';
import { titleCase } from '@invoicetrack/utils';

const colors: Record<InvoiceStatus, string> = {
  DRAFT: 'text.disabled',
  SENT: 'info.main',
  PARTIALLY_PAID: 'warning.main',
  PAID: 'success.main',
  OVERDUE: 'error.main',
  VOID: 'divider',
};

export function StatusBreakdown({ counts }: { counts: Record<InvoiceStatus, number> }) {
  const total = INVOICE_STATUSES.reduce((sum, status) => sum + counts[status], 0);

  return (
    <Card sx={{ height: '100%' }}>
      <CardHeader
        title="By status"
        subheader={`${total} invoice${total === 1 ? '' : 's'} in total`}
      />
      <CardContent>
        <Stack spacing={1.75}>
          {INVOICE_STATUSES.map((status, i) => (
            <Box key={status}>
              <Stack direction="row" sx={{ justifyContent: 'space-between', mb: 0.5 }}>
                <Typography variant="body2">{titleCase(status)}</Typography>
                <Typography variant="body2" className="tabular" sx={{ fontWeight: 650 }}>
                  {counts[status]}
                </Typography>
              </Stack>
              <Box sx={{ height: 6, borderRadius: 3, bgcolor: 'action.hover', overflow: 'hidden' }}>
                <Box
                  component={motion.div}
                  initial={{ width: 0 }}
                  animate={{ width: total ? `${(counts[status] / total) * 100}%` : 0 }}
                  transition={{ duration: 0.7, delay: 0.2 + i * 0.05, ease: [0.22, 1, 0.36, 1] }}
                  sx={{ height: '100%', borderRadius: 3, bgcolor: colors[status] }}
                />
              </Box>
            </Box>
          ))}
        </Stack>
      </CardContent>
    </Card>
  );
}
__IT_EOF__

w 'apps/web/src/features/dashboard/parts.tsx' <<'__IT_EOF__'
'use client';

import type { ReactNode } from 'react';
import Alert from '@mui/material/Alert';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Stack from '@mui/material/Stack';
import Typography from '@mui/material/Typography';

export interface PageHeaderProps {
  title: string;
  subtitle?: string;
  action?: ReactNode;
}

export function PageHeader({ title, subtitle, action }: PageHeaderProps) {
  return (
    <Stack
      direction={{ xs: 'column', sm: 'row' }}
      spacing={2}
      sx={{ justifyContent: 'space-between', alignItems: { sm: 'center' } }}
    >
      <Box>
        <Typography variant="h3" component="h1">
          {title}
        </Typography>
        {subtitle && (
          <Typography color="text.secondary" sx={{ mt: 0.5 }}>
            {subtitle}
          </Typography>
        )}
      </Box>
      {action && (
        <Stack direction="row" spacing={1}>
          {action}
        </Stack>
      )}
    </Stack>
  );
}

export function QueryError({ message, onRetry }: { message: string; onRetry: () => void }) {
  return (
    <Alert
      severity="error"
      action={
        <Button color="inherit" size="small" onClick={onRetry}>
          Try again
        </Button>
      }
    >
      {message}
    </Alert>
  );
}
__IT_EOF__

w 'apps/web/src/features/starter/StarterPage.tsx' <<'__IT_EOF__'
'use client';

import Box from '@mui/material/Box';
import Stack from '@mui/material/Stack';
import Typography from '@mui/material/Typography';
import { Logo, PageContainer, ThemeModeToggle } from '@invoicetrack/ui';
import { ApiStatusCard } from './ApiStatusCard';
import { ComponentsCard } from './ComponentsCard';
import { LinksCard } from './LinksCard';

export function StarterPage() {
  return (
    <PageContainer>
      <Stack direction="row" justifyContent="space-between" alignItems="center">
        <Logo />
        <ThemeModeToggle />
      </Stack>

      <Box>
        <Typography variant="overline" color="primary">
          Starter
        </Typography>
        <Typography variant="h2" component="h1" sx={{ mt: 0.5, mb: 1 }}>
          Everything is wired up
        </Typography>
        <Typography variant="subtitle1" color="text.secondary" sx={{ maxWidth: 560 }}>
          The web app, the API and the database are talking to each other. This page goes away once
          the landing page lands.
        </Typography>
      </Box>

      <Box
        sx={{
          display: 'grid',
          gap: 3,
          gridTemplateColumns: { xs: '1fr', md: 'repeat(2, 1fr)' },
          alignItems: 'start',
        }}
      >
        <ApiStatusCard />
        <LinksCard />
      </Box>

      <ComponentsCard />
    </PageContainer>
  );
}
__IT_EOF__

w 'apps/web/src/lib/routes.ts' <<'__IT_EOF__'
export const ROUTES = {
  home: '/',
  login: '/login',
  signUp: '/signup',
  forgotPassword: '/forgot-password',
  resetPassword: '/reset-password',
  status: '/status',
  dashboard: '/dashboard',
  invoices: '/dashboard/invoices',
  clients: '/dashboard/clients',
  payments: '/dashboard/payments',
  settings: '/dashboard/settings',
} as const;
__IT_EOF__

w 'apps/web/src/lib/token.ts' <<'__IT_EOF__'
const KEY = 'invoicetrack.token';

export function getToken(): string | null {
  try {
    return window.localStorage.getItem(KEY);
  } catch {
    return null;
  }
}

export function setToken(token: string): void {
  try {
    window.localStorage.setItem(KEY, token);
  } catch {
    // The session lasts until the tab closes
  }
}

export function clearToken(): void {
  try {
    window.localStorage.removeItem(KEY);
  } catch {
    // Storage is unavailable
  }
}
__IT_EOF__

w 'packages/api-client/src/hooks/useAccount.ts' <<'__IT_EOF__'
import { useMutation } from '@tanstack/react-query';
import type { ForgotPasswordInput, ResetPasswordInput } from '@invoicetrack/types';
import { authService } from '../services/auth.service';

export function useForgotPassword() {
  return useMutation({
    mutationFn: (input: ForgotPasswordInput) => authService.forgotPassword(input),
  });
}

export function useResetPassword() {
  return useMutation({
    mutationFn: (input: ResetPasswordInput) => authService.resetPassword(input),
  });
}
__IT_EOF__

w 'packages/api-client/src/hooks/useDashboard.ts' <<'__IT_EOF__'
import { useQuery } from '@tanstack/react-query';
import { dashboardService } from '../services/dashboard.service';
import { queryKeys } from '../query-keys';

export function useDashboardSummary() {
  return useQuery({
    queryKey: queryKeys.dashboard,
    queryFn: dashboardService.summary,
    staleTime: 30_000,
  });
}
__IT_EOF__

w 'packages/api-client/src/hooks/useInvoices.ts' <<'__IT_EOF__'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { invoicesService } from '../services/invoices.service';
import { queryKeys } from '../query-keys';

export function useInvoices(page = 1, pageSize = 10) {
  return useQuery({
    queryKey: queryKeys.invoices.list(page, pageSize),
    queryFn: () => invoicesService.list(page, pageSize),
  });
}

function useInvalidateInvoices() {
  const queryClient = useQueryClient();
  return () =>
    Promise.all([
      queryClient.invalidateQueries({ queryKey: queryKeys.invoices.all }),
      queryClient.invalidateQueries({ queryKey: queryKeys.dashboard }),
    ]);
}

export function useCreateSampleInvoice() {
  const invalidate = useInvalidateInvoices();
  return useMutation({ mutationFn: invoicesService.createSample, onSuccess: invalidate });
}

export function useCreateSampleSet() {
  const invalidate = useInvalidateInvoices();
  return useMutation({ mutationFn: invoicesService.createSampleSet, onSuccess: invalidate });
}

export function useClearSampleInvoices() {
  const invalidate = useInvalidateInvoices();
  return useMutation({ mutationFn: invoicesService.clearSamples, onSuccess: invalidate });
}
__IT_EOF__

w 'packages/api-client/src/http.ts' <<'__IT_EOF__'
import axios, { type AxiosError, type AxiosInstance } from 'axios';
import type { ApiError } from '@invoicetrack/types';

let instance: AxiosInstance | null = null;

export class ApiRequestError extends Error {
  constructor(
    message: string,
    public readonly statusCode: number,
    public readonly details?: unknown,
    public readonly code?: string,
  ) {
    super(message);
    this.name = 'ApiRequestError';
  }
}

export interface HttpOptions {
  baseURL?: string;
  getToken?: () => string | null;
  onUnauthorized?: () => void;
}

// The API address is fixed at build time, only development may assume a local one
export function resolveApiUrl(value = process.env.NEXT_PUBLIC_API_URL): string {
  const url = value?.trim().replace(/\/+$/, '');
  if (url) return url;
  return process.env.NODE_ENV === 'production' ? '' : 'http://localhost:4000/api';
}

function toRequestError(error: AxiosError<ApiError>, baseURL: string): ApiRequestError {
  const { response } = error;
  if (!response) {
    const timedOut = error.code === 'ECONNABORTED' || error.code === 'ETIMEDOUT';
    return new ApiRequestError(
      timedOut
        ? `The server at ${baseURL} took too long to answer. It may still be waking up. Try again.`
        : `No answer from ${baseURL}. Check your connection. If you manage this site, check that the API is running and that CORS_ORIGIN includes this website.`,
      0,
      undefined,
      timedOut ? 'TIMEOUT' : 'NETWORK_ERROR',
    );
  }
  const body = response.data;
  const first = Array.isArray(body?.details) ? String(body.details[0]) : undefined;
  return new ApiRequestError(
    first ??
      body?.message ??
      `The server at ${baseURL} answered ${response.status} without details. Check that the API address ends in /api.`,
    response.status,
    body?.details,
    body?.code,
  );
}

export function createHttp({ baseURL, getToken, onUnauthorized }: HttpOptions = {}): AxiosInstance {
  const url = baseURL ?? resolveApiUrl();
  const http = axios.create({
    baseURL: url,
    timeout: 15_000,
    headers: { 'Content-Type': 'application/json' },
  });

  http.interceptors.request.use((config) => {
    if (!url) {
      throw new ApiRequestError(
        'This website has no API address. Set NEXT_PUBLIC_API_URL in the hosting settings and redeploy.',
        0,
        undefined,
        'API_URL_MISSING',
      );
    }
    const token = getToken?.();
    if (token) config.headers.Authorization = `Bearer ${token}`;
    return config;
  });

  http.interceptors.response.use(
    (response) => response,
    (error: unknown) => {
      if (axios.isAxiosError<ApiError>(error)) {
        if (error.response?.status === 401 && getToken?.()) onUnauthorized?.();
        throw toRequestError(error, url);
      }
      throw error;
    },
  );

  return http;
}

export function configureHttp(options: HttpOptions): AxiosInstance {
  instance = createHttp(options);
  return instance;
}

export function getHttp(): AxiosInstance {
  instance ??= createHttp();
  return instance;
}

export function getErrorMessage(error: unknown, fallback = 'Something went wrong'): string {
  return error instanceof Error && error.message ? error.message : fallback;
}
__IT_EOF__

w 'packages/api-client/src/index.ts' <<'__IT_EOF__'
export * from './http';
export * from './query-keys';
export * from './QueryProvider';
export * from './services/auth.service';
export * from './services/dashboard.service';
export * from './services/health.service';
export * from './services/invoices.service';
export * from './hooks/useAccount';
export * from './hooks/useDashboard';
export * from './hooks/useHealth';
export * from './hooks/useInvoices';
__IT_EOF__

w 'packages/api-client/src/query-keys.ts' <<'__IT_EOF__'
export const queryKeys = {
  health: ['health'] as const,
  dbHealth: ['health', 'db'] as const,
  dashboard: ['dashboard'] as const,
  invoices: {
    all: ['invoices'] as const,
    list: (page: number, pageSize: number) => ['invoices', 'list', page, pageSize] as const,
  },
};
__IT_EOF__

w 'packages/api-client/src/services/auth.service.ts' <<'__IT_EOF__'
import type {
  ApiResponse,
  AuthResponse,
  AuthUser,
  ForgotPasswordInput,
  LoginInput,
  ResetPasswordInput,
  SignUpInput,
} from '@invoicetrack/types';
import { getHttp } from '../http';

// The first request after idle can wait on Render waking up
const WAKE = { timeout: 75_000 };

export const authService = {
  async signUp(input: SignUpInput): Promise<AuthResponse> {
    const { data } = await getHttp().post<ApiResponse<AuthResponse>>('/auth/signup', input, WAKE);
    return data.data;
  },

  async login(input: LoginInput): Promise<AuthResponse> {
    const { data } = await getHttp().post<ApiResponse<AuthResponse>>('/auth/login', input, WAKE);
    return data.data;
  },

  async me(): Promise<AuthUser> {
    const { data } = await getHttp().get<ApiResponse<AuthUser>>('/auth/me', WAKE);
    return data.data;
  },

  async forgotPassword(input: ForgotPasswordInput): Promise<{ sent: true }> {
    const { data } = await getHttp().post<ApiResponse<{ sent: true }>>(
      '/auth/forgot-password',
      input,
      WAKE,
    );
    return data.data;
  },

  async resetPassword(input: ResetPasswordInput): Promise<{ reset: true }> {
    const { data } = await getHttp().post<ApiResponse<{ reset: true }>>(
      '/auth/reset-password',
      input,
      WAKE,
    );
    return data.data;
  },
};
__IT_EOF__

w 'packages/api-client/src/services/dashboard.service.ts' <<'__IT_EOF__'
import type { ApiResponse, DashboardSummary } from '@invoicetrack/types';
import { getHttp } from '../http';

export const dashboardService = {
  async summary(): Promise<DashboardSummary> {
    const { data } = await getHttp().get<ApiResponse<DashboardSummary>>('/dashboard/summary');
    return data.data;
  },
};
__IT_EOF__

w 'packages/api-client/src/services/invoices.service.ts' <<'__IT_EOF__'
import type { ApiResponse, Invoice, PaginatedResult } from '@invoicetrack/types';
import { getHttp } from '../http';

export const invoicesService = {
  async list(page = 1, pageSize = 10): Promise<PaginatedResult<Invoice>> {
    const { data } = await getHttp().get<ApiResponse<PaginatedResult<Invoice>>>('/invoices', {
      params: { page, pageSize },
    });
    return data.data;
  },

  async createSample(): Promise<Invoice> {
    const { data } = await getHttp().post<ApiResponse<Invoice>>('/invoices/sample');
    return data.data;
  },

  async createSampleSet(): Promise<{ created: number }> {
    const { data } = await getHttp().post<ApiResponse<{ created: number }>>('/invoices/samples');
    return data.data;
  },

  async clearSamples(): Promise<{ deleted: number }> {
    const { data } = await getHttp().delete<ApiResponse<{ deleted: number }>>('/invoices/samples');
    return data.data;
  },
};
__IT_EOF__

w 'packages/types/src/api.ts' <<'__IT_EOF__'
export interface ApiResponse<T> {
  success: true;
  data: T;
}

export interface ApiError {
  success: false;
  statusCode: number;
  code?: string;
  message: string;
  details?: unknown;
}

export interface PaginatedResult<T> {
  items: T[];
  total: number;
  page: number;
  pageSize: number;
}

export interface PaginationQuery {
  page?: number;
  pageSize?: number;
}
__IT_EOF__

w 'packages/types/src/auth.ts' <<'__IT_EOF__'
export interface AuthUser {
  id: string;
  email: string;
  name: string | null;
}

export interface SignUpInput {
  email: string;
  password: string;
  name?: string;
}

export interface LoginInput {
  email: string;
  password: string;
}

export interface AuthResponse {
  token: string;
  user: AuthUser;
}

export interface ForgotPasswordInput {
  email: string;
}

export interface ResetPasswordInput {
  token: string;
  password: string;
}
__IT_EOF__

w 'packages/types/src/dashboard.ts' <<'__IT_EOF__'
import type { Invoice, InvoiceStatus } from './invoice';

export interface MonthlyIncome {
  month: string;
  label: string;
  amount: number;
}

// Money fields are in minor units (kobo)
export interface DashboardSummary {
  currency: string;
  outstanding: number;
  overdue: number;
  overdueCount: number;
  paidThisMonth: number;
  invoiceCount: number;
  byStatus: Record<InvoiceStatus, number>;
  monthly: MonthlyIncome[];
  recent: Invoice[];
}
__IT_EOF__

w 'packages/types/src/index.ts' <<'__IT_EOF__'
export * from './api';
export * from './auth';
export * from './dashboard';
export * from './health';
export * from './invoice';
__IT_EOF__

w 'packages/types/src/invoice.ts' <<'__IT_EOF__'
export const INVOICE_STATUSES = [
  'DRAFT',
  'SENT',
  'PARTIALLY_PAID',
  'PAID',
  'OVERDUE',
  'VOID',
] as const;

export type InvoiceStatus = (typeof INVOICE_STATUSES)[number];

// Amounts are stored in minor units (kobo, cents)
export interface Invoice {
  id: string;
  number: string;
  clientName: string;
  currency: string;
  amount: number;
  amountPaid: number;
  status: InvoiceStatus;
  issuedAt: string;
  dueAt: string;
  paidAt: string | null;
  createdAt: string;
}
__IT_EOF__

w 'packages/ui/src/theme/index.ts' <<'__IT_EOF__'
export * from './theme';
export * from './tokens';
export * from './AppThemeProvider';
__IT_EOF__

w 'packages/ui/src/theme/theme.ts' <<'__IT_EOF__'
import { createTheme, type Shadows } from '@mui/material/styles';

declare module '@mui/material/Paper' {
  interface PaperPropsVariantOverrides {
    sheet: true;
    panel: true;
    ink: true;
  }
}

const fontFamily =
  '"Inter Variable", Inter, system-ui, -apple-system, "Segoe UI", Roboto, sans-serif';

const shadows = [...createTheme().shadows] as Shadows;
shadows[1] = '0 1px 2px rgba(16, 24, 40, 0.06)';
shadows[2] = '0 2px 6px rgba(16, 24, 40, 0.08)';
shadows[8] = '0 12px 28px rgba(16, 24, 40, 0.14)';

export const theme = createTheme({
  cssVariables: { colorSchemeSelector: 'data' },
  colorSchemes: {
    light: {
      palette: {
        primary: { main: '#0f766e', light: '#14b8a6', dark: '#115e59', contrastText: '#ffffff' },
        secondary: { main: '#4f46e5', contrastText: '#ffffff' },
        success: { main: '#15803d' },
        warning: { main: '#b45309' },
        error: { main: '#b91c1c' },
        info: { main: '#1d4ed8' },
        background: { default: '#f6f7f9', paper: '#ffffff' },
        text: { primary: '#101828', secondary: '#475467', disabled: '#98a2b3' },
        divider: '#e4e7ec',
      },
    },
    dark: {
      palette: {
        primary: { main: '#2dd4bf', light: '#5eead4', dark: '#14b8a6', contrastText: '#04201d' },
        secondary: { main: '#a5b4fc', contrastText: '#12123a' },
        success: { main: '#4ade80' },
        warning: { main: '#fbbf24' },
        error: { main: '#f87171' },
        info: { main: '#7aa2ff' },
        background: { default: '#0b0f14', paper: '#121821' },
        text: { primary: '#eef1f5', secondary: '#9aa4b2', disabled: '#5d6877' },
        divider: '#1f2835',
      },
    },
  },
  typography: {
    fontFamily,
    h1: { fontSize: '2.75rem', fontWeight: 700, letterSpacing: '-0.03em', lineHeight: 1.1 },
    h2: { fontSize: '2rem', fontWeight: 700, letterSpacing: '-0.025em', lineHeight: 1.2 },
    h3: { fontSize: '1.5rem', fontWeight: 650, letterSpacing: '-0.02em', lineHeight: 1.25 },
    h4: { fontSize: '1.25rem', fontWeight: 650, letterSpacing: '-0.015em' },
    h5: { fontSize: '1.0625rem', fontWeight: 650, letterSpacing: '-0.01em' },
    h6: { fontSize: '0.9375rem', fontWeight: 650 },
    subtitle1: { fontSize: '1rem', lineHeight: 1.6 },
    subtitle2: { fontSize: '0.8125rem', fontWeight: 600, letterSpacing: '0.02em' },
    body1: { fontSize: '0.9375rem', lineHeight: 1.6 },
    body2: { fontSize: '0.8125rem', lineHeight: 1.55 },
    caption: { fontSize: '0.75rem', letterSpacing: '0.01em' },
    overline: { fontSize: '0.6875rem', fontWeight: 650, letterSpacing: '0.08em' },
    button: { textTransform: 'none', fontWeight: 600, letterSpacing: 0 },
  },
  shape: { borderRadius: 10 },
  shadows,
  components: {
    MuiCssBaseline: {
      styleOverrides: {
        body: {
          fontFeatureSettings: '"cv11", "ss01"',
          WebkitFontSmoothing: 'antialiased',
          MozOsxFontSmoothing: 'grayscale',
        },
        '::selection': { backgroundColor: 'var(--mui-palette-primary-main)', color: '#fff' },
        '.tabular': { fontVariantNumeric: 'tabular-nums' },
        html: {
          scrollBehavior: 'smooth',
          '--logo-tile': '#23201c',
          '--logo-letter': '#fffdf9',
          '--logo-accent': '#f4701f',
          '@media (prefers-reduced-motion: reduce)': { scrollBehavior: 'auto' },
        },
        '[data-mui-color-scheme="dark"]': { '--logo-tile': '#eef1f5', '--logo-letter': '#0b0f14' },
      },
    },
    MuiButtonBase: { defaultProps: { disableRipple: true } },
    MuiButton: {
      defaultProps: { disableElevation: true },
      styleOverrides: {
        root: ({ theme }) => ({
          borderRadius: 9,
          padding: '7px 16px',
          transition: theme.transitions.create(['background-color', 'border-color', 'box-shadow']),
          '&.Mui-focusVisible': {
            outline: `2px solid ${(theme.vars ?? theme).palette.primary.main}`,
            outlineOffset: 2,
          },
        }),
        sizeSmall: { padding: '4px 12px', fontSize: '0.8125rem' },
        sizeLarge: { padding: '10px 22px', fontSize: '1rem' },
        outlined: ({ theme }) => ({
          borderColor: (theme.vars ?? theme).palette.divider,
          color: (theme.vars ?? theme).palette.text.primary,
          '&:hover': {
            borderColor: (theme.vars ?? theme).palette.text.disabled,
            backgroundColor: (theme.vars ?? theme).palette.action.hover,
          },
        }),
      },
    },
    MuiIconButton: {
      styleOverrides: { root: { borderRadius: 9 } },
    },
    MuiPaper: {
      defaultProps: { elevation: 0 },
      styleOverrides: { root: { backgroundImage: 'none' } },
      variants: [
        {
          props: { variant: 'panel' },
          style: ({ theme }) => ({
            borderRadius: 16,
            border: `1px solid ${(theme.vars ?? theme).palette.divider}`,
            backgroundColor: (theme.vars ?? theme).palette.background.paper,
          }),
        },
        {
          props: { variant: 'sheet' },
          style: ({ theme }) => ({
            borderRadius: 14,
            border: `1px solid ${(theme.vars ?? theme).palette.divider}`,
            backgroundColor: (theme.vars ?? theme).palette.background.paper,
            boxShadow: theme.shadows[8],
          }),
        },
        {
          props: { variant: 'ink' },
          style: ({ theme }) => ({
            borderRadius: 20,
            color: (theme.vars ?? theme).palette.primary.contrastText,
            backgroundColor: (theme.vars ?? theme).palette.primary.dark,
          }),
        },
      ],
    },
    MuiCard: {
      defaultProps: { variant: 'outlined' },
      styleOverrides: {
        root: ({ theme }) => ({
          borderRadius: 14,
          borderColor: (theme.vars ?? theme).palette.divider,
          boxShadow: theme.shadows[1],
        }),
      },
    },
    MuiCardHeader: {
      styleOverrides: {
        root: { padding: '18px 22px 6px', flexWrap: 'wrap', gap: 12 },
        content: { minWidth: 0, flex: '1 1 160px' },
        action: { margin: 0, alignSelf: 'center' },
        title: { fontSize: '1rem', fontWeight: 650 },
        subheader: { fontSize: '0.8125rem' },
      },
    },
    MuiCardContent: {
      styleOverrides: {
        root: { padding: '14px 22px 22px', '&:last-child': { paddingBottom: 22 } },
      },
    },
    MuiChip: {
      styleOverrides: {
        root: { borderRadius: 7, fontWeight: 600, fontSize: '0.75rem', height: 24 },
        outlined: ({ theme }) => ({ borderColor: (theme.vars ?? theme).palette.divider }),
        colorSuccess: ({ theme }) => ({
          backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.success.main} 14%, transparent)`,
          color: (theme.vars ?? theme).palette.success.main,
        }),
        colorWarning: ({ theme }) => ({
          backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.warning.main} 16%, transparent)`,
          color: (theme.vars ?? theme).palette.warning.main,
        }),
        colorError: ({ theme }) => ({
          backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.error.main} 14%, transparent)`,
          color: (theme.vars ?? theme).palette.error.main,
        }),
        colorInfo: ({ theme }) => ({
          backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.info.main} 14%, transparent)`,
          color: (theme.vars ?? theme).palette.info.main,
        }),
        colorDefault: ({ theme }) => ({
          backgroundColor: (theme.vars ?? theme).palette.action.hover,
          color: (theme.vars ?? theme).palette.text.secondary,
        }),
      },
    },
    MuiTextField: { defaultProps: { size: 'small', variant: 'outlined' } },
    MuiOutlinedInput: {
      styleOverrides: {
        root: ({ theme }) => ({
          borderRadius: 9,
          backgroundColor: (theme.vars ?? theme).palette.background.paper,
          '& fieldset': { borderColor: (theme.vars ?? theme).palette.divider },
          '&:hover fieldset': { borderColor: (theme.vars ?? theme).palette.text.disabled },
        }),
      },
    },
    MuiTableCell: {
      styleOverrides: {
        root: ({ theme }) => ({
          borderColor: (theme.vars ?? theme).palette.divider,
          padding: '12px 16px',
          whiteSpace: 'nowrap',
        }),
        head: ({ theme }) => ({
          color: (theme.vars ?? theme).palette.text.secondary,
          fontSize: '0.75rem',
          fontWeight: 650,
          letterSpacing: '0.04em',
          textTransform: 'uppercase',
          whiteSpace: 'nowrap',
        }),
      },
    },
    MuiTableRow: {
      styleOverrides: {
        root: ({ theme }) => ({
          '&:last-child td': { borderBottom: 0 },
          '&.MuiTableRow-hover:hover': {
            backgroundColor: (theme.vars ?? theme).palette.action.hover,
          },
        }),
      },
    },
    MuiAlert: {
      styleOverrides: {
        root: { borderRadius: 10, alignItems: 'center', fontSize: '0.875rem' },
        standardSuccess: ({ theme }) => ({
          backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.success.main} 12%, ${(theme.vars ?? theme).palette.background.paper})`,
          color: (theme.vars ?? theme).palette.text.primary,
        }),
        standardError: ({ theme }) => ({
          backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.error.main} 12%, ${(theme.vars ?? theme).palette.background.paper})`,
          color: (theme.vars ?? theme).palette.text.primary,
        }),
        standardInfo: ({ theme }) => ({
          backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.info.main} 12%, ${(theme.vars ?? theme).palette.background.paper})`,
          color: (theme.vars ?? theme).palette.text.primary,
        }),
        standardWarning: ({ theme }) => ({
          backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.warning.main} 12%, ${(theme.vars ?? theme).palette.background.paper})`,
          color: (theme.vars ?? theme).palette.text.primary,
        }),
      },
    },
    MuiSnackbar: {
      defaultProps: { anchorOrigin: { vertical: 'bottom', horizontal: 'right' } },
    },
    MuiTooltip: {
      styleOverrides: {
        tooltip: ({ theme }) => ({
          backgroundColor: (theme.vars ?? theme).palette.text.primary,
          color: (theme.vars ?? theme).palette.background.default,
          fontSize: '0.75rem',
          borderRadius: 7,
        }),
        arrow: ({ theme }) => ({ color: (theme.vars ?? theme).palette.text.primary }),
      },
    },
    MuiToggleButtonGroup: {
      styleOverrides: {
        root: ({ theme }) => ({
          backgroundColor: (theme.vars ?? theme).palette.background.paper,
          borderRadius: 10,
          padding: 3,
          gap: 2,
          border: `1px solid ${(theme.vars ?? theme).palette.divider}`,
        }),
        grouped: {
          border: 0,
          borderRadius: '7px !important',
          '&:not(:first-of-type)': { marginLeft: 0 },
        },
      },
    },
    MuiToggleButton: {
      styleOverrides: {
        root: ({ theme }) => ({
          padding: 6,
          color: (theme.vars ?? theme).palette.text.secondary,
          '&.Mui-selected': {
            color: (theme.vars ?? theme).palette.primary.main,
            backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.primary.main} 14%, transparent)`,
          },
        }),
      },
    },
    MuiLink: {
      defaultProps: { underline: 'hover' },
      styleOverrides: { root: { fontWeight: 600 } },
    },
    MuiListItemButton: {
      styleOverrides: {
        root: ({ theme }) => ({
          borderRadius: 9,
          marginBottom: 2,
          paddingTop: 8,
          paddingBottom: 8,
          color: (theme.vars ?? theme).palette.text.secondary,
          '&:hover': { backgroundColor: (theme.vars ?? theme).palette.action.hover },
          '&.Mui-selected': {
            color: (theme.vars ?? theme).palette.primary.main,
            backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.primary.main} 12%, transparent)`,
            '&:hover': {
              backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.primary.main} 18%, transparent)`,
            },
          },
        }),
      },
    },
    MuiListItemIcon: {
      styleOverrides: { root: { minWidth: 38, color: 'inherit' } },
    },
    MuiListItemText: {
      styleOverrides: { primary: { fontSize: '0.875rem', fontWeight: 600 } },
    },
    MuiDrawer: {
      styleOverrides: { paper: { backgroundImage: 'none' } },
    },
    MuiSkeleton: { defaultProps: { animation: 'wave' } },
    MuiDivider: {
      styleOverrides: {
        root: ({ theme }) => ({ borderColor: (theme.vars ?? theme).palette.divider }),
      },
    },
  },
});
__IT_EOF__

w 'packages/ui/src/theme/tokens.ts' <<'__IT_EOF__'
import type { Theme } from '@mui/material/styles';
import type {} from '@mui/material/themeCssVarsAugmentation';

export const vars = (theme: Theme) => theme.vars ?? theme;

export const tint = (color: string, percent: number, base = 'transparent') =>
  `color-mix(in srgb, ${color} ${percent}%, ${base})`;
__IT_EOF__

w 'packages/utils/src/format.ts' <<'__IT_EOF__'
export function formatDate(value: Date | string, locale = 'en-NG'): string {
  return new Date(value).toLocaleDateString(locale, {
    year: 'numeric',
    month: 'short',
    day: 'numeric',
  });
}

// amount is in minor units (kobo, cents)
export function formatMoney(amount: number, currency = 'NGN', locale = 'en-NG'): string {
  return new Intl.NumberFormat(locale, { style: 'currency', currency }).format(amount / 100);
}

export function capitalize(value: string): string {
  return value.charAt(0).toUpperCase() + value.slice(1).toLowerCase();
}

export function clamp(value: number, min: number, max: number): number {
  return Math.min(Math.max(value, min), max);
}

export function titleCase(value: string): string {
  return value
    .split(/[_\s]+/)
    .map(capitalize)
    .join(' ');
}

export function formatMoneyWhole(amount: number, currency = 'NGN', locale = 'en-NG'): string {
  return new Intl.NumberFormat(locale, {
    style: 'currency',
    currency,
    maximumFractionDigits: 0,
  }).format(amount / 100);
}
__IT_EOF__

rm -f 'apps/web/src/features/auth/AuthPlaceholder.tsx' && echo 'remove apps/web/src/features/auth/AuthPlaceholder.tsx'
rm -f 'apps/web/src/features/starter/InvoicesDemoCard.tsx' && echo 'remove apps/web/src/features/starter/InvoicesDemoCard.tsx'

pnpm --filter @invoicetrack/api add @nestjs/jwt@^10.2.0 bcryptjs@^2.4.3 nodemailer@^10.6.3
pnpm --filter @invoicetrack/api add -D @types/nodemailer@^8.0.2 @types/bcryptjs@^2.4.6
pnpm --filter @invoicetrack/web add framer-motion@^15.0.1
pnpm db:generate
pnpm lint
pnpm typecheck
pnpm test

echo
echo "Done. Next: move this script out of the repo, commit and push."
