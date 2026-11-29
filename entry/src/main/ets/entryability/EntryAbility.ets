import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { xOAuth } from '../services/XOAuthService';

const DOMAIN = 0x0001;
const TAG = 'XHarmonyAbility';

export default class EntryAbility extends UIAbility {
  private mainWindow?: window.Window;
  private onAvoidAreaChanged = (_event: window.AvoidAreaOptions): void => {
    this.updateWindowInsets();
  };

  private updateWindowInsets(): void {
    const win = this.mainWindow;
    if (!win) return;
    try {
      const system = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const cutout = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
      const gesture = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const keyboard = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_KEYBOARD);
      const insets: Padding = {
        top: `${Math.max(system.topRect.height, cutout.topRect.height)}px`,
        left: `${Math.max(system.leftRect.width, cutout.leftRect.width)}px`,
        right: `${Math.max(system.rightRect.width, cutout.rightRect.width)}px`,
        bottom: `${keyboard.bottomRect.height ? 0 :
          Math.max(system.bottomRect.height, cutout.bottomRect.height, gesture.bottomRect.height)}px`
      };
      const previous = AppStorage.get<Padding>('xWindowInsets');
      if (!previous || previous.top !== insets.top || previous.bottom !== insets.bottom ||
        previous.left !== insets.left || previous.right !== insets.right) {
        AppStorage.setOrCreate<Padding>('xWindowInsets', insets);
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'Read window avoid area: %{public}s', JSON.stringify(err));
    }
  }

  private captureIncomingWant(want: Want): void {
    const incomingUri = (want && want.uri) ? want.uri.trim() : '';
    if (incomingUri && xOAuth.receiveCallback(incomingUri)) return;
    if (incomingUri.length > 0) {
      hilog.info(DOMAIN, TAG, 'Received app link');
      const route = /^https:\/\/(www\.)?x\.com\/i\/oauth2\/authorize(?:[/?#]|$)/i.test(incomingUri)
        ? 'xharmony-open://authorize' : incomingUri;
      AppStorage.setOrCreate<string>('pendingDeepLinkUri', route);
      AppStorage.setOrCreate<number>('deepLinkSeq', Date.now());
    }
  }

  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onCreate');
    AppStorage.setOrCreate<boolean>('x_is_device_runtime', true);
    AppStorage.setOrCreate<number>('xOAuthRevision', xOAuth.revision);
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'setColorMode warning: %{public}s', JSON.stringify(err));
    }
    const initMode = this.context.config.colorMode ?? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    AppStorage.setOrCreate<number>('systemColorMode', initMode);
    try {
      webview.WebviewController.initializeWebEngine();
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'initializeWebEngine warning: %{public}s', JSON.stringify(err));
    }
    AppStorage.setOrCreate('appContext', this.context);
    this.captureIncomingWant(want);
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onNewWant');
    this.captureIncomingWant(want);
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    if (newConfig.colorMode !== undefined) {
      AppStorage.setOrCreate<number>('systemColorMode', newConfig.colorMode);
    }
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onDestroy');
  }

  async onWindowStageCreate(windowStage: window.WindowStage): Promise<void> {
    try {
      const win = windowStage.getMainWindowSync();
      AppStorage.setOrCreate('mainWindow', win);
      // The drawer material fills the window. Its controls use one set of measured insets.
      await win.setWindowLayoutFullScreen(true);
      this.mainWindow = win;
      win.on('avoidAreaChange', this.onAvoidAreaChanged);
      this.updateWindowInsets();
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'Window setup: %{public}s', JSON.stringify(err));
    }
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'loadContent failed: %{public}s', JSON.stringify(err));
      } else {
        this.updateWindowInsets();
      }
    });
  }

  onWindowStageDestroy(): void {
    this.mainWindow?.off('avoidAreaChange', this.onAvoidAreaChanged);
    this.mainWindow = undefined;
    AppStorage.delete('mainWindow');
    AppStorage.delete('xWindowInsets');
  }

  onForeground(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onForeground');
  }

  onBackground(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onBackground');
  }
}
