'use client';

import { useState, type FormEvent } from 'react';
import Alert from '@mui/material/Alert';
import Button from '@mui/material/Button';
import Stack from '@mui/material/Stack';
import TextField from '@mui/material/TextField';
import { getErrorMessage, useForgotPassword } from '@invoicetrack/api-client';
import { ButtonLink } from '@/components/ButtonLink';
import { ROUTES } from '@/lib/routes';
import { AuthCard } from './AuthCard';
import { SlowServerHint } from './SlowServerHint';

export function ForgotPasswordPage() {
  const forgot = useForgotPassword();
  const [email, setEmail] = useState('');

  if (forgot.isSuccess) {
    return (
      <AuthCard
        title="Check your email"
        description={`If an account exists for ${email}, a reset link is on its way. It works for 1 hour.`}
      >
        <Alert severity="info">Nothing after a few minutes? Look in your spam folder.</Alert>
        <ButtonLink href={ROUTES.login} variant="contained" size="large">
          Back to log in
        </ButtonLink>
        <Button onClick={() => forgot.reset()}>Use a different email</Button>
      </AuthCard>
    );
  }

  function submit(event: FormEvent) {
    event.preventDefault();
    forgot.mutate({ email: email.trim() });
  }

  return (
    <AuthCard
      title="Forgot your password?"
      description="Enter your email and we will send you a reset link."
    >
      <Stack component="form" method="post" onSubmit={submit} spacing={2}>
        <TextField
          type="email"
          label="Email"
          autoComplete="email"
          value={email}
          onChange={(e) => setEmail(e.target.value)}
          required
        />
        {forgot.error && getErrorMessage(forgot.error) && (
          <Alert severity="error">{getErrorMessage(forgot.error)}</Alert>
        )}
        <SlowServerHint active={forgot.isPending} />
        <Button type="submit" variant="contained" size="large" disabled={forgot.isPending}>
          {forgot.isPending ? 'Sending...' : 'Send reset link'}
        </Button>
      </Stack>
    </AuthCard>
  );
}
