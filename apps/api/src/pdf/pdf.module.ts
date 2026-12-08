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
