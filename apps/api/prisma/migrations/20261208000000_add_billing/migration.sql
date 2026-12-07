-- Existing invoices were starter samples; the new model requires line items and a private link.
DELETE FROM "Invoice";
CREATE TYPE "PaymentMethod" AS ENUM ('PAYSTACK', 'TRANSFER', 'CASH', 'OTHER');
CREATE TYPE "DiscountType" AS ENUM ('PERCENT', 'FIXED');
ALTER TABLE "Invoice" ADD COLUMN "clientId" TEXT,
  ADD COLUMN "discountAmount" INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN "discountType" "DiscountType" NOT NULL DEFAULT 'PERCENT',
  ADD COLUMN "discountValue" INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN "isSample" BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN "lastReminderAt" TIMESTAMP(3), ADD COLUMN "notes" TEXT,
  ADD COLUMN "publicToken" TEXT NOT NULL, ADD COLUMN "reminderCount" INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN "sentAt" TIMESTAMP(3), ADD COLUMN "subtotal" INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN "taxAmount" INTEGER NOT NULL DEFAULT 0, ADD COLUMN "taxBps" INTEGER NOT NULL DEFAULT 0;
CREATE TABLE "BusinessProfile" (
  "id" TEXT NOT NULL, "userId" TEXT NOT NULL, "businessName" TEXT NOT NULL DEFAULT '',
  "email" TEXT, "phone" TEXT, "address" TEXT, "logo" TEXT, "bankDetails" TEXT,
  "currency" TEXT NOT NULL DEFAULT 'NGN', "invoicePrefix" TEXT NOT NULL DEFAULT 'INV',
  "nextNumber" INTEGER NOT NULL DEFAULT 1, "defaultDueDays" INTEGER NOT NULL DEFAULT 14,
  "defaultTaxBps" INTEGER NOT NULL DEFAULT 0, "defaultNotes" TEXT,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP, "updatedAt" TIMESTAMP(3) NOT NULL,
  CONSTRAINT "BusinessProfile_pkey" PRIMARY KEY ("id"));
CREATE TABLE "Client" (
  "id" TEXT NOT NULL, "userId" TEXT NOT NULL, "name" TEXT NOT NULL, "email" TEXT,
  "phone" TEXT, "address" TEXT, "notes" TEXT, "isSample" BOOLEAN NOT NULL DEFAULT false,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP, "updatedAt" TIMESTAMP(3) NOT NULL,
  CONSTRAINT "Client_pkey" PRIMARY KEY ("id"));
CREATE TABLE "InvoiceItem" (
  "id" TEXT NOT NULL, "invoiceId" TEXT NOT NULL, "description" TEXT NOT NULL,
  "quantity" DOUBLE PRECISION NOT NULL, "unitPrice" INTEGER NOT NULL,
  "position" INTEGER NOT NULL DEFAULT 0, CONSTRAINT "InvoiceItem_pkey" PRIMARY KEY ("id"));
CREATE TABLE "Payment" (
  "id" TEXT NOT NULL, "userId" TEXT NOT NULL, "invoiceId" TEXT NOT NULL, "amount" INTEGER NOT NULL,
  "method" "PaymentMethod" NOT NULL, "reference" TEXT, "note" TEXT,
  "paidAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "Payment_pkey" PRIMARY KEY ("id"));
CREATE UNIQUE INDEX "BusinessProfile_userId_key" ON "BusinessProfile"("userId");
CREATE INDEX "Client_userId_name_idx" ON "Client"("userId", "name");
CREATE INDEX "InvoiceItem_invoiceId_idx" ON "InvoiceItem"("invoiceId");
CREATE UNIQUE INDEX "Payment_reference_key" ON "Payment"("reference");
CREATE INDEX "Payment_userId_paidAt_idx" ON "Payment"("userId", "paidAt");
CREATE INDEX "Payment_invoiceId_idx" ON "Payment"("invoiceId");
CREATE UNIQUE INDEX "Invoice_publicToken_key" ON "Invoice"("publicToken");
CREATE INDEX "Invoice_userId_clientId_idx" ON "Invoice"("userId", "clientId");
ALTER TABLE "BusinessProfile" ADD CONSTRAINT "BusinessProfile_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "Client" ADD CONSTRAINT "Client_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "Invoice" ADD CONSTRAINT "Invoice_clientId_fkey" FOREIGN KEY ("clientId") REFERENCES "Client"("id") ON DELETE SET NULL ON UPDATE CASCADE;
ALTER TABLE "InvoiceItem" ADD CONSTRAINT "InvoiceItem_invoiceId_fkey" FOREIGN KEY ("invoiceId") REFERENCES "Invoice"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "Payment" ADD CONSTRAINT "Payment_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "Payment" ADD CONSTRAINT "Payment_invoiceId_fkey" FOREIGN KEY ("invoiceId") REFERENCES "Invoice"("id") ON DELETE CASCADE ON UPDATE CASCADE;
