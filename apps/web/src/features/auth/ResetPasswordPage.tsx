'use client';

import { useState, type FormEvent } from 'react';
import { useSearchParams } from 'next/navigation';
import Alert from '@mui/material/Alert';
import Button from '@mui/material/Button';
import Stack from '@mui/material/Stack';
import TextField from '@mui/material/TextField';
import { getErrorMessage, useResetPassword } from '@invoicetrack/api-client';
import { ButtonLink } from '@/components/ButtonLink';
import { ROUTES } from '@/lib/routes';
import { AuthCard } from './AuthCard';
import { useAuth } from './AuthProvider';
import { SlowServerHint } from './SlowServerHint';

const field = { htmlInput: { minLength: 8, maxLength: 72 } };

export function ResetPasswordPage() {
  const token = useSearchParams().get('token') ?? '';
  const reset = useResetPassword();
  const { logout } = useAuth();
  const [password, setPassword] = useState('');
  const [confirm, setConfirm] = useState('');
  const [mismatch, setMismatch] = useState(false);

  if (!token) {
    return (
      <AuthCard
        title="This link is not valid"
        description="The reset link is missing or incomplete."
      >
        <ButtonLink href={ROUTES.forgotPassword} variant="contained" size="large">
          Request a new link
        </ButtonLink>
      </AuthCard>
    );
  }

  if (reset.isSuccess) {
    return (
      <AuthCard title="Password updated" description="You can now log in with your new password.">
        <ButtonLink href={ROUTES.login} variant="contained" size="large">
          Log in
        </ButtonLink>
      </AuthCard>
    );
  }

  function submit(event: FormEvent) {
    event.preventDefault();
    const differs = password !== confirm;
    setMismatch(differs);
    if (!differs) reset.mutate({ token, password }, { onSuccess: logout });
  }

  return (
    <AuthCard title="Choose a new password" description="Pick something you have not used before.">
      <Stack component="form" method="post" onSubmit={submit} spacing={2}>
        <TextField
          type="password"
          label="New password"
          autoComplete="new-password"
          helperText="At least 8 characters"
          slotProps={field}
          value={password}
          onChange={(e) => setPassword(e.target.value)}
          required
        />
        <TextField
          type="password"
          label="Confirm new password"
          autoComplete="new-password"
          slotProps={field}
          value={confirm}
          onChange={(e) => setConfirm(e.target.value)}
          error={mismatch}
          helperText={mismatch ? 'The passwords do not match' : undefined}
          required
        />
        {reset.error && getErrorMessage(reset.error) && (
          <Alert severity="error">{getErrorMessage(reset.error)}</Alert>
        )}
        <SlowServerHint active={reset.isPending} />
        <Button type="submit" variant="contained" size="large" disabled={reset.isPending}>
          {reset.isPending ? 'Saving...' : 'Reset password'}
        </Button>
        {reset.error && <ButtonLink href={ROUTES.forgotPassword}>Request a new link</ButtonLink>}
      </Stack>
    </AuthCard>
  );
}
