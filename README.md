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
