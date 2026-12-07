import { createTheme, type Shadows } from '@mui/material/styles';

declare module '@mui/material/Paper' {
  interface PaperPropsVariantOverrides {
    sheet: true;
    panel: true;
    ink: true;
  }
}

const fontFamily =
  '"Inter Variable", Inter, system-ui, -apple-system, "Segoe UI", Roboto, sans-serif';

const shadows = [...createTheme().shadows] as Shadows;
shadows[1] = '0 1px 2px rgba(16, 24, 40, 0.06)';
shadows[2] = '0 2px 6px rgba(16, 24, 40, 0.08)';
shadows[8] = '0 12px 28px rgba(16, 24, 40, 0.14)';

export const theme = createTheme({
  cssVariables: { colorSchemeSelector: 'data' },
  colorSchemes: {
    light: {
      palette: {
        primary: { main: '#0f766e', light: '#14b8a6', dark: '#115e59', contrastText: '#ffffff' },
        secondary: { main: '#4f46e5', contrastText: '#ffffff' },
        success: { main: '#15803d' },
        warning: { main: '#b45309' },
        error: { main: '#b91c1c' },
        info: { main: '#1d4ed8' },
        background: { default: '#f6f7f9', paper: '#ffffff' },
        text: { primary: '#101828', secondary: '#475467', disabled: '#98a2b3' },
        divider: '#e4e7ec',
      },
    },
    dark: {
      palette: {
        primary: { main: '#2dd4bf', light: '#5eead4', dark: '#14b8a6', contrastText: '#04201d' },
        secondary: { main: '#a5b4fc', contrastText: '#12123a' },
        success: { main: '#4ade80' },
        warning: { main: '#fbbf24' },
        error: { main: '#f87171' },
        info: { main: '#7aa2ff' },
        background: { default: '#0b0f14', paper: '#121821' },
        text: { primary: '#eef1f5', secondary: '#9aa4b2', disabled: '#5d6877' },
        divider: '#1f2835',
      },
    },
  },
  typography: {
    fontFamily,
    h1: { fontSize: '2.75rem', fontWeight: 700, letterSpacing: '-0.03em', lineHeight: 1.1 },
    h2: { fontSize: '2rem', fontWeight: 700, letterSpacing: '-0.025em', lineHeight: 1.2 },
    h3: { fontSize: '1.5rem', fontWeight: 650, letterSpacing: '-0.02em', lineHeight: 1.25 },
    h4: { fontSize: '1.25rem', fontWeight: 650, letterSpacing: '-0.015em' },
    h5: { fontSize: '1.0625rem', fontWeight: 650, letterSpacing: '-0.01em' },
    h6: { fontSize: '0.9375rem', fontWeight: 650 },
    subtitle1: { fontSize: '1rem', lineHeight: 1.6 },
    subtitle2: { fontSize: '0.8125rem', fontWeight: 600, letterSpacing: '0.02em' },
    body1: { fontSize: '0.9375rem', lineHeight: 1.6 },
    body2: { fontSize: '0.8125rem', lineHeight: 1.55 },
    caption: { fontSize: '0.75rem', letterSpacing: '0.01em' },
    overline: { fontSize: '0.6875rem', fontWeight: 650, letterSpacing: '0.08em' },
    button: { textTransform: 'none', fontWeight: 600, letterSpacing: 0 },
  },
  shape: { borderRadius: 10 },
  shadows,
  components: {
    MuiCssBaseline: {
      styleOverrides: {
        body: {
          fontFeatureSettings: '"cv11", "ss01"',
          WebkitFontSmoothing: 'antialiased',
          MozOsxFontSmoothing: 'grayscale',
        },
        '::selection': { backgroundColor: 'var(--mui-palette-primary-main)', color: '#fff' },
        '.tabular': { fontVariantNumeric: 'tabular-nums' },
        html: {
          scrollBehavior: 'smooth',
          '--logo-tile': '#23201c',
          '--logo-letter': '#fffdf9',
          '--logo-accent': '#f4701f',
          '@media (prefers-reduced-motion: reduce)': { scrollBehavior: 'auto' },
        },
        '[data-mui-color-scheme="dark"]': { '--logo-tile': '#eef1f5', '--logo-letter': '#0b0f14' },
      },
    },
    MuiButtonBase: { defaultProps: { disableRipple: true } },
    MuiButton: {
      defaultProps: { disableElevation: true },
      styleOverrides: {
        root: ({ theme }) => ({
          borderRadius: 9,
          padding: '7px 16px',
          transition: theme.transitions.create(['background-color', 'border-color', 'box-shadow']),
          '&.Mui-focusVisible': {
            outline: `2px solid ${(theme.vars ?? theme).palette.primary.main}`,
            outlineOffset: 2,
          },
        }),
        sizeSmall: { padding: '4px 12px', fontSize: '0.8125rem' },
        sizeLarge: { padding: '10px 22px', fontSize: '1rem' },
        outlined: ({ theme }) => ({
          borderColor: (theme.vars ?? theme).palette.divider,
          color: (theme.vars ?? theme).palette.text.primary,
          '&:hover': {
            borderColor: (theme.vars ?? theme).palette.text.disabled,
            backgroundColor: (theme.vars ?? theme).palette.action.hover,
          },
        }),
      },
    },
    MuiIconButton: {
      styleOverrides: { root: { borderRadius: 9 } },
    },
    MuiPaper: {
      defaultProps: { elevation: 0 },
      styleOverrides: { root: { backgroundImage: 'none' } },
      variants: [
        {
          props: { variant: 'panel' },
          style: ({ theme }) => ({
            borderRadius: 16,
            border: `1px solid ${(theme.vars ?? theme).palette.divider}`,
            backgroundColor: (theme.vars ?? theme).palette.background.paper,
          }),
        },
        {
          props: { variant: 'sheet' },
          style: ({ theme }) => ({
            borderRadius: 14,
            border: `1px solid ${(theme.vars ?? theme).palette.divider}`,
            backgroundColor: (theme.vars ?? theme).palette.background.paper,
            boxShadow: theme.shadows[8],
          }),
        },
        {
          props: { variant: 'ink' },
          style: ({ theme }) => ({
            borderRadius: 20,
            color: (theme.vars ?? theme).palette.primary.contrastText,
            backgroundColor: (theme.vars ?? theme).palette.primary.dark,
          }),
        },
      ],
    },
    MuiCard: {
      defaultProps: { variant: 'outlined' },
      styleOverrides: {
        root: ({ theme }) => ({
          borderRadius: 14,
          borderColor: (theme.vars ?? theme).palette.divider,
          boxShadow: theme.shadows[1],
        }),
      },
    },
    MuiCardHeader: {
      styleOverrides: {
        root: { padding: '18px 22px 6px', flexWrap: 'wrap', gap: 12 },
        content: { minWidth: 0, flex: '1 1 160px' },
        action: { margin: 0, alignSelf: 'center' },
        title: { fontSize: '1rem', fontWeight: 650 },
        subheader: { fontSize: '0.8125rem' },
      },
    },
    MuiCardContent: {
      styleOverrides: {
        root: { padding: '14px 22px 22px', '&:last-child': { paddingBottom: 22 } },
      },
    },
    MuiChip: {
      styleOverrides: {
        root: { borderRadius: 7, fontWeight: 600, fontSize: '0.75rem', height: 24 },
        outlined: ({ theme }) => ({ borderColor: (theme.vars ?? theme).palette.divider }),
        colorSuccess: ({ theme }) => ({
          backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.success.main} 14%, transparent)`,
          color: (theme.vars ?? theme).palette.success.main,
        }),
        colorWarning: ({ theme }) => ({
          backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.warning.main} 16%, transparent)`,
          color: (theme.vars ?? theme).palette.warning.main,
        }),
        colorError: ({ theme }) => ({
          backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.error.main} 14%, transparent)`,
          color: (theme.vars ?? theme).palette.error.main,
        }),
        colorInfo: ({ theme }) => ({
          backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.info.main} 14%, transparent)`,
          color: (theme.vars ?? theme).palette.info.main,
        }),
        colorDefault: ({ theme }) => ({
          backgroundColor: (theme.vars ?? theme).palette.action.hover,
          color: (theme.vars ?? theme).palette.text.secondary,
        }),
      },
    },
    MuiTextField: { defaultProps: { size: 'small', variant: 'outlined' } },
    MuiOutlinedInput: {
      styleOverrides: {
        root: ({ theme }) => ({
          borderRadius: 9,
          backgroundColor: (theme.vars ?? theme).palette.background.paper,
          '& fieldset': { borderColor: (theme.vars ?? theme).palette.divider },
          '&:hover fieldset': { borderColor: (theme.vars ?? theme).palette.text.disabled },
        }),
      },
    },
    MuiTableCell: {
      styleOverrides: {
        root: ({ theme }) => ({
          borderColor: (theme.vars ?? theme).palette.divider,
          padding: '12px 16px',
          whiteSpace: 'nowrap',
        }),
        head: ({ theme }) => ({
          color: (theme.vars ?? theme).palette.text.secondary,
          fontSize: '0.75rem',
          fontWeight: 650,
          letterSpacing: '0.04em',
          textTransform: 'uppercase',
          whiteSpace: 'nowrap',
        }),
      },
    },
    MuiTableRow: {
      styleOverrides: {
        root: ({ theme }) => ({
          '&:last-child td': { borderBottom: 0 },
          '&.MuiTableRow-hover:hover': {
            backgroundColor: (theme.vars ?? theme).palette.action.hover,
          },
        }),
      },
    },
    MuiAlert: {
      styleOverrides: {
        root: { borderRadius: 10, alignItems: 'center', fontSize: '0.875rem' },
        standardSuccess: ({ theme }) => ({
          backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.success.main} 12%, ${(theme.vars ?? theme).palette.background.paper})`,
          color: (theme.vars ?? theme).palette.text.primary,
        }),
        standardError: ({ theme }) => ({
          backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.error.main} 12%, ${(theme.vars ?? theme).palette.background.paper})`,
          color: (theme.vars ?? theme).palette.text.primary,
        }),
        standardInfo: ({ theme }) => ({
          backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.info.main} 12%, ${(theme.vars ?? theme).palette.background.paper})`,
          color: (theme.vars ?? theme).palette.text.primary,
        }),
        standardWarning: ({ theme }) => ({
          backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.warning.main} 12%, ${(theme.vars ?? theme).palette.background.paper})`,
          color: (theme.vars ?? theme).palette.text.primary,
        }),
      },
    },
    MuiSnackbar: {
      defaultProps: { anchorOrigin: { vertical: 'bottom', horizontal: 'right' } },
    },
    MuiTooltip: {
      styleOverrides: {
        tooltip: ({ theme }) => ({
          backgroundColor: (theme.vars ?? theme).palette.text.primary,
          color: (theme.vars ?? theme).palette.background.default,
          fontSize: '0.75rem',
          borderRadius: 7,
        }),
        arrow: ({ theme }) => ({ color: (theme.vars ?? theme).palette.text.primary }),
      },
    },
    MuiToggleButtonGroup: {
      styleOverrides: {
        root: ({ theme }) => ({
          backgroundColor: (theme.vars ?? theme).palette.background.paper,
          borderRadius: 10,
          padding: 3,
          gap: 2,
          border: `1px solid ${(theme.vars ?? theme).palette.divider}`,
        }),
        grouped: {
          border: 0,
          borderRadius: '7px !important',
          '&:not(:first-of-type)': { marginLeft: 0 },
        },
      },
    },
    MuiToggleButton: {
      styleOverrides: {
        root: ({ theme }) => ({
          padding: 6,
          color: (theme.vars ?? theme).palette.text.secondary,
          '&.Mui-selected': {
            color: (theme.vars ?? theme).palette.primary.main,
            backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.primary.main} 14%, transparent)`,
          },
        }),
      },
    },
    MuiLink: {
      defaultProps: { underline: 'hover' },
      styleOverrides: { root: { fontWeight: 600 } },
    },
    MuiListItemButton: {
      styleOverrides: {
        root: ({ theme }) => ({
          borderRadius: 9,
          marginBottom: 2,
          paddingTop: 8,
          paddingBottom: 8,
          color: (theme.vars ?? theme).palette.text.secondary,
          '&:hover': { backgroundColor: (theme.vars ?? theme).palette.action.hover },
          '&.Mui-selected': {
            color: (theme.vars ?? theme).palette.primary.main,
            backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.primary.main} 12%, transparent)`,
            '&:hover': {
              backgroundColor: `color-mix(in srgb, ${(theme.vars ?? theme).palette.primary.main} 18%, transparent)`,
            },
          },
        }),
      },
    },
    MuiListItemIcon: {
      styleOverrides: { root: { minWidth: 38, color: 'inherit' } },
    },
    MuiListItemText: {
      styleOverrides: { primary: { fontSize: '0.875rem', fontWeight: 600 } },
    },
    MuiDrawer: {
      styleOverrides: { paper: { backgroundImage: 'none' } },
    },
    MuiSkeleton: { defaultProps: { animation: 'wave' } },
    MuiDivider: {
      styleOverrides: {
        root: ({ theme }) => ({ borderColor: (theme.vars ?? theme).palette.divider }),
      },
    },
  },
});
