'use client';

import { useEffect, useState, type FormEvent } from 'react';
import NextLink from 'next/link';
import { useRouter } from 'next/navigation';
import CheckCircleRounded from '@mui/icons-material/CheckCircleRounded';
import VisibilityOffOutlined from '@mui/icons-material/VisibilityOffOutlined';
import VisibilityOutlined from '@mui/icons-material/VisibilityOutlined';
import Alert from '@mui/material/Alert';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Container from '@mui/material/Container';
import IconButton from '@mui/material/IconButton';
import InputAdornment from '@mui/material/InputAdornment';
import Link from '@mui/material/Link';
import Paper from '@mui/material/Paper';
import Stack from '@mui/material/Stack';
import TextField from '@mui/material/TextField';
import Typography from '@mui/material/Typography';
import { getErrorMessage } from '@invoicetrack/api-client';
import { ButtonLink } from '@/components/ButtonLink';
import { ROUTES } from '@/lib/routes';
import { site } from '@/lib/site';
import { AppHeader } from './AppHeader';
import { useAuth } from './AuthProvider';
import { SlowServerHint } from './SlowServerHint';

const copy = {
  login: {
    title: 'Welcome back',
    body: 'Log in to see what you are owed.',
    submit: 'Log in',
    switchText: `New to ${site.name}?`,
    switchLabel: 'Create an account',
    switchHref: ROUTES.signUp,
    headerLabel: 'Sign up',
  },
  signup: {
    title: 'Create your account',
    body: 'Start sending invoices in a few minutes.',
    submit: 'Create account',
    switchText: 'Already have an account?',
    switchLabel: 'Log in',
    switchHref: ROUTES.login,
    headerLabel: 'Log in',
  },
} as const;

const points = [
  'Invoices your clients can pay in one tap',
  'See who owes what at a glance',
  'Reminders that do the awkward part for you',
];

export function AuthPage({ mode }: { mode: keyof typeof copy }) {
  const text = copy[mode];
  const signup = mode === 'signup';
  const { status, login, signUp } = useAuth();
  const router = useRouter();
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [visible, setVisible] = useState(false);

  useEffect(() => {
    if (status === 'authenticated') router.replace(ROUTES.dashboard);
  }, [status, router]);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    setError(null);
    setBusy(true);
    try {
      const email = String(form.get('email'));
      const password = String(form.get('password'));
      if (signup) await signUp({ email, password, name: String(form.get('name') ?? '') });
      else await login({ email, password });
    } catch (err) {
      setError(getErrorMessage(err, 'Something went wrong. Try again.'));
      setBusy(false);
    }
  }

  return (
    <Box sx={{ minHeight: '100dvh', display: 'flex', flexDirection: 'column' }}>
      <AppHeader
        action={
          <ButtonLink href={text.switchHref} variant="outlined" size="small">
            {text.headerLabel}
          </ButtonLink>
        }
      />
      <Container
        component="main"
        sx={{
          flex: 1,
          display: 'grid',
          gap: 3,
          alignContent: 'center',
          gridTemplateColumns: { xs: 'minmax(0,440px)', md: 'minmax(0,440px) minmax(0,520px)' },
          justifyContent: 'center',
          py: 4,
        }}
      >
        <Paper variant="sheet" sx={{ p: { xs: 2.5, sm: 4 } }}>
          <Typography variant="h3" component="h1">
            {text.title}
          </Typography>
          <Typography color="text.secondary" sx={{ mt: 0.75, mb: 3 }}>
            {text.body}
          </Typography>
          <Stack component="form" method="post" onSubmit={submit} spacing={2}>
            {signup && (
              <TextField
                name="name"
                label="Name (optional)"
                autoComplete="name"
                slotProps={{ htmlInput: { maxLength: 80 } }}
              />
            )}
            <TextField name="email" type="email" label="Email" autoComplete="email" required />
            <TextField
              name="password"
              type={visible ? 'text' : 'password'}
              label="Password"
              autoComplete={signup ? 'new-password' : 'current-password'}
              helperText={signup ? 'At least 8 characters' : undefined}
              required
              slotProps={{
                htmlInput: { minLength: signup ? 8 : undefined, maxLength: 72 },
                input: {
                  endAdornment: (
                    <InputAdornment position="end">
                      <IconButton
                        size="small"
                        aria-label={visible ? 'Hide password' : 'Show password'}
                        onClick={() => setVisible((v) => !v)}
                      >
                        {visible ? (
                          <VisibilityOffOutlined fontSize="small" />
                        ) : (
                          <VisibilityOutlined fontSize="small" />
                        )}
                      </IconButton>
                    </InputAdornment>
                  ),
                },
              }}
            />
            {!signup && (
              <Link
                component={NextLink}
                href={ROUTES.forgotPassword}
                variant="body2"
                sx={{ alignSelf: 'flex-end' }}
              >
                Forgot password?
              </Link>
            )}
            {error && <Alert severity="error">{error}</Alert>}
            <SlowServerHint active={busy} />
            <Button
              type="submit"
              variant="contained"
              size="large"
              disabled={busy || status === 'loading'}
            >
              {busy ? 'Please wait...' : text.submit}
            </Button>
          </Stack>
          <Typography variant="body2" color="text.secondary" sx={{ mt: 2.5, textAlign: 'center' }}>
            {text.switchText}{' '}
            <Link component={NextLink} href={text.switchHref}>
              {text.switchLabel}
            </Link>
          </Typography>
        </Paper>

        <Paper
          variant="ink"
          sx={{
            p: 5,
            display: { xs: 'none', md: 'flex' },
            flexDirection: 'column',
            justifyContent: 'center',
            gap: 3,
          }}
        >
          <Typography variant="h2" component="p">
            Send invoices. Get paid on time.
          </Typography>
          <Stack spacing={1.5}>
            {points.map((point) => (
              <Stack key={point} direction="row" spacing={1.5} sx={{ alignItems: 'center' }}>
                <CheckCircleRounded fontSize="small" />
                <Typography>{point}</Typography>
              </Stack>
            ))}
          </Stack>
        </Paper>
      </Container>
    </Box>
  );
}
