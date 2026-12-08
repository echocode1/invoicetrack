'use client';

import { useEffect, useRef, useState } from 'react';
import InputAdornment from '@mui/material/InputAdornment';
import TextField, { type TextFieldProps } from '@mui/material/TextField';
import { currencySymbol, formatNairaInput, parseNaira } from '@/lib/money';

interface MoneyFieldProps extends Omit<TextFieldProps, 'value' | 'onChange' | 'type'> {
  value: number;
  onValueChange: (kobo: number) => void;
  currency?: string;
}

// Holds what the user typed and reports whole kobo, so "12." never fights the cursor
export function MoneyField({ value, onValueChange, currency = 'NGN', ...rest }: MoneyFieldProps) {
  const [text, setText] = useState(() => formatNairaInput(value));
  const emitted = useRef(value);

  useEffect(() => {
    if (value !== emitted.current) {
      emitted.current = value;
      setText(formatNairaInput(value));
    }
  }, [value]);

  return (
    <TextField
      {...rest}
      value={text}
      onChange={(event) => {
        const next = event.target.value;
        setText(next);
        const kobo = next.trim() === '' ? 0 : parseNaira(next);
        if (kobo !== null) {
          emitted.current = kobo;
          onValueChange(kobo);
        }
      }}
      onBlur={(event) => {
        setText(formatNairaInput(emitted.current));
        rest.onBlur?.(event);
      }}
      slotProps={{
        ...rest.slotProps,
        htmlInput: { inputMode: 'decimal', ...(rest.slotProps?.htmlInput as object) },
        input: {
          startAdornment: (
            <InputAdornment position="start">{currencySymbol(currency)}</InputAdornment>
          ),
        },
      }}
    />
  );
}
