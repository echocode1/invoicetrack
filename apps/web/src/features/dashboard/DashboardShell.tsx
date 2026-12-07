'use client';

import { useState, type ReactNode } from 'react';
import Link from 'next/link';
import { usePathname, useRouter } from 'next/navigation';
import DashboardOutlined from '@mui/icons-material/DashboardOutlined';
import LogoutRounded from '@mui/icons-material/LogoutRounded';
import MenuRounded from '@mui/icons-material/MenuRounded';
import PaymentsOutlined from '@mui/icons-material/PaymentsOutlined';
import PeopleAltOutlined from '@mui/icons-material/PeopleAltOutlined';
import ReceiptLongOutlined from '@mui/icons-material/ReceiptLongOutlined';
import SettingsOutlined from '@mui/icons-material/SettingsOutlined';
import Box from '@mui/material/Box';
import Drawer from '@mui/material/Drawer';
import IconButton from '@mui/material/IconButton';
import List from '@mui/material/List';
import ListItemButton from '@mui/material/ListItemButton';
import ListItemIcon from '@mui/material/ListItemIcon';
import ListItemText from '@mui/material/ListItemText';
import Paper from '@mui/material/Paper';
import Stack from '@mui/material/Stack';
import Typography from '@mui/material/Typography';
import { Logo, ThemeModeToggle } from '@invoicetrack/ui';
import { useAuth } from '@/features/auth/AuthProvider';
import { ROUTES } from '@/lib/routes';
import { clearToken } from '@/lib/token';
import { site } from '@/lib/site';

const links = [
  { label: 'Overview', href: ROUTES.dashboard, Icon: DashboardOutlined },
  { label: 'Invoices', href: ROUTES.invoices, Icon: ReceiptLongOutlined },
  { label: 'Clients', href: ROUTES.clients, Icon: PeopleAltOutlined },
  { label: 'Payments', href: ROUTES.payments, Icon: PaymentsOutlined },
  { label: 'Settings', href: ROUTES.settings, Icon: SettingsOutlined },
];

export function DashboardShell({ children }: { children: ReactNode }) {
  const { user, logout } = useAuth();
  const router = useRouter();
  const path = usePathname();
  const [open, setOpen] = useState(false);

  const isActive = (href: string) =>
    href === ROUTES.dashboard ? path === href : path.startsWith(href);
  const title = links.find((link) => isActive(link.href))?.label ?? 'Overview';

  function signOut() {
    // Drop the token now, then leave before the state resets so the guard does not bounce to login
    clearToken();
    router.push(ROUTES.home);
    window.setTimeout(logout, 300);
  }

  const sidebar = (
    <Box sx={{ height: '100%', display: 'flex', flexDirection: 'column', p: 1.5, gap: 2.5 }}>
      <Box sx={{ px: 0.5, pt: 0.5 }}>
        <Link href={ROUTES.dashboard} style={{ color: 'inherit', textDecoration: 'none' }}>
          <Logo name={site.name} />
        </Link>
      </Box>
      <List component="nav" aria-label="Dashboard" disablePadding>
        {links.map(({ label, href, Icon }) => (
          <ListItemButton
            key={href}
            component={Link}
            href={href}
            selected={isActive(href)}
            aria-current={isActive(href) ? 'page' : undefined}
            onClick={() => setOpen(false)}
          >
            <ListItemIcon>
              <Icon fontSize="small" />
            </ListItemIcon>
            <ListItemText primary={label} />
          </ListItemButton>
        ))}
      </List>
      <Box sx={{ mt: 'auto' }}>
        <Paper variant="panel" sx={{ p: 1.5, mb: 1 }}>
          <Typography variant="subtitle2" noWrap>
            {user?.name || 'Your account'}
          </Typography>
          <Typography variant="caption" color="text.secondary" noWrap component="p">
            {user?.email}
          </Typography>
        </Paper>
        <ListItemButton onClick={signOut}>
          <ListItemIcon>
            <LogoutRounded fontSize="small" />
          </ListItemIcon>
          <ListItemText primary="Log out" />
        </ListItemButton>
      </Box>
    </Box>
  );

  return (
    <Box
      sx={{
        display: 'grid',
        gridTemplateColumns: { xs: 'minmax(0, 1fr)', md: '248px minmax(0, 1fr)' },
        minHeight: '100dvh',
      }}
    >
      <Paper
        square
        component="aside"
        sx={{
          display: { xs: 'none', md: 'block' },
          position: 'sticky',
          top: 0,
          height: '100dvh',
          overflowY: 'auto',
          borderRight: 1,
          borderColor: 'divider',
        }}
      >
        {sidebar}
      </Paper>
      <Drawer
        open={open}
        onClose={() => setOpen(false)}
        slotProps={{ paper: { sx: { width: 264 } } }}
      >
        {sidebar}
      </Drawer>
      <Box sx={{ minWidth: 0 }}>
        <Stack
          direction="row"
          spacing={1}
          sx={{
            alignItems: 'center',
            px: { xs: 2, md: 3 },
            py: 1,
            minHeight: 56,
            borderBottom: 1,
            borderColor: 'divider',
            position: 'sticky',
            top: 0,
            zIndex: 10,
            bgcolor: 'background.default',
          }}
        >
          <IconButton
            aria-label="Open menu"
            onClick={() => setOpen(true)}
            sx={{ display: { md: 'none' } }}
          >
            <MenuRounded />
          </IconButton>
          <Typography variant="subtitle2" sx={{ flexGrow: 1 }}>
            {title}
          </Typography>
          <ThemeModeToggle />
        </Stack>
        <Box
          component="main"
          sx={{
            p: { xs: 2, md: 3 },
            display: 'grid',
            gridTemplateColumns: 'minmax(0, 1fr)',
            gap: 3,
            maxWidth: 1280,
            alignContent: 'start',
          }}
        >
          {children}
        </Box>
      </Box>
    </Box>
  );
}
