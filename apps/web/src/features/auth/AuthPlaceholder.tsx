'use client';
import Stack from '@mui/material/Stack';
import Typography from '@mui/material/Typography';
import { Logo, PageContainer } from '@invoicetrack/ui';
import Link from 'next/link';
import Button from '@mui/material/Button';
export function AuthPlaceholder({ title }: { title: string }) {
  return (
    <PageContainer>
      <Stack spacing={3} sx={{ maxWidth: 480, mx: 'auto', py: 8 }}>
        <Logo />
        <Typography variant="h2" component="h1">
          {title}
        </Typography>
        <Typography color="text.secondary">
          Accounts open with the dashboard release. Until then you can look around the landing page.
        </Typography>
        <Button component={Link} href="/" variant="outlined" sx={{ alignSelf: 'flex-start' }}>
          Back to home
        </Button>
      </Stack>
    </PageContainer>
  );
}
