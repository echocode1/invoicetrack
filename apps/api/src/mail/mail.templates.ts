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
