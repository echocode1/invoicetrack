'use client';

import OpenInNewRounded from '@mui/icons-material/OpenInNewRounded';
import Link from '@mui/material/Link';
import Stack from '@mui/material/Stack';
import Typography from '@mui/material/Typography';
import { SectionCard } from '@invoicetrack/ui';

const apiUrl = process.env.NEXT_PUBLIC_API_URL ?? 'http://localhost:4000/api';
const docsUrl = apiUrl.replace(/\/api\/?$/, '/docs');

const links = [
  { label: 'API health', href: `${apiUrl}/health` },
  { label: 'Database health', href: `${apiUrl}/health/db` },
  { label: 'Invoices endpoint', href: `${apiUrl}/invoices` },
  { label: 'Swagger docs', href: docsUrl },
];

export function LinksCard() {
  return (
    <SectionCard title="Run links" subtitle="Open these to check each piece on its own">
      <Stack spacing={1.25}>
        {links.map((link) => (
          <Stack key={link.label} direction="row" justifyContent="space-between" spacing={2}>
            <Link href={link.href} target="_blank" rel="noopener noreferrer">
              {link.label}
              <OpenInNewRounded sx={{ fontSize: 14, ml: 0.5, verticalAlign: '-2px' }} />
            </Link>
            <Typography
              variant="caption"
              color="text.secondary"
              noWrap
              sx={{ minWidth: 0, display: { xs: 'none', sm: 'block' } }}
            >
              {link.href}
            </Typography>
          </Stack>
        ))}
      </Stack>
    </SectionCard>
  );
}
