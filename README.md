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
