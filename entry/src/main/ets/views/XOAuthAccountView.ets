import { common } from '@kit.AbilityKit';
import { XHdsPageScaffold } from '../components/XHdsAdapters';
import { XLuminousButton } from '../components/XLuminousEffects';
import { LIGHT_COLORS, XColors } from '../theme/XTheme';
import { openXSystemBrowser, xOAuth } from '../services/XOAuthService';

@Component
export struct XOAuthAccountView {
  @Prop colors: XColors = LIGHT_COLORS;
  @Prop immersiveEnabled: boolean = true;
  @Prop accountName: string = '';
  @Prop accountBusy: boolean = false;
  @Prop accountError: string = '';
  @StorageProp('xOAuthRevision') @Watch('updateState') private oauthRevision: number = 0;
  @State private clientId: string = '';
  @State private redirectText: string = '';
  @State private phase: string = 'idle';
  @State private message: string = '';
  @State private editing: boolean = false;
  @State private headerOffset: number = 44;
  @State private bottomInset: number = 0;
  private scroller = new Scroller();
  onClose: () => void = () => {};
  onReady: () => void = () => {};
  onLoadAccount: () => void = () => {};
  onSignOut: () => void = () => {};
  onCopyCallback: (address: string) => void = () => {};

  aboutToAppear(): void {
    xOAuth.initialize();
    this.clientId = xOAuth.clientId();
    this.redirectText = xOAuth.redirectUri();
    this.editing = !this.clientId || !this.redirectText;
    this.updateState();
  }

  updateState(): void {
    this.phase = xOAuth.phase;
    this.message = xOAuth.notice;
  }

  private async openAuthorization(): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    try {
      if (this.phase === 'waiting') await xOAuth.reopenBrowser(context);
      else await xOAuth.begin(context, this.clientId, this.redirectText);
      this.editing = false;
    } catch (err) {
      this.message = err instanceof Error ? err.message : '未能打开授权页。';
    }
  }

  @Builder
  private button(label: string, primary: boolean, action: () => void, enabled: boolean = true) {
    XLuminousButton({ label: label, variant: primary ? 'primary' : 'outline', colors: this.colors,
      immersiveEnabled: this.immersiveEnabled, fullWidth: true, btnHeight: 48, onPress: action }).enabled(enabled)
  }

  @Builder
  private registration() {
    Column({ space: 10 }) {
      Text('配置 X 应用').fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.colors.textPrimary)
      Text('在 X 开发者控制台创建 Native App，开启 OAuth 2.0，只读权限。部署并登记你自己的 HTTPS 回调地址，再填写地址和公开 Client ID。')
        .fontSize(14).lineHeight(21).fontColor(this.colors.textSecondary)
      Text('回调地址').fontSize(13).fontColor(this.colors.textSecondary)
      TextInput({ placeholder: '已登记的 HTTPS 回调地址', text: this.redirectText })
        .height(48).fontColor(this.colors.textPrimary).backgroundColor(this.colors.bgInput)
        .accessibilityText('已登记的 HTTPS 回调地址').onChange((value: string) => { this.redirectText = value; })
      Row({ space: 8 }) {
        Button('复制回调地址', { buttonStyle: ButtonStyleMode.TEXTUAL }).height(44).enabled(!!this.redirectText.trim()).onClick(() => this.onCopyCallback(this.redirectText.trim()))
        Button('开发者控制台', { buttonStyle: ButtonStyleMode.TEXTUAL }).height(44).onClick(() => {
          const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
          openXSystemBrowser(context, 'https://console.x.com').catch(() => { this.message = '无法打开开发者控制台。'; });
        })
      }
      TextInput({ placeholder: '公开 OAuth 2.0 Client ID', text: this.clientId })
        .height(48).fontColor(this.colors.textPrimary).backgroundColor(this.colors.bgInput)
        .accessibilityText('公开 OAuth 2.0 Client ID').onChange((value: string) => { this.clientId = value; })
    }
    .width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  private body() {
    Scroll(this.scroller) {
      Column({ space: 14 }) {
        if (this.editing) { this.registration() }
        if (this.accountName && this.phase === 'authorized') {
          Text(this.accountName).fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.colors.textPrimary)
          this.button('查看关注时间线', true, this.onReady)
          this.button('重新授权', false, () => this.openAuthorization())
          this.button('退出 XHarmony 授权账号', false, this.onSignOut)
        } else {
          Text(this.phase === 'waiting' ? '等待浏览器授权' :
            this.phase === 'exchanging' || this.accountBusy ? '正在连接 X 账号' : '授权读取关注时间线')
            .fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.colors.textPrimary)
          Text('授权后，XHarmony 可以读取你的账号资料和按时间排序的关注帖子。系统浏览器负责账号验证。')
            .fontSize(14).lineHeight(21).fontColor(this.colors.textSecondary)
          if (this.accountBusy || this.phase === 'exchanging') {
            LoadingProgress().width(32).height(32).color(this.colors.textPrimary)
          } else if (xOAuth.hasSession() && this.phase === 'authorized') {
            this.button('重新读取账号', true, this.onLoadAccount)
            this.button('重新授权', false, () => this.openAuthorization())
            this.button('退出本机授权', false, this.onSignOut)
          } else if (xOAuth.canRetryExchange()) {
            this.button('重试授权交换', true, () => xOAuth.retryExchange())
          } else {
            this.button(this.phase === 'waiting' ? '重新打开系统浏览器' : '在系统浏览器授权', true,
              () => this.openAuthorization(), this.clientId.trim().length > 0 && this.redirectText.trim().length > 0)
          }
        }
        if (this.accountError || (this.message && !(this.accountName && this.phase === 'authorized'))) {
          Text(this.accountError || this.message).fontSize(14).lineHeight(21).fontColor(this.colors.textSecondary)
            .width('100%')
        }
        if (this.phase === 'waiting' || xOAuth.canRetryExchange()) {
          this.button('取消本次授权', false, () => {
            try { xOAuth.cancelPending(); } catch (_err) { this.message = '无法清除待处理的授权，请解锁设备后重试。'; }
          })
        }
        if (!this.editing && this.phase !== 'waiting' && this.phase !== 'exchanging') {
          Button('查看应用注册信息', { buttonStyle: ButtonStyleMode.TEXTUAL }).height(44)
            .onClick(() => { this.editing = true; })
        }
      }
      .width('100%').constraintSize({ maxWidth: 440 }).alignItems(HorizontalAlign.Start)
      .padding({ left: 20, right: 20, top: this.headerOffset + 16, bottom: this.bottomInset + 16 })
    }
    .width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Auto)
  }

  build() {
    XHdsPageScaffold({
      colors: this.colors, immersiveEnabled: this.immersiveEnabled, mainTitle: 'X 账号授权', scrollers: [this.scroller],
      onHeaderLayout: (height: number, inset: number) => { this.headerOffset = height; this.bottomInset = inset; },
      onBack: this.onClose, content: (): void => { this.body(); }
    })
  }
}
