import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { XThemeMode } from '../theme/XTheme';
import { XOAuthRegistration } from './XOAuthRegistration';

const STORE_NAME = 'xharmony_prefs';
const KEY_THEME = 'theme_mode_v2';
const KEY_IMMERSIVE = 'immersive_light_enabled';
const KEY_SEARCH_HISTORY = 'search_history';
const KEY_SKIP_WELCOME = 'skip_welcome';

export class XPrefsService {
  private pref: preferences.Preferences | undefined = undefined;

  private ensurePref(): preferences.Preferences | undefined {
    if (this.pref) {
      return this.pref;
    }
    const ctx = AppStorage.get<common.UIAbilityContext>('appContext');
    if (!ctx) {
      return undefined;
    }
    try {
      this.pref = preferences.getPreferencesSync(ctx, { name: STORE_NAME });
      return this.pref;
    } catch (_err) {
      return undefined;
    }
  }

  getOAuthRegistration(): XOAuthRegistration {
    const defaults: XOAuthRegistration = { clientId: '', redirectUri: '' };
    const pref = this.ensurePref();
    if (!pref) return defaults;
    try {
      const saved = pref.getSync('oauth2_public_registration', '') as string;
      if (!saved) return defaults;
      const value = JSON.parse(saved) as XOAuthRegistration;
      return { clientId: typeof value.clientId === 'string' ? value.clientId : '',
        redirectUri: typeof value.redirectUri === 'string' ? value.redirectUri : '' };
    } catch (_err) { return defaults; }
  }

  setOAuthRegistration(value: XOAuthRegistration): void {
    const pref = this.ensurePref();
    if (!pref) throw new Error('无法打开应用设置，请重新打开应用后重试。');
    try {
      pref.putSync('oauth2_public_registration', JSON.stringify(value));
      pref.flushSync();
    } catch (_err) { throw new Error('无法保存公开应用注册信息，请解锁设备后重试。'); }
  }

  getThemeMode(): XThemeMode {
    const p = this.ensurePref();
    if (!p) {
      return 'system';
    }
    try {
      const val = p.getSync(KEY_THEME, 'system') as string;
      if (val === 'system' || val === 'light' || val === 'dim' || val === 'dark') {
        return val;
      }
      return 'system';
    } catch (_err) {
      return 'system';
    }
  }

  saveThemeMode(mode: XThemeMode): void {
    const p = this.ensurePref();
    if (!p) {
      return;
    }
    try {
      p.putSync(KEY_THEME, mode);
      p.flush().catch((): void => {});
    } catch (_err) {
    }
  }

  getImmersiveEnabled(): boolean {
    const p = this.ensurePref();
    if (!p) {
      return true;
    }
    try {
      return p.getSync(KEY_IMMERSIVE, true) as boolean;
    } catch (_err) {
      return true;
    }
  }

  saveImmersiveEnabled(enabled: boolean): void {
    const p = this.ensurePref();
    if (!p) {
      return;
    }
    try {
      p.putSync(KEY_IMMERSIVE, enabled);
      p.flushSync();
    } catch (_err) {
    }
  }

  getSearchHistory(): string[] {
    const p = this.ensurePref();
    if (!p) {
      return [];
    }
    try {
      const raw = p.getSync(KEY_SEARCH_HISTORY, '[]') as string;
      const arr = JSON.parse(raw) as string[];
      if (Array.isArray(arr)) {
        return arr;
      }
      return [];
    } catch (_err) {
      return [];
    }
  }

  saveSearchHistory(items: string[]): void {
    const p = this.ensurePref();
    if (!p) {
      return;
    }
    try {
      p.putSync(KEY_SEARCH_HISTORY, JSON.stringify(items.slice(0, 12)));
      p.flushSync();
    } catch (_err) {
    }
  }

  getSkipWelcome(): boolean {
    const p = this.ensurePref();
    if (!p) {
      return false;
    }
    try {
      return p.getSync(KEY_SKIP_WELCOME, false) as boolean;
    } catch (_err) {
      return false;
    }
  }

  setSkipWelcome(skip: boolean): void {
    const p = this.ensurePref();
    if (!p) {
      return;
    }
    try {
      p.putSync(KEY_SKIP_WELCOME, skip);
      p.flushSync();
    } catch (_err) {
    }
  }
}

export const xPrefs = new XPrefsService();
