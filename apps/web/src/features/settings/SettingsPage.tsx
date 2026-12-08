'use client';

import { useState, type FormEvent } from 'react';
import { useRouter } from 'next/navigation';
import Alert from '@mui/material/Alert';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import CardHeader from '@mui/material/CardHeader';
import Dialog from '@mui/material/Dialog';
import DialogActions from '@mui/material/DialogActions';
import DialogContent from '@mui/material/DialogContent';
import DialogContentText from '@mui/material/DialogContentText';
import DialogTitle from '@mui/material/DialogTitle';
import Skeleton from '@mui/material/Skeleton';
import Stack from '@mui/material/Stack';
import Tab from '@mui/material/Tab';
import Tabs from '@mui/material/Tabs';
import TextField from '@mui/material/TextField';
import Typography from '@mui/material/Typography';
import {
  getErrorMessage,
  useBusinessProfile,
  useChangePassword,
  useClearSampleInvoices,
  useCreateSampleSet,
  useDeleteAccount,
  useUpdateAccount,
} from '@invoicetrack/api-client';
import { ThemeModeToggle, useToast } from '@invoicetrack/ui';
import { useAuth } from '@/features/auth/AuthProvider';
import { PageHeader, QueryError } from '@/features/dashboard/parts';
import { ROUTES } from '@/lib/routes';
import { clearToken } from '@/lib/token';
import { BusinessForm, InvoicingForm } from './ProfileForms';

type Section = 'business' | 'invoicing' | 'account' | 'data';

function AccountSection() {
  const toast = useToast();
  const { user, updateUser } = useAuth();
  const rename = useUpdateAccount();
  const change = useChangePassword();
  const [passwordError, setPasswordError] = useState<string | null>(null);

  function saveName(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const name = String(new FormData(event.currentTarget).get('name') ?? '');
    rename.mutate(
      { name },
      {
        onSuccess: (next) => {
          updateUser(next);
          toast.success('Name updated');
        },
        onError: (error) => toast.error(getErrorMessage(error)),
      },
    );
  }

  function savePassword(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = event.currentTarget;
    const data = new FormData(form);
    const next = String(data.get('newPassword'));
    if (next !== String(data.get('confirm')))
      return setPasswordError('The new passwords do not match');
    setPasswordError(null);
    change.mutate(
      { currentPassword: String(data.get('currentPassword')), newPassword: next },
      {
        onSuccess: () => {
          form.reset();
          toast.success('Password changed');
        },
        onError: (error) => setPasswordError(getErrorMessage(error)),
      },
    );
  }

  return (
    <Box sx={{ display: 'grid', gap: 3, maxWidth: 640 }}>
      <Card component="form" onSubmit={saveName}>
        <CardHeader title="Your account" subheader={user?.email} />
        <CardContent sx={{ display: 'grid', gap: 2 }}>
          <TextField
            name="name"
            label="Your name"
            defaultValue={user?.name ?? ''}
            slotProps={{ htmlInput: { maxLength: 80 } }}
          />
          <Box>
            <Button type="submit" variant="contained" disabled={rename.isPending}>
              {rename.isPending ? 'Saving...' : 'Save name'}
            </Button>
          </Box>
        </CardContent>
      </Card>

      <Card component="form" onSubmit={savePassword}>
        <CardHeader title="Change password" />
        <CardContent sx={{ display: 'grid', gap: 2 }}>
          {passwordError && <Alert severity="error">{passwordError}</Alert>}
          <TextField
            name="currentPassword"
            type="password"
            label="Current password"
            autoComplete="current-password"
            required
          />
          <TextField
            name="newPassword"
            type="password"
            label="New password"
            autoComplete="new-password"
            helperText="At least 8 characters"
            required
            slotProps={{ htmlInput: { minLength: 8, maxLength: 72 } }}
          />
          <TextField
            name="confirm"
            type="password"
            label="Repeat new password"
            autoComplete="new-password"
            required
          />
          <Box>
            <Button type="submit" variant="contained" disabled={change.isPending}>
              {change.isPending ? 'Saving...' : 'Change password'}
            </Button>
          </Box>
        </CardContent>
      </Card>

      <Card>
        <CardHeader title="Appearance" subheader="Light, dark or follow your device" />
        <CardContent>
          <ThemeModeToggle />
        </CardContent>
      </Card>
    </Box>
  );
}

function DataSection() {
  const router = useRouter();
  const toast = useToast();
  const { logout } = useAuth();
  const load = useCreateSampleSet();
  const clear = useClearSampleInvoices();
  const remove = useDeleteAccount();
  const [deleting, setDeleting] = useState(false);
  const [error, setError] = useState<string | null>(null);

  function deleteAccount(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const password = String(new FormData(event.currentTarget).get('password') ?? '');
    setError(null);
    remove.mutate(
      { password },
      {
        onSuccess: () => {
          clearToken();
          router.push(ROUTES.home);
          window.setTimeout(logout, 300);
        },
        onError: (err) => setError(getErrorMessage(err)),
      },
    );
  }

  return (
    <Box sx={{ display: 'grid', gap: 3, maxWidth: 640 }}>
      <Card>
        <CardHeader
          title="Sample data"
          subheader="A few made-up clients and invoices to try things out"
        />
        <CardContent>
          <Stack direction="row" spacing={1.5}>
            <Button
              variant="outlined"
              disabled={load.isPending}
              onClick={() =>
                load.mutate(undefined, {
                  onSuccess: ({ created }) => toast.success(`Added ${created} sample invoices`),
                  onError: (e) => toast.error(getErrorMessage(e)),
                })
              }
            >
              {load.isPending ? 'Adding...' : 'Add sample data'}
            </Button>
            <Button
              variant="outlined"
              color="inherit"
              disabled={clear.isPending}
              onClick={() =>
                clear.mutate(undefined, {
                  onSuccess: ({ deleted }) => toast.info(`Removed ${deleted} sample invoices`),
                  onError: (e) => toast.error(getErrorMessage(e)),
                })
              }
            >
              Remove sample data
            </Button>
          </Stack>
          <Typography variant="body2" color="text.secondary" sx={{ mt: 1.5 }}>
            Removing sample data never touches the invoices and clients you made yourself.
          </Typography>
        </CardContent>
      </Card>

      <Card sx={{ borderColor: 'error.main' }}>
        <CardHeader
          title="Delete account"
          subheader="Removes your profile, clients, invoices and payments for good"
        />
        <CardContent>
          <Button variant="outlined" color="error" onClick={() => setDeleting(true)}>
            Delete my account
          </Button>
        </CardContent>
      </Card>

      <Dialog
        open={deleting}
        onClose={remove.isPending ? undefined : () => setDeleting(false)}
        maxWidth="xs"
        fullWidth
      >
        <form onSubmit={deleteAccount}>
          <DialogTitle>Delete your account?</DialogTitle>
          <DialogContent>
            <DialogContentText sx={{ mb: 2 }}>
              Everything is removed and this cannot be undone. Enter your password to confirm.
            </DialogContentText>
            {error && (
              <Alert severity="error" sx={{ mb: 2 }}>
                {error}
              </Alert>
            )}
            <TextField
              name="password"
              type="password"
              label="Password"
              fullWidth
              required
              autoFocus
            />
          </DialogContent>
          <DialogActions sx={{ px: 3, pb: 2 }}>
            <Button onClick={() => setDeleting(false)} disabled={remove.isPending}>
              Cancel
            </Button>
            <Button type="submit" variant="contained" color="error" disabled={remove.isPending}>
              {remove.isPending ? 'Deleting...' : 'Delete everything'}
            </Button>
          </DialogActions>
        </form>
      </Dialog>
    </Box>
  );
}

export function SettingsPage() {
  const [section, setSection] = useState<Section>('business');
  const profile = useBusinessProfile();

  return (
    <>
      <PageHeader title="Settings" subtitle="Your business, invoice defaults and account." />
      <Tabs
        value={section}
        onChange={(_, value: Section) => setSection(value)}
        variant="scrollable"
        scrollButtons="auto"
        aria-label="Settings sections"
        sx={{ borderBottom: 1, borderColor: 'divider' }}
      >
        <Tab value="business" label="Business" />
        <Tab value="invoicing" label="Invoicing" />
        <Tab value="account" label="Account" />
        <Tab value="data" label="Data" />
      </Tabs>

      {(section === 'business' || section === 'invoicing') &&
        (profile.isPending ? (
          <Skeleton variant="rounded" height={360} />
        ) : profile.isError ? (
          <QueryError
            message={getErrorMessage(profile.error)}
            onRetry={() => void profile.refetch()}
          />
        ) : section === 'business' ? (
          <BusinessForm key={profile.dataUpdatedAt} profile={profile.data} />
        ) : (
          <InvoicingForm key={profile.dataUpdatedAt} profile={profile.data} />
        ))}
      {section === 'account' && <AccountSection />}
      {section === 'data' && <DataSection />}
    </>
  );
}
