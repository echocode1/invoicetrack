'use client';
import { useEffect, useState, type ReactNode } from 'react';
import { AnimatePresence, motion, useReducedMotion } from 'framer-motion';
import ArrowForwardRounded from '@mui/icons-material/ArrowForwardRounded';
import CheckRounded from '@mui/icons-material/CheckRounded';
import CheckCircleRounded from '@mui/icons-material/CheckCircleRounded';
import CloseRounded from '@mui/icons-material/CloseRounded';
import MenuRounded from '@mui/icons-material/MenuRounded';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import ButtonBase from '@mui/material/ButtonBase';
import Chip from '@mui/material/Chip';
import Container from '@mui/material/Container';
import IconButton from '@mui/material/IconButton';
import LinearProgress from '@mui/material/LinearProgress';
import Paper from '@mui/material/Paper';
import Stack from '@mui/material/Stack';
import Typography from '@mui/material/Typography';
import Link from '@mui/material/Link';
import { formatMoney } from '@invoicetrack/utils';
import { Logo, StatusChip } from '../index';
import { ThemeModeToggle } from '../components/ThemeModeToggle';
import { sampleInvoice, sampleTotals, stages } from './sample';

const reveal = {
  initial: { opacity: 0, y: 18 },
  whileInView: { opacity: 1, y: 0 },
  viewport: { once: true, amount: 'some' as const },
  transition: { duration: 0.45, ease: 'easeOut' as const },
};
const nav = [
  ['Features', '#features'],
  ['How it works', '#workflow'],
  ['Payments', '#payments'],
  ['Dashboard', '#dashboard'],
  ['FAQ', '#faq'],
] as const;
const faqs = [
  [
    'Is InvoiceTrack free?',
    'Yes. It is a portfolio project and runs on free hosting, so there are no plans or card details to enter.',
  ],
  [
    'How do payments work?',
    'Clients pay from the invoice link through Paystack. The app runs in test mode, so no real money moves.',
  ],
  [
    'Does my client need an account?',
    'No. They open the invoice link, see what is due and pay. Only you sign in.',
  ],
  [
    'Can I take part payments?',
    'Yes. Record a deposit or balance and the invoice shows the amount still due.',
  ],
  [
    'Which currency does it use?',
    'Naira is the default. Amounts are stored in kobo, so totals stay exact.',
  ],
  [
    'Is the data on this page real?',
    'No. The invoices, clients and figures shown here are sample data.',
  ],
] as const;
function Reveal({ children }: { children: ReactNode }) {
  return <motion.div {...reveal}>{children}</motion.div>;
}
function Section({
  id,
  title,
  body,
  children,
}: {
  id: string;
  title: string;
  body?: string;
  children: ReactNode;
}) {
  return (
    <Box component="section" id={id} sx={{ py: { xs: 6, md: 9 }, scrollMarginTop: 72 }}>
      <Container>
        <Reveal>
          <Box sx={{ maxWidth: 650, mb: { xs: 4, md: 6 } }}>
            <Typography variant="h2" sx={{ fontSize: { xs: '1.8rem', md: '2.35rem' } }}>
              {title}
            </Typography>
            {body && (
              <Typography color="text.secondary" sx={{ mt: 1.5 }}>
                {body}
              </Typography>
            )}
          </Box>
        </Reveal>
        {children}
      </Container>
    </Box>
  );
}
function InvoicePreview() {
  const reduce = useReducedMotion();
  const [index, setIndex] = useState(0);
  const [automatic, setAutomatic] = useState(true);
  useEffect(() => {
    if (!automatic || reduce) return;
    const t = setInterval(() => setIndex((v) => (v + 1) % stages.length), 2800);
    return () => clearInterval(t);
  }, [automatic, reduce]);
  const stage = stages[index] ?? stages[0]!;
  const pct = Math.round((stage.paid / sampleTotals.total) * 100);
  return (
    <Box sx={{ position: 'relative', maxWidth: 460, mx: 'auto', width: '100%' }}>
      <Paper variant="sheet" sx={{ p: { xs: 2.5, sm: 3 } }}>
        <Stack direction="row" justifyContent="space-between">
          <Box>
            <Typography variant="overline" color="text.secondary">
              INVOICE
            </Typography>
            <Typography variant="h4">{sampleInvoice.number}</Typography>
          </Box>
          <AnimatePresence mode="wait">
            <motion.div
              key={stage.status}
              initial={reduce ? false : { opacity: 0, scale: 0.9 }}
              animate={{ opacity: 1, scale: 1 }}
              exit={{ opacity: 0, scale: 0.9 }}
            >
              <StatusChip status={stage.status} />
            </motion.div>
          </AnimatePresence>
        </Stack>
        <Stack direction="row" justifyContent="space-between" sx={{ mt: 2.5 }}>
          <Box>
            <Typography variant="caption" color="text.secondary">
              Billed to
            </Typography>
            <Typography>{sampleInvoice.client}</Typography>
          </Box>
          <Box sx={{ textAlign: 'right' }}>
            <Typography variant="caption" color="text.secondary">
              Due
            </Typography>
            <Typography>{sampleInvoice.due}</Typography>
          </Box>
        </Stack>
        <Box
          sx={{
            my: 2.5,
            py: 1,
            borderTop: '1px solid',
            borderBottom: '1px solid',
            borderColor: 'divider',
          }}
        >
          {sampleInvoice.items.map((x) => (
            <Stack key={x.name} direction="row" justifyContent="space-between" sx={{ py: 0.5 }}>
              <Typography variant="body2">{x.name}</Typography>
              <Typography variant="body2">{formatMoney(x.amount)}</Typography>
            </Stack>
          ))}
        </Box>
        <Stack direction="row" justifyContent="space-between">
          <Typography color="text.secondary">VAT {sampleInvoice.taxRate}%</Typography>
          <Typography>{formatMoney(sampleTotals.tax)}</Typography>
        </Stack>
        <Stack direction="row" justifyContent="space-between">
          <Typography variant="h6">Total</Typography>
          <Typography variant="h6">{formatMoney(sampleTotals.total)}</Typography>
        </Stack>
        <Stack direction="row" justifyContent="space-between" sx={{ mt: 2, mb: 0.5 }}>
          <Typography variant="caption" color="text.secondary">
            {stage.note}
          </Typography>
          <Typography variant="caption">{pct}%</Typography>
        </Stack>
        <LinearProgress variant="determinate" value={pct} />
      </Paper>
      <AnimatePresence>
        {stage.paid > 0 && (
          <motion.div
            initial={reduce ? false : { opacity: 0, y: 10 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: 10 }}
            style={{ position: 'absolute', right: -12, bottom: 68 }}
          >
            <Paper
              variant="panel"
              aria-live="polite"
              sx={{ p: 1.5, display: 'flex', gap: 1, alignItems: 'center', boxShadow: 8 }}
            >
              <CheckCircleRounded color="success" />
              <Box>
                <Typography variant="body2" fontWeight={650}>
                  Payment received
                </Typography>
                <Typography variant="caption">{formatMoney(stage.paid)} via Paystack</Typography>
              </Box>
            </Paper>
          </motion.div>
        )}
      </AnimatePresence>
      <Stack direction="row" justifyContent="center" sx={{ mt: 3 }}>
        {stages.map((s, i) => (
          <ButtonBase
            key={s.status}
            onClick={() => {
              setAutomatic(false);
              setIndex(i);
            }}
            aria-pressed={index === i}
            sx={{
              px: 1.3,
              py: 0.5,
              borderRadius: 9,
              color: index === i ? 'text.primary' : 'text.secondary',
              bgcolor: index === i ? 'action.selected' : 'transparent',
            }}
          >
            {s.label}
          </ButtonBase>
        ))}
      </Stack>
    </Box>
  );
}
function Header() {
  const [open, setOpen] = useState(false);
  return (
    <Box
      component="header"
      sx={{
        position: 'sticky',
        top: 0,
        zIndex: 20,
        backdropFilter: 'blur(14px)',
        backgroundColor:
          'color-mix(in srgb, var(--mui-palette-background-default) 88%, transparent)',
        borderBottom: '1px solid',
        borderColor: 'divider',
      }}
    >
      <Container sx={{ height: 66, display: 'flex', alignItems: 'center', gap: 2 }}>
        <Link href="#top" style={{ color: 'inherit', textDecoration: 'none' }}>
          <Logo />
        </Link>
        <Stack
          component="nav"
          aria-label="Primary"
          direction="row"
          spacing={3}
          sx={{ ml: 3, flex: 1, display: { xs: 'none', md: 'flex' } }}
        >
          {nav.map(([n, h]) => (
            <Link href={h} key={h} style={{ color: 'inherit', textDecoration: 'none' }}>
              {n}
            </Link>
          ))}
        </Stack>
        <Box sx={{ flex: 1, display: { md: 'none' } }} />
        <Box sx={{ display: { xs: 'none', sm: 'block' } }}>
          <ThemeModeToggle />
        </Box>
        <Stack direction="row" spacing={1} sx={{ display: { xs: 'none', md: 'flex' } }}>
          <Button component={Link} href="/login" color="inherit">
            Log in
          </Button>
          <Button component={Link} href="/signup" variant="contained">
            Get started
          </Button>
        </Stack>
        <IconButton
          aria-label={open ? 'Close menu' : 'Open menu'}
          aria-expanded={open}
          onClick={() => setOpen((x) => !x)}
          sx={{ display: { md: 'none' } }}
        >
          {open ? <CloseRounded /> : <MenuRounded />}
        </IconButton>
      </Container>
      <AnimatePresence>
        {open && (
          <motion.div
            initial={{ height: 0, opacity: 0 }}
            animate={{ height: 'auto', opacity: 1 }}
            exit={{ height: 0, opacity: 0 }}
            style={{ overflow: 'hidden' }}
          >
            <Container sx={{ pb: 2, display: 'grid', gap: 1 }}>
              {nav.map(([n, h]) => (
                <Link key={h} href={h} onClick={() => setOpen(false)}>
                  {n}
                </Link>
              ))}
              <Stack direction="row">
                <Button component={Link} href="/login">
                  Log in
                </Button>
                <Button component={Link} href="/signup" variant="contained">
                  Get started
                </Button>
                <Box sx={{ ml: 'auto' }}>
                  <ThemeModeToggle />
                </Box>
              </Stack>
            </Container>
          </motion.div>
        )}
      </AnimatePresence>
    </Box>
  );
}
const features = [
  [
    'Line items, tax and discounts',
    'Totals are calculated in naira, with invoice numbers that run automatically.',
  ],
  [
    'Status that follows the money',
    'Invoices move from draft to paid. Overdue is calculated from the due date.',
  ],
  ['Part payments', 'Record a deposit or balance and the invoice updates itself.'],
  ['Who owes what', 'Every client carries a running balance, so following up is a short list.'],
  ['A PDF that looks the part', 'Download a clean invoice or send it straight to your client.'],
  [
    'Reminders that go out for you',
    'Polite email reminders help you keep overdue invoices moving.',
  ],
];
function FeatureGrid() {
  return (
    <Box
      sx={{
        display: 'grid',
        gap: 2.5,
        gridTemplateColumns: { xs: '1fr', md: 'repeat(6,minmax(0,1fr))' },
      }}
    >
      {features.map(([title, body], i) => (
        <Box
          key={title}
          sx={{ gridColumn: { md: i < 2 ? 'span 3' : i === 5 ? 'span 6' : 'span 2' } }}
        >
          <motion.div
            {...reveal}
            transition={{ duration: 0.4, delay: i * 0.05 }}
            whileHover={{ y: -3 }}
            style={{ height: '100%' }}
          >
            <Paper
              variant="panel"
              sx={{
                p: 3,
                height: '100%',
                minHeight: 190,
                display: 'flex',
                flexDirection: 'column',
                justifyContent: 'space-between',
                gap: 2,
              }}
            >
              <Typography variant="overline" color="primary">
                0{i + 1}
              </Typography>
              <Box>
                <Typography variant="h5">{title}</Typography>
                <Typography variant="body2" color="text.secondary" sx={{ mt: 1 }}>
                  {body}
                </Typography>
              </Box>
            </Paper>
          </motion.div>
        </Box>
      ))}
    </Box>
  );
}
function Workflow() {
  const [active, setActive] = useState(0);
  const steps = [
    [
      'Create',
      'Pick a client, add the work, and the totals take care of themselves.',
      [
        'Line items with quantity, rate, tax and discount',
        'Naira by default, other currencies when needed',
        'Invoice numbers generated automatically',
      ],
    ],
    [
      'Send',
      'Email the invoice or share a link. Your client needs no account.',
      [
        'A branded PDF attached to the email',
        'A public invoice page that opens on any phone',
        'Invoice moves from draft to sent automatically',
      ],
    ],
    [
      'Get paid',
      'Clients pay from the link, or you record a transfer yourself.',
      [
        'Pay in full or in parts through Paystack',
        'Manual payments for cash and bank transfers',
        'Status updates when payment lands',
      ],
    ],
    [
      'Follow up',
      'See what is outstanding and who is late without opening a spreadsheet.',
      [
        'Overdue worked out from the due date',
        'Email reminders for invoices past due',
        'Client balances and monthly income at a glance',
      ],
    ],
  ] as const;
  const s = steps[active]!;
  return (
    <Box sx={{ display: 'grid', gap: 3, gridTemplateColumns: { xs: '1fr', md: '.8fr 1.2fr' } }}>
      <Stack role="tablist" aria-label="Invoice steps" spacing={1}>
        {steps.map(([title], i) => (
          <ButtonBase
            key={title}
            role="tab"
            aria-selected={i === active}
            onClick={() => setActive(i)}
            sx={{
              justifyContent: 'flex-start',
              gap: 2,
              p: 2,
              border: '1px solid',
              borderColor: i === active ? 'primary.main' : 'divider',
              borderRadius: 3,
              bgcolor: i === active ? 'background.paper' : 'transparent',
            }}
          >
            <Chip label={i + 1} color={i === active ? 'primary' : 'default'} />
            <Typography variant="h6">{title}</Typography>
          </ButtonBase>
        ))}
      </Stack>
      <Paper variant="panel" role="tabpanel" sx={{ p: { xs: 3, md: 4 }, overflow: 'hidden' }}>
        <AnimatePresence mode="wait">
          <motion.div
            key={active}
            initial={{ opacity: 0, y: 10 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: -8 }}
            transition={{ duration: 0.22 }}
          >
            <Typography variant="h3">{s[0]}</Typography>
            <Typography color="text.secondary" sx={{ mt: 1.5 }}>
              {s[1]}
            </Typography>
            <Stack spacing={1.5} sx={{ mt: 3 }}>
              {s[2].map((p) => (
                <Stack key={p} direction="row" spacing={1}>
                  <CheckRounded color="primary" />
                  <Typography>{p}</Typography>
                </Stack>
              ))}
            </Stack>
          </motion.div>
        </AnimatePresence>
      </Paper>
    </Box>
  );
}
function Dashboard() {
  const stats = [
    ['Outstanding', 342_000_000],
    ['Overdue', 64_000_000],
    ['Collected in December', 215_000_000],
  ] as const;
  const months = [120, 168, 142, 205, 186, 215];
  return (
    <Reveal>
      <Paper variant="sheet" sx={{ p: { xs: 2, md: 3 }, display: 'grid', gap: 2 }}>
        <Box
          sx={{ display: 'grid', gap: 2, gridTemplateColumns: { xs: '1fr', sm: 'repeat(3,1fr)' } }}
        >
          {stats.map(([l, v], i) => (
            <motion.div key={l} {...reveal} transition={{ duration: 0.35, delay: i * 0.06 }}>
              <Paper variant="panel" sx={{ p: 2.5 }}>
                <Typography color="text.secondary">{l}</Typography>
                <Typography variant="h4" sx={{ mt: 0.5 }}>
                  {formatMoney(v)}
                </Typography>
              </Paper>
            </motion.div>
          ))}
        </Box>
        <Box sx={{ display: 'grid', gap: 2, gridTemplateColumns: { xs: '1fr', md: '1.3fr 1fr' } }}>
          <Paper variant="panel" sx={{ p: 2.5 }}>
            <Typography variant="h6">Income by month</Typography>
            <Stack direction="row" alignItems="flex-end" spacing={2} sx={{ height: 170, mt: 2 }}>
              {months.map((v, i) => (
                <Box key={i} sx={{ flex: 1, textAlign: 'center' }}>
                  <Typography variant="caption">{v}</Typography>
                  <motion.div
                    initial={{ scaleY: 0 }}
                    whileInView={{ scaleY: 1 }}
                    viewport={{ once: true }}
                    transition={{ duration: 0.5, delay: i * 0.06 }}
                    style={{
                      height: `${(v / 215) * 120}px`,
                      transformOrigin: 'bottom',
                      background: 'var(--mui-palette-primary-main)',
                      opacity: i === 5 ? 1 : 0.38,
                      borderRadius: '6px 6px 0 0',
                    }}
                  />
                  <Typography variant="caption">
                    {['Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][i]}
                  </Typography>
                </Box>
              ))}
            </Stack>
          </Paper>
          <Paper variant="panel" sx={{ p: 2.5 }}>
            <Typography variant="h6">Recent activity</Typography>
            {(
              [
                ['INV-0042 sent to Okafor Studio', 'SENT'],
                ['INV-0041 paid in full', 'PAID'],
                ['INV-0039 passed its due date', 'OVERDUE'],
              ] as const
            ).map(([t, s]) => (
              <Stack
                key={t}
                direction="row"
                justifyContent="space-between"
                alignItems="center"
                sx={{ mt: 2 }}
              >
                <Typography variant="body2">{t}</Typography>
                <StatusChip status={s} />
              </Stack>
            ))}
          </Paper>
        </Box>
      </Paper>
    </Reveal>
  );
}
function Compare() {
  const rows = [
    ['Totals and tax', 'Formulas you maintain', 'Calculated for every invoice'],
    ['Spotting late invoices', 'Scan the dates yourself', 'Flagged from the due date'],
    ['Part payments', 'Notes in a spare column', 'Balance updates automatically'],
    ['Getting paid', 'Send account details', 'Client pays from a link'],
    ['Sending a PDF', 'Export, rename, attach', 'One click, emailed for you'],
  ];
  return (
    <Reveal>
      <Paper variant="panel" sx={{ p: { xs: 1, md: 2 }, overflowX: 'auto' }}>
        <Box sx={{ minWidth: 600, display: 'grid', gridTemplateColumns: '1fr 1.2fr 1.2fr' }}>
          {['Job', 'Spreadsheet', 'InvoiceTrack', ...rows.flat()].map((x, i) => (
            <Typography
              key={i}
              sx={{
                p: 1.5,
                borderBottom: '1px solid',
                borderColor: 'divider',
                fontWeight: i < 3 || i % 3 === 0 ? 650 : 400,
                color: i % 3 === 1 && i >= 3 ? 'text.secondary' : 'text.primary',
              }}
            >
              {i >= 3 && i % 3 === 2 ? '— ' : ''}
              {x}
            </Typography>
          ))}
        </Box>
      </Paper>
    </Reveal>
  );
}
function Faq() {
  return (
    <Reveal>
      <Box sx={{ maxWidth: 780, borderTop: '1px solid', borderColor: 'divider' }}>
        {faqs.map(([q, a], i) => (
          <Box key={q} sx={{ py: 2, borderBottom: '1px solid', borderColor: 'divider' }}>
            <details open={i === 0}>
              <summary style={{ cursor: 'pointer', fontWeight: 650 }}>{q}</summary>
              <Typography color="text.secondary" sx={{ mt: 1 }}>
                {a}
              </Typography>
            </details>
          </Box>
        ))}
      </Box>
    </Reveal>
  );
}
export function Landing() {
  return (
    <Box id="top">
      <Header />
      <main>
        <Box
          component="section"
          sx={{
            pt: { xs: 6, md: 10 },
            pb: { xs: 8, md: 9 },
            background:
              'radial-gradient(ellipse at 70% 30%, color-mix(in srgb, var(--mui-palette-primary-main) 13%, transparent), transparent 60%)',
          }}
        >
          <Container
            sx={{
              display: 'grid',
              gap: 7,
              alignItems: 'center',
              gridTemplateColumns: { xs: '1fr', md: '1.05fr .95fr' },
            }}
          >
            <motion.div
              initial={{ opacity: 0, y: 18 }}
              animate={{ opacity: 1, y: 0 }}
              transition={{ duration: 0.5 }}
            >
              <Typography
                variant="h1"
                sx={{ fontSize: { xs: '2.4rem', md: '3.65rem' }, textWrap: 'balance' }}
              >
                Send the invoice. Know when it’s paid.
              </Typography>
              <Typography
                color="text.secondary"
                sx={{ mt: 2.5, maxWidth: 540, fontSize: { md: '1.1rem' } }}
              >
                Create invoices in naira, send them with a payment link, and watch each one move
                from draft to paid. Clients, reminders and monthly income stay in one place.
              </Typography>
              <Stack direction={{ xs: 'column', sm: 'row' }} spacing={1.5} sx={{ mt: 4 }}>
                <Button
                  component={Link}
                  href="/signup"
                  variant="contained"
                  size="large"
                  endIcon={<ArrowForwardRounded />}
                >
                  Create your first invoice
                </Button>
                <Button component={Link} href="#workflow" variant="outlined" size="large">
                  See how it works
                </Button>
              </Stack>
              <Stack direction={{ xs: 'column', sm: 'row' }} spacing={2} sx={{ mt: 3 }}>
                {['Free to use', 'Pay by card or transfer', 'PDF and email built in'].map((x) => (
                  <Stack key={x} direction="row" spacing={0.5}>
                    <CheckRounded color="primary" />
                    <Typography variant="body2" color="text.secondary">
                      {x}
                    </Typography>
                  </Stack>
                ))}
              </Stack>
            </motion.div>
            <motion.div
              initial={{ opacity: 0, y: 24 }}
              animate={{ opacity: 1, y: 0 }}
              transition={{ duration: 0.55, delay: 0.1 }}
            >
              <InvoicePreview />
            </motion.div>
          </Container>
        </Box>
        <Section
          id="features"
          title="Everything an invoice needs, nothing it doesn’t"
          body="A look at the workspace. The clients, invoices and amounts are sample data."
        >
          <FeatureGrid />
        </Section>
        <Section
          id="workflow"
          title="From first draft to money in the bank"
          body="Four steps. Pick one to see what it covers."
        >
          <Workflow />
        </Section>
        <Section
          id="payments"
          title="Clients pay from a link"
          body="Every invoice gets its own page. Your client opens it, sees exactly what is due and pays, with no account to create."
        >
          <Reveal>
            <Paper
              variant="panel"
              sx={{
                p: { xs: 3, md: 5 },
                display: 'grid',
                gap: 3,
                gridTemplateColumns: { xs: '1fr', md: '1fr 1fr' },
                alignItems: 'center',
              }}
            >
              <Stack spacing={1.5}>
                {[
                  'One link per invoice, no sign-up for your client',
                  'Full or partial payments, each logged against the invoice',
                  'Paystack test mode; nothing real is charged',
                ].map((x) => (
                  <Stack key={x} direction="row" spacing={1}>
                    <CheckRounded color="primary" />
                    <Typography>{x}</Typography>
                  </Stack>
                ))}
              </Stack>
              <Paper
                variant="sheet"
                sx={{ p: 3, maxWidth: 390, width: '100%', justifySelf: 'center' }}
              >
                <Stack direction="row" justifyContent="space-between">
                  <Typography>{sampleInvoice.number}</Typography>
                  <StatusChip status="PARTIALLY_PAID" />
                </Stack>
                <Typography color="text.secondary" sx={{ mt: 2 }}>
                  Amount due
                </Typography>
                <Typography variant="h2">
                  {formatMoney(sampleTotals.total - Math.round(sampleTotals.total / 2))}
                </Typography>
                <Typography color="text.secondary">to {sampleInvoice.client}</Typography>
                <Button fullWidth variant="contained" size="large" sx={{ mt: 3 }}>
                  Pay with Paystack
                </Button>
                <Typography
                  variant="caption"
                  color="text.secondary"
                  sx={{ display: 'block', textAlign: 'center', mt: 1 }}
                >
                  Card, bank and transfer · Test mode
                </Typography>
              </Paper>
            </Paper>
          </Reveal>
        </Section>
        <Section
          id="dashboard"
          title="Your cash flow, in one view"
          body="What is owed, what is late and what came in this month. Sample data shown."
        >
          <Dashboard />
        </Section>
        <Section
          id="compare"
          title="Why not a spreadsheet?"
          body="A spreadsheet works until the third late payment. Here is where the time goes."
        >
          <Compare />
        </Section>
        <Section id="faq" title="Questions, answered" body="What to know before you start.">
          <Faq />
        </Section>
        <Container sx={{ pb: 8 }}>
          <Reveal>
            <Paper
              variant="ink"
              sx={{
                p: { xs: 4, md: 7 },
                borderRadius: 4,
                textAlign: { md: 'center' },
                display: 'grid',
                gap: 2,
                justifyItems: { md: 'center' },
              }}
            >
              <Typography variant="h2">Send your first invoice today</Typography>
              <Typography sx={{ opacity: 0.85 }}>
                Create an account, add a client and have an invoice out in a couple of minutes.
              </Typography>
              <Button
                component={Link}
                href="/signup"
                variant="contained"
                color="secondary"
                size="large"
                endIcon={<ArrowForwardRounded />}
              >
                Get started free
              </Button>
            </Paper>
          </Reveal>
        </Container>
      </main>
      <Box component="footer" sx={{ borderTop: '1px solid', borderColor: 'divider', py: 5 }}>
        <Container
          sx={{
            display: 'grid',
            gap: 4,
            gridTemplateColumns: { xs: '1fr 1fr', md: '2fr repeat(3,1fr)' },
          }}
        >
          <Box>
            <Logo />
            <Typography color="text.secondary" variant="body2" sx={{ mt: 1 }}>
              Invoicing and payment tracking for freelancers, built around naira and Paystack.
            </Typography>
          </Box>
          {[
            ['Product', ['Features', 'Payments', 'Dashboard', 'FAQ']],
            ['Account', ['Log in', 'Create account', 'System status']],
            ['Build', ['Source code', 'API docs']],
          ].map(([title, items]) => (
            <Box key={String(title)}>
              <Typography variant="subtitle2">{title}</Typography>
              {(items as string[]).map((label) => (
                <Typography key={label} variant="body2" sx={{ mt: 1 }}>
                  <Link
                    href={
                      label === 'Log in'
                        ? '/login'
                        : label === 'Create account'
                          ? '/signup'
                          : label === 'System status'
                            ? '/status'
                            : label === 'Source code'
                              ? 'https://github.com/echocode1/invoicetrack'
                              : label === 'API docs'
                                ? 'https://invoicetrack-api.onrender.com/docs'
                                : `#${label.toLowerCase()}`
                    }
                    style={{ color: 'inherit' }}
                  >
                    {label}
                  </Link>
                </Typography>
              ))}
            </Box>
          ))}
          <Typography
            variant="caption"
            color="text.secondary"
            sx={{ gridColumn: '1/-1', pt: 2, borderTop: '1px solid', borderColor: 'divider' }}
          >
            Sample data, test-mode payments. No real money moves. Built by Dev John.
          </Typography>
        </Container>
      </Box>
    </Box>
  );
}
