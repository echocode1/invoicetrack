'use client';

import Button, { type ButtonProps } from '@mui/material/Button';
import Link from 'next/link';

export function ButtonLink({ href, ...props }: ButtonProps & { href: string }) {
  return <Button component={Link} href={href} {...props} />;
}
