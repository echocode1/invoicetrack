'use client';

import { useColorScheme } from '@mui/material/styles';
import ToggleButton from '@mui/material/ToggleButton';
import ToggleButtonGroup from '@mui/material/ToggleButtonGroup';
import Tooltip from '@mui/material/Tooltip';
import DarkModeOutlined from '@mui/icons-material/DarkModeOutlined';
import LightModeOutlined from '@mui/icons-material/LightModeOutlined';
import SettingsBrightnessOutlined from '@mui/icons-material/SettingsBrightnessOutlined';

type Mode = 'light' | 'system' | 'dark';

export function ThemeModeToggle() {
  const { mode, setMode } = useColorScheme();
  if (!mode) return null;

  return (
    <ToggleButtonGroup
      exclusive
      size="small"
      value={mode}
      aria-label="Colour theme"
      onChange={(_, next: Mode | null) => next && setMode(next)}
    >
      <Tooltip title="Light">
        <ToggleButton value="light" aria-label="Light theme">
          <LightModeOutlined fontSize="small" />
        </ToggleButton>
      </Tooltip>
      <Tooltip title="System">
        <ToggleButton value="system" aria-label="System theme">
          <SettingsBrightnessOutlined fontSize="small" />
        </ToggleButton>
      </Tooltip>
      <Tooltip title="Dark">
        <ToggleButton value="dark" aria-label="Dark theme">
          <DarkModeOutlined fontSize="small" />
        </ToggleButton>
      </Tooltip>
    </ToggleButtonGroup>
  );
}
