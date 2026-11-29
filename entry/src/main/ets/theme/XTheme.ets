import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { CustomTheme, uiMaterial, window } from '@kit.ArkUI';

export type XThemeMode = 'system' | 'light' | 'dim' | 'dark';
export type XResolvedTheme = 'light' | 'dim' | 'dark';

export interface XColors {
  mode: XResolvedTheme;
  isDark: boolean;
  bg: string;
  bgElevated: string;
  bgCard: string;
  bgInput: string;
  border: string;
  textPrimary: string;
  textSecondary: string;
  textTertiary: string;
  accent: string;
  accentOnText: string;
  accentSoft: string;
  linkColor: string;
  like: string;
  likeSoft: string;
  repost: string;
  repostSoft: string;
  gold: string;
  danger: string;
  overlayScrim: string;
  buttonPrimaryBg: string;
  buttonPrimaryText: string;
  tabBarBg: string;
  glassSurface: string;
  glassHeaderBg: string;
  glassRim: string;
  glassRimTop: string;
  glassRimBottom: string;
  glassShadow: string;
  dockTint: string;
  dockAura: string;
  dockPillBg: string;
  dockPillBorder: string;
  dockPointLight: string;
  veilTop: string;
  veilMid: string;
  veilLow: string;
  ambientGlowTop: string;
  ambientGlowAccent: string;
  lightEffectColor: string;
  activeTabPill: string;
  touchLightCore: string;
  touchLightEdge: string;
}

export const DARK_COLORS: XColors = {
  mode: 'dark',
  isDark: true,
  bg: '#000000',
  bgElevated: '#12151B',
  bgCard: '#0B0E13',
  bgInput: '#1C2028',
  border: '#282D35',
  textPrimary: '#F5F7F8',
  textSecondary: '#95A2AD',
  textTertiary: '#919DA7',
  accent: '#F5F7F8',
  accentOnText: '#000000',
  accentSoft: '#24FFFFFF',
  linkColor: '#1D9BF0',
  like: '#F91880',
  likeSoft: '#26F91880',
  repost: '#00BA7C',
  repostSoft: '#2600BA7C',
  gold: '#E8B004',
  danger: '#F4212E',
  overlayScrim: '#AD000000',
  buttonPrimaryBg: '#FFFFFF',
  buttonPrimaryText: '#000000',
  tabBarBg: '#70101319',
  glassSurface: '#94141820',
  glassHeaderBg: '#9E000000',
  glassRim: '#42FFFFFF',
  glassRimTop: '#7AFFFFFF',
  glassRimBottom: '#24FFFFFF',
  glassShadow: '#B8000000',
  dockTint: '#AD12161F',
  dockAura: '#33FFFFFF',
  dockPillBg: '#2BFFFFFF',
  dockPillBorder: '#66FFFFFF',
  dockPointLight: '#88FFFFFF',
  veilTop: '#D9000000',
  veilMid: '#66000000',
  veilLow: '#26000000',
  ambientGlowTop: '#26FFFFFF',
  ambientGlowAccent: '#188E99A8',
  lightEffectColor: '#66FFFFFF',
  activeTabPill: '#26FFFFFF',
  touchLightCore: '#78FFFFFF',
  touchLightEdge: '#26FFFFFF'
};

export const DIM_COLORS: XColors = {
  mode: 'dim',
  isDark: true,
  bg: '#15202B',
  bgElevated: '#1D2A38',
  bgCard: '#182431',
  bgInput: '#263445',
  border: '#344352',
  textPrimary: '#F7F9F9',
  textSecondary: '#91A0AE',
  textTertiary: '#93A5B5',
  accent: '#F7F9F9',
  accentOnText: '#0F1419',
  accentSoft: '#26FFFFFF',
  linkColor: '#1D9BF0',
  like: '#F91880',
  likeSoft: '#26F91880',
  repost: '#00BA7C',
  repostSoft: '#2600BA7C',
  gold: '#E8B004',
  danger: '#F4212E',
  overlayScrim: '#9E070D14',
  buttonPrimaryBg: '#F7F9F9',
  buttonPrimaryText: '#0F1419',
  tabBarBg: '#75182635',
  glassSurface: '#961D2C3D',
  glassHeaderBg: '#A315202B',
  glassRim: '#48FFFFFF',
  glassRimTop: '#80FFFFFF',
  glassRimBottom: '#28FFFFFF',
  glassShadow: '#99060E17',
  dockTint: '#B21A2939',
  dockAura: '#33FFFFFF',
  dockPillBg: '#2EFFFFFF',
  dockPillBorder: '#70FFFFFF',
  dockPointLight: '#88FFFFFF',
  veilTop: '#D915202B',
  veilMid: '#6615202B',
  veilLow: '#2615202B',
  ambientGlowTop: '#28FFFFFF',
  ambientGlowAccent: '#1A8B98A5',
  lightEffectColor: '#66FFFFFF',
  activeTabPill: '#28FFFFFF',
  touchLightCore: '#78FFFFFF',
  touchLightEdge: '#2AFFFFFF'
};

export const LIGHT_COLORS: XColors = {
  mode: 'light',
  isDark: false,
  bg: '#FFFFFF',
  bgElevated: '#F3F5F8',
  bgCard: '#F8FAFC',
  bgInput: '#EDF0F4',
  border: '#E4E8EE',
  textPrimary: '#0F1419',
  textSecondary: '#536471',
  textTertiary: '#5C6B76',
  accent: '#0F1419',
  accentOnText: '#FFFFFF',
  accentSoft: '#140F1419',
  linkColor: '#1D9BF0',
  like: '#F91880',
  likeSoft: '#1FF91880',
  repost: '#00BA7C',
  repostSoft: '#1F00BA7C',
  gold: '#D49A00',
  danger: '#F4212E',
  overlayScrim: '#660F1419',
  buttonPrimaryBg: '#0F1419',
  buttonPrimaryText: '#FFFFFF',
  tabBarBg: '#85FFFFFF',
  glassSurface: '#A6F5F7FA',
  glassHeaderBg: '#A8FFFFFF',
  glassRim: '#EBFFFFFF',
  glassRimTop: '#FFFFFFFF',
  glassRimBottom: '#1F0F1419',
  glassShadow: '#240F1419',
  dockTint: '#C7FFFFFF',
  dockAura: '#220F1419',
  dockPillBg: '#180F1419',
  dockPillBorder: '#CCFFFFFF',
  dockPointLight: '#550F1419',
  veilTop: '#D9FFFFFF',
  veilMid: '#66FFFFFF',
  veilLow: '#24FFFFFF',
  ambientGlowTop: '#160F1419',
  ambientGlowAccent: '#12536471',
  lightEffectColor: '#CCFFFFFF',
  activeTabPill: '#160F1419',
  touchLightCore: '#BAFFFFFF',
  touchLightEdge: '#240F1419'
};

export function resolveThemeColors(mode: XThemeMode, systemIsDark: boolean): XColors {
  if (mode === 'system') {
    return systemIsDark ? DARK_COLORS : LIGHT_COLORS;
  }
  if (mode === 'dim') {
    return DIM_COLORS;
  }
  if (mode === 'light') {
    return LIGHT_COLORS;
  }
  return DARK_COLORS;
}

export function getThemeColors(mode: XThemeMode): XColors {
  const sysMode = AppStorage.get<number>('systemColorMode');
  const isDark = sysMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  return resolveThemeColors(mode, isDark);
}

export function detectSystemIsDark(hostContext?: common.Context): boolean {
  const stored = AppStorage.get<number>('systemColorMode');
  if (stored === ConfigurationConstant.ColorMode.COLOR_MODE_DARK) {
    return true;
  }
  if (stored === ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT) {
    return false;
  }
  const ctx = hostContext ?? AppStorage.get<common.UIAbilityContext>('appContext');
  if (ctx) {
    try {
      const markerColor = ctx.resourceManager.getColorByNameSync('system_mode_marker');
      const redChannel = (markerColor >> 16) & 0xFF;
      return redChannel < 128;
    } catch (_err) {
    }
  }
  return false;
}

// Reads the colour mode from a @StorageProp('systemColorMode') value, so a build expression that calls this
// re-evaluates when the system switches between light and dark.
export function isSystemDarkMode(colorMode: number): boolean {
  if (colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK) return true;
  if (colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT) return false;
  return detectSystemIsDark();
}

// Translucent page colour laid under blurred bars, so light icons stay legible over bright content (and dark
// icons over dark content). Over the page itself it is invisible.
export function themeVeilColor(colors: XColors, alphaHex: string): string {
  return '#' + alphaHex + colors.bg.slice(1);
}

let cachedImmersiveHwSupport: boolean | undefined = undefined;

export function isImmersiveHardwareSupported(): boolean {
  if (cachedImmersiveHwSupport !== undefined) {
    return cachedImmersiveHwSupport;
  }
  try {
    cachedImmersiveHwSupport = uiMaterial.isImmersiveMaterialSupported();
  } catch (_err) {
    cachedImmersiveHwSupport = false;
  }
  return cachedImmersiveHwSupport;
}

export function createImmersiveMaterialInstance(
  enabled: boolean,
  style: uiMaterial.ImmersiveStyle,
  interactive: boolean,
  colorInvert: boolean = false,
  materialColor?: ResourceColor
): uiMaterial.ImmersiveMaterial | undefined {
  if (!enabled || !isImmersiveHardwareSupported()) {
    return undefined;
  }
  try {
    return new uiMaterial.ImmersiveMaterial({
      style: style,
      colorInvert: colorInvert,
      interactive: interactive,
      materialColor: materialColor
    });
  } catch (_err) {
    return undefined;
  }
}

export function createImmersiveGlass(
  enabled: boolean,
  style: uiMaterial.ImmersiveStyle,
  interactive: boolean,
  colorInvert: boolean = false
): uiMaterial.Material | undefined {
  if (!enabled && isImmersiveHardwareSupported()) {
    return uiMaterial.Material.empty;
  }
  return createImmersiveMaterialInstance(
    enabled,
    style,
    interactive,
    colorInvert
  );
}

// Dock-style immersive material with explicit light feedback. Plain containers, Search and Button do not
// enable the light feedback by default (only Tabs and a few system components do), so it is passed in.
// Returns Material.empty when immersive effects are off on supporting hardware, undefined without support.
export function createLitMaterial(enabled: boolean,
  style: uiMaterial.ImmersiveStyle = uiMaterial.ImmersiveStyle.THIN): uiMaterial.Material | undefined {
  if (!isImmersiveHardwareSupported()) return undefined;
  if (!enabled) return uiMaterial.Material.empty;
  try {
    return new uiMaterial.ImmersiveMaterial({
      style: style,
      interactive: true,
      colorInvert: false,
      lightEffect: { color: Color.White }
    });
  } catch (_err) {
    return undefined;
  }
}

export function buildXCustomTheme(colors: XColors): CustomTheme {
  return {
    colors: {
      brand: colors.accent,
      primary: colors.accent,
      onPrimary: colors.accentOnText,
      fontEmphasize: colors.accent,
      iconEmphasize: colors.accent,
      backgroundEmphasize: colors.accent,
      compBackgroundEmphasize: colors.accent,
      fontPrimary: colors.textPrimary,
      fontSecondary: colors.textSecondary,
      fontTertiary: colors.textTertiary,
      backgroundPrimary: colors.bg,
      backgroundSecondary: colors.bgElevated,
      compBackgroundPrimary: colors.bgElevated,
      compBackgroundSecondary: colors.bgInput,
      compDivider: colors.border
    },
    darkColors: {
      brand: colors.accent,
      primary: colors.accent,
      onPrimary: colors.accentOnText,
      fontEmphasize: colors.accent,
      iconEmphasize: colors.accent,
      backgroundEmphasize: colors.accent,
      compBackgroundEmphasize: colors.accent,
      fontPrimary: colors.textPrimary,
      fontSecondary: colors.textSecondary,
      fontTertiary: colors.textTertiary,
      backgroundPrimary: colors.bg,
      backgroundSecondary: colors.bgElevated,
      compBackgroundPrimary: colors.bgElevated,
      compBackgroundSecondary: colors.bgInput,
      compDivider: colors.border
    }
  };
}

export function isHdsKitRuntimeReady(): boolean {
  const isDeviceRuntime = AppStorage.get<boolean>('x_is_device_runtime') === true;
  if (!isDeviceRuntime) {
    return false;
  }
  try {
    return canIUse('SystemCapability.UIDesign.HDSComponent.Core');
  } catch (_err) {
    return false;
  }
}

export function isHdsListCardRuntimeReady(): boolean {
  if (!isHdsKitRuntimeReady()) {
    return false;
  }
  try {
    return canIUse('SystemCapability.UIDesign.HDSComponent.Full');
  } catch (_err) {
    return false;
  }
}

export function getImmersiveMaterialStatusText(): string {
  return isImmersiveHardwareSupported() ? '光感效果随系统设置和设备能力调整' : '此设备使用系统模糊或纯色背景';
}

export function applyWindowSystemBarTheme(isDark: boolean, bgColor?: string): void {
  const win = AppStorage.get<window.Window>('mainWindow');
  if (!win) {
    return;
  }
  const contentColor = isDark ? '#F5F7F8' : '#0F1419';
  try {
    win.setWindowBackgroundColor(bgColor ?? (isDark ? '#000000' : '#FFFFFF'));
    win.setWindowSystemBarProperties({
      statusBarColor: '#00000000',
      navigationBarColor: '#00000000',
      statusBarContentColor: contentColor,
      navigationBarContentColor: contentColor
    }).catch(() => {
    });
  } catch (_err) {
  }
}
