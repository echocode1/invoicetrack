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
