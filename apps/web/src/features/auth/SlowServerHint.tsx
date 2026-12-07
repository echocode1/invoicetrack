'use client';

import { useEffect, useState } from 'react';
import Alert from '@mui/material/Alert';

export function SlowServerHint({ active }: { active: boolean }) {
  const [slow, setSlow] = useState(false);

  useEffect(() => {
    if (!active) {
      setSlow(false);
      return;
    }
    const timer = window.setTimeout(() => setSlow(true), 4000);
    return () => window.clearTimeout(timer);
  }, [active]);

  return slow ? (
    <Alert severity="info">Waking up the server. The first request can take about a minute.</Alert>
  ) : null;
}
