'use client';

import { useRef, useState, type FormEvent } from 'react';
import ImageOutlined from '@mui/icons-material/ImageOutlined';
import Alert from '@mui/material/Alert';
import Avatar from '@mui/material/Avatar';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import CardHeader from '@mui/material/CardHeader';
import MenuItem from '@mui/material/MenuItem';
import Stack from '@mui/material/Stack';
import TextField from '@mui/material/TextField';
import Typography from '@mui/material/Typography';
import { getErrorMessage, useSaveBusinessProfile } from '@invoicetrack/api-client';
import type { BusinessProfile, BusinessProfileInput } from '@invoicetrack/types';
import { useToast } from '@invoicetrack/ui';
import { bpsToPercent, percentToBps } from '@invoicetrack/utils';
import { CURRENCIES } from '@/lib/money';

const MAX_LOGO_BYTES = 250_000;

const nullable = (value: FormDataEntryValue | null) => String(value ?? '').trim() || null;

function useProfileSave() {
  const toast = useToast();
  const save = useSaveBusinessProfile();
  const [error, setError] = useState<string | null>(null);

  function submit(input: BusinessProfileInput, message: string) {
    setError(null);
    save.mutate(input, {
      onSuccess: () => toast.success(message),
      onError: (err) => setError(getErrorMessage(err)),
    });
  }
  return { submit, error, busy: save.isPending };
}

export function BusinessForm({ profile }: { profile: BusinessProfile }) {
  const { submit, error, busy } = useProfileSave();
  const [logo, setLogo] = useState(profile.logo);
  const [logoError, setLogoError] = useState<string | null>(null);
  const picker = useRef<HTMLInputElement>(null);

  function pickLogo(file: File | undefined) {
    if (!file) return;
    if (!['image/png', 'image/jpeg'].includes(file.type))
      return setLogoError('Use a PNG or JPEG image');
    if (file.size > MAX_LOGO_BYTES) return setLogoError('Keep the logo under 250 KB');
    const reader = new FileReader();
    reader.onload = () => {
      setLogoError(null);
      setLogo(String(reader.result));
    };
    reader.readAsDataURL(file);
  }

  function onSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    submit(
      {
        ...profile,
        businessName: String(form.get('businessName') ?? '').trim(),
        email: nullable(form.get('email')),
        phone: nullable(form.get('phone')),
        address: nullable(form.get('address')),
        bankDetails: nullable(form.get('bankDetails')),
        logo,
      },
      'Business details saved',
    );
  }

  return (
    <Card component="form" onSubmit={onSubmit}>
      <CardHeader
        title="Business details"
        subheader="Shown on every invoice, PDF and payment page"
      />
      <CardContent sx={{ display: 'grid', gap: 2.5, maxWidth: 640 }}>
        {error && <Alert severity="error">{error}</Alert>}
        <Stack direction="row" spacing={2} alignItems="center">
          <Avatar
            variant="rounded"
            src={logo ?? undefined}
            sx={{ width: 64, height: 64, bgcolor: 'action.hover', color: 'text.secondary' }}
          >
            <ImageOutlined />
          </Avatar>
          <Box>
            <Stack direction="row" spacing={1}>
              <Button size="small" variant="outlined" onClick={() => picker.current?.click()}>
                {logo ? 'Change logo' : 'Upload logo'}
              </Button>
              {logo && (
                <Button size="small" color="inherit" onClick={() => setLogo(null)}>
                  Remove
                </Button>
              )}
            </Stack>
            <Typography
              variant="caption"
              color={logoError ? 'error' : 'text.secondary'}
              component="p"
              sx={{ mt: 0.5 }}
            >
              {logoError ?? 'PNG or JPEG, up to 250 KB'}
            </Typography>
          </Box>
          <input
            ref={picker}
            type="file"
            accept="image/png,image/jpeg"
            hidden
            onChange={(event) => {
              pickLogo(event.target.files?.[0]);
              event.target.value = '';
            }}
          />
        </Stack>
        <TextField
          name="businessName"
          label="Business or your name"
          defaultValue={profile.businessName}
          required
          slotProps={{ htmlInput: { maxLength: 120 } }}
        />
        <Box sx={{ display: 'grid', gap: 2, gridTemplateColumns: { xs: '1fr', sm: '1fr 1fr' } }}>
          <TextField
            name="email"
            type="email"
            label="Contact email"
            defaultValue={profile.email ?? ''}
          />
          <TextField name="phone" label="Phone" defaultValue={profile.phone ?? ''} />
        </Box>
        <TextField
          name="address"
          label="Address"
          defaultValue={profile.address ?? ''}
          multiline
          minRows={2}
        />
        <TextField
          name="bankDetails"
          label="Payment details"
          defaultValue={profile.bankDetails ?? ''}
          multiline
          minRows={2}
          helperText="Account name, number and bank. Printed on invoices for clients who pay by transfer."
        />
        <Box>
          <Button type="submit" variant="contained" disabled={busy}>
            {busy ? 'Saving...' : 'Save changes'}
          </Button>
        </Box>
      </CardContent>
    </Card>
  );
}

export function InvoicingForm({ profile }: { profile: BusinessProfile }) {
  const { submit, error, busy } = useProfileSave();

  function onSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    submit(
      {
        ...profile,
        currency: String(form.get('currency')),
        invoicePrefix:
          String(form.get('invoicePrefix') ?? '')
            .trim()
            .toUpperCase() || 'INV',
        nextNumber: Number(form.get('nextNumber')) || profile.nextNumber,
        defaultDueDays: Number(form.get('defaultDueDays')) || 0,
        defaultTaxBps: percentToBps(Number(form.get('defaultTax')) || 0),
        defaultNotes: nullable(form.get('defaultNotes')),
      },
      'Invoice defaults saved',
    );
  }

  return (
    <Card component="form" onSubmit={onSubmit}>
      <CardHeader title="Invoice defaults" subheader="Used whenever you start a new invoice" />
      <CardContent sx={{ display: 'grid', gap: 2.5, maxWidth: 640 }}>
        {error && <Alert severity="error">{error}</Alert>}
        <Box
          sx={{ display: 'grid', gap: 2, gridTemplateColumns: { xs: '1fr', sm: 'repeat(3, 1fr)' } }}
        >
          <TextField select name="currency" label="Currency" defaultValue={profile.currency}>
            {CURRENCIES.map((code) => (
              <MenuItem key={code} value={code}>
                {code}
              </MenuItem>
            ))}
          </TextField>
          <TextField
            name="invoicePrefix"
            label="Number prefix"
            defaultValue={profile.invoicePrefix}
            helperText="Gives INV-0001"
            slotProps={{ htmlInput: { maxLength: 8 } }}
          />
          <TextField
            name="nextNumber"
            type="number"
            label="Next number"
            defaultValue={profile.nextNumber}
            slotProps={{ htmlInput: { min: profile.nextNumber, max: 999999 } }}
          />
        </Box>
        <Box sx={{ display: 'grid', gap: 2, gridTemplateColumns: { xs: '1fr', sm: '1fr 1fr' } }}>
          <TextField
            name="defaultDueDays"
            type="number"
            label="Payment terms (days)"
            defaultValue={profile.defaultDueDays}
            slotProps={{ htmlInput: { min: 0, max: 365 } }}
          />
          <TextField
            name="defaultTax"
            label="Default tax %"
            defaultValue={profile.defaultTaxBps ? bpsToPercent(profile.defaultTaxBps) : ''}
            helperText="Leave empty for none. VAT is 7.5%"
            slotProps={{ htmlInput: { inputMode: 'decimal' } }}
          />
        </Box>
        <TextField
          name="defaultNotes"
          label="Default invoice notes"
          defaultValue={profile.defaultNotes ?? ''}
          multiline
          minRows={3}
          helperText="Terms or a thank you line, added to each new invoice"
        />
        <Box>
          <Button type="submit" variant="contained" disabled={busy}>
            {busy ? 'Saving...' : 'Save defaults'}
          </Button>
        </Box>
      </CardContent>
    </Card>
  );
}
