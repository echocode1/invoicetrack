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
