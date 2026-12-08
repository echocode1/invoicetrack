#!/usr/bin/env bash
# InvoiceTrack: the rest of the dashboard on top of the billing foundation.
# Invoices (create, edit, send, PDF, void), clients, payments, settings, the public pay page with Paystack, reminders and CSV export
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

w '.github/workflows/reminders.yml' <<'__IT_EOF__'
name: Invoice reminders
on:
  schedule:
    - cron: '0 8 * * *'
  workflow_dispatch:
jobs:
  remind:
    runs-on: ubuntu-latest
    steps:
      # Render's free tier sleeps, so the first call can take a minute
      - run: |
          curl -fsS --retry 5 --retry-delay 20 --retry-all-errors --max-time 120 \
            -X POST "$API_URL/api/reminders/run" \
            -H "x-cron-secret: $CRON_SECRET"
        env:
          API_URL: ${{ secrets.API_URL }}
          CRON_SECRET: ${{ secrets.CRON_SECRET }}
__IT_EOF__

w 'README.md' <<'__IT_EOF__'
# InvoiceTrack

Invoicing and payment tracking for freelancers: clients, invoices, PDF export, payment status and Paystack checkout.

**Stack:** Next.js 15 (App Router) · NestJS 10 · MUI 6 · TanStack Query 5 · Axios · Prisma 6 + PostgreSQL (Neon) · strict TypeScript · Turborepo + pnpm

**Status:** the full app is in: landing page, authentication, dashboard, clients, invoices with PDF and email, payments, Paystack checkout, reminders and settings.

## Build stages

1. Starter: health checks, theme, toast and shared UI (done)
2. Landing page (done)
3. Authentication and dashboard home (done)
4. Dashboard: invoices, clients, PDF, payments, Paystack, reminders, settings (done)
5. Polish: seed data, README screenshots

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

Sign up, then press **Load sample data** on the dashboard to fill it with clients and invoices. Sample data can be removed again without touching anything you created. `/status` shows live checks for the API and the database.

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

Everything except health, auth, the public invoice link and webhooks needs a bearer token, and every query is scoped to the signed in user.

| Method          | Path                                    | Notes                                                       |
| --------------- | --------------------------------------- | ----------------------------------------------------------- |
| GET             | `/api/health`, `/api/health/db`         | Liveness and database checks, no auth                       |
| POST            | `/api/auth/signup`, `/login`            | Returns a token and the user                                |
| POST            | `/api/auth/forgot-password`             | Always answers the same. `/reset-password` takes the token  |
| GET, PATCH      | `/api/auth/me`                          | Current user, rename                                        |
| POST, DELETE    | `/api/auth/change-password`, `/me`      | Both ask for the current password                           |
| GET, PUT        | `/api/settings/profile`                 | Business details, logo, numbering, defaults                 |
| GET, POST       | `/api/clients`                          | Search with `search`, paginated, balances included          |
| GET, PATCH, DEL | `/api/clients/:id`                      | A client with invoices cannot be deleted                    |
| GET, POST       | `/api/invoices`                         | Filter by `status`, `clientId`, `search`                    |
| GET, PUT, DEL   | `/api/invoices/:id`                     | Only drafts can be edited or deleted                        |
| POST            | `/api/invoices/:id/send`                | Emails the PDF and a pay link, moves draft to sent          |
| POST            | `/api/invoices/:id/mark-sent`           | For invoices shared by link or message                      |
| POST            | `/api/invoices/:id/remind`              | Reminder email for a late invoice                           |
| POST            | `/api/invoices/:id/void`                | Not allowed once payments exist                             |
| POST            | `/api/invoices/:id/duplicate`           | Copies items into a new draft                               |
| GET             | `/api/invoices/:id/pdf`                 | The invoice as a PDF                                        |
| POST            | `/api/invoices/:id/payments`            | Record a transfer, cash or other payment                    |
| GET, DELETE     | `/api/payments`, `/payments/:id`        | List with `method`, `/payments/summary`. Paystack is locked |
| POST, DELETE    | `/api/invoices/samples`, `/samples/all` | Add or remove sample data only                              |
| GET             | `/api/public/invoices/:token`           | What a client sees, no auth. Also `/pdf`                    |
| POST            | `/api/public/invoices/:token/pay`       | Starts a Paystack checkout. `/verify` confirms it           |
| POST            | `/api/webhooks/paystack`                | Signature checked, safe to receive twice                    |
| POST            | `/api/reminders/run`                    | Needs the `x-cron-secret` header                            |
| GET             | `/api/dashboard/summary`                | Totals, status counts, income, top clients, recent          |

Every success is `{ success: true, data }`, every failure is `{ success: false, statusCode, message, details? }`. Rate limit is 100 requests a minute per IP, and `/health` is exempt so a keep-alive ping is never blocked.

## Authentication

Passwords are hashed with bcrypt and sessions are signed JWTs sent as a bearer token, kept in the browser's local storage. Every invoice belongs to a user and every query is scoped to the signed in user.

Password reset emails a one hour link. Only a hash of the token is stored, it works once, and requests are throttled. Mail goes out over SMTP, so any provider works. With Brevo use host `smtp-relay.brevo.com`, port `2525`, your SMTP login as `SMTP_USER`, an SMTP key as `SMTP_PASS`, and a verified sender as `MAIL_FROM`. Without `SMTP_HOST` the link is printed in the API console, which is enough for local work.

Money is stored in minor units (kobo, cents) as integers and formatted with `formatMoney`. Tax and percent discounts are stored in basis points, so 7.5% is `750`. One invoice can be at most 20,000,000 in total, which is the limit of the integer column.

## Invoices and payments

- Numbers come from a counter in the business profile (`INV-0001`), advanced in the same transaction that creates the invoice.
- Status moves with the money: draft, sent, part paid, paid. **Overdue** is never typed in. A sent or part paid invoice past its due date is shown as overdue everywhere, including list filters and the dashboard.
- Payments update `amountPaid` with a compare and swap, so two payments at once cannot both pass the balance check. Removing a manual payment moves the status back.
- Each invoice has a private link, `/pay/<token>`. Drafts return 404 there.

## Paystack

Test mode only, nothing real is charged.

1. Create a free Paystack account and copy the **test secret key** (`sk_test_...`) into `PAYSTACK_SECRET_KEY` on the API.
2. The client opens the invoice link and pays. Paystack sends them back to `/pay/<token>?reference=...`, and the API verifies the reference with Paystack before recording the payment.
3. Optional, for payments where the client closes the tab: set the webhook URL in Paystack to `https://<api>/api/webhooks/paystack`. The signature is checked and a reference is recorded once.

Test cards are listed in the Paystack docs.

## Reminders

`POST /api/reminders/run` emails clients about invoices that are past due, at most three times each and three days apart. It does nothing unless `CRON_SECRET` is set on the API. The workflow in `.github/workflows/reminders.yml` calls it every morning. Add two repository secrets, `API_URL` (like `https://invoicetrack-api.onrender.com`) and `CRON_SECRET`. The call also wakes the Render service.

## Deploy

Everything runs on free tiers.

**Database (Neon):** pooled connection string for `DATABASE_URL`, direct one for `DIRECT_URL`.

**API (Render):** web service on the repo root.

- Build command: `pnpm install --frozen-lockfile && pnpm turbo run build --filter=@invoicetrack/api`
- Start command: `pnpm --filter @invoicetrack/api run start:prod`
- Env: `DATABASE_URL`, `DIRECT_URL`, `JWT_SECRET`, `CORS_ORIGIN` (your Vercel URL, comma separated if several), `APP_URL` (your Vercel URL, used in reset links), `NODE_ENV=production`
- Mail: `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASS`, `MAIL_FROM`
- Payments and reminders: `PAYSTACK_SECRET_KEY`, `CRON_SECRET`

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

# Paystack test secret key (sk_test_...). Without it the invoice page hides online payment
PAYSTACK_SECRET_KEY=

# Protects POST /api/reminders/run. Without it the endpoint is switched off
CRON_SECRET=
__IT_EOF__

w 'apps/api/src/app.module.ts' <<'__IT_EOF__'
import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { APP_GUARD } from '@nestjs/core';
import { ThrottlerGuard, ThrottlerModule } from '@nestjs/throttler';
import { AuthModule } from './auth/auth.module';
import { ClientsModule } from './clients/clients.module';
import { validateEnv } from './config/env.validation';
import { DashboardModule } from './dashboard/dashboard.module';
import { HealthModule } from './health/health.module';
import { InvoicesModule } from './invoices/invoices.module';
import { PaymentsModule } from './payments/payments.module';
import { PaystackModule } from './paystack/paystack.module';
import { PrismaModule } from './prisma/prisma.module';
import { PublicModule } from './public/public.module';
import { RemindersModule } from './reminders/reminders.module';
import { SettingsModule } from './settings/settings.module';

@Module({
  imports: [
    ConfigModule.forRoot({ isGlobal: true, validate: validateEnv }),
    ThrottlerModule.forRoot([{ ttl: 60_000, limit: 100 }]),
    PrismaModule,
    AuthModule,
    HealthModule,
    ClientsModule,
    InvoicesModule,
    PaymentsModule,
    PaystackModule,
    PublicModule,
    RemindersModule,
    SettingsModule,
    DashboardModule,
  ],
  providers: [{ provide: APP_GUARD, useClass: ThrottlerGuard }],
})
export class AppModule {}
__IT_EOF__

w 'apps/api/src/auth/auth.controller.ts' <<'__IT_EOF__'
import { Body, Controller, Delete, Get, HttpCode, Patch, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import {
  ChangePasswordDto,
  DeleteAccountDto,
  LoginDto,
  SignUpDto,
  UpdateAccountDto,
} from './auth.dto';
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

  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Patch('me')
  updateMe(@CurrentUser() user: RequestUser, @Body() dto: UpdateAccountDto) {
    return this.auth.updateName(user.id, dto);
  }

  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Throttle(STRICT)
  @HttpCode(200)
  @Post('change-password')
  changePassword(@CurrentUser() user: RequestUser, @Body() dto: ChangePasswordDto) {
    return this.auth.changePassword(user.id, dto);
  }

  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Throttle(STRICT)
  @Delete('me')
  deleteMe(@CurrentUser() user: RequestUser, @Body() dto: DeleteAccountDto) {
    return this.auth.deleteAccount(user.id, dto);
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

export class UpdateAccountDto {
  @IsString() @MaxLength(80) name!: string;
}

export class ChangePasswordDto {
  @IsString() @MaxLength(72) currentPassword!: string;
  @IsString() @MinLength(8) @MaxLength(72) newPassword!: string;
}

export class DeleteAccountDto {
  @IsString() @MaxLength(72) password!: string;
}
__IT_EOF__

w 'apps/api/src/auth/auth.service.ts' <<'__IT_EOF__'
import {
  BadRequestException,
  ConflictException,
  Injectable,
  UnauthorizedException,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import type { AuthResponse, AuthUser } from '@invoicetrack/types';
import * as bcrypt from 'bcryptjs';
import { PrismaService } from '../prisma/prisma.module';
import type {
  ChangePasswordDto,
  DeleteAccountDto,
  LoginDto,
  SignUpDto,
  UpdateAccountDto,
} from './auth.dto';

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

  async updateName(id: string, dto: UpdateAccountDto): Promise<AuthUser> {
    const user = await this.prisma.user.update({
      where: { id },
      data: { name: dto.name.trim() || null },
    });
    return this.toUser(user);
  }

  async changePassword(id: string, dto: ChangePasswordDto): Promise<{ changed: true }> {
    const user = await this.requirePassword(id, dto.currentPassword);
    if (dto.currentPassword === dto.newPassword) {
      throw new BadRequestException('Choose a password you have not used on this account');
    }
    await this.prisma.user.update({
      where: { id: user.id },
      data: { passwordHash: await bcrypt.hash(dto.newPassword, ROUNDS) },
    });
    return { changed: true };
  }

  async deleteAccount(id: string, dto: DeleteAccountDto): Promise<{ deleted: true }> {
    await this.requirePassword(id, dto.password);
    await this.prisma.user.delete({ where: { id } });
    return { deleted: true };
  }

  private async requirePassword(id: string, password: string) {
    const user = await this.prisma.user.findUnique({ where: { id } });
    if (!user) throw new UnauthorizedException('Account no longer exists');
    if (!(await bcrypt.compare(password, user.passwordHash))) {
      throw new BadRequestException('That password is not correct');
    }
    return user;
  }

  private issue(user: AuthUser): AuthResponse {
    return { token: this.jwt.sign({ sub: user.id, email: user.email }), user: this.toUser(user) };
  }

  private toUser({ id, email, name }: AuthUser): AuthUser {
    return { id, email, name };
  }
}
__IT_EOF__

w 'apps/api/src/clients/clients.module.ts' <<'__IT_EOF__'
import {
  Body,
  ConflictException,
  Controller,
  Delete,
  Get,
  Injectable,
  Module,
  NotFoundException,
  Param,
  Patch,
  Post,
  Query,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Transform, Type } from 'class-transformer';
import {
  IsEmail,
  IsInt,
  IsOptional,
  IsString,
  Max,
  MaxLength,
  Min,
  MinLength,
  ValidateIf,
} from 'class-validator';
import type { Client as ClientRow } from '@prisma/client';
import type { Client, ClientInput, ClientWithBalance, PaginatedResult } from '@invoicetrack/types';
import { CurrentUser, JwtAuthGuard, type RequestUser } from '../auth/jwt-auth.guard';
import { PrismaService } from '../prisma/prisma.module';

const blankToNull = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.trim() || null : value;

export class ClientDto implements ClientInput {
  @Transform(({ value }) => (typeof value === 'string' ? value.trim() : value))
  @IsString()
  @MinLength(1)
  @MaxLength(120)
  name!: string;
  @IsOptional()
  @Transform(blankToNull)
  @ValidateIf((_, v) => v != null)
  @IsEmail()
  @MaxLength(254)
  email?: string;
  @IsOptional()
  @Transform(blankToNull)
  @ValidateIf((_, v) => v != null)
  @IsString()
  @MaxLength(40)
  phone?: string;
  @IsOptional()
  @Transform(blankToNull)
  @ValidateIf((_, v) => v != null)
  @IsString()
  @MaxLength(300)
  address?: string;
  @IsOptional()
  @Transform(blankToNull)
  @ValidateIf((_, v) => v != null)
  @IsString()
  @MaxLength(1000)
  notes?: string;
}

export class ListClientsQuery {
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) page = 1;
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize = 20;
  @IsOptional() @IsString() @MaxLength(80) search?: string;
}

export function toClient(row: ClientRow): Client {
  return {
    id: row.id,
    name: row.name,
    email: row.email,
    phone: row.phone,
    address: row.address,
    notes: row.notes,
    createdAt: row.createdAt.toISOString(),
  };
}

@Injectable()
export class ClientsService {
  constructor(private readonly prisma: PrismaService) {}

  async list(userId: string, query: ListClientsQuery): Promise<PaginatedResult<ClientWithBalance>> {
    const where = {
      userId,
      ...(query.search
        ? {
            OR: [
              { name: { contains: query.search, mode: 'insensitive' as const } },
              { email: { contains: query.search, mode: 'insensitive' as const } },
            ],
          }
        : {}),
    };
    const [rows, total] = await Promise.all([
      this.prisma.client.findMany({
        where,
        orderBy: { name: 'asc' },
        skip: (query.page - 1) * query.pageSize,
        take: query.pageSize,
        include: { invoices: { select: { amount: true, amountPaid: true, status: true } } },
      }),
      this.prisma.client.count({ where }),
    ]);
    return {
      items: rows.map(({ invoices, ...row }) => this.withBalance(row, invoices)),
      total,
      page: query.page,
      pageSize: query.pageSize,
    };
  }

  async get(userId: string, id: string): Promise<ClientWithBalance> {
    const row = await this.prisma.client.findFirst({
      where: { id, userId },
      include: { invoices: { select: { amount: true, amountPaid: true, status: true } } },
    });
    if (!row) throw new NotFoundException('Client not found');
    const { invoices, ...client } = row;
    return this.withBalance(client, invoices);
  }

  async create(userId: string, dto: ClientDto): Promise<Client> {
    const row = await this.prisma.client.create({ data: { userId, ...this.data(dto) } });
    return toClient(row);
  }

  async update(userId: string, id: string, dto: ClientDto): Promise<Client> {
    await this.require(userId, id);
    const row = await this.prisma.client.update({ where: { id }, data: this.data(dto) });
    // Keep the name printed on existing invoices in step with the client
    await this.prisma.invoice.updateMany({
      where: { userId, clientId: id },
      data: { clientName: row.name },
    });
    return toClient(row);
  }

  async remove(userId: string, id: string): Promise<{ deleted: true }> {
    await this.require(userId, id);
    const used = await this.prisma.invoice.count({ where: { userId, clientId: id } });
    if (used > 0) {
      throw new ConflictException(
        `This client has ${used} invoice${used === 1 ? '' : 's'}. Delete or void ${used === 1 ? 'it' : 'them'} first.`,
      );
    }
    await this.prisma.client.delete({ where: { id } });
    return { deleted: true };
  }

  private async require(userId: string, id: string) {
    const row = await this.prisma.client.findFirst({ where: { id, userId }, select: { id: true } });
    if (!row) throw new NotFoundException('Client not found');
  }

  private data(dto: ClientDto) {
    return {
      name: dto.name,
      email: dto.email ?? null,
      phone: dto.phone ?? null,
      address: dto.address ?? null,
      notes: dto.notes ?? null,
    };
  }

  // Drafts and voided invoices were never billed
  private withBalance(
    row: ClientRow,
    invoices: { amount: number; amountPaid: number; status: string }[],
  ): ClientWithBalance {
    const billed = invoices.filter((i) => i.status !== 'DRAFT' && i.status !== 'VOID');
    const total = billed.reduce((sum, i) => sum + i.amount, 0);
    const paid = billed.reduce((sum, i) => sum + i.amountPaid, 0);
    return {
      ...toClient(row),
      invoiceCount: invoices.length,
      billed: total,
      paid,
      balance: Math.max(0, total - paid),
    };
  }
}

@ApiTags('clients')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('clients')
export class ClientsController {
  constructor(private readonly clients: ClientsService) {}

  @Get()
  list(@CurrentUser() user: RequestUser, @Query() query: ListClientsQuery) {
    return this.clients.list(user.id, query);
  }

  @Get(':id')
  get(@CurrentUser() user: RequestUser, @Param('id') id: string) {
    return this.clients.get(user.id, id);
  }

  @Post()
  create(@CurrentUser() user: RequestUser, @Body() dto: ClientDto) {
    return this.clients.create(user.id, dto);
  }

  @Patch(':id')
  update(@CurrentUser() user: RequestUser, @Param('id') id: string, @Body() dto: ClientDto) {
    return this.clients.update(user.id, id, dto);
  }

  @Delete(':id')
  remove(@CurrentUser() user: RequestUser, @Param('id') id: string) {
    return this.clients.remove(user.id, id);
  }
}

@Module({
  controllers: [ClientsController],
  providers: [ClientsService],
  exports: [ClientsService],
})
export class ClientsModule {}
__IT_EOF__

w 'apps/api/src/common/csv.spec.ts' <<'__IT_EOF__'
import { isoDay, money, toCsv } from './csv';

describe('toCsv', () => {
  it('quotes commas, quotes and new lines', () => {
    expect(toCsv([['a,b', 'say "hi"', 'x\ny']])).toBe('\uFEFF"a,b","say ""hi""","x\ny"\r\n');
  });

  it('keeps numbers and blanks plain', () => {
    expect(toCsv([[1, null, undefined, 'ok']])).toBe('\uFEFF1,,,ok\r\n');
  });

  it('defuses spreadsheet formulas', () => {
    expect(toCsv([['=SUM(A1)', '+1', '-2', '@x']])).toBe("\uFEFF'=SUM(A1),'+1,'-2,'@x\r\n");
  });

  it('formats money and dates', () => {
    expect(money(12_345_050)).toBe('123450.50');
    expect(isoDay(new Date('2026-12-07T23:00:00Z'))).toBe('2026-12-07');
    expect(isoDay(null)).toBe('');
  });
});
__IT_EOF__

w 'apps/api/src/common/csv.ts' <<'__IT_EOF__'
type Cell = string | number | null | undefined;

// Spreadsheet apps run cells that start with these, so they get a leading quote
const FORMULA_START = /^[=+\-@\t\r]/;

function cell(value: Cell): string {
  if (value === null || value === undefined) return '';
  if (typeof value === 'number') return String(value);
  const text = FORMULA_START.test(value) ? `'${value}` : value;
  return /[",\n\r]/.test(text) ? `"${text.replace(/"/g, '""')}"` : text;
}

// BOM first so Excel reads the file as UTF-8
export function toCsv(rows: Cell[][]): string {
  return `\uFEFF${rows.map((row) => row.map(cell).join(',')).join('\r\n')}\r\n`;
}

export const money = (kobo: number): string => (kobo / 100).toFixed(2);

export const isoDay = (date: Date | null): string => (date ? date.toISOString().slice(0, 10) : '');
__IT_EOF__

w 'apps/api/src/common/response.interceptor.spec.ts' <<'__IT_EOF__'
import { lastValueFrom, of } from 'rxjs';
import { StreamableFile, type CallHandler, type ExecutionContext } from '@nestjs/common';
import { ResponseInterceptor } from './response.interceptor';

describe('ResponseInterceptor', () => {
  it('wraps data in the success envelope', async () => {
    const handler: CallHandler = { handle: () => of({ id: 1 }) };
    const result = await lastValueFrom(
      new ResponseInterceptor().intercept({} as ExecutionContext, handler),
    );
    expect(result).toEqual({ success: true, data: { id: 1 } });
  });

  it('leaves file downloads untouched', async () => {
    const file = new StreamableFile(Buffer.from('%PDF'));
    const handler: CallHandler = { handle: () => of(file) };
    const result = await lastValueFrom(
      new ResponseInterceptor().intercept({} as ExecutionContext, handler),
    );
    expect(result).toBe(file);
  });
});
__IT_EOF__

w 'apps/api/src/common/response.interceptor.ts' <<'__IT_EOF__'
import {
  Injectable,
  StreamableFile,
  type CallHandler,
  type ExecutionContext,
  type NestInterceptor,
} from '@nestjs/common';
import type { ApiResponse } from '@invoicetrack/types';
import { map, type Observable } from 'rxjs';

@Injectable()
export class ResponseInterceptor<T> implements NestInterceptor<T, ApiResponse<T>> {
  intercept(_context: ExecutionContext, next: CallHandler<T>): Observable<ApiResponse<T>> {
    // Files go out as they are, only JSON is wrapped
    return next
      .handle()
      .pipe(
        map((data) =>
          data instanceof StreamableFile ? (data as never) : { success: true as const, data },
        ),
      );
  }
}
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
  PAYSTACK_SECRET_KEY?: string;
  PAYSTACK_BASE_URL?: string;
  CRON_SECRET?: string;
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
    PAYSTACK_SECRET_KEY: optional(raw, 'PAYSTACK_SECRET_KEY'),
    PAYSTACK_BASE_URL: optional(raw, 'PAYSTACK_BASE_URL'),
    CRON_SECRET: optional(raw, 'CRON_SECRET'),
  };
}
__IT_EOF__

w 'apps/api/src/dashboard/dashboard.module.spec.ts' <<'__IT_EOF__'
import type { Invoice } from '@prisma/client';
import { buildSummary, type PaymentFact } from './dashboard.module';

const now = new Date('2026-12-06T12:00:00Z');
const day = 86_400_000;

function row(over: Partial<Invoice>): Invoice {
  return {
    id: 'i',
    userId: 'u1',
    clientId: 'c1',
    number: 'INV-0001',
    clientName: 'Kora Labs',
    currency: 'NGN',
    subtotal: 100_000,
    discountType: 'PERCENT',
    discountValue: 0,
    discountAmount: 0,
    taxBps: 0,
    taxAmount: 0,
    amount: 100_000,
    amountPaid: 0,
    status: 'SENT',
    notes: null,
    publicToken: 'token',
    isSample: false,
    issuedAt: new Date(now.getTime() - 3 * day),
    dueAt: new Date(now.getTime() + 10 * day),
    sentAt: null,
    paidAt: null,
    lastReminderAt: null,
    reminderCount: 0,
    createdAt: new Date(now.getTime() - 3 * day),
    updatedAt: now,
    ...over,
  };
}

const pay = (amount: number, paidAt: string, clientName = 'Kora Labs'): PaymentFact => ({
  amount,
  paidAt: new Date(paidAt),
  clientName,
});

describe('buildSummary', () => {
  it('is empty for a new account', () => {
    const summary = buildSummary([], [], now);
    expect(summary.invoiceCount).toBe(0);
    expect(summary.outstanding).toBe(0);
    expect(summary.topClients).toEqual([]);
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
      [],
      now,
    );
    expect(summary.outstanding).toBe(100_000 + 60_000 + 50_000 + 100_000);
    expect(summary.overdue).toBe(50_000 + 100_000);
    expect(summary.overdueCount).toBe(2);
    expect(summary.byStatus).toMatchObject({
      SENT: 1,
      PARTIALLY_PAID: 1,
      DRAFT: 1,
      VOID: 1,
      OVERDUE: 2,
    });
  });

  it('counts a part payment in the month the money arrived', () => {
    const summary = buildSummary(
      [row({ status: 'PARTIALLY_PAID', amountPaid: 40_000 })],
      [pay(25_000, '2026-11-20T00:00:00Z'), pay(15_000, '2026-12-02T00:00:00Z')],
      now,
    );
    expect(summary.paidThisMonth).toBe(15_000);
    expect(summary.monthly.find((m) => m.month === '2026-11')?.amount).toBe(25_000);
  });

  it('ranks clients by what they have paid', () => {
    const summary = buildSummary(
      [],
      [
        pay(10_000, '2026-12-01T00:00:00Z', 'A'),
        pay(70_000, '2026-10-01T00:00:00Z', 'B'),
        pay(30_000, '2025-01-01T00:00:00Z', 'A'),
      ],
      now,
    );
    expect(summary.topClients).toEqual([
      { name: 'B', paid: 70_000 },
      { name: 'A', paid: 40_000 },
    ]);
  });

  it('returns the five most recently issued invoices', () => {
    const rows = Array.from({ length: 7 }, (_, i) =>
      row({ id: `i${i}`, issuedAt: new Date(now.getTime() - i * day) }),
    );
    const summary = buildSummary(rows, [], now);
    expect(summary.recent.map((r) => r.id)).toEqual(['i0', 'i1', 'i2', 'i3', 'i4']);
  });
});
__IT_EOF__

w 'apps/api/src/dashboard/dashboard.module.ts' <<'__IT_EOF__'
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
__IT_EOF__

w 'apps/api/src/invoices/invoice-math.spec.ts' <<'__IT_EOF__'
import {
  calculateTotals,
  displayStatus,
  formatInvoiceNumber,
  statusAfterPayment,
} from '@invoicetrack/utils';

describe('calculateTotals', () => {
  const lines = [
    { quantity: 2, unitPrice: 25_000_000 },
    { quantity: 1.5, unitPrice: 1_000_001 },
  ];

  it('sums lines, applies a percent discount, then tax on the discounted amount', () => {
    const totals = calculateTotals(lines, 'PERCENT', 1000, 750);
    expect(totals.subtotal).toBe(50_000_000 + 1_500_002);
    expect(totals.discountAmount).toBe(Math.round(51_500_002 * 0.1));
    expect(totals.taxAmount).toBe(Math.round((51_500_002 - totals.discountAmount) * 0.075));
    expect(totals.total).toBe(totals.subtotal - totals.discountAmount + totals.taxAmount);
  });

  it('caps a fixed discount at the subtotal', () => {
    const totals = calculateTotals([{ quantity: 1, unitPrice: 1_000 }], 'FIXED', 5_000, 0);
    expect(totals).toMatchObject({ discountAmount: 1_000, total: 0 });
  });

  it('keeps whole kobo for odd quantities', () => {
    expect(calculateTotals([{ quantity: 0.33, unitPrice: 1_000 }], 'PERCENT', 0, 0).total).toBe(
      330,
    );
  });
});

describe('invoice helpers', () => {
  it('pads invoice numbers', () => {
    expect(formatInvoiceNumber('INV', 7)).toBe('INV-0007');
    expect(formatInvoiceNumber('INV', 12345)).toBe('INV-12345');
  });

  it('shows late sent invoices as overdue', () => {
    const now = new Date('2026-12-06T00:00:00Z');
    const past = new Date('2026-12-01T00:00:00Z');
    expect(displayStatus('SENT', past, now)).toBe('OVERDUE');
    expect(displayStatus('PARTIALLY_PAID', past, now)).toBe('OVERDUE');
    expect(displayStatus('PAID', past, now)).toBe('PAID');
    expect(displayStatus('DRAFT', past, now)).toBe('DRAFT');
  });

  it('moves status with the money paid', () => {
    expect(statusAfterPayment('SENT', 100, 40, true)).toBe('PARTIALLY_PAID');
    expect(statusAfterPayment('PARTIALLY_PAID', 100, 100, true)).toBe('PAID');
    expect(statusAfterPayment('PAID', 100, 0, true)).toBe('SENT');
    expect(statusAfterPayment('PAID', 100, 0, false)).toBe('DRAFT');
    expect(statusAfterPayment('VOID', 100, 0, true)).toBe('VOID');
  });
});
__IT_EOF__

w 'apps/api/src/invoices/invoice.mapper.ts' <<'__IT_EOF__'
import type { Prisma } from '@prisma/client';
import type { Invoice, InvoiceDetail } from '@invoicetrack/types';
import { displayStatus, lineAmount } from '@invoicetrack/utils';

export const detailInclude = {
  items: { orderBy: { position: 'asc' } },
  payments: { orderBy: { paidAt: 'desc' } },
  client: { select: { email: true } },
} satisfies Prisma.InvoiceInclude;

export type InvoiceFull = Prisma.InvoiceGetPayload<{ include: typeof detailInclude }>;
type InvoiceRow = Prisma.InvoiceGetPayload<object>;

export function toInvoice(row: InvoiceRow, now = new Date()): Invoice {
  return {
    id: row.id,
    number: row.number,
    clientId: row.clientId,
    clientName: row.clientName,
    currency: row.currency,
    amount: row.amount,
    amountPaid: row.amountPaid,
    status: displayStatus(row.status, row.dueAt, now),
    issuedAt: row.issuedAt.toISOString(),
    dueAt: row.dueAt.toISOString(),
    paidAt: row.paidAt?.toISOString() ?? null,
    createdAt: row.createdAt.toISOString(),
  };
}

export function toItems(row: InvoiceFull) {
  return row.items.map((item) => ({
    id: item.id,
    description: item.description,
    quantity: item.quantity,
    unitPrice: item.unitPrice,
    amount: lineAmount(item),
  }));
}

export function toInvoiceDetail(row: InvoiceFull, now = new Date()): InvoiceDetail {
  return {
    ...toInvoice(row, now),
    subtotal: row.subtotal,
    discountType: row.discountType,
    discountValue: row.discountValue,
    discountAmount: row.discountAmount,
    taxBps: row.taxBps,
    taxAmount: row.taxAmount,
    notes: row.notes,
    publicToken: row.publicToken,
    sentAt: row.sentAt?.toISOString() ?? null,
    lastReminderAt: row.lastReminderAt?.toISOString() ?? null,
    reminderCount: row.reminderCount,
    clientEmail: row.client?.email ?? null,
    items: toItems(row),
    payments: row.payments.map((payment) => ({
      id: payment.id,
      amount: payment.amount,
      method: payment.method,
      reference: payment.reference,
      note: payment.note,
      paidAt: payment.paidAt.toISOString(),
    })),
  };
}
__IT_EOF__

w 'apps/api/src/invoices/invoices.dto.ts' <<'__IT_EOF__'
import { Transform, Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsDateString,
  IsIn,
  IsInt,
  IsNumber,
  IsOptional,
  IsString,
  Matches,
  Max,
  MaxLength,
  Min,
  MinLength,
  ValidateNested,
} from 'class-validator';
import { INVOICE_STATUSES, type InvoiceStatus } from '@invoicetrack/types';

const trim = ({ value }: { value: unknown }) => (typeof value === 'string' ? value.trim() : value);

export class InvoiceItemDto {
  @Transform(trim) @IsString() @MinLength(1) @MaxLength(300) description!: string;
  @IsNumber({ maxDecimalPlaces: 2 }) @Min(0.01) @Max(1_000_000) quantity!: number;
  @IsInt() @Min(0) @Max(2_000_000_000) unitPrice!: number;
}

export class InvoiceDto {
  @IsString() @MinLength(1) clientId!: string;
  @IsDateString() issuedAt!: string;
  @IsDateString() dueAt!: string;
  @IsOptional() @IsString() @Matches(/^[A-Z]{3}$/) currency?: string;
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(50)
  @ValidateNested({ each: true })
  @Type(() => InvoiceItemDto)
  items!: InvoiceItemDto[];
  @IsIn(['PERCENT', 'FIXED']) discountType!: 'PERCENT' | 'FIXED';
  @IsInt() @Min(0) @Max(2_000_000_000) discountValue!: number;
  @IsInt() @Min(0) @Max(10_000) taxBps!: number;
  @IsOptional() @Transform(trim) @IsString() @MaxLength(1000) notes?: string;
}

export class ListInvoicesQuery {
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) page = 1;
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(50) pageSize = 10;
  @IsOptional() @IsIn(INVOICE_STATUSES) status?: InvoiceStatus;
  @IsOptional() @Transform(trim) @IsString() @MaxLength(80) search?: string;
  @IsOptional() @IsString() clientId?: string;
}

export class RecordPaymentDto {
  @IsInt() @Min(1) @Max(2_000_000_000) amount!: number;
  @IsIn(['TRANSFER', 'CASH', 'OTHER']) method!: 'TRANSFER' | 'CASH' | 'OTHER';
  @IsOptional() @IsDateString() paidAt?: string;
  @IsOptional() @Transform(trim) @IsString() @MaxLength(300) note?: string;
}
__IT_EOF__

w 'apps/api/src/invoices/invoices.module.spec.ts' <<'__IT_EOF__'
import { BadRequestException, ConflictException } from '@nestjs/common';
import type { ConfigService } from '@nestjs/config';
import type { MailService } from '../mail/mail.service';
import type { PdfService } from '../pdf/pdf.module';
import type { PrismaService } from '../prisma/prisma.module';
import type { SettingsService } from '../settings/settings.module';
import type { InvoiceDto } from './invoices.dto';
import { InvoicesService, statusFilter } from './invoices.module';

const profile = {
  userId: 'u1',
  currency: 'NGN',
  defaultDueDays: 14,
  invoicePrefix: 'INV',
  nextNumber: 5,
};

function build(overrides: Record<string, unknown> = {}) {
  const tx = {
    businessProfile: {
      update: jest.fn().mockResolvedValue({ invoicePrefix: 'INV', nextNumber: 6 }),
    },
    invoice: { create: jest.fn().mockResolvedValue({ id: 'inv_1' }) },
  };
  const prisma = {
    client: { findFirst: jest.fn().mockResolvedValue({ id: 'c1', name: 'Kora Labs' }) },
    invoice: { findFirst: jest.fn(), delete: jest.fn(), update: jest.fn() },
    $transaction: jest.fn(async (fn: (t: typeof tx) => unknown) => fn(tx)),
    ...overrides,
  };
  const settings = { getRow: jest.fn().mockResolvedValue(profile) };
  const service = new InvoicesService(
    prisma as unknown as PrismaService,
    settings as unknown as SettingsService,
    {} as PdfService,
    {} as MailService,
    { get: jest.fn() } as unknown as ConfigService,
  );
  return { service, prisma, tx };
}

const dto = (over: Partial<InvoiceDto> = {}): InvoiceDto => ({
  clientId: 'c1',
  issuedAt: '2026-12-01T00:00:00Z',
  dueAt: '2026-12-15T00:00:00Z',
  items: [{ description: 'Design', quantity: 2, unitPrice: 50_000 }],
  discountType: 'PERCENT',
  discountValue: 1000,
  taxBps: 750,
  ...over,
});

describe('InvoicesService.create', () => {
  it('numbers the invoice from the counter and stores computed totals', async () => {
    const { service, tx } = build();
    jest.spyOn(service, 'get').mockResolvedValue({} as never);
    await service.create('u1', dto());
    const data = tx.invoice.create.mock.calls[0]?.[0].data;
    expect(data.number).toBe('INV-0005');
    expect(data).toMatchObject({
      subtotal: 100_000,
      discountAmount: 10_000,
      taxAmount: 6_750,
      amount: 96_750,
      userId: 'u1',
      clientName: 'Kora Labs',
    });
    expect(data.publicToken).toHaveLength(24);
  });

  it('rejects a client that belongs to someone else', async () => {
    const { service } = build({ client: { findFirst: jest.fn().mockResolvedValue(null) } });
    await expect(service.create('u1', dto())).rejects.toBeInstanceOf(BadRequestException);
  });

  it('rejects a discount bigger than the invoice', async () => {
    const { service } = build();
    await expect(
      service.create('u1', dto({ discountType: 'FIXED', discountValue: 999_999 })),
    ).rejects.toThrow('discount is larger');
  });

  it('rejects a due date before the issue date', async () => {
    const { service } = build();
    await expect(service.create('u1', dto({ dueAt: '2026-11-01T00:00:00Z' }))).rejects.toThrow(
      'due date',
    );
  });

  it('rejects totals above the cap', async () => {
    const { service } = build();
    await expect(
      service.create(
        'u1',
        dto({ items: [{ description: 'x', quantity: 1000, unitPrice: 5_000_000 }] }),
      ),
    ).rejects.toThrow('at most');
  });
});

describe('InvoicesService edits', () => {
  it('only edits drafts', async () => {
    const { service, prisma } = build();
    prisma.invoice.findFirst.mockResolvedValue({
      id: 'i',
      status: 'SENT',
      items: [],
      payments: [],
    });
    await expect(service.update('u1', 'i', dto())).rejects.toBeInstanceOf(ConflictException);
  });

  it('will not void an invoice that has payments', async () => {
    const { service, prisma } = build();
    prisma.invoice.findFirst.mockResolvedValue({
      id: 'i',
      status: 'PARTIALLY_PAID',
      amountPaid: 100,
      items: [],
      payments: [],
    });
    await expect(service.void('u1', 'i')).rejects.toBeInstanceOf(ConflictException);
  });

  it('keeps sent invoices from being deleted', async () => {
    const { service, prisma } = build();
    prisma.invoice.findFirst.mockResolvedValue({
      id: 'i',
      status: 'SENT',
      items: [],
      payments: [],
    });
    await expect(service.remove('u1', 'i')).rejects.toBeInstanceOf(ConflictException);
    expect(prisma.invoice.delete).not.toHaveBeenCalled();
  });
});

describe('statusFilter', () => {
  const now = new Date('2026-12-06T00:00:00Z');

  it('treats a late sent invoice as overdue', () => {
    expect(statusFilter('OVERDUE', now)).toEqual({
      OR: [
        { status: 'OVERDUE' },
        { status: { in: ['SENT', 'PARTIALLY_PAID'] }, dueAt: { lt: now } },
      ],
    });
  });

  it('keeps sent invoices on time when filtering by sent', () => {
    expect(statusFilter('SENT', now)).toEqual({ status: 'SENT', dueAt: { gte: now } });
  });

  it('filters other statuses directly', () => {
    expect(statusFilter('PAID', now)).toEqual({ status: 'PAID' });
  });
});
__IT_EOF__

w 'apps/api/src/invoices/invoices.module.ts' <<'__IT_EOF__'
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
__IT_EOF__

w 'apps/api/src/invoices/invoices.samples.ts' <<'__IT_EOF__'
import type { InvoiceStatus, PaymentMethod } from '@invoicetrack/types';

export interface SampleSpec {
  client: string;
  items: { description: string; quantity: number; unitPrice: number }[];
  taxBps: number;
  status: InvoiceStatus;
  issuedDaysAgo: number;
  termDays?: number;
  paidDaysAgo?: number;
  paidShare?: number;
  method?: PaymentMethod;
}

const line = (description: string, unitPrice: number, quantity = 1) => ({
  description,
  quantity,
  unitPrice,
});

// Amounts in kobo. Six months of history so the dashboard charts have something to show
export const SAMPLE_SET: SampleSpec[] = [
  {
    client: 'Kora Labs',
    items: [line('Mobile app UI design', 60_000_000), line('Design system', 12_500_000)],
    taxBps: 0,
    status: 'PAID',
    issuedDaysAgo: 160,
    paidDaysAgo: 150,
  },
  {
    client: 'Brightpath',
    items: [line('Brand identity', 31_000_000)],
    taxBps: 0,
    status: 'PAID',
    issuedDaysAgo: 130,
    paidDaysAgo: 120,
  },
  {
    client: 'Tallis & Co',
    items: [line('Website build', 40_000_000), line('Copywriting', 5_000_000)],
    taxBps: 0,
    status: 'PAID',
    issuedDaysAgo: 100,
    paidDaysAgo: 92,
    method: 'PAYSTACK',
  },
  {
    client: 'Northwind Ltd',
    items: [line('Dashboard prototype', 28_000_000)],
    taxBps: 0,
    status: 'PAID',
    issuedDaysAgo: 72,
    paidDaysAgo: 64,
  },
  {
    client: 'Adaeze Studio',
    items: [line('Landing page', 45_000_000), line('SEO setup', 7_000_000)],
    taxBps: 0,
    status: 'PAID',
    issuedDaysAgo: 42,
    paidDaysAgo: 34,
    method: 'PAYSTACK',
  },
  {
    client: 'Kora Labs',
    items: [line('Product illustrations', 4_000_000, 12), line('Revisions', 13_000_000)],
    taxBps: 0,
    status: 'PAID',
    issuedDaysAgo: 9,
    paidDaysAgo: 3,
    method: 'PAYSTACK',
  },
  {
    client: 'Adaeze Studio',
    items: [line('Brand refresh', 43_000_000)],
    taxBps: 750,
    status: 'PARTIALLY_PAID',
    issuedDaysAgo: 8,
    paidDaysAgo: 2,
    paidShare: 0.5,
    method: 'PAYSTACK',
  },
  {
    client: 'Northwind Ltd',
    items: [line('Maintenance retainer', 18_000_000)],
    taxBps: 0,
    status: 'OVERDUE',
    issuedDaysAgo: 30,
  },
  {
    client: 'Kora Labs',
    items: [line('Sprint design', 22_000_000)],
    taxBps: 0,
    status: 'SENT',
    issuedDaysAgo: 20,
    termDays: 30,
  },
  {
    client: 'Brightpath',
    items: [line('Social templates', 1_900_000, 5)],
    taxBps: 0,
    status: 'SENT',
    issuedDaysAgo: 3,
  },
  {
    client: 'Tallis & Co',
    items: [line('Pitch deck', 34_000_000)],
    taxBps: 0,
    status: 'DRAFT',
    issuedDaysAgo: 0,
  },
];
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
  attachments?: { filename: string; content: Buffer; contentType: string }[];
}

const mask = (address: string) => {
  const at = address.lastIndexOf('@');
  return at <= 0 ? '***' : `${address[0]}***${address.slice(at)}`;
};

@Injectable()
export class MailService {
  private readonly logger = new Logger(MailService.name);

  constructor(private readonly config: ConfigService) {}

  // Resolves to false when no SMTP server is configured, so callers can tell the user
  async send(message: MailMessage): Promise<boolean> {
    const host = this.config.get<string>('SMTP_HOST');
    if (!host) {
      if (process.env.NODE_ENV === 'production') {
        this.logger.warn('No SMTP server configured (set SMTP_HOST). Email not sent.');
      } else {
        this.logger.log(
          `[dev mail] to=${message.to} subject="${message.subject}"\n${message.text}`,
        );
      }
      return false;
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
        attachments: message.attachments,
      });
      if (info.rejected?.length) {
        throw new Error(`SMTP refused recipient: ${info.response ?? 'no reason given'}`);
      }
      this.logger.log(`Email to ${mask(message.to)} accepted by ${host}:${port}`);
      return true;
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

interface InvoiceMailInput {
  business: string;
  number: string;
  clientName: string;
  total: string;
  balance: string;
  dueDate: string;
  link: string;
  note?: string | null;
}

function shell(title: string, body: string, link: string, cta: string, business: string) {
  const href = escapeHtml(link);
  return `<!doctype html><html><body style="margin:0;padding:24px;background:#f6f7f9;font-family:Arial,Helvetica,sans-serif;color:#101828"><table role="presentation" width="100%"><tr><td align="center"><table role="presentation" width="100%" style="max-width:520px;background:#ffffff;border:1px solid #e4e7ec;border-radius:14px"><tr><td style="padding:32px 28px"><p style="font-size:18px;font-weight:700;margin:0 0 20px;color:#0f766e">${escapeHtml(business)}</p><h1 style="font-size:20px;margin:0 0 12px">${escapeHtml(title)}</h1>${body}<p style="margin:24px 0"><a href="${href}" style="display:inline-block;padding:12px 22px;background:#0f766e;color:#ffffff;text-decoration:none;border-radius:9px;font-weight:600">${escapeHtml(cta)}</a></p><p style="font-size:13px;color:#475467">Or paste this link into your browser:</p><p style="font-size:13px;word-break:break-all"><a href="${href}" style="color:#0f766e">${href}</a></p></td></tr></table><p style="font-size:12px;color:#98a2b3;margin-top:16px">Sent with InvoiceTrack</p></td></tr></table></body></html>`;
}

const detailRows = (input: InvoiceMailInput) =>
  `<table role="presentation" width="100%" style="font-size:14px;margin:16px 0;border-top:1px solid #e4e7ec"><tr><td style="padding:10px 0;color:#475467">Invoice</td><td align="right" style="font-weight:600">${escapeHtml(input.number)}</td></tr><tr><td style="padding:10px 0;color:#475467;border-top:1px solid #e4e7ec">Total</td><td align="right" style="border-top:1px solid #e4e7ec">${escapeHtml(input.total)}</td></tr><tr><td style="padding:10px 0;color:#475467;border-top:1px solid #e4e7ec">Amount due</td><td align="right" style="font-weight:700;border-top:1px solid #e4e7ec">${escapeHtml(input.balance)}</td></tr><tr><td style="padding:10px 0;color:#475467;border-top:1px solid #e4e7ec">Due date</td><td align="right" style="border-top:1px solid #e4e7ec">${escapeHtml(input.dueDate)}</td></tr></table>`;

export function invoiceEmail(input: InvoiceMailInput) {
  const subject = `Invoice ${input.number} from ${input.business}`;
  const note = input.note ? `<p style="line-height:1.6">${escapeHtml(input.note)}</p>` : '';
  const text = `Hi ${input.clientName},\n\n${input.business} sent you invoice ${input.number} for ${input.total}. The amount due is ${input.balance}, by ${input.dueDate}.\n\nView and pay it here:\n${input.link}\n\nThe invoice is attached as a PDF.\n\n${input.business}`;
  const html = shell(
    `Invoice ${input.number}`,
    `<p style="line-height:1.6">Hi ${escapeHtml(input.clientName)}, ${escapeHtml(input.business)} sent you an invoice. The PDF is attached.</p>${detailRows(input)}${note}`,
    input.link,
    'View and pay',
    input.business,
  );
  return { subject, html, text };
}

export function reminderEmail(input: InvoiceMailInput & { daysLate: number }) {
  const late =
    input.daysLate <= 0
      ? 'is due'
      : `was due ${input.daysLate} day${input.daysLate === 1 ? '' : 's'} ago`;
  const subject = `Reminder: invoice ${input.number} ${late}`;
  const text = `Hi ${input.clientName},\n\nA quick reminder that invoice ${input.number} ${late}. The amount due is ${input.balance}.\n\nYou can pay it here:\n${input.link}\n\nIf you have already paid, thank you and please ignore this note.\n\n${input.business}`;
  const html = shell(
    `Invoice ${input.number} ${late}`,
    `<p style="line-height:1.6">Hi ${escapeHtml(input.clientName)}, a quick reminder from ${escapeHtml(input.business)}. If you have already paid, thank you and please ignore this note.</p>${detailRows(input)}`,
    input.link,
    'Pay now',
    input.business,
  );
  return { subject, html, text };
}
__IT_EOF__

w 'apps/api/src/main.ts' <<'__IT_EOF__'
import 'reflect-metadata';
import { ValidationPipe } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { NestFactory } from '@nestjs/core';
import type { NestExpressApplication } from '@nestjs/platform-express';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import { AppModule } from './app.module';
import { HttpExceptionFilter } from './common/http-exception.filter';
import { ResponseInterceptor } from './common/response.interceptor';

async function bootstrap() {
  // rawBody is needed to check Paystack webhook signatures
  const app = await NestFactory.create<NestExpressApplication>(AppModule, { rawBody: true });
  const config = app.get(ConfigService);

  // One proxy hop (Render), so the throttler sees the real client IP
  app.set('trust proxy', 1);
  // Room for a small logo sent as a data URL
  app.useBodyParser('json', { limit: '600kb' });
  app.setGlobalPrefix('api');
  app.enableCors({
    origin: config
      .getOrThrow<string>('CORS_ORIGIN')
      .split(',')
      .map((o) => o.trim()),
    credentials: true,
  });
  app.useGlobalPipes(new ValidationPipe({ whitelist: true, transform: true }));
  app.useGlobalInterceptors(new ResponseInterceptor());
  app.useGlobalFilters(new HttpExceptionFilter());

  const swagger = new DocumentBuilder()
    .setTitle('InvoiceTrack API')
    .setVersion('1.0')
    .addBearerAuth()
    .build();
  SwaggerModule.setup('docs', app, SwaggerModule.createDocument(app, swagger));

  const port = config.get<number>('PORT') ?? 4000;
  await app.listen(port);
  console.log(`API running on http://localhost:${port}/api (docs: /docs)`);
}

void bootstrap();
__IT_EOF__

w 'apps/api/src/payments/payments.module.spec.ts' <<'__IT_EOF__'
import { BadRequestException, ConflictException } from '@nestjs/common';
import type { PrismaService } from '../prisma/prisma.module';
import { PaymentsService } from './payments.module';

const invoice = {
  id: 'inv',
  userId: 'u1',
  number: 'INV-0001',
  clientName: 'Kora Labs',
  currency: 'NGN',
  amount: 100_000,
  amountPaid: 0,
  status: 'SENT' as const,
  sentAt: new Date(),
  paidAt: null,
};

function build(row: Record<string, unknown> = invoice) {
  const tx = {
    invoice: { updateMany: jest.fn().mockResolvedValue({ count: 1 }) },
    payment: {
      create: jest.fn().mockImplementation(({ data }) =>
        Promise.resolve({
          id: 'p1',
          createdAt: new Date(),
          reference: null,
          note: null,
          invoiceId: 'inv',
          invoice: { number: 'INV-0001', clientName: 'Kora Labs', currency: 'NGN' },
          ...data,
        }),
      ),
    },
  };
  const prisma = {
    invoice: {
      findFirst: jest.fn().mockResolvedValue(row),
      findUnique: jest.fn().mockResolvedValue(row),
    },
    payment: { findUnique: jest.fn().mockResolvedValue(null) },
    $transaction: jest.fn(async (fn: (t: typeof tx) => unknown) => fn(tx)),
  };
  return { service: new PaymentsService(prisma as unknown as PrismaService), prisma, tx };
}

describe('PaymentsService.record', () => {
  it('marks the invoice part paid', async () => {
    const { service, tx } = build();
    await service.record('u1', 'inv', { amount: 40_000, method: 'TRANSFER' });
    expect(tx.invoice.updateMany).toHaveBeenCalledWith({
      where: { id: 'inv', amountPaid: 0 },
      data: expect.objectContaining({ amountPaid: 40_000, status: 'PARTIALLY_PAID', paidAt: null }),
    });
  });

  it('marks the invoice paid when the balance is cleared', async () => {
    const { service, tx } = build();
    await service.record('u1', 'inv', { amount: 100_000, method: 'CASH' });
    expect(tx.invoice.updateMany.mock.calls[0]?.[0].data).toMatchObject({
      status: 'PAID',
      amountPaid: 100_000,
    });
  });

  it('refuses more than the balance', async () => {
    const { service } = build({ ...invoice, amountPaid: 70_000, status: 'PARTIALLY_PAID' });
    await expect(
      service.record('u1', 'inv', { amount: 40_000, method: 'CASH' }),
    ).rejects.toBeInstanceOf(BadRequestException);
  });

  it('refuses payments on void invoices', async () => {
    const { service } = build({ ...invoice, status: 'VOID' });
    await expect(
      service.record('u1', 'inv', { amount: 10, method: 'CASH' }),
    ).rejects.toBeInstanceOf(ConflictException);
  });

  it('fails cleanly when the invoice changed under it', async () => {
    const { service, tx } = build();
    tx.invoice.updateMany.mockResolvedValue({ count: 0 });
    await expect(service.record('u1', 'inv', { amount: 10, method: 'CASH' })).rejects.toThrow(
      'changed while saving',
    );
  });
});

describe('PaymentsService.recordOnline', () => {
  it('is idempotent for a reference it has already stored', async () => {
    const { service, prisma, tx } = build();
    prisma.payment.findUnique.mockResolvedValue({
      id: 'p9',
      invoiceId: 'inv',
      amount: 5,
      method: 'PAYSTACK',
      reference: 'ref',
      note: null,
      paidAt: new Date(),
      invoice: { number: 'INV-0001', clientName: 'Kora Labs', currency: 'NGN' },
    });
    const result = await service.recordOnline('inv', 5, 'ref');
    expect(result.id).toBe('p9');
    expect(tx.payment.create).not.toHaveBeenCalled();
  });

  it('records money that already moved even above the balance', async () => {
    const { service, tx } = build();
    await service.recordOnline('inv', 150_000, 'ref2');
    expect(tx.invoice.updateMany.mock.calls[0]?.[0].data).toMatchObject({
      status: 'PAID',
      amountPaid: 150_000,
    });
  });
});
__IT_EOF__

w 'apps/api/src/payments/payments.module.ts' <<'__IT_EOF__'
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
__IT_EOF__

w 'apps/api/src/paystack/paystack.module.spec.ts' <<'__IT_EOF__'
import type { ConfigService } from '@nestjs/config';
import { createHmac } from 'node:crypto';
import { PaystackService } from './paystack.module';

const secret = 'sk_test_secret';
const service = (values: Record<string, string | undefined>) =>
  new PaystackService({ get: (key: string) => values[key] } as unknown as ConfigService);

describe('PaystackService', () => {
  const body = Buffer.from('{"event":"charge.success"}');
  const good = createHmac('sha512', secret).update(body).digest('hex');

  it('accepts a correctly signed body', () => {
    expect(service({ PAYSTACK_SECRET_KEY: secret }).isValidSignature(body, good)).toBe(true);
  });

  it('rejects a wrong or missing signature', () => {
    const paystack = service({ PAYSTACK_SECRET_KEY: secret });
    expect(paystack.isValidSignature(body, 'abc')).toBe(false);
    expect(paystack.isValidSignature(body, undefined)).toBe(false);
    expect(paystack.isValidSignature(Buffer.from('tampered'), good)).toBe(false);
  });

  it('rejects everything without a secret key', () => {
    const paystack = service({});
    expect(paystack.enabled).toBe(false);
    expect(paystack.isValidSignature(body, good)).toBe(false);
  });
});
__IT_EOF__

w 'apps/api/src/paystack/paystack.module.ts' <<'__IT_EOF__'
import {
  BadGatewayException,
  Controller,
  Headers,
  HttpCode,
  Injectable,
  Logger,
  Module,
  Post,
  Req,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { ApiTags } from '@nestjs/swagger';
import { SkipThrottle } from '@nestjs/throttler';
import type { Request } from 'express';
import { createHmac, timingSafeEqual } from 'node:crypto';
import { PaymentsModule, PaymentsService } from '../payments/payments.module';

export interface PaystackCharge {
  status: string;
  reference: string;
  amount: number;
  currency: string;
  metadata?: { invoiceId?: string } | null;
}

interface PaystackEnvelope<T> {
  status: boolean;
  message: string;
  data: T;
}

@Injectable()
export class PaystackService {
  private readonly logger = new Logger(PaystackService.name);

  constructor(private readonly config: ConfigService) {}

  get enabled(): boolean {
    return Boolean(this.config.get<string>('PAYSTACK_SECRET_KEY'));
  }

  async initialize(input: {
    email: string;
    amount: number;
    currency: string;
    reference: string;
    callbackUrl: string;
    invoiceId: string;
  }): Promise<{ authorizationUrl: string; reference: string }> {
    const data = await this.call<{ authorization_url: string; reference: string }>(
      'POST',
      '/transaction/initialize',
      {
        email: input.email,
        amount: input.amount,
        currency: input.currency,
        reference: input.reference,
        callback_url: input.callbackUrl,
        metadata: { invoiceId: input.invoiceId },
      },
    );
    return { authorizationUrl: data.authorization_url, reference: data.reference };
  }

  verify(reference: string): Promise<PaystackCharge> {
    return this.call<PaystackCharge>('GET', `/transaction/verify/${encodeURIComponent(reference)}`);
  }

  // Paystack signs the raw request body with the secret key
  isValidSignature(raw: Buffer | undefined, signature: string | undefined): boolean {
    const secret = this.config.get<string>('PAYSTACK_SECRET_KEY');
    if (!secret || !raw || !signature) return false;
    const expected = createHmac('sha512', secret).update(raw).digest('hex');
    const a = Buffer.from(expected);
    const b = Buffer.from(signature);
    return a.length === b.length && timingSafeEqual(a, b);
  }

  private async call<T>(method: 'GET' | 'POST', path: string, body?: unknown): Promise<T> {
    const secret = this.config.get<string>('PAYSTACK_SECRET_KEY');
    if (!secret) throw new ServiceUnavailableException('Online payments are not set up yet.');
    const base = this.config.get<string>('PAYSTACK_BASE_URL') || 'https://api.paystack.co';

    let response: Response;
    try {
      response = await fetch(`${base}${path}`, {
        method,
        headers: { Authorization: `Bearer ${secret}`, 'Content-Type': 'application/json' },
        body: body ? JSON.stringify(body) : undefined,
        signal: AbortSignal.timeout(15_000),
      });
    } catch (error) {
      this.logger.error(
        `Paystack ${path} unreachable: ${error instanceof Error ? error.message : error}`,
      );
      throw new BadGatewayException('Could not reach Paystack. Try again in a moment.');
    }
    const json = (await response.json().catch(() => null)) as PaystackEnvelope<T> | null;
    if (!response.ok || !json?.status) {
      this.logger.warn(
        `Paystack ${path} answered ${response.status}: ${json?.message ?? 'no body'}`,
      );
      throw new BadGatewayException(json?.message || 'Paystack did not accept the request.');
    }
    return json.data;
  }
}

@ApiTags('webhooks')
@SkipThrottle()
@Controller('webhooks')
export class PaystackWebhookController {
  private readonly logger = new Logger('PaystackWebhook');

  constructor(
    private readonly paystack: PaystackService,
    private readonly payments: PaymentsService,
  ) {}

  @HttpCode(200)
  @Post('paystack')
  async handle(
    @Req() req: Request & { rawBody?: Buffer },
    @Headers('x-paystack-signature') signature?: string,
  ) {
    if (!this.paystack.isValidSignature(req.rawBody, signature)) {
      this.logger.warn('Rejected a webhook with a bad signature');
      throw new UnauthorizedException('Invalid signature');
    }
    const event = req.body as { event?: string; data?: PaystackCharge };
    const charge = event.data;
    if (event.event === 'charge.success' && charge?.metadata?.invoiceId && charge.reference) {
      await this.payments.recordOnline(charge.metadata.invoiceId, charge.amount, charge.reference);
    }
    return { received: true };
  }
}

@Module({
  imports: [PaymentsModule],
  controllers: [PaystackWebhookController],
  providers: [PaystackService],
  exports: [PaystackService],
})
export class PaystackModule {}
__IT_EOF__

w 'apps/api/src/pdf/pdf.module.ts' <<'__IT_EOF__'
import { Injectable, Module } from '@nestjs/common';
import PDFDocument from 'pdfkit';

export interface PdfInvoice {
  number: string;
  status: string;
  currency: string;
  issuedAt: Date;
  dueAt: Date;
  client: { name: string; email: string | null; address: string | null };
  items: { description: string; quantity: number; unitPrice: number; amount: number }[];
  subtotal: number;
  discountAmount: number;
  taxBps: number;
  taxAmount: number;
  amount: number;
  amountPaid: number;
  notes: string | null;
  business: {
    name: string;
    email: string | null;
    phone: string | null;
    address: string | null;
    logo: string | null;
    bankDetails: string | null;
  };
}

const INK = '#101828';
const MUTED = '#667085';
const LINE = '#e4e7ec';
const BRAND = '#0f766e';

// The built in PDF fonts have no naira sign, so amounts print with the currency code
export function pdfMoney(amount: number, currency: string): string {
  const value = new Intl.NumberFormat('en-NG', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  }).format(amount / 100);
  return `${currency} ${value}`;
}

const day = (date: Date) =>
  date.toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' });

function logoBuffer(logo: string | null): Buffer | null {
  const match = logo?.match(/^data:image\/(?:png|jpeg);base64,(.+)$/);
  return match?.[1] ? Buffer.from(match[1], 'base64') : null;
}

@Injectable()
export class PdfService {
  render(invoice: PdfInvoice): Promise<Buffer> {
    return new Promise((resolve, reject) => {
      const doc = new PDFDocument({
        size: 'A4',
        margin: 48,
        info: { Title: `Invoice ${invoice.number}` },
      });
      const chunks: Buffer[] = [];
      doc.on('data', (chunk: Buffer) => chunks.push(chunk));
      doc.on('end', () => resolve(Buffer.concat(chunks)));
      doc.on('error', reject);

      try {
        this.draw(doc, invoice);
        doc.end();
      } catch (error) {
        reject(error instanceof Error ? error : new Error(String(error)));
      }
    });
  }

  private draw(doc: PDFKit.PDFDocument, invoice: PdfInvoice) {
    const left = doc.page.margins.left;
    const right = doc.page.width - doc.page.margins.right;
    const width = right - left;
    const money = (amount: number) => pdfMoney(amount, invoice.currency);

    doc.rect(0, 0, doc.page.width, 6).fill(BRAND);

    let top = 48;
    const logo = logoBuffer(invoice.business.logo);
    if (logo) {
      try {
        doc.image(logo, left, top, { fit: [120, 48] });
        top += 58;
      } catch {
        // A damaged logo should not block the invoice
      }
    }
    doc
      .fillColor(INK)
      .font('Helvetica-Bold')
      .fontSize(16)
      .text(invoice.business.name || 'Invoice', left, top, { width: width / 2 });
    const businessLines = [
      invoice.business.address,
      invoice.business.email,
      invoice.business.phone,
    ].filter(Boolean) as string[];
    doc.font('Helvetica').fontSize(9).fillColor(MUTED);
    for (const line of businessLines) doc.text(line, left, doc.y + 2, { width: width / 2 });
    const leftEnd = doc.y;

    doc
      .fillColor(INK)
      .font('Helvetica-Bold')
      .fontSize(26)
      .text('INVOICE', left, 48, { width, align: 'right' });
    doc
      .font('Helvetica')
      .fontSize(10)
      .fillColor(MUTED)
      .text(invoice.number, left, 80, { width, align: 'right' });
    doc.fontSize(9).text(invoice.status.replace('_', ' '), left, 95, { width, align: 'right' });

    let y = Math.max(leftEnd, 120) + 28;
    doc.fillColor(MUTED).font('Helvetica-Bold').fontSize(8).text('BILLED TO', left, y);
    doc
      .fillColor(INK)
      .font('Helvetica-Bold')
      .fontSize(11)
      .text(invoice.client.name, left, y + 14, { width: width / 2 });
    doc.font('Helvetica').fontSize(9).fillColor(MUTED);
    for (const line of [invoice.client.address, invoice.client.email].filter(Boolean) as string[]) {
      doc.text(line, left, doc.y + 2, { width: width / 2 });
    }
    const billedEnd = doc.y;

    const meta: [string, string][] = [
      ['Issued', day(invoice.issuedAt)],
      ['Due', day(invoice.dueAt)],
    ];
    meta.forEach(([label, value], i) => {
      const rowY = y + i * 30;
      doc
        .fillColor(MUTED)
        .font('Helvetica-Bold')
        .fontSize(8)
        .text(label.toUpperCase(), left + width * 0.6, rowY, {
          width: width * 0.4,
          align: 'right',
        });
      doc
        .fillColor(INK)
        .font('Helvetica')
        .fontSize(10)
        .text(value, left + width * 0.6, rowY + 12, { width: width * 0.4, align: 'right' });
    });

    y = Math.max(billedEnd, y + 64) + 24;

    const col = {
      desc: left,
      qty: left + width * 0.52,
      price: left + width * 0.64,
      amount: left + width * 0.82,
    };
    doc.rect(left, y, width, 24).fill('#f2f4f7');
    doc.fillColor(MUTED).font('Helvetica-Bold').fontSize(8);
    doc.text('DESCRIPTION', col.desc + 8, y + 8);
    doc.text('QTY', col.qty, y + 8, { width: width * 0.1, align: 'right' });
    doc.text('UNIT PRICE', col.price, y + 8, { width: width * 0.16, align: 'right' });
    doc.text('AMOUNT', col.amount, y + 8, { width: width * 0.18 - 8, align: 'right' });
    y += 30;

    doc.font('Helvetica').fontSize(10).fillColor(INK);
    for (const item of invoice.items) {
      const height = Math.max(doc.heightOfString(item.description, { width: width * 0.48 }), 14);
      if (y + height > doc.page.height - 200) {
        doc.addPage();
        y = doc.page.margins.top;
      }
      doc.fillColor(INK).text(item.description, col.desc + 8, y, { width: width * 0.48 });
      doc.text(String(item.quantity), col.qty, y, { width: width * 0.1, align: 'right' });
      doc.text(money(item.unitPrice), col.price, y, { width: width * 0.16, align: 'right' });
      doc.text(money(item.amount), col.amount, y, { width: width * 0.18 - 8, align: 'right' });
      y += height + 8;
      doc
        .moveTo(left, y - 3)
        .lineTo(right, y - 3)
        .strokeColor(LINE)
        .lineWidth(0.5)
        .stroke();
    }

    if (y > doc.page.height - 230) {
      doc.addPage();
      y = doc.page.margins.top;
    }
    y += 10;
    const totalsX = left + width * 0.55;
    const totalsW = width * 0.45 - 8;
    const row = (label: string, value: string, bold = false) => {
      doc
        .font(bold ? 'Helvetica-Bold' : 'Helvetica')
        .fontSize(bold ? 12 : 10)
        .fillColor(bold ? INK : MUTED);
      doc.text(label, totalsX, y, { width: totalsW / 2 });
      doc
        .fillColor(INK)
        .text(value, totalsX + totalsW / 2, y, { width: totalsW / 2, align: 'right' });
      y += bold ? 24 : 18;
    };
    row('Subtotal', money(invoice.subtotal));
    if (invoice.discountAmount > 0) row('Discount', `-${money(invoice.discountAmount)}`);
    if (invoice.taxAmount > 0) row(`Tax (${invoice.taxBps / 100}%)`, money(invoice.taxAmount));
    doc
      .moveTo(totalsX, y - 4)
      .lineTo(right - 8, y - 4)
      .strokeColor(LINE)
      .lineWidth(0.5)
      .stroke();
    y += 4;
    row('Total', money(invoice.amount), true);
    if (invoice.amountPaid > 0) {
      row('Paid', `-${money(invoice.amountPaid)}`);
      row('Amount due', money(Math.max(0, invoice.amount - invoice.amountPaid)), true);
    }

    y += 16;
    const blocks: [string, string | null][] = [
      ['Notes', invoice.notes],
      ['Payment details', invoice.business.bankDetails],
    ];
    for (const [title, body] of blocks) {
      if (!body) continue;
      if (y > doc.page.height - 120) {
        doc.addPage();
        y = doc.page.margins.top;
      }
      doc.fillColor(MUTED).font('Helvetica-Bold').fontSize(8).text(title.toUpperCase(), left, y);
      doc
        .fillColor(INK)
        .font('Helvetica')
        .fontSize(9)
        .text(body, left, y + 13, { width: width * 0.6 });
      y = doc.y + 16;
    }

    // The footer sits inside the bottom margin, so lift the margin or PDFKit starts a new page
    doc.page.margins.bottom = 0;
    doc
      .fillColor(MUTED)
      .font('Helvetica')
      .fontSize(8)
      .text(`Generated with InvoiceTrack`, left, doc.page.height - 40, { width, align: 'center' });
  }
}

@Module({ providers: [PdfService], exports: [PdfService] })
export class PdfModule {}
__IT_EOF__

w 'apps/api/src/public/public.module.ts' <<'__IT_EOF__'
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
__IT_EOF__

w 'apps/api/src/reminders/reminders.module.ts' <<'__IT_EOF__'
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
__IT_EOF__

w 'apps/api/src/settings/settings.module.ts' <<'__IT_EOF__'
import {
  BadRequestException,
  Body,
  Controller,
  Get,
  Injectable,
  Module,
  Put,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import {
  IsEmail,
  IsInt,
  IsOptional,
  IsString,
  Matches,
  Max,
  MaxLength,
  Min,
  ValidateIf,
} from 'class-validator';
import type { BusinessProfile as ProfileRow } from '@prisma/client';
import type { BusinessProfile, BusinessProfileInput } from '@invoicetrack/types';
import { CurrentUser, JwtAuthGuard, type RequestUser } from '../auth/jwt-auth.guard';
import { PrismaService } from '../prisma/prisma.module';

const blankToNull = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.trim() || null : value;

// PNG or JPEG only, around 300 KB once decoded
const LOGO = /^data:image\/(png|jpeg);base64,[A-Za-z0-9+/=]+$/;
const MAX_LOGO_CHARS = 400_000;

export class UpdateProfileDto implements BusinessProfileInput {
  @IsString()
  @MaxLength(120)
  @Transform(({ value }) => (typeof value === 'string' ? value.trim() : value))
  businessName!: string;
  @Transform(blankToNull) @ValidateIf((_, v) => v !== null) @IsEmail() @MaxLength(254) email!:
    string | null;
  @Transform(blankToNull) @ValidateIf((_, v) => v !== null) @IsString() @MaxLength(40) phone!:
    string | null;
  @Transform(blankToNull) @ValidateIf((_, v) => v !== null) @IsString() @MaxLength(300) address!:
    string | null;
  @Transform(blankToNull)
  @ValidateIf((_, v) => v !== null)
  @IsString()
  @MaxLength(MAX_LOGO_CHARS)
  @Matches(LOGO, { message: 'Logo must be a PNG or JPEG image' })
  logo!: string | null;
  @Transform(blankToNull)
  @ValidateIf((_, v) => v !== null)
  @IsString()
  @MaxLength(600)
  bankDetails!: string | null;
  @IsString()
  @Matches(/^[A-Z]{3}$/, { message: 'Currency must be a 3 letter code such as NGN' })
  currency!: string;
  @IsString()
  @Matches(/^[A-Za-z0-9]{1,8}$/, { message: 'Prefix can use up to 8 letters or numbers' })
  invoicePrefix!: string;
  @IsOptional() @IsInt() @Min(1) @Max(999_999) nextNumber?: number;
  @IsInt() @Min(0) @Max(365) defaultDueDays!: number;
  @IsInt() @Min(0) @Max(10_000) defaultTaxBps!: number;
  @Transform(blankToNull)
  @ValidateIf((_, v) => v !== null)
  @IsString()
  @MaxLength(1000)
  defaultNotes!: string | null;
}

export function toProfile(row: ProfileRow): BusinessProfile {
  return {
    businessName: row.businessName,
    email: row.email,
    phone: row.phone,
    address: row.address,
    logo: row.logo,
    bankDetails: row.bankDetails,
    currency: row.currency,
    invoicePrefix: row.invoicePrefix,
    nextNumber: row.nextNumber,
    defaultDueDays: row.defaultDueDays,
    defaultTaxBps: row.defaultTaxBps,
    defaultNotes: row.defaultNotes,
  };
}

@Injectable()
export class SettingsService {
  constructor(private readonly prisma: PrismaService) {}

  // Created on first use, so older accounts need no migration step
  getRow(userId: string): Promise<ProfileRow> {
    return this.prisma.businessProfile.upsert({
      where: { userId },
      create: { userId },
      update: {},
    });
  }

  async get(userId: string): Promise<BusinessProfile> {
    return toProfile(await this.getRow(userId));
  }

  async update(userId: string, dto: UpdateProfileDto): Promise<BusinessProfile> {
    const current = await this.getRow(userId);
    const taken = dto.nextNumber ?? current.nextNumber;
    if (taken < current.nextNumber) {
      // A lower number could collide with invoices that already exist
      const clash = await this.prisma.invoice.count({
        where: { userId, number: { startsWith: `${dto.invoicePrefix}-` } },
      });
      if (clash > 0) {
        throw new BadRequestException('The next number cannot go backwards once invoices exist');
      }
    }
    const row = await this.prisma.businessProfile.update({
      where: { userId },
      data: {
        businessName: dto.businessName,
        email: dto.email,
        phone: dto.phone,
        address: dto.address,
        logo: dto.logo,
        bankDetails: dto.bankDetails,
        currency: dto.currency,
        invoicePrefix: dto.invoicePrefix.toUpperCase(),
        nextNumber: taken,
        defaultDueDays: dto.defaultDueDays,
        defaultTaxBps: dto.defaultTaxBps,
        defaultNotes: dto.defaultNotes,
      },
    });
    return toProfile(row);
  }
}

@ApiTags('settings')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('settings')
export class SettingsController {
  constructor(private readonly settings: SettingsService) {}

  @Get('profile')
  get(@CurrentUser() user: RequestUser) {
    return this.settings.get(user.id);
  }

  @Put('profile')
  update(@CurrentUser() user: RequestUser, @Body() dto: UpdateProfileDto) {
    return this.settings.update(user.id, dto);
  }
}

@Module({
  controllers: [SettingsController],
  providers: [SettingsService],
  exports: [SettingsService],
})
export class SettingsModule {}
__IT_EOF__

w 'apps/web/src/app/dashboard/clients/[id]/page.tsx' <<'__IT_EOF__'
import type { Metadata } from 'next';
import { ClientDetailPage } from '@/features/clients/ClientDetailPage';

export const metadata: Metadata = { title: 'Client' };

export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  return <ClientDetailPage id={id} />;
}
__IT_EOF__

w 'apps/web/src/app/dashboard/clients/page.tsx' <<'__IT_EOF__'
import type { Metadata } from 'next';
import { ClientsPage } from '@/features/clients/ClientsPage';

export const metadata: Metadata = { title: 'Clients' };

export default function Page() {
  return <ClientsPage />;
}
__IT_EOF__

w 'apps/web/src/app/dashboard/invoices/[id]/edit/page.tsx' <<'__IT_EOF__'
import type { Metadata } from 'next';
import { Suspense } from 'react';
import { EditInvoicePage } from '@/features/invoices/InvoiceFormPage';

export const metadata: Metadata = { title: 'Edit invoice' };

export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  return (
    <Suspense>
      <EditInvoicePage id={id} />
    </Suspense>
  );
}
__IT_EOF__

w 'apps/web/src/app/dashboard/invoices/[id]/page.tsx' <<'__IT_EOF__'
import type { Metadata } from 'next';
import { InvoiceDetailPage } from '@/features/invoices/InvoiceDetailPage';

export const metadata: Metadata = { title: 'Invoice' };

export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  return <InvoiceDetailPage id={id} />;
}
__IT_EOF__

w 'apps/web/src/app/dashboard/invoices/new/page.tsx' <<'__IT_EOF__'
import type { Metadata } from 'next';
import { Suspense } from 'react';
import { NewInvoicePage } from '@/features/invoices/InvoiceFormPage';

export const metadata: Metadata = { title: 'New invoice' };

export default function Page() {
  return (
    <Suspense>
      <NewInvoicePage />
    </Suspense>
  );
}
__IT_EOF__

w 'apps/web/src/app/dashboard/invoices/page.tsx' <<'__IT_EOF__'
import type { Metadata } from 'next';
import { InvoicesPage } from '@/features/invoices/InvoicesPage';

export const metadata: Metadata = { title: 'Invoices' };

export default function Page() {
  return <InvoicesPage />;
}
__IT_EOF__

w 'apps/web/src/app/dashboard/payments/page.tsx' <<'__IT_EOF__'
import type { Metadata } from 'next';
import { PaymentsPage } from '@/features/payments/PaymentsPage';

export const metadata: Metadata = { title: 'Payments' };

export default function Page() {
  return <PaymentsPage />;
}
__IT_EOF__

w 'apps/web/src/app/dashboard/settings/page.tsx' <<'__IT_EOF__'
import type { Metadata } from 'next';
import { SettingsPage } from '@/features/settings/SettingsPage';

export const metadata: Metadata = { title: 'Settings' };

export default function Page() {
  return <SettingsPage />;
}
__IT_EOF__

w 'apps/web/src/app/pay/[token]/page.tsx' <<'__IT_EOF__'
import type { Metadata } from 'next';
import { Suspense } from 'react';
import { PublicInvoicePage } from '@/features/public/PublicInvoicePage';

export const metadata: Metadata = {
  title: 'Invoice',
  robots: { index: false, follow: false },
};

export default async function Page({ params }: { params: Promise<{ token: string }> }) {
  const { token } = await params;
  return (
    <Suspense>
      <PublicInvoicePage token={token} />
    </Suspense>
  );
}
__IT_EOF__

w 'apps/web/src/components/ConfirmDialog.tsx' <<'__IT_EOF__'
'use client';

import Button from '@mui/material/Button';
import Dialog from '@mui/material/Dialog';
import DialogActions from '@mui/material/DialogActions';
import DialogContent from '@mui/material/DialogContent';
import DialogContentText from '@mui/material/DialogContentText';
import DialogTitle from '@mui/material/DialogTitle';

interface ConfirmDialogProps {
  open: boolean;
  title: string;
  body: string;
  confirmLabel: string;
  busy?: boolean;
  danger?: boolean;
  onConfirm: () => void;
  onClose: () => void;
}

export function ConfirmDialog({
  open,
  title,
  body,
  confirmLabel,
  busy,
  danger = true,
  onConfirm,
  onClose,
}: ConfirmDialogProps) {
  return (
    <Dialog open={open} onClose={busy ? undefined : onClose} maxWidth="xs" fullWidth>
      <DialogTitle>{title}</DialogTitle>
      <DialogContent>
        <DialogContentText>{body}</DialogContentText>
      </DialogContent>
      <DialogActions sx={{ px: 3, pb: 2 }}>
        <Button onClick={onClose} disabled={busy}>
          Cancel
        </Button>
        <Button
          variant="contained"
          color={danger ? 'error' : 'primary'}
          onClick={onConfirm}
          disabled={busy}
        >
          {busy ? 'Working...' : confirmLabel}
        </Button>
      </DialogActions>
    </Dialog>
  );
}
__IT_EOF__

w 'apps/web/src/components/ExportButton.tsx' <<'__IT_EOF__'
'use client';

import { useState } from 'react';
import FileDownloadOutlined from '@mui/icons-material/FileDownloadOutlined';
import Button from '@mui/material/Button';
import { getErrorMessage } from '@invoicetrack/api-client';
import { useToast } from '@invoicetrack/ui';
import { saveBlob } from '@/lib/download';

interface ExportButtonProps {
  name: string;
  load: () => Promise<Blob>;
}

export function ExportButton({ name, load }: ExportButtonProps) {
  const toast = useToast();
  const [busy, setBusy] = useState(false);

  async function run() {
    setBusy(true);
    try {
      saveBlob(await load(), `${name}-${new Date().toISOString().slice(0, 10)}.csv`);
    } catch (error) {
      toast.error(getErrorMessage(error, 'Could not export'));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Button
      variant="outlined"
      startIcon={<FileDownloadOutlined />}
      disabled={busy}
      onClick={() => void run()}
    >
      {busy ? 'Exporting...' : 'Export CSV'}
    </Button>
  );
}
__IT_EOF__

w 'apps/web/src/components/MoneyField.tsx' <<'__IT_EOF__'
'use client';

import { useEffect, useRef, useState } from 'react';
import InputAdornment from '@mui/material/InputAdornment';
import TextField, { type TextFieldProps } from '@mui/material/TextField';
import { currencySymbol, formatNairaInput, parseNaira } from '@/lib/money';

interface MoneyFieldProps extends Omit<TextFieldProps, 'value' | 'onChange' | 'type'> {
  value: number;
  onValueChange: (kobo: number) => void;
  currency?: string;
}

// Holds what the user typed and reports whole kobo, so "12." never fights the cursor
export function MoneyField({ value, onValueChange, currency = 'NGN', ...rest }: MoneyFieldProps) {
  const [text, setText] = useState(() => formatNairaInput(value));
  const emitted = useRef(value);

  useEffect(() => {
    if (value !== emitted.current) {
      emitted.current = value;
      setText(formatNairaInput(value));
    }
  }, [value]);

  return (
    <TextField
      {...rest}
      value={text}
      onChange={(event) => {
        const next = event.target.value;
        setText(next);
        const kobo = next.trim() === '' ? 0 : parseNaira(next);
        if (kobo !== null) {
          emitted.current = kobo;
          onValueChange(kobo);
        }
      }}
      onBlur={(event) => {
        setText(formatNairaInput(emitted.current));
        rest.onBlur?.(event);
      }}
      slotProps={{
        ...rest.slotProps,
        htmlInput: { inputMode: 'decimal', ...(rest.slotProps?.htmlInput as object) },
        input: {
          startAdornment: (
            <InputAdornment position="start">{currencySymbol(currency)}</InputAdornment>
          ),
        },
      }}
    />
  );
}
__IT_EOF__

w 'apps/web/src/components/Pager.tsx' <<'__IT_EOF__'
'use client';

import TablePagination from '@mui/material/TablePagination';

interface PagerProps {
  total: number;
  page: number;
  pageSize: number;
  onPage: (page: number) => void;
}

export function Pager({ total, page, pageSize, onPage }: PagerProps) {
  if (total <= pageSize) return null;
  return (
    <TablePagination
      component="div"
      count={total}
      page={page - 1}
      rowsPerPage={pageSize}
      rowsPerPageOptions={[]}
      onPageChange={(_, next) => onPage(next + 1)}
    />
  );
}
__IT_EOF__

w 'apps/web/src/components/useDebounced.ts' <<'__IT_EOF__'
import { useEffect, useState } from 'react';

export function useDebounced<T>(value: T, delay = 300): T {
  const [debounced, setDebounced] = useState(value);
  useEffect(() => {
    const timer = window.setTimeout(() => setDebounced(value), delay);
    return () => window.clearTimeout(timer);
  }, [value, delay]);
  return debounced;
}
__IT_EOF__

w 'apps/web/src/features/clients/ClientDetailPage.tsx' <<'__IT_EOF__'
'use client';

import { useState } from 'react';
import { useRouter } from 'next/navigation';
import AddRounded from '@mui/icons-material/AddRounded';
import ArrowBackRounded from '@mui/icons-material/ArrowBackRounded';
import DeleteOutlineRounded from '@mui/icons-material/DeleteOutlineRounded';
import EditOutlined from '@mui/icons-material/EditOutlined';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import CardHeader from '@mui/material/CardHeader';
import Skeleton from '@mui/material/Skeleton';
import Typography from '@mui/material/Typography';
import { getErrorMessage, useClient, useDeleteClient, useInvoices } from '@invoicetrack/api-client';
import { useToast } from '@invoicetrack/ui';
import { formatMoneyWhole } from '@invoicetrack/utils';
import { ButtonLink } from '@/components/ButtonLink';
import { ConfirmDialog } from '@/components/ConfirmDialog';
import { PageHeader, QueryError } from '@/features/dashboard/parts';
import { InvoiceTable } from '@/features/invoices/InvoiceTable';
import { StatCard } from '@/features/dashboard/StatCard';
import { ROUTES } from '@/lib/routes';
import { ClientDialog } from './ClientDialog';

function Detail({ label, value }: { label: string; value?: string | null }) {
  return (
    <Box>
      <Typography variant="caption" color="text.secondary">
        {label}
      </Typography>
      <Typography sx={{ whiteSpace: 'pre-line' }}>{value || '–'}</Typography>
    </Box>
  );
}

export function ClientDetailPage({ id }: { id: string }) {
  const router = useRouter();
  const toast = useToast();
  const client = useClient(id);
  const invoices = useInvoices({ clientId: id, pageSize: 50 });
  const remove = useDeleteClient();
  const [editing, setEditing] = useState(false);
  const [confirming, setConfirming] = useState(false);

  if (client.isPending) return <Skeleton variant="rounded" height={320} />;
  if (client.isError) {
    return (
      <QueryError
        message={getErrorMessage(client.error, 'Could not load this client')}
        onRetry={() => void client.refetch()}
      />
    );
  }
  const data = client.data;

  return (
    <>
      <Button
        startIcon={<ArrowBackRounded />}
        onClick={() => router.push(ROUTES.clients)}
        sx={{ justifySelf: 'start', ml: -1 }}
      >
        All clients
      </Button>
      <PageHeader
        title={data.name}
        subtitle={data.email ?? 'No email on file'}
        action={
          <>
            <Button
              variant="outlined"
              startIcon={<EditOutlined />}
              onClick={() => setEditing(true)}
            >
              Edit
            </Button>
            <Button
              variant="outlined"
              color="error"
              startIcon={<DeleteOutlineRounded />}
              onClick={() => setConfirming(true)}
            >
              Delete
            </Button>
            <ButtonLink
              href={`${ROUTES.newInvoice}?client=${data.id}`}
              variant="contained"
              startIcon={<AddRounded />}
            >
              New invoice
            </ButtonLink>
          </>
        }
      />

      <Box
        sx={{
          display: 'grid',
          gap: 2,
          gridTemplateColumns: { xs: 'repeat(2, minmax(0, 1fr))', lg: 'repeat(3, minmax(0, 1fr))' },
        }}
      >
        <StatCard
          index={0}
          label="Billed"
          value={formatMoneyWhole(data.billed)}
          hint="Sent invoices"
          icon={null}
          tone="info"
        />
        <StatCard
          index={1}
          label="Paid"
          value={formatMoneyWhole(data.paid)}
          hint="Received so far"
          icon={null}
          tone="success"
        />
        <StatCard
          index={2}
          label="Owes you"
          value={formatMoneyWhole(data.balance)}
          hint={data.balance > 0 ? 'Still to collect' : 'All settled'}
          icon={null}
          tone={data.balance > 0 ? 'error' : 'primary'}
        />
      </Box>

      <Card>
        <CardHeader title="Details" />
        <CardContent
          sx={{ display: 'grid', gap: 2, gridTemplateColumns: { xs: '1fr', sm: 'repeat(2, 1fr)' } }}
        >
          <Detail label="Email" value={data.email} />
          <Detail label="Phone" value={data.phone} />
          <Detail label="Address" value={data.address} />
          <Detail label="Private notes" value={data.notes} />
        </CardContent>
      </Card>

      <Card>
        <CardHeader title="Invoices" />
        <CardContent>
          {invoices.isPending ? (
            <Skeleton variant="rounded" height={140} />
          ) : invoices.data && invoices.data.items.length > 0 ? (
            <InvoiceTable invoices={invoices.data.items} hideClient />
          ) : (
            <Typography color="text.secondary" variant="body2">
              No invoices for this client yet.
            </Typography>
          )}
        </CardContent>
      </Card>

      <ClientDialog open={editing} client={data} onClose={() => setEditing(false)} />
      <ConfirmDialog
        open={confirming}
        title="Delete this client?"
        body="This cannot be undone. A client with invoices cannot be deleted, so delete or void those first."
        confirmLabel="Delete client"
        busy={remove.isPending}
        onClose={() => setConfirming(false)}
        onConfirm={() =>
          remove.mutate(data.id, {
            onSuccess: () => {
              toast.info('Client deleted');
              router.push(ROUTES.clients);
            },
            onError: (error) => {
              setConfirming(false);
              toast.error(getErrorMessage(error));
            },
          })
        }
      />
    </>
  );
}
__IT_EOF__

w 'apps/web/src/features/clients/ClientDialog.tsx' <<'__IT_EOF__'
'use client';

import { useState, type FormEvent } from 'react';
import Alert from '@mui/material/Alert';
import Button from '@mui/material/Button';
import Dialog from '@mui/material/Dialog';
import DialogActions from '@mui/material/DialogActions';
import DialogContent from '@mui/material/DialogContent';
import DialogTitle from '@mui/material/DialogTitle';
import Stack from '@mui/material/Stack';
import TextField from '@mui/material/TextField';
import { getErrorMessage, useCreateClient, useUpdateClient } from '@invoicetrack/api-client';
import type { Client } from '@invoicetrack/types';
import { useToast } from '@invoicetrack/ui';

interface ClientDialogProps {
  open: boolean;
  client?: Client;
  onClose: () => void;
  onSaved?: (client: Client) => void;
}

export function ClientDialog({ open, client, onClose, onSaved }: ClientDialogProps) {
  const toast = useToast();
  const create = useCreateClient();
  const update = useUpdateClient(client?.id ?? '');
  const [error, setError] = useState<string | null>(null);
  const busy = create.isPending || update.isPending;

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    const field = (name: string) => String(form.get(name) ?? '').trim();
    const input = {
      name: field('name'),
      email: field('email'),
      phone: field('phone'),
      address: field('address'),
      notes: field('notes'),
    };
    setError(null);
    const done = (saved: Client) => {
      toast.success(client ? 'Client updated' : 'Client added');
      onSaved?.(saved);
      onClose();
    };
    const fail = (err: unknown) => setError(getErrorMessage(err));
    if (client) update.mutate(input, { onSuccess: done, onError: fail });
    else create.mutate(input, { onSuccess: done, onError: fail });
  }

  return (
    <Dialog open={open} onClose={busy ? undefined : onClose} maxWidth="sm" fullWidth>
      <form onSubmit={submit}>
        <DialogTitle>{client ? 'Edit client' : 'New client'}</DialogTitle>
        <DialogContent>
          <Stack spacing={2} sx={{ pt: 1 }}>
            {error && <Alert severity="error">{error}</Alert>}
            <TextField
              name="name"
              label="Name"
              defaultValue={client?.name}
              required
              autoFocus
              slotProps={{ htmlInput: { maxLength: 120 } }}
            />
            <TextField
              name="email"
              type="email"
              label="Email"
              defaultValue={client?.email ?? ''}
              helperText="Needed to email invoices and reminders"
            />
            <TextField name="phone" label="Phone" defaultValue={client?.phone ?? ''} />
            <TextField
              name="address"
              label="Address"
              defaultValue={client?.address ?? ''}
              multiline
              minRows={2}
            />
            <TextField
              name="notes"
              label="Private notes"
              defaultValue={client?.notes ?? ''}
              multiline
              minRows={2}
              helperText="Only you can see these"
            />
          </Stack>
        </DialogContent>
        <DialogActions sx={{ px: 3, pb: 2 }}>
          <Button onClick={onClose} disabled={busy}>
            Cancel
          </Button>
          <Button type="submit" variant="contained" disabled={busy}>
            {busy ? 'Saving...' : 'Save client'}
          </Button>
        </DialogActions>
      </form>
    </Dialog>
  );
}
__IT_EOF__

w 'apps/web/src/features/clients/ClientsPage.tsx' <<'__IT_EOF__'
'use client';

import { useState } from 'react';
import { useRouter } from 'next/navigation';
import AddRounded from '@mui/icons-material/AddRounded';
import SearchRounded from '@mui/icons-material/SearchRounded';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Card from '@mui/material/Card';
import InputAdornment from '@mui/material/InputAdornment';
import Skeleton from '@mui/material/Skeleton';
import Table from '@mui/material/Table';
import TableBody from '@mui/material/TableBody';
import TableCell from '@mui/material/TableCell';
import TableContainer from '@mui/material/TableContainer';
import TableHead from '@mui/material/TableHead';
import TableRow from '@mui/material/TableRow';
import TextField from '@mui/material/TextField';
import Typography from '@mui/material/Typography';
import { getErrorMessage, useClients } from '@invoicetrack/api-client';
import { EmptyState } from '@invoicetrack/ui';
import { formatMoneyWhole } from '@invoicetrack/utils';
import { Pager } from '@/components/Pager';
import { useDebounced } from '@/components/useDebounced';
import { PageHeader, QueryError } from '@/features/dashboard/parts';
import { ROUTES } from '@/lib/routes';
import { ClientDialog } from './ClientDialog';

const PAGE_SIZE = 15;

export function ClientsPage() {
  const router = useRouter();
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);
  const [adding, setAdding] = useState(false);
  const term = useDebounced(search.trim());
  const clients = useClients({ page, pageSize: PAGE_SIZE, search: term || undefined });
  const data = clients.data;
  const nothingYet = data && data.total === 0 && !term;

  return (
    <>
      <PageHeader
        title="Clients"
        subtitle="Everyone you bill, and what each of them owes."
        action={
          <Button variant="contained" startIcon={<AddRounded />} onClick={() => setAdding(true)}>
            New client
          </Button>
        }
      />

      {clients.isError && (
        <QueryError
          message={getErrorMessage(clients.error)}
          onRetry={() => void clients.refetch()}
        />
      )}

      {nothingYet ? (
        <Card sx={{ p: 2 }}>
          <EmptyState
            title="No clients yet"
            description="Add the people you invoice. Their details fill in every invoice you write."
            action={
              <Button variant="contained" onClick={() => setAdding(true)}>
                Add your first client
              </Button>
            }
          />
        </Card>
      ) : (
        <Card>
          <Box sx={{ p: 2 }}>
            <TextField
              fullWidth
              placeholder="Search by name or email"
              value={search}
              onChange={(event) => {
                setSearch(event.target.value);
                setPage(1);
              }}
              slotProps={{
                input: {
                  startAdornment: (
                    <InputAdornment position="start">
                      <SearchRounded fontSize="small" />
                    </InputAdornment>
                  ),
                },
              }}
              sx={{ maxWidth: 360 }}
            />
          </Box>
          {clients.isPending ? (
            <Box sx={{ p: 2 }}>
              <Skeleton variant="rounded" height={220} />
            </Box>
          ) : data && data.items.length === 0 ? (
            <Typography color="text.secondary" sx={{ p: 3, textAlign: 'center' }}>
              No clients match that search.
            </Typography>
          ) : (
            <TableContainer>
              <Table>
                <TableHead>
                  <TableRow>
                    <TableCell>Client</TableCell>
                    <TableCell sx={{ display: { xs: 'none', sm: 'table-cell' } }}>Email</TableCell>
                    <TableCell align="right">Invoices</TableCell>
                    <TableCell align="right" sx={{ display: { xs: 'none', md: 'table-cell' } }}>
                      Paid
                    </TableCell>
                    <TableCell align="right">Owes</TableCell>
                  </TableRow>
                </TableHead>
                <TableBody>
                  {data?.items.map((client) => (
                    <TableRow
                      key={client.id}
                      hover
                      onClick={() => router.push(ROUTES.client(client.id))}
                      sx={{ cursor: 'pointer' }}
                    >
                      <TableCell sx={{ fontWeight: 600 }}>{client.name}</TableCell>
                      <TableCell sx={{ display: { xs: 'none', sm: 'table-cell' } }}>
                        {client.email ?? '–'}
                      </TableCell>
                      <TableCell align="right">{client.invoiceCount}</TableCell>
                      <TableCell
                        align="right"
                        className="tabular"
                        sx={{ display: { xs: 'none', md: 'table-cell' } }}
                      >
                        {formatMoneyWhole(client.paid)}
                      </TableCell>
                      <TableCell
                        align="right"
                        className="tabular"
                        sx={{
                          fontWeight: 600,
                          color: client.balance > 0 ? 'warning.main' : 'text.secondary',
                        }}
                      >
                        {client.balance > 0 ? formatMoneyWhole(client.balance) : 'Settled'}
                      </TableCell>
                    </TableRow>
                  ))}
                </TableBody>
              </Table>
            </TableContainer>
          )}
          {data && <Pager total={data.total} page={page} pageSize={PAGE_SIZE} onPage={setPage} />}
        </Card>
      )}

      <ClientDialog
        open={adding}
        onClose={() => setAdding(false)}
        onSaved={(client) => router.push(ROUTES.client(client.id))}
      />
    </>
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
      <CardHeader title="Income by month" subheader="Payments received, in thousands of naira" />
      <CardContent>
        {total === 0 ? (
          <Typography color="text.secondary" variant="body2" sx={{ py: 6, textAlign: 'center' }}>
            Payments will show up here.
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
import Stack from '@mui/material/Stack';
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
import { TopClients } from './TopClients';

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
                Remove sample data
              </Button>
            )}
            <ButtonLink href={ROUTES.newInvoice} variant="contained" startIcon={<AddRounded />}>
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
                  description="Write your first invoice, or load sample data to see the dashboard filled in."
                  action={
                    <Stack direction="row" spacing={1}>
                      <ButtonLink href={ROUTES.newInvoice} variant="contained">
                        Create an invoice
                      </ButtonLink>
                      <Button variant="outlined" onClick={loadSamples} disabled={load.isPending}>
                        {load.isPending ? 'Loading...' : 'Load sample data'}
                      </Button>
                    </Stack>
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
              <TopClients clients={data.topClients} />
              <RecentInvoices invoices={data.recent} />
            </>
          )}
        </>
      )}
    </>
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
  icon?: ReactNode;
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
          {icon && (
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
          )}
        </CardContent>
      </Card>
    </motion.div>
  );
}
__IT_EOF__

w 'apps/web/src/features/dashboard/TopClients.tsx' <<'__IT_EOF__'
'use client';

import Link from 'next/link';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import CardHeader from '@mui/material/CardHeader';
import Stack from '@mui/material/Stack';
import Typography from '@mui/material/Typography';
import { motion } from 'framer-motion';
import type { TopClient } from '@invoicetrack/types';
import { formatMoneyWhole } from '@invoicetrack/utils';
import { ROUTES } from '@/lib/routes';

export function TopClients({ clients }: { clients: TopClient[] }) {
  if (clients.length === 0) return null;
  const peak = Math.max(...clients.map((c) => c.paid));

  return (
    <Card>
      <CardHeader
        title="Top clients"
        subheader="By money received"
        action={
          <Button component={Link} href={ROUTES.clients} size="small" variant="outlined">
            All clients
          </Button>
        }
      />
      <CardContent sx={{ display: 'grid', gap: 2 }}>
        {clients.map((client, i) => (
          <Box key={client.name}>
            <Stack direction="row" justifyContent="space-between" sx={{ mb: 0.5 }}>
              <Typography variant="body2" sx={{ fontWeight: 600 }}>
                {client.name}
              </Typography>
              <Typography variant="body2" className="tabular" color="text.secondary">
                {formatMoneyWhole(client.paid)}
              </Typography>
            </Stack>
            <Box sx={{ height: 6, borderRadius: 99, bgcolor: 'action.hover', overflow: 'hidden' }}>
              <Box
                component={motion.div}
                initial={{ scaleX: 0 }}
                animate={{ scaleX: 1 }}
                transition={{ duration: 0.7, delay: 0.1 + i * 0.08, ease: [0.22, 1, 0.36, 1] }}
                sx={{
                  height: '100%',
                  width: `${(client.paid / peak) * 100}%`,
                  transformOrigin: 'left',
                  bgcolor: 'primary.main',
                  borderRadius: 99,
                }}
              />
            </Box>
          </Box>
        ))}
      </CardContent>
    </Card>
  );
}
__IT_EOF__

w 'apps/web/src/features/invoices/InvoiceDetailPage.tsx' <<'__IT_EOF__'
'use client';

import { useState } from 'react';
import { useRouter } from 'next/navigation';
import ArrowBackRounded from '@mui/icons-material/ArrowBackRounded';
import ContentCopyRounded from '@mui/icons-material/ContentCopyRounded';
import DeleteOutlineRounded from '@mui/icons-material/DeleteOutlineRounded';
import DownloadRounded from '@mui/icons-material/DownloadRounded';
import EditOutlined from '@mui/icons-material/EditOutlined';
import NotificationsActiveOutlined from '@mui/icons-material/NotificationsActiveOutlined';
import PaymentsOutlined from '@mui/icons-material/PaymentsOutlined';
import SendRounded from '@mui/icons-material/SendRounded';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import CardHeader from '@mui/material/CardHeader';
import Chip from '@mui/material/Chip';
import IconButton from '@mui/material/IconButton';
import Link from '@mui/material/Link';
import Skeleton from '@mui/material/Skeleton';
import Stack from '@mui/material/Stack';
import Table from '@mui/material/Table';
import TableBody from '@mui/material/TableBody';
import TableCell from '@mui/material/TableCell';
import TableContainer from '@mui/material/TableContainer';
import TableHead from '@mui/material/TableHead';
import TableRow from '@mui/material/TableRow';
import Tooltip from '@mui/material/Tooltip';
import Typography from '@mui/material/Typography';
import {
  getErrorMessage,
  invoicesService,
  useDeleteInvoice,
  useDeletePayment,
  useDuplicateInvoice,
  useInvoice,
  useMarkInvoiceSent,
  useRemindInvoice,
  useSendInvoice,
  useVoidInvoice,
} from '@invoicetrack/api-client';
import type { InvoiceDetail } from '@invoicetrack/types';
import { StatusChip, useToast } from '@invoicetrack/ui';
import { bpsToPercent, formatDate, formatMoney, titleCase } from '@invoicetrack/utils';
import { ConfirmDialog } from '@/components/ConfirmDialog';
import { PageHeader, QueryError } from '@/features/dashboard/parts';
import { copyText, saveBlob } from '@/lib/download';
import { ROUTES } from '@/lib/routes';
import { RecordPaymentDialog } from './RecordPaymentDialog';

type Confirm = 'void' | 'delete' | null;

function Fact({ label, value }: { label: string; value: string }) {
  return (
    <Box>
      <Typography variant="caption" color="text.secondary">
        {label}
      </Typography>
      <Typography sx={{ fontWeight: 600 }}>{value}</Typography>
    </Box>
  );
}

export function InvoiceDetailPage({ id }: { id: string }) {
  const router = useRouter();
  const toast = useToast();
  const query = useInvoice(id);
  const send = useSendInvoice();
  const remind = useRemindInvoice();
  const markSent = useMarkInvoiceSent();
  const voidInvoice = useVoidInvoice();
  const remove = useDeleteInvoice();
  const duplicate = useDuplicateInvoice();
  const removePayment = useDeletePayment();
  const [paying, setPaying] = useState(false);
  const [confirm, setConfirm] = useState<Confirm>(null);
  const [downloading, setDownloading] = useState(false);

  if (query.isPending) return <Skeleton variant="rounded" height={460} />;
  if (query.isError) {
    return (
      <QueryError
        message={getErrorMessage(query.error, 'Could not load this invoice')}
        onRetry={() => void query.refetch()}
      />
    );
  }

  const invoice: InvoiceDetail = query.data;
  const balance = Math.max(0, invoice.amount - invoice.amountPaid);
  const draft = invoice.status === 'DRAFT';
  const closed = invoice.status === 'VOID' || invoice.status === 'PAID';
  const money = (amount: number) => formatMoney(amount, invoice.currency);
  const link =
    typeof window === 'undefined'
      ? ''
      : `${window.location.origin}${ROUTES.pay(invoice.publicToken)}`;

  async function download() {
    setDownloading(true);
    try {
      saveBlob(await invoicesService.pdf(invoice.id), `${invoice.number}.pdf`);
    } catch (error) {
      toast.error(getErrorMessage(error, 'Could not create the PDF'));
    } finally {
      setDownloading(false);
    }
  }

  async function copyLink() {
    if (await copyText(link)) toast.success('Invoice link copied');
    else toast.error('Could not copy. Select the link and copy it by hand.');
  }

  const onSent = ({ delivered }: { delivered: boolean }, verb: string) => {
    if (delivered) toast.success(`${verb} to ${invoice.clientName}`);
    else
      toast.info(
        'Email is not set up on the server, so nothing was emailed. Share the link instead.',
      );
  };
  const fail = (error: unknown) => toast.error(getErrorMessage(error));

  return (
    <>
      <Button
        startIcon={<ArrowBackRounded />}
        onClick={() => router.push(ROUTES.invoices)}
        sx={{ justifySelf: 'start', ml: -1 }}
      >
        All invoices
      </Button>
      <PageHeader
        title={invoice.number}
        subtitle={`${invoice.clientName}, ${formatMoney(invoice.amount, invoice.currency)}`}
        action={<StatusChip status={invoice.status} />}
      />

      <Stack direction="row" useFlexGap flexWrap="wrap" gap={1}>
        {draft && (
          <>
            <Button
              variant="contained"
              startIcon={<SendRounded />}
              disabled={send.isPending || !invoice.clientEmail}
              onClick={() =>
                send.mutate(invoice.id, {
                  onSuccess: (r) => onSent(r, 'Invoice sent'),
                  onError: fail,
                })
              }
            >
              {send.isPending ? 'Sending...' : 'Send invoice'}
            </Button>
            <Button
              variant="outlined"
              disabled={markSent.isPending}
              onClick={() =>
                markSent.mutate(invoice.id, {
                  onSuccess: () => toast.success('Marked as sent'),
                  onError: fail,
                })
              }
            >
              Mark as sent
            </Button>
            <Button
              variant="outlined"
              startIcon={<EditOutlined />}
              onClick={() => router.push(ROUTES.editInvoice(invoice.id))}
            >
              Edit
            </Button>
          </>
        )}
        {!draft && !closed && (
          <>
            <Button
              variant="contained"
              startIcon={<PaymentsOutlined />}
              onClick={() => setPaying(true)}
            >
              Record payment
            </Button>
            <Button
              variant="outlined"
              startIcon={<NotificationsActiveOutlined />}
              disabled={remind.isPending || !invoice.clientEmail}
              onClick={() =>
                remind.mutate(invoice.id, {
                  onSuccess: (r) => onSent(r, 'Reminder sent'),
                  onError: fail,
                })
              }
            >
              {remind.isPending ? 'Sending...' : 'Send reminder'}
            </Button>
            <Button
              variant="outlined"
              startIcon={<SendRounded />}
              disabled={send.isPending || !invoice.clientEmail}
              onClick={() =>
                send.mutate(invoice.id, {
                  onSuccess: (r) => onSent(r, 'Invoice sent again'),
                  onError: fail,
                })
              }
            >
              Resend
            </Button>
          </>
        )}
        <Button
          variant="outlined"
          startIcon={<DownloadRounded />}
          disabled={downloading}
          onClick={() => void download()}
        >
          {downloading ? 'Preparing...' : 'PDF'}
        </Button>
        <Button
          variant="outlined"
          disabled={duplicate.isPending}
          onClick={() =>
            duplicate.mutate(invoice.id, {
              onSuccess: (copy) => {
                toast.success(`Copied as ${copy.number}`);
                router.push(ROUTES.invoice(copy.id));
              },
              onError: fail,
            })
          }
        >
          Duplicate
        </Button>
        {draft ? (
          <Button
            color="error"
            startIcon={<DeleteOutlineRounded />}
            onClick={() => setConfirm('delete')}
          >
            Delete
          </Button>
        ) : (
          invoice.status !== 'VOID' && (
            <Button color="error" onClick={() => setConfirm('void')}>
              Void
            </Button>
          )
        )}
      </Stack>

      {draft && !invoice.clientEmail && (
        <Typography variant="body2" color="text.secondary">
          This client has no email on file. Add one on the client page to send by email, or mark the
          invoice as sent and share the link.
        </Typography>
      )}

      <Box
        sx={{
          display: 'grid',
          gap: 3,
          gridTemplateColumns: { xs: 'minmax(0, 1fr)', lg: 'minmax(0, 1.7fr) minmax(0, 1fr)' },
          alignItems: 'start',
        }}
      >
        <Card>
          <CardContent sx={{ display: 'grid', gap: 3 }}>
            <Box
              sx={{
                display: 'grid',
                gap: 2,
                gridTemplateColumns: { xs: 'repeat(2, 1fr)', sm: 'repeat(4, 1fr)' },
              }}
            >
              <Fact label="Client" value={invoice.clientName} />
              <Fact label="Issued" value={formatDate(invoice.issuedAt)} />
              <Fact label="Due" value={formatDate(invoice.dueAt)} />
              <Fact label="Balance" value={money(draft ? invoice.amount : balance)} />
            </Box>

            <TableContainer>
              <Table size="small">
                <TableHead>
                  <TableRow>
                    <TableCell>Description</TableCell>
                    <TableCell align="right">Qty</TableCell>
                    <TableCell align="right">Price</TableCell>
                    <TableCell align="right">Amount</TableCell>
                  </TableRow>
                </TableHead>
                <TableBody>
                  {invoice.items.map((item) => (
                    <TableRow key={item.id}>
                      <TableCell>{item.description}</TableCell>
                      <TableCell align="right">{item.quantity}</TableCell>
                      <TableCell align="right" className="tabular">
                        {money(item.unitPrice)}
                      </TableCell>
                      <TableCell align="right" className="tabular">
                        {money(item.amount)}
                      </TableCell>
                    </TableRow>
                  ))}
                </TableBody>
              </Table>
            </TableContainer>

            <Stack spacing={0.75} sx={{ ml: 'auto', width: { xs: '100%', sm: 300 } }}>
              {[
                ['Subtotal', money(invoice.subtotal)],
                ...(invoice.discountAmount > 0
                  ? [['Discount', `-${money(invoice.discountAmount)}`]]
                  : []),
                ...(invoice.taxAmount > 0
                  ? [[`Tax (${bpsToPercent(invoice.taxBps)}%)`, money(invoice.taxAmount)]]
                  : []),
              ].map(([label, value]) => (
                <Stack key={label} direction="row" justifyContent="space-between">
                  <Typography color="text.secondary">{label}</Typography>
                  <Typography className="tabular">{value}</Typography>
                </Stack>
              ))}
              <Stack
                direction="row"
                justifyContent="space-between"
                sx={{ pt: 0.75, borderTop: 1, borderColor: 'divider' }}
              >
                <Typography sx={{ fontWeight: 700 }}>Total</Typography>
                <Typography className="tabular" sx={{ fontWeight: 700, fontSize: '1.125rem' }}>
                  {money(invoice.amount)}
                </Typography>
              </Stack>
              {invoice.amountPaid > 0 && (
                <>
                  <Stack direction="row" justifyContent="space-between">
                    <Typography color="text.secondary">Paid</Typography>
                    <Typography className="tabular" color="success.main">
                      -{money(invoice.amountPaid)}
                    </Typography>
                  </Stack>
                  <Stack direction="row" justifyContent="space-between">
                    <Typography sx={{ fontWeight: 700 }}>Balance due</Typography>
                    <Typography className="tabular" sx={{ fontWeight: 700 }}>
                      {money(balance)}
                    </Typography>
                  </Stack>
                </>
              )}
            </Stack>

            {invoice.notes && (
              <Box>
                <Typography variant="caption" color="text.secondary">
                  Notes
                </Typography>
                <Typography sx={{ whiteSpace: 'pre-line' }}>{invoice.notes}</Typography>
              </Box>
            )}
          </CardContent>
        </Card>

        <Stack spacing={3}>
          <Card>
            <CardHeader
              title="Payments"
              subheader={invoice.payments.length === 0 ? 'Nothing received yet' : undefined}
            />
            {invoice.payments.length > 0 && (
              <CardContent sx={{ display: 'grid', gap: 1.5 }}>
                {invoice.payments.map((payment) => (
                  <Stack key={payment.id} direction="row" spacing={1} alignItems="center">
                    <Box sx={{ flex: 1, minWidth: 0 }}>
                      <Typography className="tabular" sx={{ fontWeight: 600 }}>
                        {money(payment.amount)}
                      </Typography>
                      <Typography variant="caption" color="text.secondary">
                        {formatDate(payment.paidAt)}, {titleCase(payment.method)}
                        {payment.note ? `, ${payment.note}` : ''}
                      </Typography>
                    </Box>
                    {payment.method !== 'PAYSTACK' && invoice.status !== 'VOID' && (
                      <Tooltip title="Remove this payment">
                        <IconButton
                          size="small"
                          aria-label="Remove payment"
                          disabled={removePayment.isPending}
                          onClick={() =>
                            removePayment.mutate(payment.id, {
                              onSuccess: () => toast.info('Payment removed'),
                              onError: fail,
                            })
                          }
                        >
                          <DeleteOutlineRounded fontSize="small" />
                        </IconButton>
                      </Tooltip>
                    )}
                  </Stack>
                ))}
              </CardContent>
            )}
          </Card>

          <Card>
            <CardHeader title="Share" subheader="Your client can view and pay without an account" />
            <CardContent sx={{ display: 'grid', gap: 1.5, gridTemplateColumns: 'minmax(0, 1fr)' }}>
              {draft ? (
                <Typography variant="body2" color="text.secondary">
                  The link works once the invoice is sent.
                </Typography>
              ) : (
                <>
                  <Stack direction="row" spacing={0.5} alignItems="center">
                    <Link
                      href={link}
                      target="_blank"
                      rel="noreferrer"
                      noWrap
                      sx={{ flex: 1, minWidth: 0, fontSize: '0.8125rem' }}
                    >
                      {link}
                    </Link>
                    <Tooltip title="Copy link">
                      <IconButton
                        size="small"
                        aria-label="Copy invoice link"
                        onClick={() => void copyLink()}
                      >
                        <ContentCopyRounded fontSize="small" />
                      </IconButton>
                    </Tooltip>
                  </Stack>
                  <Stack direction="row" gap={1} flexWrap="wrap">
                    {invoice.sentAt && (
                      <Chip size="small" label={`Sent ${formatDate(invoice.sentAt)}`} />
                    )}
                    {invoice.reminderCount > 0 && (
                      <Chip
                        size="small"
                        label={`${invoice.reminderCount} reminder${invoice.reminderCount === 1 ? '' : 's'}`}
                      />
                    )}
                  </Stack>
                </>
              )}
            </CardContent>
          </Card>
        </Stack>
      </Box>

      {paying && (
        <RecordPaymentDialog
          open
          invoiceId={invoice.id}
          number={invoice.number}
          currency={invoice.currency}
          balance={balance}
          onClose={() => setPaying(false)}
        />
      )}

      <ConfirmDialog
        open={confirm === 'void'}
        title="Void this invoice?"
        body="A voided invoice stays on record but can no longer be paid or sent. This cannot be undone."
        confirmLabel="Void invoice"
        busy={voidInvoice.isPending}
        onClose={() => setConfirm(null)}
        onConfirm={() =>
          voidInvoice.mutate(invoice.id, {
            onSuccess: () => {
              setConfirm(null);
              toast.info('Invoice voided');
            },
            onError: (error) => {
              setConfirm(null);
              fail(error);
            },
          })
        }
      />
      <ConfirmDialog
        open={confirm === 'delete'}
        title="Delete this draft?"
        body="The draft will be removed for good."
        confirmLabel="Delete draft"
        busy={remove.isPending}
        onClose={() => setConfirm(null)}
        onConfirm={() =>
          remove.mutate(invoice.id, {
            onSuccess: () => {
              toast.info('Draft deleted');
              router.push(ROUTES.invoices);
            },
            onError: (error) => {
              setConfirm(null);
              fail(error);
            },
          })
        }
      />
    </>
  );
}
__IT_EOF__

w 'apps/web/src/features/invoices/InvoiceFormPage.tsx' <<'__IT_EOF__'
'use client';

import { useEffect, useMemo, useState } from 'react';
import { useRouter, useSearchParams } from 'next/navigation';
import AddRounded from '@mui/icons-material/AddRounded';
import ArrowBackRounded from '@mui/icons-material/ArrowBackRounded';
import DeleteOutlineRounded from '@mui/icons-material/DeleteOutlineRounded';
import Alert from '@mui/material/Alert';
import Autocomplete from '@mui/material/Autocomplete';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import CardHeader from '@mui/material/CardHeader';
import IconButton from '@mui/material/IconButton';
import MenuItem from '@mui/material/MenuItem';
import Skeleton from '@mui/material/Skeleton';
import Stack from '@mui/material/Stack';
import TextField from '@mui/material/TextField';
import Typography from '@mui/material/Typography';
import {
  getErrorMessage,
  useBusinessProfile,
  useClients,
  useCreateInvoice,
  useInvoice,
  useSendInvoice,
  useUpdateInvoice,
} from '@invoicetrack/api-client';
import type { Client, DiscountType, InvoiceDetail, InvoiceInput } from '@invoicetrack/types';
import { useToast } from '@invoicetrack/ui';
import {
  MAX_INVOICE_AMOUNT,
  bpsToPercent,
  calculateTotals,
  percentToBps,
} from '@invoicetrack/utils';
import { formatMoney } from '@invoicetrack/utils';
import { MoneyField } from '@/components/MoneyField';
import { ClientDialog } from '@/features/clients/ClientDialog';
import { PageHeader, QueryError } from '@/features/dashboard/parts';
import { addDays, fromInputDate, toInputDate } from '@/lib/dates';
import { CURRENCIES } from '@/lib/money';
import { ROUTES } from '@/lib/routes';

interface Line {
  key: number;
  description: string;
  quantity: string;
  unitPrice: number;
}

interface FormState {
  client: Pick<Client, 'id' | 'name' | 'email'> | null;
  issuedAt: string;
  dueAt: string;
  currency: string;
  lines: Line[];
  discountType: DiscountType;
  discountPercent: string;
  discountFixed: number;
  taxPercent: string;
  notes: string;
}

let nextKey = 1;
const blankLine = (): Line => ({ key: nextKey++, description: '', quantity: '1', unitPrice: 0 });

const toNumber = (text: string) => (text.trim() === '' ? NaN : Number(text));

function fromInvoice(invoice: InvoiceDetail): FormState {
  return {
    client: invoice.clientId
      ? { id: invoice.clientId, name: invoice.clientName, email: invoice.clientEmail }
      : null,
    issuedAt: toInputDate(invoice.issuedAt),
    dueAt: toInputDate(invoice.dueAt),
    currency: invoice.currency,
    lines: invoice.items.map((item) => ({
      key: nextKey++,
      description: item.description,
      quantity: String(item.quantity),
      unitPrice: item.unitPrice,
    })),
    discountType: invoice.discountType,
    discountPercent:
      invoice.discountType === 'PERCENT' ? String(bpsToPercent(invoice.discountValue)) : '',
    discountFixed: invoice.discountType === 'FIXED' ? invoice.discountValue : 0,
    taxPercent: invoice.taxBps ? String(bpsToPercent(invoice.taxBps)) : '',
    notes: invoice.notes ?? '',
  };
}

function Totals({ rows }: { rows: [string, string, boolean?][] }) {
  return (
    <Stack spacing={0.75} sx={{ ml: 'auto', width: { xs: '100%', sm: 320 } }}>
      {rows.map(([label, value, strong]) => (
        <Stack key={label} direction="row" justifyContent="space-between">
          <Typography
            color={strong ? 'text.primary' : 'text.secondary'}
            sx={{ fontWeight: strong ? 700 : 400 }}
          >
            {label}
          </Typography>
          <Typography
            className="tabular"
            sx={{ fontWeight: strong ? 700 : 500, fontSize: strong ? '1.125rem' : undefined }}
          >
            {value}
          </Typography>
        </Stack>
      ))}
    </Stack>
  );
}

// The same form writes a new invoice or edits a draft
function InvoiceForm({ invoice }: { invoice?: InvoiceDetail }) {
  const router = useRouter();
  const params = useSearchParams();
  const toast = useToast();
  const profile = useBusinessProfile();
  const clients = useClients({ pageSize: 100 });
  const create = useCreateInvoice();
  const update = useUpdateInvoice(invoice?.id ?? '');
  const send = useSendInvoice();
  const [addingClient, setAddingClient] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const defaults = profile.data;
  const [form, setForm] = useState<FormState>(() => {
    if (invoice) return fromInvoice(invoice);
    const today = new Date();
    return {
      client: null,
      issuedAt: toInputDate(today),
      dueAt: toInputDate(addDays(today, defaults?.defaultDueDays ?? 14)),
      currency: defaults?.currency ?? 'NGN',
      lines: [blankLine()],
      discountType: 'PERCENT',
      discountPercent: '',
      discountFixed: 0,
      taxPercent: defaults?.defaultTaxBps ? String(bpsToPercent(defaults.defaultTaxBps)) : '',
      notes: defaults?.defaultNotes ?? '',
    };
  });

  const wanted = params.get('client');
  const clientOptions = clients.data?.items ?? [];
  const selected =
    form.client ?? (!invoice ? (clientOptions.find((c) => c.id === wanted) ?? null) : null);
  const patch = (next: Partial<FormState>) => setForm((current) => ({ ...current, ...next }));
  const setLine = (key: number, next: Partial<Line>) =>
    setForm((current) => ({
      ...current,
      lines: current.lines.map((line) => (line.key === key ? { ...line, ...next } : line)),
    }));

  const discountValue =
    form.discountType === 'PERCENT'
      ? percentToBps(toNumber(form.discountPercent) || 0)
      : form.discountFixed;
  const taxBps = percentToBps(toNumber(form.taxPercent) || 0);

  const totals = useMemo(
    () =>
      calculateTotals(
        form.lines.map((line) => ({
          quantity: toNumber(line.quantity) || 0,
          unitPrice: line.unitPrice,
        })),
        form.discountType,
        discountValue,
        taxBps,
      ),
    [form.lines, form.discountType, discountValue, taxBps],
  );

  function build(): InvoiceInput | null {
    if (!selected) return fail('Choose a client for this invoice');
    if (form.lines.some((line) => !line.description.trim()))
      return fail('Every line needs a description');
    if (form.lines.some((line) => !(toNumber(line.quantity) > 0)))
      return fail('Every line needs a quantity above zero');
    if (form.dueAt < form.issuedAt) return fail('The due date cannot be before the issue date');
    if (form.discountType === 'PERCENT' && discountValue > 10_000)
      return fail('A discount cannot be more than 100%');
    if (taxBps > 10_000) return fail('Tax cannot be more than 100%');
    if (totals.total > MAX_INVOICE_AMOUNT)
      return fail('An invoice can be at most 20,000,000 in total');
    setError(null);
    return {
      clientId: selected.id,
      issuedAt: fromInputDate(form.issuedAt),
      dueAt: fromInputDate(form.dueAt),
      currency: form.currency,
      items: form.lines.map((line) => ({
        description: line.description.trim(),
        quantity: Number(line.quantity),
        unitPrice: line.unitPrice,
      })),
      discountType: form.discountType,
      discountValue,
      taxBps,
      notes: form.notes.trim() || undefined,
    };
  }

  function fail(message: string): null {
    setError(message);
    window.scrollTo({ top: 0, behavior: 'smooth' });
    return null;
  }

  function save(andSend: boolean) {
    const input = build();
    if (!input) return;
    const onError = (err: unknown) => fail(getErrorMessage(err));
    const done = (saved: InvoiceDetail) => {
      if (!andSend) {
        toast.success('Draft saved');
        return router.push(ROUTES.invoice(saved.id));
      }
      send.mutate(saved.id, {
        onSuccess: ({ delivered }) => {
          if (delivered) toast.success('Invoice sent');
          else toast.info('Marked as sent. Email is not set up, so share the link yourself.');
          router.push(ROUTES.invoice(saved.id));
        },
        onError: (err) => {
          toast.error(`Saved as a draft, but it was not sent. ${getErrorMessage(err)}`);
          router.push(ROUTES.invoice(saved.id));
        },
      });
    };
    if (invoice) update.mutate(input, { onSuccess: done, onError });
    else create.mutate(input, { onSuccess: done, onError });
  }

  const busy = create.isPending || update.isPending || send.isPending;
  const canSend = Boolean(selected?.email);

  return (
    <>
      <Button
        startIcon={<ArrowBackRounded />}
        onClick={() => router.push(invoice ? ROUTES.invoice(invoice.id) : ROUTES.invoices)}
        sx={{ justifySelf: 'start', ml: -1 }}
      >
        {invoice ? invoice.number : 'Invoices'}
      </Button>
      <PageHeader
        title={invoice ? `Edit ${invoice.number}` : 'New invoice'}
        subtitle={
          invoice
            ? 'Drafts can be changed until you send them.'
            : 'The number is added when you save.'
        }
      />

      {error && <Alert severity="error">{error}</Alert>}

      <Card>
        <CardHeader title="Client and dates" />
        <CardContent
          sx={{
            display: 'grid',
            gap: 2,
            gridTemplateColumns: { xs: '1fr', md: '1.4fr 1fr 1fr 0.7fr' },
          }}
        >
          <Autocomplete
            value={selected}
            options={clientOptions}
            loading={clients.isPending}
            getOptionLabel={(option) => option.name}
            isOptionEqualToValue={(a, b) => a.id === b.id}
            onChange={(_, value) => patch({ client: value })}
            noOptionsText="No clients yet"
            renderInput={(inputParams) => (
              <TextField
                {...inputParams}
                label="Client"
                required
                helperText={
                  selected && !selected.email ? (
                    'No email on file. You can still share the invoice link.'
                  ) : (
                    <Button
                      size="small"
                      onClick={() => setAddingClient(true)}
                      sx={{ p: 0, minWidth: 0 }}
                    >
                      Add a new client
                    </Button>
                  )
                }
              />
            )}
          />
          <TextField
            type="date"
            label="Issue date"
            value={form.issuedAt}
            onChange={(e) => patch({ issuedAt: e.target.value })}
            slotProps={{ inputLabel: { shrink: true } }}
          />
          <TextField
            type="date"
            label="Due date"
            value={form.dueAt}
            onChange={(e) => patch({ dueAt: e.target.value })}
            slotProps={{ inputLabel: { shrink: true } }}
          />
          <TextField
            select
            label="Currency"
            value={form.currency}
            onChange={(e) => patch({ currency: e.target.value })}
          >
            {CURRENCIES.map((code) => (
              <MenuItem key={code} value={code}>
                {code}
              </MenuItem>
            ))}
          </TextField>
        </CardContent>
      </Card>

      <Card>
        <CardHeader title="Items" />
        <CardContent sx={{ display: 'grid', gap: 2 }}>
          {form.lines.map((line, index) => (
            <Box
              key={line.key}
              sx={{
                display: 'grid',
                gap: 1.5,
                alignItems: 'start',
                gridTemplateColumns: { xs: '1fr 1fr', md: '2.6fr 0.7fr 1.2fr 1.1fr auto' },
              }}
            >
              <TextField
                label={index === 0 ? 'Description' : undefined}
                placeholder="What the work was"
                value={line.description}
                onChange={(e) => setLine(line.key, { description: e.target.value })}
                slotProps={{ htmlInput: { maxLength: 300, 'aria-label': 'Description' } }}
                sx={{ gridColumn: { xs: '1 / -1', md: 'auto' } }}
              />
              <TextField
                label={index === 0 ? 'Qty' : undefined}
                value={line.quantity}
                onChange={(e) => setLine(line.key, { quantity: e.target.value })}
                slotProps={{ htmlInput: { inputMode: 'decimal', 'aria-label': 'Quantity' } }}
              />
              <MoneyField
                label={index === 0 ? 'Unit price' : undefined}
                value={line.unitPrice}
                slotProps={{ htmlInput: { 'aria-label': 'Unit price' } }}
                currency={form.currency}
                onValueChange={(unitPrice) => setLine(line.key, { unitPrice })}
              />
              <Typography
                className="tabular"
                sx={{ pt: 1, fontWeight: 600, textAlign: { md: 'right' } }}
              >
                {formatMoney(
                  Math.round((toNumber(line.quantity) || 0) * line.unitPrice),
                  form.currency,
                )}
              </Typography>
              <IconButton
                aria-label="Remove line"
                disabled={form.lines.length === 1}
                onClick={() => patch({ lines: form.lines.filter((l) => l.key !== line.key) })}
              >
                <DeleteOutlineRounded fontSize="small" />
              </IconButton>
            </Box>
          ))}
          <Button
            startIcon={<AddRounded />}
            onClick={() => patch({ lines: [...form.lines, blankLine()] })}
            sx={{ justifySelf: 'start' }}
          >
            Add item
          </Button>
        </CardContent>
      </Card>

      <Box
        sx={{
          display: 'grid',
          gap: 3,
          gridTemplateColumns: { xs: '1fr', lg: '1fr 1fr' },
          alignItems: 'start',
        }}
      >
        <Card>
          <CardHeader title="Discount, tax and notes" />
          <CardContent sx={{ display: 'grid', gap: 2 }}>
            <Box
              sx={{
                display: 'grid',
                gap: 1.5,
                gridTemplateColumns: { xs: '1fr 1fr', sm: '1fr 1fr 1fr' },
              }}
            >
              <TextField
                select
                label="Discount"
                value={form.discountType}
                onChange={(e) => patch({ discountType: e.target.value as DiscountType })}
              >
                <MenuItem value="PERCENT">Percent</MenuItem>
                <MenuItem value="FIXED">Amount</MenuItem>
              </TextField>
              {form.discountType === 'PERCENT' ? (
                <TextField
                  label="Discount %"
                  value={form.discountPercent}
                  onChange={(e) => patch({ discountPercent: e.target.value })}
                  slotProps={{ htmlInput: { inputMode: 'decimal' } }}
                />
              ) : (
                <MoneyField
                  label="Discount"
                  value={form.discountFixed}
                  currency={form.currency}
                  onValueChange={(discountFixed) => patch({ discountFixed })}
                />
              )}
              <TextField
                label="Tax %"
                sx={{ gridColumn: { xs: '1 / -1', sm: 'auto' } }}
                value={form.taxPercent}
                onChange={(e) => patch({ taxPercent: e.target.value })}
                helperText="VAT is 7.5%"
                slotProps={{ htmlInput: { inputMode: 'decimal' } }}
              />
            </Box>
            <TextField
              label="Notes shown on the invoice"
              value={form.notes}
              onChange={(e) => patch({ notes: e.target.value })}
              multiline
              minRows={3}
              slotProps={{ htmlInput: { maxLength: 1000 } }}
            />
          </CardContent>
        </Card>

        <Card>
          <CardHeader title="Summary" />
          <CardContent>
            <Totals
              rows={[
                ['Subtotal', formatMoney(totals.subtotal, form.currency)],
                ...(totals.discountAmount > 0
                  ? ([['Discount', `-${formatMoney(totals.discountAmount, form.currency)}`]] as [
                      string,
                      string,
                    ][])
                  : []),
                ...(totals.taxAmount > 0
                  ? ([
                      [
                        `Tax (${bpsToPercent(taxBps)}%)`,
                        formatMoney(totals.taxAmount, form.currency),
                      ],
                    ] as [string, string][])
                  : []),
                ['Total', formatMoney(totals.total, form.currency), true],
              ]}
            />
          </CardContent>
        </Card>
      </Box>

      <Stack
        direction={{ xs: 'column-reverse', sm: 'row' }}
        spacing={1.5}
        sx={{ justifyContent: 'flex-end' }}
      >
        <Button onClick={() => router.back()} disabled={busy}>
          Cancel
        </Button>
        <Button variant="outlined" onClick={() => save(false)} disabled={busy}>
          {busy ? 'Saving...' : 'Save draft'}
        </Button>
        <Button
          variant="contained"
          onClick={() => save(true)}
          disabled={busy || !canSend}
          title={canSend ? undefined : 'Add an email to this client to send by email'}
        >
          Save and send
        </Button>
      </Stack>

      <ClientDialog
        open={addingClient}
        onClose={() => setAddingClient(false)}
        onSaved={(client) => patch({ client })}
      />
    </>
  );
}

export function NewInvoicePage() {
  const profile = useBusinessProfile();
  if (profile.isPending) return <Skeleton variant="rounded" height={420} />;
  return <InvoiceForm />;
}

export function EditInvoicePage({ id }: { id: string }) {
  const router = useRouter();
  const invoice = useInvoice(id);
  const locked = invoice.data !== undefined && invoice.data.status !== 'DRAFT';

  useEffect(() => {
    if (locked) router.replace(ROUTES.invoice(id));
  }, [locked, router, id]);

  if (invoice.isPending || locked) return <Skeleton variant="rounded" height={420} />;
  if (invoice.isError) {
    return (
      <QueryError
        message={getErrorMessage(invoice.error, 'Could not load this invoice')}
        onRetry={() => void invoice.refetch()}
      />
    );
  }
  return <InvoiceForm invoice={invoice.data} />;
}
__IT_EOF__

w 'apps/web/src/features/invoices/InvoiceTable.tsx' <<'__IT_EOF__'
'use client';

import { useRouter } from 'next/navigation';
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

export function InvoiceTable({
  invoices,
  hideClient,
}: {
  invoices: Invoice[];
  hideClient?: boolean;
}) {
  const router = useRouter();
  return (
    <TableContainer>
      <Table size="small">
        <TableHead>
          <TableRow>
            <TableCell>Number</TableCell>
            {!hideClient && <TableCell>Client</TableCell>}
            <TableCell sx={{ display: { xs: 'none', md: 'table-cell' } }}>Issued</TableCell>
            <TableCell>Due</TableCell>
            <TableCell>Status</TableCell>
            <TableCell align="right">Amount</TableCell>
            <TableCell align="right" sx={{ display: { xs: 'none', sm: 'table-cell' } }}>
              Balance
            </TableCell>
          </TableRow>
        </TableHead>
        <TableBody>
          {invoices.map((invoice) => {
            const balance = Math.max(0, invoice.amount - invoice.amountPaid);
            return (
              <TableRow
                key={invoice.id}
                hover
                onClick={() => router.push(ROUTES.invoice(invoice.id))}
                sx={{ cursor: 'pointer' }}
              >
                <TableCell sx={{ fontWeight: 600 }}>{invoice.number}</TableCell>
                {!hideClient && <TableCell>{invoice.clientName}</TableCell>}
                <TableCell sx={{ display: { xs: 'none', md: 'table-cell' } }}>
                  {formatDate(invoice.issuedAt)}
                </TableCell>
                <TableCell>{formatDate(invoice.dueAt)}</TableCell>
                <TableCell>
                  <StatusChip status={invoice.status} />
                </TableCell>
                <TableCell align="right" className="tabular">
                  {formatMoney(invoice.amount, invoice.currency)}
                </TableCell>
                <TableCell
                  align="right"
                  className="tabular"
                  sx={{ display: { xs: 'none', sm: 'table-cell' } }}
                >
                  {balance > 0 && invoice.status !== 'VOID' && invoice.status !== 'DRAFT' ? (
                    formatMoney(balance, invoice.currency)
                  ) : (
                    <Typography component="span" variant="body2" color="text.disabled">
                      –
                    </Typography>
                  )}
                </TableCell>
              </TableRow>
            );
          })}
        </TableBody>
      </Table>
    </TableContainer>
  );
}
__IT_EOF__

w 'apps/web/src/features/invoices/InvoicesPage.tsx' <<'__IT_EOF__'
'use client';

import { useState } from 'react';
import AddRounded from '@mui/icons-material/AddRounded';
import SearchRounded from '@mui/icons-material/SearchRounded';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Card from '@mui/material/Card';
import InputAdornment from '@mui/material/InputAdornment';
import Skeleton from '@mui/material/Skeleton';
import Tab from '@mui/material/Tab';
import Tabs from '@mui/material/Tabs';
import TextField from '@mui/material/TextField';
import Typography from '@mui/material/Typography';
import { getErrorMessage, invoicesService, useInvoices } from '@invoicetrack/api-client';
import type { InvoiceStatus } from '@invoicetrack/types';
import { EmptyState } from '@invoicetrack/ui';
import { ButtonLink } from '@/components/ButtonLink';
import { ExportButton } from '@/components/ExportButton';
import { Pager } from '@/components/Pager';
import { useDebounced } from '@/components/useDebounced';
import { PageHeader, QueryError } from '@/features/dashboard/parts';
import { ROUTES } from '@/lib/routes';
import { InvoiceTable } from './InvoiceTable';

const PAGE_SIZE = 10;

const tabs: { value: InvoiceStatus | 'ALL'; label: string }[] = [
  { value: 'ALL', label: 'All' },
  { value: 'DRAFT', label: 'Draft' },
  { value: 'SENT', label: 'Sent' },
  { value: 'PARTIALLY_PAID', label: 'Part paid' },
  { value: 'OVERDUE', label: 'Overdue' },
  { value: 'PAID', label: 'Paid' },
  { value: 'VOID', label: 'Void' },
];

export function InvoicesPage() {
  const [status, setStatus] = useState<InvoiceStatus | 'ALL'>('ALL');
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);
  const term = useDebounced(search.trim());
  const invoices = useInvoices({
    page,
    pageSize: PAGE_SIZE,
    status: status === 'ALL' ? undefined : status,
    search: term || undefined,
  });
  const data = invoices.data;
  const filtering = status !== 'ALL' || term !== '';
  const nothingYet = data && data.total === 0 && !filtering;

  return (
    <>
      <PageHeader
        title="Invoices"
        subtitle="Create, send and follow every invoice."
        action={
          <>
            <ExportButton
              name="invoices"
              load={() =>
                invoicesService.exportCsv({
                  status: status === 'ALL' ? undefined : status,
                  search: term || undefined,
                })
              }
            />
            <ButtonLink href={ROUTES.newInvoice} variant="contained" startIcon={<AddRounded />}>
              New invoice
            </ButtonLink>
          </>
        }
      />

      {invoices.isError && (
        <QueryError
          message={getErrorMessage(invoices.error)}
          onRetry={() => void invoices.refetch()}
        />
      )}

      {nothingYet ? (
        <Card sx={{ p: 2 }}>
          <EmptyState
            title="No invoices yet"
            description="Add a client, then write your first invoice. It takes about a minute."
            action={
              <ButtonLink href={ROUTES.newInvoice} variant="contained">
                Create an invoice
              </ButtonLink>
            }
          />
        </Card>
      ) : (
        <Card>
          <Box
            sx={{
              px: 2,
              pt: 1,
              display: 'flex',
              flexDirection: { xs: 'column', md: 'row' },
              gap: 1,
              alignItems: { md: 'center' },
            }}
          >
            <Tabs
              value={status}
              onChange={(_, value: InvoiceStatus | 'ALL') => {
                setStatus(value);
                setPage(1);
              }}
              variant="scrollable"
              scrollButtons="auto"
              aria-label="Filter by status"
              sx={{ flex: 1, minWidth: 0 }}
            >
              {tabs.map((tab) => (
                <Tab key={tab.value} value={tab.value} label={tab.label} />
              ))}
            </Tabs>
            <TextField
              placeholder="Search number or client"
              value={search}
              onChange={(event) => {
                setSearch(event.target.value);
                setPage(1);
              }}
              slotProps={{
                input: {
                  startAdornment: (
                    <InputAdornment position="start">
                      <SearchRounded fontSize="small" />
                    </InputAdornment>
                  ),
                },
              }}
              sx={{ minWidth: { md: 260 }, mb: { xs: 1, md: 0 } }}
            />
          </Box>

          {invoices.isPending ? (
            <Box sx={{ p: 2 }}>
              <Skeleton variant="rounded" height={260} />
            </Box>
          ) : data && data.items.length === 0 ? (
            <Box sx={{ p: 4, textAlign: 'center' }}>
              <Typography color="text.secondary">No invoices match these filters.</Typography>
              <Button
                sx={{ mt: 1 }}
                onClick={() => {
                  setStatus('ALL');
                  setSearch('');
                }}
              >
                Clear filters
              </Button>
            </Box>
          ) : (
            data && <InvoiceTable invoices={data.items} />
          )}
          {data && <Pager total={data.total} page={page} pageSize={PAGE_SIZE} onPage={setPage} />}
        </Card>
      )}
    </>
  );
}
__IT_EOF__

w 'apps/web/src/features/invoices/RecordPaymentDialog.tsx' <<'__IT_EOF__'
'use client';

import { useState, type FormEvent } from 'react';
import Alert from '@mui/material/Alert';
import Button from '@mui/material/Button';
import Dialog from '@mui/material/Dialog';
import DialogActions from '@mui/material/DialogActions';
import DialogContent from '@mui/material/DialogContent';
import DialogTitle from '@mui/material/DialogTitle';
import MenuItem from '@mui/material/MenuItem';
import Stack from '@mui/material/Stack';
import TextField from '@mui/material/TextField';
import Typography from '@mui/material/Typography';
import { getErrorMessage, useRecordPayment } from '@invoicetrack/api-client';
import type { RecordPaymentInput } from '@invoicetrack/types';
import { useToast } from '@invoicetrack/ui';
import { formatMoney } from '@invoicetrack/utils';
import { MoneyField } from '@/components/MoneyField';
import { fromInputDate, toInputDate } from '@/lib/dates';

interface RecordPaymentDialogProps {
  open: boolean;
  invoiceId: string;
  number: string;
  currency: string;
  balance: number;
  onClose: () => void;
}

type Method = RecordPaymentInput['method'];

const methods: { value: Method; label: string }[] = [
  { value: 'TRANSFER', label: 'Bank transfer' },
  { value: 'CASH', label: 'Cash' },
  { value: 'OTHER', label: 'Other' },
];

export function RecordPaymentDialog({
  open,
  invoiceId,
  number,
  currency,
  balance,
  onClose,
}: RecordPaymentDialogProps) {
  const toast = useToast();
  const record = useRecordPayment(invoiceId);
  const [amount, setAmount] = useState(balance);
  const [method, setMethod] = useState<Method>('TRANSFER');
  const [error, setError] = useState<string | null>(null);

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    if (amount <= 0) return setError('Enter the amount you received');
    if (amount > balance)
      return setError(`The most you can record is ${formatMoney(balance, currency)}`);
    setError(null);
    const date = String(form.get('date') ?? '');
    record.mutate(
      {
        amount,
        method,
        paidAt: date ? fromInputDate(date) : undefined,
        note: String(form.get('note') ?? '').trim() || undefined,
      },
      {
        onSuccess: () => {
          toast.success('Payment recorded');
          onClose();
        },
        onError: (err) => setError(getErrorMessage(err)),
      },
    );
  }

  return (
    <Dialog open={open} onClose={record.isPending ? undefined : onClose} maxWidth="xs" fullWidth>
      <form onSubmit={submit}>
        <DialogTitle>Record a payment</DialogTitle>
        <DialogContent>
          <Stack spacing={2} sx={{ pt: 1 }}>
            <Typography variant="body2" color="text.secondary">
              {number} has {formatMoney(balance, currency)} left to pay.
            </Typography>
            {error && <Alert severity="error">{error}</Alert>}
            <MoneyField
              label="Amount received"
              value={amount}
              onValueChange={setAmount}
              currency={currency}
              autoFocus
              required
            />
            <TextField
              select
              label="Method"
              value={method}
              onChange={(e) => setMethod(e.target.value as Method)}
            >
              {methods.map((item) => (
                <MenuItem key={item.value} value={item.value}>
                  {item.label}
                </MenuItem>
              ))}
            </TextField>
            <TextField
              name="date"
              type="date"
              label="Date received"
              defaultValue={toInputDate(new Date())}
              slotProps={{ inputLabel: { shrink: true } }}
            />
            <TextField
              name="note"
              label="Note (optional)"
              slotProps={{ htmlInput: { maxLength: 300 } }}
            />
          </Stack>
        </DialogContent>
        <DialogActions sx={{ px: 3, pb: 2 }}>
          <Button onClick={onClose} disabled={record.isPending}>
            Cancel
          </Button>
          <Button type="submit" variant="contained" disabled={record.isPending}>
            {record.isPending ? 'Saving...' : 'Record payment'}
          </Button>
        </DialogActions>
      </form>
    </Dialog>
  );
}
__IT_EOF__

w 'apps/web/src/features/payments/PaymentsPage.tsx' <<'__IT_EOF__'
'use client';

import { useState } from 'react';
import { useRouter } from 'next/navigation';
import AddRounded from '@mui/icons-material/AddRounded';
import Autocomplete from '@mui/material/Autocomplete';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Card from '@mui/material/Card';
import Chip from '@mui/material/Chip';
import Dialog from '@mui/material/Dialog';
import DialogActions from '@mui/material/DialogActions';
import DialogContent from '@mui/material/DialogContent';
import DialogTitle from '@mui/material/DialogTitle';
import Skeleton from '@mui/material/Skeleton';
import Table from '@mui/material/Table';
import TableBody from '@mui/material/TableBody';
import TableCell from '@mui/material/TableCell';
import TableContainer from '@mui/material/TableContainer';
import TableHead from '@mui/material/TableHead';
import TableRow from '@mui/material/TableRow';
import TextField from '@mui/material/TextField';
import ToggleButton from '@mui/material/ToggleButton';
import ToggleButtonGroup from '@mui/material/ToggleButtonGroup';
import {
  getErrorMessage,
  paymentsService,
  useInvoices,
  usePaymentSummary,
  usePayments,
} from '@invoicetrack/api-client';
import type { Invoice, PaymentMethod } from '@invoicetrack/types';
import { EmptyState } from '@invoicetrack/ui';
import { formatDate, formatMoney, formatMoneyWhole, titleCase } from '@invoicetrack/utils';
import { ExportButton } from '@/components/ExportButton';
import { Pager } from '@/components/Pager';
import { PageHeader, QueryError } from '@/features/dashboard/parts';
import { StatCard } from '@/features/dashboard/StatCard';
import { RecordPaymentDialog } from '@/features/invoices/RecordPaymentDialog';
import { ROUTES } from '@/lib/routes';

const PAGE_SIZE = 12;
const OPEN = ['SENT', 'PARTIALLY_PAID', 'OVERDUE', 'DRAFT'];

function PickInvoice({
  onPick,
  onClose,
}: {
  onPick: (invoice: Invoice) => void;
  onClose: () => void;
}) {
  const invoices = useInvoices({ pageSize: 50 });
  const options = (invoices.data?.items ?? []).filter(
    (invoice) => OPEN.includes(invoice.status) && invoice.amount > invoice.amountPaid,
  );
  const [chosen, setChosen] = useState<Invoice | null>(null);

  return (
    <Dialog open onClose={onClose} maxWidth="xs" fullWidth>
      <DialogTitle>Which invoice was paid?</DialogTitle>
      <DialogContent>
        <Autocomplete
          sx={{ pt: 1 }}
          options={options}
          loading={invoices.isPending}
          value={chosen}
          onChange={(_, value) => setChosen(value)}
          getOptionLabel={(invoice) => `${invoice.number}, ${invoice.clientName}`}
          noOptionsText="No unpaid invoices"
          renderInput={(params) => <TextField {...params} label="Invoice" autoFocus />}
        />
      </DialogContent>
      <DialogActions sx={{ px: 3, pb: 2 }}>
        <Button onClick={onClose}>Cancel</Button>
        <Button variant="contained" disabled={!chosen} onClick={() => chosen && onPick(chosen)}>
          Continue
        </Button>
      </DialogActions>
    </Dialog>
  );
}

export function PaymentsPage() {
  const router = useRouter();
  const [method, setMethod] = useState<PaymentMethod | 'ALL'>('ALL');
  const [page, setPage] = useState(1);
  const [picking, setPicking] = useState(false);
  const [target, setTarget] = useState<Invoice | null>(null);
  const summary = usePaymentSummary();
  const payments = usePayments({
    page,
    pageSize: PAGE_SIZE,
    method: method === 'ALL' ? undefined : method,
  });
  const data = payments.data;
  const nothingYet = data && data.total === 0 && method === 'ALL';

  return (
    <>
      <PageHeader
        title="Payments"
        subtitle="Every payment you have received, online or by hand."
        action={
          <>
            <ExportButton
              name="payments"
              load={() => paymentsService.exportCsv(method === 'ALL' ? undefined : method)}
            />
            <Button variant="contained" startIcon={<AddRounded />} onClick={() => setPicking(true)}>
              Record payment
            </Button>
          </>
        }
      />

      {summary.data && (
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
            tone="success"
            label="This month"
            value={formatMoneyWhole(summary.data.thisMonth)}
            hint="Received so far"
          />
          <StatCard
            index={1}
            label="All time"
            value={formatMoneyWhole(summary.data.allTime)}
            hint={`${summary.data.count} payments`}
          />
          <StatCard
            index={2}
            tone="info"
            label="Via Paystack"
            value={formatMoneyWhole(summary.data.byMethod.PAYSTACK)}
            hint="Paid online"
          />
          <StatCard
            index={3}
            label="By hand"
            value={formatMoneyWhole(
              summary.data.byMethod.TRANSFER +
                summary.data.byMethod.CASH +
                summary.data.byMethod.OTHER,
            )}
            hint="Transfers and cash"
          />
        </Box>
      )}

      {payments.isError && (
        <QueryError
          message={getErrorMessage(payments.error)}
          onRetry={() => void payments.refetch()}
        />
      )}

      {nothingYet ? (
        <Card sx={{ p: 2 }}>
          <EmptyState
            title="No payments yet"
            description="Payments show up here when a client pays online or when you record one by hand."
          />
        </Card>
      ) : (
        <Card>
          <Box sx={{ p: 2 }}>
            <ToggleButtonGroup
              exclusive
              size="small"
              value={method}
              aria-label="Filter by method"
              onChange={(_, value: PaymentMethod | 'ALL' | null) => {
                if (value) {
                  setMethod(value);
                  setPage(1);
                }
              }}
            >
              {(['ALL', 'PAYSTACK', 'TRANSFER', 'CASH', 'OTHER'] as const).map((value) => (
                <ToggleButton key={value} value={value} sx={{ px: 1.75 }}>
                  {value === 'ALL' ? 'All' : titleCase(value)}
                </ToggleButton>
              ))}
            </ToggleButtonGroup>
          </Box>
          {payments.isPending ? (
            <Box sx={{ p: 2 }}>
              <Skeleton variant="rounded" height={240} />
            </Box>
          ) : (
            <TableContainer>
              <Table size="small">
                <TableHead>
                  <TableRow>
                    <TableCell>Date</TableCell>
                    <TableCell>Invoice</TableCell>
                    <TableCell sx={{ display: { xs: 'none', sm: 'table-cell' } }}>Client</TableCell>
                    <TableCell>Method</TableCell>
                    <TableCell align="right">Amount</TableCell>
                  </TableRow>
                </TableHead>
                <TableBody>
                  {data?.items.map((payment) => (
                    <TableRow
                      key={payment.id}
                      hover
                      onClick={() => router.push(ROUTES.invoice(payment.invoiceId))}
                      sx={{ cursor: 'pointer' }}
                    >
                      <TableCell>{formatDate(payment.paidAt)}</TableCell>
                      <TableCell sx={{ fontWeight: 600 }}>{payment.invoiceNumber}</TableCell>
                      <TableCell sx={{ display: { xs: 'none', sm: 'table-cell' } }}>
                        {payment.clientName}
                      </TableCell>
                      <TableCell>
                        <Chip
                          size="small"
                          label={titleCase(payment.method)}
                          variant={payment.method === 'PAYSTACK' ? 'filled' : 'outlined'}
                        />
                      </TableCell>
                      <TableCell align="right" className="tabular" sx={{ fontWeight: 600 }}>
                        {formatMoney(payment.amount, payment.currency)}
                      </TableCell>
                    </TableRow>
                  ))}
                </TableBody>
              </Table>
            </TableContainer>
          )}
          {data && <Pager total={data.total} page={page} pageSize={PAGE_SIZE} onPage={setPage} />}
        </Card>
      )}

      {picking && (
        <PickInvoice
          onClose={() => setPicking(false)}
          onPick={(invoice) => {
            setPicking(false);
            setTarget(invoice);
          }}
        />
      )}
      {target && (
        <RecordPaymentDialog
          open
          invoiceId={target.id}
          number={target.number}
          currency={target.currency}
          balance={target.amount - target.amountPaid}
          onClose={() => setTarget(null)}
        />
      )}
    </>
  );
}
__IT_EOF__

w 'apps/web/src/features/public/PublicInvoicePage.tsx' <<'__IT_EOF__'
'use client';

import { useEffect, useRef, useState, type FormEvent } from 'react';
import { useSearchParams } from 'next/navigation';
import CheckCircleRounded from '@mui/icons-material/CheckCircleRounded';
import DownloadRounded from '@mui/icons-material/DownloadRounded';
import LockOutlined from '@mui/icons-material/LockOutlined';
import Alert from '@mui/material/Alert';
import Avatar from '@mui/material/Avatar';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import CircularProgress from '@mui/material/CircularProgress';
import Container from '@mui/material/Container';
import Paper from '@mui/material/Paper';
import Stack from '@mui/material/Stack';
import Table from '@mui/material/Table';
import TableBody from '@mui/material/TableBody';
import TableCell from '@mui/material/TableCell';
import TableContainer from '@mui/material/TableContainer';
import TableHead from '@mui/material/TableHead';
import TableRow from '@mui/material/TableRow';
import TextField from '@mui/material/TextField';
import Typography from '@mui/material/Typography';
import {
  getErrorMessage,
  publicService,
  usePayInvoice,
  usePublicInvoice,
  useVerifyPayment,
} from '@invoicetrack/api-client';
import type { PublicInvoice } from '@invoicetrack/types';
import { Logo, StatusChip, ThemeModeToggle } from '@invoicetrack/ui';
import { bpsToPercent, formatDate, formatMoney, titleCase } from '@invoicetrack/utils';
import { MoneyField } from '@/components/MoneyField';
import { site } from '@/lib/site';

function Row({ label, value, strong }: { label: string; value: string; strong?: boolean }) {
  return (
    <Stack direction="row" justifyContent="space-between">
      <Typography
        color={strong ? 'text.primary' : 'text.secondary'}
        sx={{ fontWeight: strong ? 700 : 400 }}
      >
        {label}
      </Typography>
      <Typography className="tabular" sx={{ fontWeight: strong ? 700 : 500 }}>
        {value}
      </Typography>
    </Stack>
  );
}

function PayPanel({ token, invoice }: { token: string; invoice: PublicInvoice }) {
  const pay = usePayInvoice(token);
  const [amount, setAmount] = useState(invoice.balance);
  const [error, setError] = useState<string | null>(null);
  const money = (value: number) => formatMoney(value, invoice.currency);

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const email = String(new FormData(event.currentTarget).get('email') ?? '').trim();
    if (amount <= 0 || amount > invoice.balance)
      return setError(`Enter an amount up to ${money(invoice.balance)}`);
    setError(null);
    pay.mutate(
      { email, amount },
      {
        onSuccess: ({ authorizationUrl }) => window.location.assign(authorizationUrl),
        onError: (err) => setError(getErrorMessage(err)),
      },
    );
  }

  return (
    <Paper
      variant="sheet"
      component="form"
      onSubmit={submit}
      sx={{ p: 3, display: 'grid', gap: 2 }}
    >
      <Box>
        <Typography variant="h5">Pay this invoice</Typography>
        <Typography variant="body2" color="text.secondary">
          Pay all of it, or part now and the rest later.
        </Typography>
      </Box>
      {error && <Alert severity="error">{error}</Alert>}
      <TextField
        name="email"
        type="email"
        label="Your email"
        helperText="Paystack sends your receipt here"
        required
      />
      <MoneyField
        label="Amount"
        value={amount}
        onValueChange={setAmount}
        currency={invoice.currency}
        required
      />
      <Button type="submit" variant="contained" size="large" disabled={pay.isPending}>
        {pay.isPending ? 'Opening Paystack...' : `Pay ${money(amount)}`}
      </Button>
      <Stack direction="row" spacing={0.75} alignItems="center" justifyContent="center">
        <LockOutlined sx={{ fontSize: 14, color: 'text.secondary' }} />
        <Typography variant="caption" color="text.secondary">
          Secure checkout by Paystack
        </Typography>
      </Stack>
    </Paper>
  );
}

export function PublicInvoicePage({ token }: { token: string }) {
  const params = useSearchParams();
  const reference = params.get('reference') ?? params.get('trxref');
  const query = usePublicInvoice(token);
  const verify = useVerifyPayment(token);
  const checked = useRef<string | null>(null);

  // Paystack sends the client back here with the payment reference
  useEffect(() => {
    if (reference && checked.current !== reference) {
      checked.current = reference;
      verify.mutate(reference);
    }
  }, [reference, verify]);

  const invoice = query.data;
  const money = (value: number) => formatMoney(value, invoice?.currency);

  return (
    <Box sx={{ minHeight: '100dvh', bgcolor: 'background.default' }}>
      <Container maxWidth="md" sx={{ py: 3 }}>
        <Stack direction="row" justifyContent="space-between" alignItems="center" sx={{ mb: 3 }}>
          <Logo name={site.name} />
          <ThemeModeToggle />
        </Stack>

        {query.isPending && (
          <Stack alignItems="center" spacing={2} sx={{ py: 10 }}>
            <CircularProgress aria-label="Loading invoice" />
            <Typography color="text.secondary" variant="body2">
              Loading the invoice. The first load can take a few seconds.
            </Typography>
          </Stack>
        )}

        {query.isError && (
          <Alert severity="error">
            {getErrorMessage(query.error, 'This invoice link is not valid.')}
          </Alert>
        )}

        {invoice && (
          <Box sx={{ display: 'grid', gap: 3 }}>
            {verify.isPending && (
              <Alert severity="info">Confirming your payment with Paystack...</Alert>
            )}
            {verify.isSuccess && (
              <Alert severity="success" icon={<CheckCircleRounded />}>
                Payment received. Thank you.
              </Alert>
            )}
            {verify.isError && <Alert severity="error">{getErrorMessage(verify.error)}</Alert>}

            <Box
              sx={{
                display: 'grid',
                gap: 3,
                gridTemplateColumns: {
                  xs: 'minmax(0, 1fr)',
                  md: 'minmax(0, 1.6fr) minmax(0, 1fr)',
                },
                alignItems: 'start',
              }}
            >
              <Paper variant="sheet" sx={{ p: { xs: 2.5, sm: 4 }, display: 'grid', gap: 3 }}>
                <Stack
                  direction="row"
                  justifyContent="space-between"
                  alignItems="flex-start"
                  gap={2}
                >
                  <Stack direction="row" spacing={1.5} alignItems="center" sx={{ minWidth: 0 }}>
                    {invoice.business.logo && (
                      <Avatar
                        variant="rounded"
                        src={invoice.business.logo}
                        sx={{ width: 48, height: 48 }}
                      />
                    )}
                    <Box sx={{ minWidth: 0 }}>
                      <Typography variant="h5" noWrap>
                        {invoice.business.name || 'Invoice'}
                      </Typography>
                      <Typography
                        variant="body2"
                        color="text.secondary"
                        sx={{ whiteSpace: 'pre-line' }}
                      >
                        {[invoice.business.address, invoice.business.email, invoice.business.phone]
                          .filter(Boolean)
                          .join('\n')}
                      </Typography>
                    </Box>
                  </Stack>
                  <Box sx={{ textAlign: 'right' }}>
                    <Typography variant="overline" color="text.secondary">
                      Invoice
                    </Typography>
                    <Typography variant="h4">{invoice.number}</Typography>
                    <StatusChip status={invoice.status} />
                  </Box>
                </Stack>

                <Box sx={{ display: 'grid', gap: 2, gridTemplateColumns: 'repeat(3, 1fr)' }}>
                  <Box>
                    <Typography variant="caption" color="text.secondary">
                      Billed to
                    </Typography>
                    <Typography sx={{ fontWeight: 600 }}>{invoice.clientName}</Typography>
                  </Box>
                  <Box>
                    <Typography variant="caption" color="text.secondary">
                      Issued
                    </Typography>
                    <Typography sx={{ fontWeight: 600 }}>{formatDate(invoice.issuedAt)}</Typography>
                  </Box>
                  <Box>
                    <Typography variant="caption" color="text.secondary">
                      Due
                    </Typography>
                    <Typography sx={{ fontWeight: 600 }}>{formatDate(invoice.dueAt)}</Typography>
                  </Box>
                </Box>

                <TableContainer>
                  <Table size="small">
                    <TableHead>
                      <TableRow>
                        <TableCell>Description</TableCell>
                        <TableCell align="right">Qty</TableCell>
                        <TableCell align="right">Amount</TableCell>
                      </TableRow>
                    </TableHead>
                    <TableBody>
                      {invoice.items.map((item) => (
                        <TableRow key={item.id}>
                          <TableCell>{item.description}</TableCell>
                          <TableCell align="right">{item.quantity}</TableCell>
                          <TableCell align="right" className="tabular">
                            {money(item.amount)}
                          </TableCell>
                        </TableRow>
                      ))}
                    </TableBody>
                  </Table>
                </TableContainer>

                <Stack spacing={0.75} sx={{ ml: 'auto', width: { xs: '100%', sm: 300 } }}>
                  <Row label="Subtotal" value={money(invoice.subtotal)} />
                  {invoice.discountAmount > 0 && (
                    <Row label="Discount" value={`-${money(invoice.discountAmount)}`} />
                  )}
                  {invoice.taxAmount > 0 && (
                    <Row
                      label={`Tax (${bpsToPercent(invoice.taxBps)}%)`}
                      value={money(invoice.taxAmount)}
                    />
                  )}
                  <Row label="Total" value={money(invoice.amount)} strong />
                  {invoice.amountPaid > 0 && (
                    <Row label="Paid" value={`-${money(invoice.amountPaid)}`} />
                  )}
                  <Row label="Balance due" value={money(invoice.balance)} strong />
                </Stack>

                {invoice.payments.length > 0 && (
                  <Box>
                    <Typography variant="caption" color="text.secondary">
                      Payments received
                    </Typography>
                    {invoice.payments.map((payment, index) => (
                      <Typography key={index} variant="body2">
                        {formatDate(payment.paidAt)}, {titleCase(payment.method)},{' '}
                        {money(payment.amount)}
                      </Typography>
                    ))}
                  </Box>
                )}

                {invoice.notes && (
                  <Box>
                    <Typography variant="caption" color="text.secondary">
                      Notes
                    </Typography>
                    <Typography variant="body2" sx={{ whiteSpace: 'pre-line' }}>
                      {invoice.notes}
                    </Typography>
                  </Box>
                )}

                <Button
                  component="a"
                  href={publicService.pdfUrl(token)}
                  variant="outlined"
                  startIcon={<DownloadRounded />}
                  sx={{ justifySelf: 'start' }}
                >
                  Download PDF
                </Button>
              </Paper>

              <Stack spacing={2}>
                {invoice.canPay ? (
                  <PayPanel key={invoice.amountPaid} token={token} invoice={invoice} />
                ) : (
                  <Paper variant="panel" sx={{ p: 3 }}>
                    <Typography variant="h5">
                      {invoice.status === 'PAID'
                        ? 'This invoice is paid'
                        : invoice.status === 'VOID'
                          ? 'This invoice was cancelled'
                          : 'Pay by transfer'}
                    </Typography>
                    <Typography
                      variant="body2"
                      color="text.secondary"
                      sx={{ mt: 0.75, whiteSpace: 'pre-line' }}
                    >
                      {invoice.status === 'PAID'
                        ? 'Nothing more is due. Thank you.'
                        : invoice.status === 'VOID'
                          ? 'There is nothing to pay.'
                          : (invoice.business.bankDetails ??
                            'Online payment is not available for this invoice. Contact the sender to pay.')}
                    </Typography>
                  </Paper>
                )}
                {invoice.canPay && invoice.business.bankDetails && (
                  <Paper variant="panel" sx={{ p: 2.5 }}>
                    <Typography variant="subtitle2">Prefer a bank transfer?</Typography>
                    <Typography
                      variant="body2"
                      color="text.secondary"
                      sx={{ mt: 0.5, whiteSpace: 'pre-line' }}
                    >
                      {invoice.business.bankDetails}
                    </Typography>
                  </Paper>
                )}
              </Stack>
            </Box>
          </Box>
        )}

        <Typography
          variant="caption"
          color="text.secondary"
          sx={{ display: 'block', textAlign: 'center', mt: 5 }}
        >
          Sent with {site.name}
        </Typography>
      </Container>
    </Box>
  );
}
__IT_EOF__

w 'apps/web/src/features/settings/ProfileForms.tsx' <<'__IT_EOF__'
'use client';

import { useRef, useState, type FormEvent } from 'react';
import ImageOutlined from '@mui/icons-material/ImageOutlined';
import Alert from '@mui/material/Alert';
import Avatar from '@mui/material/Avatar';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import CardHeader from '@mui/material/CardHeader';
import MenuItem from '@mui/material/MenuItem';
import Stack from '@mui/material/Stack';
import TextField from '@mui/material/TextField';
import Typography from '@mui/material/Typography';
import { getErrorMessage, useSaveBusinessProfile } from '@invoicetrack/api-client';
import type { BusinessProfile, BusinessProfileInput } from '@invoicetrack/types';
import { useToast } from '@invoicetrack/ui';
import { bpsToPercent, percentToBps } from '@invoicetrack/utils';
import { CURRENCIES } from '@/lib/money';

const MAX_LOGO_BYTES = 250_000;

const nullable = (value: FormDataEntryValue | null) => String(value ?? '').trim() || null;

function useProfileSave() {
  const toast = useToast();
  const save = useSaveBusinessProfile();
  const [error, setError] = useState<string | null>(null);

  function submit(input: BusinessProfileInput, message: string) {
    setError(null);
    save.mutate(input, {
      onSuccess: () => toast.success(message),
      onError: (err) => setError(getErrorMessage(err)),
    });
  }
  return { submit, error, busy: save.isPending };
}

export function BusinessForm({ profile }: { profile: BusinessProfile }) {
  const { submit, error, busy } = useProfileSave();
  const [logo, setLogo] = useState(profile.logo);
  const [logoError, setLogoError] = useState<string | null>(null);
  const picker = useRef<HTMLInputElement>(null);

  function pickLogo(file: File | undefined) {
    if (!file) return;
    if (!['image/png', 'image/jpeg'].includes(file.type))
      return setLogoError('Use a PNG or JPEG image');
    if (file.size > MAX_LOGO_BYTES) return setLogoError('Keep the logo under 250 KB');
    const reader = new FileReader();
    reader.onload = () => {
      setLogoError(null);
      setLogo(String(reader.result));
    };
    reader.readAsDataURL(file);
  }

  function onSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    submit(
      {
        ...profile,
        businessName: String(form.get('businessName') ?? '').trim(),
        email: nullable(form.get('email')),
        phone: nullable(form.get('phone')),
        address: nullable(form.get('address')),
        bankDetails: nullable(form.get('bankDetails')),
        logo,
      },
      'Business details saved',
    );
  }

  return (
    <Card component="form" onSubmit={onSubmit}>
      <CardHeader
        title="Business details"
        subheader="Shown on every invoice, PDF and payment page"
      />
      <CardContent sx={{ display: 'grid', gap: 2.5, maxWidth: 640 }}>
        {error && <Alert severity="error">{error}</Alert>}
        <Stack direction="row" spacing={2} alignItems="center">
          <Avatar
            variant="rounded"
            src={logo ?? undefined}
            sx={{ width: 64, height: 64, bgcolor: 'action.hover', color: 'text.secondary' }}
          >
            <ImageOutlined />
          </Avatar>
          <Box>
            <Stack direction="row" spacing={1}>
              <Button size="small" variant="outlined" onClick={() => picker.current?.click()}>
                {logo ? 'Change logo' : 'Upload logo'}
              </Button>
              {logo && (
                <Button size="small" color="inherit" onClick={() => setLogo(null)}>
                  Remove
                </Button>
              )}
            </Stack>
            <Typography
              variant="caption"
              color={logoError ? 'error' : 'text.secondary'}
              component="p"
              sx={{ mt: 0.5 }}
            >
              {logoError ?? 'PNG or JPEG, up to 250 KB'}
            </Typography>
          </Box>
          <input
            ref={picker}
            type="file"
            accept="image/png,image/jpeg"
            hidden
            onChange={(event) => {
              pickLogo(event.target.files?.[0]);
              event.target.value = '';
            }}
          />
        </Stack>
        <TextField
          name="businessName"
          label="Business or your name"
          defaultValue={profile.businessName}
          required
          slotProps={{ htmlInput: { maxLength: 120 } }}
        />
        <Box sx={{ display: 'grid', gap: 2, gridTemplateColumns: { xs: '1fr', sm: '1fr 1fr' } }}>
          <TextField
            name="email"
            type="email"
            label="Contact email"
            defaultValue={profile.email ?? ''}
          />
          <TextField name="phone" label="Phone" defaultValue={profile.phone ?? ''} />
        </Box>
        <TextField
          name="address"
          label="Address"
          defaultValue={profile.address ?? ''}
          multiline
          minRows={2}
        />
        <TextField
          name="bankDetails"
          label="Payment details"
          defaultValue={profile.bankDetails ?? ''}
          multiline
          minRows={2}
          helperText="Account name, number and bank. Printed on invoices for clients who pay by transfer."
        />
        <Box>
          <Button type="submit" variant="contained" disabled={busy}>
            {busy ? 'Saving...' : 'Save changes'}
          </Button>
        </Box>
      </CardContent>
    </Card>
  );
}

export function InvoicingForm({ profile }: { profile: BusinessProfile }) {
  const { submit, error, busy } = useProfileSave();

  function onSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    submit(
      {
        ...profile,
        currency: String(form.get('currency')),
        invoicePrefix:
          String(form.get('invoicePrefix') ?? '')
            .trim()
            .toUpperCase() || 'INV',
        nextNumber: Number(form.get('nextNumber')) || profile.nextNumber,
        defaultDueDays: Number(form.get('defaultDueDays')) || 0,
        defaultTaxBps: percentToBps(Number(form.get('defaultTax')) || 0),
        defaultNotes: nullable(form.get('defaultNotes')),
      },
      'Invoice defaults saved',
    );
  }

  return (
    <Card component="form" onSubmit={onSubmit}>
      <CardHeader title="Invoice defaults" subheader="Used whenever you start a new invoice" />
      <CardContent sx={{ display: 'grid', gap: 2.5, maxWidth: 640 }}>
        {error && <Alert severity="error">{error}</Alert>}
        <Box
          sx={{ display: 'grid', gap: 2, gridTemplateColumns: { xs: '1fr', sm: 'repeat(3, 1fr)' } }}
        >
          <TextField select name="currency" label="Currency" defaultValue={profile.currency}>
            {CURRENCIES.map((code) => (
              <MenuItem key={code} value={code}>
                {code}
              </MenuItem>
            ))}
          </TextField>
          <TextField
            name="invoicePrefix"
            label="Number prefix"
            defaultValue={profile.invoicePrefix}
            helperText="Gives INV-0001"
            slotProps={{ htmlInput: { maxLength: 8 } }}
          />
          <TextField
            name="nextNumber"
            type="number"
            label="Next number"
            defaultValue={profile.nextNumber}
            slotProps={{ htmlInput: { min: profile.nextNumber, max: 999999 } }}
          />
        </Box>
        <Box sx={{ display: 'grid', gap: 2, gridTemplateColumns: { xs: '1fr', sm: '1fr 1fr' } }}>
          <TextField
            name="defaultDueDays"
            type="number"
            label="Payment terms (days)"
            defaultValue={profile.defaultDueDays}
            slotProps={{ htmlInput: { min: 0, max: 365 } }}
          />
          <TextField
            name="defaultTax"
            label="Default tax %"
            defaultValue={profile.defaultTaxBps ? bpsToPercent(profile.defaultTaxBps) : ''}
            helperText="Leave empty for none. VAT is 7.5%"
            slotProps={{ htmlInput: { inputMode: 'decimal' } }}
          />
        </Box>
        <TextField
          name="defaultNotes"
          label="Default invoice notes"
          defaultValue={profile.defaultNotes ?? ''}
          multiline
          minRows={3}
          helperText="Terms or a thank you line, added to each new invoice"
        />
        <Box>
          <Button type="submit" variant="contained" disabled={busy}>
            {busy ? 'Saving...' : 'Save defaults'}
          </Button>
        </Box>
      </CardContent>
    </Card>
  );
}
__IT_EOF__

w 'apps/web/src/features/settings/SettingsPage.tsx' <<'__IT_EOF__'
'use client';

import { useState, type FormEvent } from 'react';
import { useRouter } from 'next/navigation';
import Alert from '@mui/material/Alert';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import CardHeader from '@mui/material/CardHeader';
import Dialog from '@mui/material/Dialog';
import DialogActions from '@mui/material/DialogActions';
import DialogContent from '@mui/material/DialogContent';
import DialogContentText from '@mui/material/DialogContentText';
import DialogTitle from '@mui/material/DialogTitle';
import Skeleton from '@mui/material/Skeleton';
import Stack from '@mui/material/Stack';
import Tab from '@mui/material/Tab';
import Tabs from '@mui/material/Tabs';
import TextField from '@mui/material/TextField';
import Typography from '@mui/material/Typography';
import {
  getErrorMessage,
  useBusinessProfile,
  useChangePassword,
  useClearSampleInvoices,
  useCreateSampleSet,
  useDeleteAccount,
  useUpdateAccount,
} from '@invoicetrack/api-client';
import { ThemeModeToggle, useToast } from '@invoicetrack/ui';
import { useAuth } from '@/features/auth/AuthProvider';
import { PageHeader, QueryError } from '@/features/dashboard/parts';
import { ROUTES } from '@/lib/routes';
import { clearToken } from '@/lib/token';
import { BusinessForm, InvoicingForm } from './ProfileForms';

type Section = 'business' | 'invoicing' | 'account' | 'data';

function AccountSection() {
  const toast = useToast();
  const { user, updateUser } = useAuth();
  const rename = useUpdateAccount();
  const change = useChangePassword();
  const [passwordError, setPasswordError] = useState<string | null>(null);

  function saveName(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const name = String(new FormData(event.currentTarget).get('name') ?? '');
    rename.mutate(
      { name },
      {
        onSuccess: (next) => {
          updateUser(next);
          toast.success('Name updated');
        },
        onError: (error) => toast.error(getErrorMessage(error)),
      },
    );
  }

  function savePassword(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = event.currentTarget;
    const data = new FormData(form);
    const next = String(data.get('newPassword'));
    if (next !== String(data.get('confirm')))
      return setPasswordError('The new passwords do not match');
    setPasswordError(null);
    change.mutate(
      { currentPassword: String(data.get('currentPassword')), newPassword: next },
      {
        onSuccess: () => {
          form.reset();
          toast.success('Password changed');
        },
        onError: (error) => setPasswordError(getErrorMessage(error)),
      },
    );
  }

  return (
    <Box sx={{ display: 'grid', gap: 3, maxWidth: 640 }}>
      <Card component="form" onSubmit={saveName}>
        <CardHeader title="Your account" subheader={user?.email} />
        <CardContent sx={{ display: 'grid', gap: 2 }}>
          <TextField
            name="name"
            label="Your name"
            defaultValue={user?.name ?? ''}
            slotProps={{ htmlInput: { maxLength: 80 } }}
          />
          <Box>
            <Button type="submit" variant="contained" disabled={rename.isPending}>
              {rename.isPending ? 'Saving...' : 'Save name'}
            </Button>
          </Box>
        </CardContent>
      </Card>

      <Card component="form" onSubmit={savePassword}>
        <CardHeader title="Change password" />
        <CardContent sx={{ display: 'grid', gap: 2 }}>
          {passwordError && <Alert severity="error">{passwordError}</Alert>}
          <TextField
            name="currentPassword"
            type="password"
            label="Current password"
            autoComplete="current-password"
            required
          />
          <TextField
            name="newPassword"
            type="password"
            label="New password"
            autoComplete="new-password"
            helperText="At least 8 characters"
            required
            slotProps={{ htmlInput: { minLength: 8, maxLength: 72 } }}
          />
          <TextField
            name="confirm"
            type="password"
            label="Repeat new password"
            autoComplete="new-password"
            required
          />
          <Box>
            <Button type="submit" variant="contained" disabled={change.isPending}>
              {change.isPending ? 'Saving...' : 'Change password'}
            </Button>
          </Box>
        </CardContent>
      </Card>

      <Card>
        <CardHeader title="Appearance" subheader="Light, dark or follow your device" />
        <CardContent>
          <ThemeModeToggle />
        </CardContent>
      </Card>
    </Box>
  );
}

function DataSection() {
  const router = useRouter();
  const toast = useToast();
  const { logout } = useAuth();
  const load = useCreateSampleSet();
  const clear = useClearSampleInvoices();
  const remove = useDeleteAccount();
  const [deleting, setDeleting] = useState(false);
  const [error, setError] = useState<string | null>(null);

  function deleteAccount(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const password = String(new FormData(event.currentTarget).get('password') ?? '');
    setError(null);
    remove.mutate(
      { password },
      {
        onSuccess: () => {
          clearToken();
          router.push(ROUTES.home);
          window.setTimeout(logout, 300);
        },
        onError: (err) => setError(getErrorMessage(err)),
      },
    );
  }

  return (
    <Box sx={{ display: 'grid', gap: 3, maxWidth: 640 }}>
      <Card>
        <CardHeader
          title="Sample data"
          subheader="A few made-up clients and invoices to try things out"
        />
        <CardContent>
          <Stack direction="row" spacing={1.5}>
            <Button
              variant="outlined"
              disabled={load.isPending}
              onClick={() =>
                load.mutate(undefined, {
                  onSuccess: ({ created }) => toast.success(`Added ${created} sample invoices`),
                  onError: (e) => toast.error(getErrorMessage(e)),
                })
              }
            >
              {load.isPending ? 'Adding...' : 'Add sample data'}
            </Button>
            <Button
              variant="outlined"
              color="inherit"
              disabled={clear.isPending}
              onClick={() =>
                clear.mutate(undefined, {
                  onSuccess: ({ deleted }) => toast.info(`Removed ${deleted} sample invoices`),
                  onError: (e) => toast.error(getErrorMessage(e)),
                })
              }
            >
              Remove sample data
            </Button>
          </Stack>
          <Typography variant="body2" color="text.secondary" sx={{ mt: 1.5 }}>
            Removing sample data never touches the invoices and clients you made yourself.
          </Typography>
        </CardContent>
      </Card>

      <Card sx={{ borderColor: 'error.main' }}>
        <CardHeader
          title="Delete account"
          subheader="Removes your profile, clients, invoices and payments for good"
        />
        <CardContent>
          <Button variant="outlined" color="error" onClick={() => setDeleting(true)}>
            Delete my account
          </Button>
        </CardContent>
      </Card>

      <Dialog
        open={deleting}
        onClose={remove.isPending ? undefined : () => setDeleting(false)}
        maxWidth="xs"
        fullWidth
      >
        <form onSubmit={deleteAccount}>
          <DialogTitle>Delete your account?</DialogTitle>
          <DialogContent>
            <DialogContentText sx={{ mb: 2 }}>
              Everything is removed and this cannot be undone. Enter your password to confirm.
            </DialogContentText>
            {error && (
              <Alert severity="error" sx={{ mb: 2 }}>
                {error}
              </Alert>
            )}
            <TextField
              name="password"
              type="password"
              label="Password"
              fullWidth
              required
              autoFocus
            />
          </DialogContent>
          <DialogActions sx={{ px: 3, pb: 2 }}>
            <Button onClick={() => setDeleting(false)} disabled={remove.isPending}>
              Cancel
            </Button>
            <Button type="submit" variant="contained" color="error" disabled={remove.isPending}>
              {remove.isPending ? 'Deleting...' : 'Delete everything'}
            </Button>
          </DialogActions>
        </form>
      </Dialog>
    </Box>
  );
}

export function SettingsPage() {
  const [section, setSection] = useState<Section>('business');
  const profile = useBusinessProfile();

  return (
    <>
      <PageHeader title="Settings" subtitle="Your business, invoice defaults and account." />
      <Tabs
        value={section}
        onChange={(_, value: Section) => setSection(value)}
        variant="scrollable"
        scrollButtons="auto"
        aria-label="Settings sections"
        sx={{ borderBottom: 1, borderColor: 'divider' }}
      >
        <Tab value="business" label="Business" />
        <Tab value="invoicing" label="Invoicing" />
        <Tab value="account" label="Account" />
        <Tab value="data" label="Data" />
      </Tabs>

      {(section === 'business' || section === 'invoicing') &&
        (profile.isPending ? (
          <Skeleton variant="rounded" height={360} />
        ) : profile.isError ? (
          <QueryError
            message={getErrorMessage(profile.error)}
            onRetry={() => void profile.refetch()}
          />
        ) : section === 'business' ? (
          <BusinessForm key={profile.dataUpdatedAt} profile={profile.data} />
        ) : (
          <InvoicingForm key={profile.dataUpdatedAt} profile={profile.data} />
        ))}
      {section === 'account' && <AccountSection />}
      {section === 'data' && <DataSection />}
    </>
  );
}
__IT_EOF__

w 'apps/web/src/lib/dates.ts' <<'__IT_EOF__'
const pad = (value: number) => String(value).padStart(2, '0');

// Date inputs hold yyyy-mm-dd in local time
export function toInputDate(value: Date | string): string {
  const date = new Date(value);
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

// Noon keeps the calendar day the same in every timezone
export function fromInputDate(value: string): string {
  return new Date(`${value}T12:00:00`).toISOString();
}

export function addDays(value: Date | string, days: number): Date {
  const date = new Date(value);
  date.setDate(date.getDate() + days);
  return date;
}
__IT_EOF__

w 'apps/web/src/lib/download.ts' <<'__IT_EOF__'
export function saveBlob(blob: Blob, name: string): void {
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = name;
  document.body.append(link);
  link.click();
  link.remove();
  window.setTimeout(() => URL.revokeObjectURL(url), 1000);
}

export async function copyText(text: string): Promise<boolean> {
  try {
    await navigator.clipboard.writeText(text);
    return true;
  } catch {
    return false;
  }
}
__IT_EOF__

w 'apps/web/src/lib/money.ts' <<'__IT_EOF__'
const symbols: Record<string, string> = { NGN: '₦', USD: '$', GBP: '£', EUR: '€' };

export const currencySymbol = (code: string) => symbols[code] ?? code;

export const CURRENCIES = ['NGN', 'USD', 'GBP', 'EUR'] as const;

// "1,200.5" to 120050 kobo, null when it is not a usable amount
export function parseNaira(text: string): number | null {
  const clean = text.replace(/[,\s]/g, '');
  if (!/^\d*\.?\d{0,2}$/.test(clean) || clean === '' || clean === '.') return null;
  return Math.round(Number(clean) * 100);
}

export function formatNairaInput(kobo: number): string {
  if (kobo === 0) return '';
  return (kobo / 100).toLocaleString('en-US', {
    minimumFractionDigits: kobo % 100 === 0 ? 0 : 2,
    maximumFractionDigits: 2,
  });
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
  newInvoice: '/dashboard/invoices/new',
  invoice: (id: string) => `/dashboard/invoices/${id}`,
  editInvoice: (id: string) => `/dashboard/invoices/${id}/edit`,
  clients: '/dashboard/clients',
  client: (id: string) => `/dashboard/clients/${id}`,
  payments: '/dashboard/payments',
  settings: '/dashboard/settings',
  pay: (token: string) => `/pay/${token}`,
} as const;
__IT_EOF__

w 'packages/api-client/src/hooks/useClients.ts' <<'__IT_EOF__'
import { keepPreviousData, useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import type { ClientInput } from '@invoicetrack/types';
import { clientsService, type ClientListQuery } from '../services/clients.service';
import { queryKeys } from '../query-keys';

export function useClients(query: ClientListQuery = {}) {
  return useQuery({
    queryKey: queryKeys.clients.list(query),
    queryFn: () => clientsService.list(query),
    placeholderData: keepPreviousData,
  });
}

export function useClient(id: string) {
  return useQuery({
    queryKey: queryKeys.clients.detail(id),
    queryFn: () => clientsService.get(id),
  });
}

function useInvalidateClients() {
  const queryClient = useQueryClient();
  return () =>
    Promise.all([
      queryClient.invalidateQueries({ queryKey: queryKeys.clients.all }),
      queryClient.invalidateQueries({ queryKey: queryKeys.invoices.all }),
    ]);
}

export function useCreateClient() {
  const invalidate = useInvalidateClients();
  return useMutation({ mutationFn: clientsService.create, onSuccess: invalidate });
}

export function useUpdateClient(id: string) {
  const invalidate = useInvalidateClients();
  return useMutation({
    mutationFn: (input: ClientInput) => clientsService.update(id, input),
    onSuccess: invalidate,
  });
}

export function useDeleteClient() {
  const invalidate = useInvalidateClients();
  return useMutation({ mutationFn: clientsService.remove, onSuccess: invalidate });
}
__IT_EOF__

w 'packages/api-client/src/hooks/useInvoices.ts' <<'__IT_EOF__'
import { keepPreviousData, useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import type { InvoiceInput, InvoiceListQuery } from '@invoicetrack/types';
import { invoicesService } from '../services/invoices.service';
import { queryKeys } from '../query-keys';

export function useInvoices(query: InvoiceListQuery = {}) {
  return useQuery({
    queryKey: queryKeys.invoices.list(query),
    queryFn: () => invoicesService.list(query),
    placeholderData: keepPreviousData,
  });
}

export function useInvoice(id: string) {
  return useQuery({
    queryKey: queryKeys.invoices.detail(id),
    queryFn: () => invoicesService.get(id),
  });
}

// Invoices feed the dashboard, the client balances and the payments page
export function useInvalidateBilling() {
  const queryClient = useQueryClient();
  return () =>
    Promise.all([
      queryClient.invalidateQueries({ queryKey: queryKeys.invoices.all }),
      queryClient.invalidateQueries({ queryKey: queryKeys.clients.all }),
      queryClient.invalidateQueries({ queryKey: queryKeys.payments.all }),
      queryClient.invalidateQueries({ queryKey: queryKeys.dashboard }),
    ]);
}

export function useCreateInvoice() {
  const invalidate = useInvalidateBilling();
  return useMutation({ mutationFn: invoicesService.create, onSuccess: invalidate });
}

export function useUpdateInvoice(id: string) {
  const invalidate = useInvalidateBilling();
  return useMutation({
    mutationFn: (input: InvoiceInput) => invoicesService.update(id, input),
    onSuccess: invalidate,
  });
}

export function useDeleteInvoice() {
  const invalidate = useInvalidateBilling();
  return useMutation({ mutationFn: invoicesService.remove, onSuccess: invalidate });
}

export function useVoidInvoice() {
  const invalidate = useInvalidateBilling();
  return useMutation({ mutationFn: invoicesService.void, onSuccess: invalidate });
}

export function useMarkInvoiceSent() {
  const invalidate = useInvalidateBilling();
  return useMutation({ mutationFn: invoicesService.markSent, onSuccess: invalidate });
}

export function useSendInvoice() {
  const invalidate = useInvalidateBilling();
  return useMutation({ mutationFn: invoicesService.send, onSuccess: invalidate });
}

export function useRemindInvoice() {
  const invalidate = useInvalidateBilling();
  return useMutation({ mutationFn: invoicesService.remind, onSuccess: invalidate });
}

export function useDuplicateInvoice() {
  const invalidate = useInvalidateBilling();
  return useMutation({ mutationFn: invoicesService.duplicate, onSuccess: invalidate });
}

export function useCreateSampleSet() {
  const invalidate = useInvalidateBilling();
  return useMutation({ mutationFn: invoicesService.createSampleSet, onSuccess: invalidate });
}

export function useClearSampleInvoices() {
  const invalidate = useInvalidateBilling();
  return useMutation({ mutationFn: invoicesService.clearSamples, onSuccess: invalidate });
}
__IT_EOF__

w 'packages/api-client/src/hooks/usePayments.ts' <<'__IT_EOF__'
import { keepPreviousData, useMutation, useQuery } from '@tanstack/react-query';
import type { PaymentListQuery, RecordPaymentInput } from '@invoicetrack/types';
import { paymentsService } from '../services/payments.service';
import { queryKeys } from '../query-keys';
import { useInvalidateBilling } from './useInvoices';

export function usePayments(query: PaymentListQuery = {}) {
  return useQuery({
    queryKey: queryKeys.payments.list(query),
    queryFn: () => paymentsService.list(query),
    placeholderData: keepPreviousData,
  });
}

export function usePaymentSummary() {
  return useQuery({ queryKey: queryKeys.payments.summary, queryFn: paymentsService.summary });
}

export function useRecordPayment(invoiceId: string) {
  const invalidate = useInvalidateBilling();
  return useMutation({
    mutationFn: (input: RecordPaymentInput) => paymentsService.record(invoiceId, input),
    onSuccess: invalidate,
  });
}

export function useDeletePayment() {
  const invalidate = useInvalidateBilling();
  return useMutation({ mutationFn: paymentsService.remove, onSuccess: invalidate });
}
__IT_EOF__

w 'packages/api-client/src/hooks/usePublicInvoice.ts' <<'__IT_EOF__'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import type { PayInput } from '@invoicetrack/types';
import { publicService } from '../services/public.service';
import { queryKeys } from '../query-keys';

export function usePublicInvoice(token: string) {
  return useQuery({
    queryKey: queryKeys.publicInvoice(token),
    queryFn: () => publicService.get(token),
    retry: 0,
  });
}

export function usePayInvoice(token: string) {
  return useMutation({ mutationFn: (input: PayInput) => publicService.pay(token, input) });
}

export function useVerifyPayment(token: string) {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: (reference: string) => publicService.verify(token, reference),
    onSuccess: (invoice) => queryClient.setQueryData(queryKeys.publicInvoice(token), invoice),
  });
}
__IT_EOF__

w 'packages/api-client/src/hooks/useSettings.ts' <<'__IT_EOF__'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { settingsService } from '../services/settings.service';
import { queryKeys } from '../query-keys';

export function useBusinessProfile() {
  return useQuery({ queryKey: queryKeys.settings, queryFn: settingsService.getProfile });
}

export function useSaveBusinessProfile() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: settingsService.saveProfile,
    onSuccess: (profile) => queryClient.setQueryData(queryKeys.settings, profile),
  });
}

export function useUpdateAccount() {
  return useMutation({ mutationFn: settingsService.updateAccount });
}

export function useChangePassword() {
  return useMutation({ mutationFn: settingsService.changePassword });
}

export function useDeleteAccount() {
  return useMutation({ mutationFn: settingsService.deleteAccount });
}
__IT_EOF__

w 'packages/api-client/src/index.ts' <<'__IT_EOF__'
export * from './http';
export * from './query-keys';
export * from './QueryProvider';
export * from './services/auth.service';
export * from './services/clients.service';
export * from './services/dashboard.service';
export * from './services/health.service';
export * from './services/invoices.service';
export * from './services/payments.service';
export * from './services/public.service';
export * from './services/settings.service';
export * from './hooks/useAccount';
export * from './hooks/useClients';
export * from './hooks/useDashboard';
export * from './hooks/useHealth';
export * from './hooks/useInvoices';
export * from './hooks/usePayments';
export * from './hooks/usePublicInvoice';
export * from './hooks/useSettings';
__IT_EOF__

w 'packages/api-client/src/query-keys.ts' <<'__IT_EOF__'
export const queryKeys = {
  health: ['health'] as const,
  dbHealth: ['health', 'db'] as const,
  dashboard: ['dashboard'] as const,
  invoices: {
    all: ['invoices'] as const,
    list: (query: object) => ['invoices', 'list', query] as const,
    detail: (id: string) => ['invoices', 'detail', id] as const,
  },
  clients: {
    all: ['clients'] as const,
    list: (query: object) => ['clients', 'list', query] as const,
    detail: (id: string) => ['clients', 'detail', id] as const,
  },
  payments: {
    all: ['payments'] as const,
    list: (query: object) => ['payments', 'list', query] as const,
    summary: ['payments', 'summary'] as const,
  },
  settings: ['settings', 'profile'] as const,
  publicInvoice: (token: string) => ['public', 'invoice', token] as const,
};
__IT_EOF__

w 'packages/api-client/src/services/clients.service.ts' <<'__IT_EOF__'
import type {
  ApiResponse,
  Client,
  ClientInput,
  ClientWithBalance,
  PaginatedResult,
} from '@invoicetrack/types';
import { getHttp } from '../http';

export interface ClientListQuery {
  page?: number;
  pageSize?: number;
  search?: string;
}

export const clientsService = {
  async list(query: ClientListQuery = {}): Promise<PaginatedResult<ClientWithBalance>> {
    const { data } = await getHttp().get<ApiResponse<PaginatedResult<ClientWithBalance>>>(
      '/clients',
      {
        params: query,
      },
    );
    return data.data;
  },

  async get(id: string): Promise<ClientWithBalance> {
    const { data } = await getHttp().get<ApiResponse<ClientWithBalance>>(`/clients/${id}`);
    return data.data;
  },

  async create(input: ClientInput): Promise<Client> {
    const { data } = await getHttp().post<ApiResponse<Client>>('/clients', input);
    return data.data;
  },

  async update(id: string, input: ClientInput): Promise<Client> {
    const { data } = await getHttp().patch<ApiResponse<Client>>(`/clients/${id}`, input);
    return data.data;
  },

  async remove(id: string): Promise<{ deleted: true }> {
    const { data } = await getHttp().delete<ApiResponse<{ deleted: true }>>(`/clients/${id}`);
    return data.data;
  },
};
__IT_EOF__

w 'packages/api-client/src/services/invoices.service.ts' <<'__IT_EOF__'
import type {
  ApiResponse,
  Invoice,
  InvoiceDetail,
  InvoiceInput,
  InvoiceListQuery,
  PaginatedResult,
  SendResult,
} from '@invoicetrack/types';
import { getHttp } from '../http';

// Sending can wait on PDF rendering and the mail server
const SLOW = { timeout: 45_000 };

export const invoicesService = {
  async list(query: InvoiceListQuery = {}): Promise<PaginatedResult<Invoice>> {
    const { data } = await getHttp().get<ApiResponse<PaginatedResult<Invoice>>>('/invoices', {
      params: query,
    });
    return data.data;
  },

  async exportCsv(query: InvoiceListQuery = {}): Promise<Blob> {
    const { data } = await getHttp().get<Blob>('/invoices/export/csv', {
      params: { status: query.status, search: query.search, clientId: query.clientId },
      responseType: 'blob',
      ...SLOW,
    });
    return data;
  },

  async get(id: string): Promise<InvoiceDetail> {
    const { data } = await getHttp().get<ApiResponse<InvoiceDetail>>(`/invoices/${id}`);
    return data.data;
  },

  async create(input: InvoiceInput): Promise<InvoiceDetail> {
    const { data } = await getHttp().post<ApiResponse<InvoiceDetail>>('/invoices', input);
    return data.data;
  },

  async update(id: string, input: InvoiceInput): Promise<InvoiceDetail> {
    const { data } = await getHttp().put<ApiResponse<InvoiceDetail>>(`/invoices/${id}`, input);
    return data.data;
  },

  async remove(id: string): Promise<{ deleted: true }> {
    const { data } = await getHttp().delete<ApiResponse<{ deleted: true }>>(`/invoices/${id}`);
    return data.data;
  },

  async void(id: string): Promise<InvoiceDetail> {
    const { data } = await getHttp().post<ApiResponse<InvoiceDetail>>(`/invoices/${id}/void`);
    return data.data;
  },

  async markSent(id: string): Promise<InvoiceDetail> {
    const { data } = await getHttp().post<ApiResponse<InvoiceDetail>>(`/invoices/${id}/mark-sent`);
    return data.data;
  },

  async send(id: string): Promise<SendResult> {
    const { data } = await getHttp().post<ApiResponse<SendResult>>(
      `/invoices/${id}/send`,
      {},
      SLOW,
    );
    return data.data;
  },

  async remind(id: string): Promise<SendResult> {
    const { data } = await getHttp().post<ApiResponse<SendResult>>(
      `/invoices/${id}/remind`,
      {},
      SLOW,
    );
    return data.data;
  },

  async duplicate(id: string): Promise<InvoiceDetail> {
    const { data } = await getHttp().post<ApiResponse<InvoiceDetail>>(`/invoices/${id}/duplicate`);
    return data.data;
  },

  async pdf(id: string): Promise<Blob> {
    const { data } = await getHttp().get<Blob>(`/invoices/${id}/pdf`, {
      responseType: 'blob',
      ...SLOW,
    });
    return data;
  },

  async createSampleSet(): Promise<{ created: number }> {
    const { data } = await getHttp().post<ApiResponse<{ created: number }>>('/invoices/samples');
    return data.data;
  },

  async clearSamples(): Promise<{ deleted: number }> {
    const { data } =
      await getHttp().delete<ApiResponse<{ deleted: number }>>('/invoices/samples/all');
    return data.data;
  },
};
__IT_EOF__

w 'packages/api-client/src/services/payments.service.ts' <<'__IT_EOF__'
import type {
  ApiResponse,
  PaginatedResult,
  Payment,
  PaymentListQuery,
  PaymentMethod,
  PaymentSummary,
  RecordPaymentInput,
} from '@invoicetrack/types';
import { getHttp } from '../http';

export const paymentsService = {
  async list(query: PaymentListQuery = {}): Promise<PaginatedResult<Payment>> {
    const { data } = await getHttp().get<ApiResponse<PaginatedResult<Payment>>>('/payments', {
      params: query,
    });
    return data.data;
  },

  async exportCsv(method?: PaymentMethod): Promise<Blob> {
    const { data } = await getHttp().get<Blob>('/payments/export/csv', {
      params: { method },
      responseType: 'blob',
      timeout: 45_000,
    });
    return data;
  },

  async summary(): Promise<PaymentSummary> {
    const { data } = await getHttp().get<ApiResponse<PaymentSummary>>('/payments/summary');
    return data.data;
  },

  async record(invoiceId: string, input: RecordPaymentInput): Promise<Payment> {
    const { data } = await getHttp().post<ApiResponse<Payment>>(
      `/invoices/${invoiceId}/payments`,
      input,
    );
    return data.data;
  },

  async remove(id: string): Promise<{ deleted: true }> {
    const { data } = await getHttp().delete<ApiResponse<{ deleted: true }>>(`/payments/${id}`);
    return data.data;
  },
};
__IT_EOF__

w 'packages/api-client/src/services/public.service.ts' <<'__IT_EOF__'
import type { ApiResponse, PayInit, PayInput, PublicInvoice } from '@invoicetrack/types';
import { getHttp, resolveApiUrl } from '../http';

// The client opening an invoice link has no account, so none of these send a token
export const publicService = {
  async get(token: string): Promise<PublicInvoice> {
    const { data } = await getHttp().get<ApiResponse<PublicInvoice>>(`/public/invoices/${token}`, {
      timeout: 75_000,
    });
    return data.data;
  },

  async pay(token: string, input: PayInput): Promise<PayInit> {
    const { data } = await getHttp().post<ApiResponse<PayInit>>(
      `/public/invoices/${token}/pay`,
      input,
    );
    return data.data;
  },

  async verify(token: string, reference: string): Promise<PublicInvoice> {
    const { data } = await getHttp().post<ApiResponse<PublicInvoice>>(
      `/public/invoices/${token}/verify`,
      { reference },
    );
    return data.data;
  },

  pdfUrl(token: string): string {
    return `${resolveApiUrl()}/public/invoices/${token}/pdf`;
  },
};
__IT_EOF__

w 'packages/api-client/src/services/settings.service.ts' <<'__IT_EOF__'
import type {
  ApiResponse,
  AuthUser,
  BusinessProfile,
  BusinessProfileInput,
  ChangePasswordInput,
  DeleteAccountInput,
  UpdateAccountInput,
} from '@invoicetrack/types';
import { getHttp } from '../http';

export const settingsService = {
  async getProfile(): Promise<BusinessProfile> {
    const { data } = await getHttp().get<ApiResponse<BusinessProfile>>('/settings/profile');
    return data.data;
  },

  async saveProfile(input: BusinessProfileInput): Promise<BusinessProfile> {
    const { data } = await getHttp().put<ApiResponse<BusinessProfile>>('/settings/profile', input);
    return data.data;
  },

  async updateAccount(input: UpdateAccountInput): Promise<AuthUser> {
    const { data } = await getHttp().patch<ApiResponse<AuthUser>>('/auth/me', input);
    return data.data;
  },

  async changePassword(input: ChangePasswordInput): Promise<{ changed: true }> {
    const { data } = await getHttp().post<ApiResponse<{ changed: true }>>(
      '/auth/change-password',
      input,
    );
    return data.data;
  },

  async deleteAccount(input: DeleteAccountInput): Promise<{ deleted: true }> {
    const { data } = await getHttp().delete<ApiResponse<{ deleted: true }>>('/auth/me', {
      data: input,
    });
    return data.data;
  },
};
__IT_EOF__

rm -f 'apps/web/src/features/dashboard/ComingNext.tsx' && echo 'remove apps/web/src/features/dashboard/ComingNext.tsx'

pnpm --filter @invoicetrack/api add pdfkit@^0.17.0
pnpm --filter @invoicetrack/api add -D @types/pdfkit@^0.17.0
pnpm db:generate
pnpm --filter @invoicetrack/types --filter @invoicetrack/utils build
pnpm lint
pnpm typecheck
pnpm test

echo
echo "Done. Next: pnpm db:deploy, move this script out of the repo, commit and push."
echo "Then add PAYSTACK_SECRET_KEY and CRON_SECRET on Render, and API_URL and CRON_SECRET as GitHub secrets."
