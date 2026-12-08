'use client';

import { useState } from 'react';
import FileDownloadOutlined from '@mui/icons-material/FileDownloadOutlined';
import Button from '@mui/material/Button';
import { getErrorMessage } from '@invoicetrack/api-client';
import { useToast } from '@invoicetrack/ui';
import { saveBlob } from '@/lib/download';

interface ExportButtonProps {
  name: string;
  load: () => Promise<Blob>;
}

export function ExportButton({ name, load }: ExportButtonProps) {
  const toast = useToast();
  const [busy, setBusy] = useState(false);

  async function run() {
    setBusy(true);
    try {
      saveBlob(await load(), `${name}-${new Date().toISOString().slice(0, 10)}.csv`);
    } catch (error) {
      toast.error(getErrorMessage(error, 'Could not export'));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Button
      variant="outlined"
      startIcon={<FileDownloadOutlined />}
      disabled={busy}
      onClick={() => void run()}
    >
      {busy ? 'Exporting...' : 'Export CSV'}
    </Button>
  );
}
