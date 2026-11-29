import {
  formatCountOrZero,
  XSessionState,
  XUser
} from '../models/XModels';
import {
  createLitMaterial,
  getImmersiveMaterialStatusText,
  LIGHT_COLORS,
  XColors,
  XThemeMode
} from '../theme/XTheme';
import { XAvatar } from '../components/XAvatar';
import { XHdsListCard, XHdsPageScaffold } from '../components/XHdsAdapters';
import { uiMaterial } from '@kit.ArkUI';
import {
  XLuminousButton
} from '../components/XLuminousEffects';

@Component
export struct WelcomeGatewayOverlay {
  @Prop colors: XColors = LIGHT_COLORS;
  @Prop proxyEnabled: boolean = false;
  onStartLogin: () => void = () => {};
  onCreateAccount: () => void = () => {};
  onEnterPreview: () => void = () => {};
  onToggleTheme: () => void = () => {};
  onOpenProxy: () => void = () => {};

  build() {
    Column() {
      Row() {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.wifi')).fontSize(18)
            .fontColor([this.proxyEnabled ? this.colors.linkColor : this.colors.textSecondary])
        }
        .width(48).height(48).backgroundColor(Color.Transparent)
        .accessibilityText('网络与代理').onClick(this.onOpenProxy)
        Blank()
        Image($r('app.media.ic_x_logo')).width(26).height(26).fillColor(this.colors.textPrimary)
          .accessibilityText('X')
        Blank()
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph(this.colors.isDark ? $r('sys.symbol.sun_max_fill') : $r('sys.symbol.moon_fill'))
            .fontSize(18).fontColor([this.colors.textSecondary])
        }
        .width(48).height(48).backgroundColor(Color.Transparent)
        .accessibilityText('切换外观').onClick(this.onToggleTheme)
      }
      .width('100%').padding({ left: 8, right: 8 })

      Scroll() {
        Column() {
          Text('XHarmony')
            .fontSize(36).fontWeight(FontWeight.Bold).fontColor(this.colors.textPrimary)
            .width('100%').margin({ bottom: 36 })
          Button('授权 X 账号').width('100%').height(48)
            .fontSize(16).fontWeight(FontWeight.Bold)
            .fontColor(this.colors.buttonPrimaryText).backgroundColor(this.colors.buttonPrimaryBg)
            .onClick(this.onStartLogin)
          Button('在浏览器创建 X 账号').width('100%').height(48).margin({ top: 12 })
            .fontSize(16).fontWeight(FontWeight.Medium).fontColor(this.colors.textPrimary)
            .backgroundColor(Color.Transparent).border({ width: 1, color: this.colors.border, radius: 24 })
            .onClick(this.onCreateAccount)
        }
        .width('100%').constraintSize({ maxWidth: 420 })
        .padding({ left: 28, right: 28, top: 24, bottom: 24 })
      }
      .width('100%').layoutWeight(1).align(Alignment.Center)
      Button('体验演示', { buttonStyle: ButtonStyleMode.TEXTUAL })
        .height(48).fontSize(15).fontColor(this.colors.textSecondary).backgroundColor(Color.Transparent)
        .margin({ bottom: 12 }).onClick(this.onEnterPreview)
    }
    .width('100%').height('100%').backgroundColor(this.colors.bg)
  }
}

@Component
export struct SettingsOverlay {
  @State private headerOffset: number = 44;
  @State private bottomInset: number = 0;
  @Prop colors: XColors = LIGHT_COLORS;
  @Prop themeMode: XThemeMode = 'system';
  @Prop immersiveEnabled: boolean = true;
  @Prop proxyEnabled: boolean = false;
  @Prop proxyMounted: boolean = true;
  @Prop proxyStatusText: string = '';
  @Prop session: XSessionState;
  @Prop currentUser: XUser;
  // Signing out and clearing the history ask once more in place before they run.
  @State private confirmLogout: boolean = false;
  @State private confirmClearHistory: boolean = false;

  private settingsScroller: Scroller = new Scroller();

  onClose: () => void = () => {};
  onChangeTheme: (mode: XThemeMode) => void = () => {};
  onToggleImmersive: (enabled: boolean) => void = () => {};
  onOpenProxy: () => void = () => {};
  onOpenLogin: () => void = () => {};
  onLogout: () => void = () => {};
  onClearSearchHistory: () => void = () => {};
  onOpenWebUrl: (title: string, url: string) => void = () => {};

  @Builder
  private renderThemeCard(mode: XThemeMode, title: string, previewBg: string, previewInk: string, splitHalf: boolean) {
    Column({ space: 6 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (splitHalf) {
          Row() {
            Column().width('50%').height('100%').backgroundColor('#FFFFFF')
            Column().width('50%').height('100%').backgroundColor('#000000')
          }
          .width('100%')
          .height(48)
        } else {
          Column({ space: 4 }) {
            Row()
              .width(28)
              .height(5)
              .borderRadius(2.5)
              .backgroundColor(previewInk)
            Row()
              .width(42)
              .height(4)
              .borderRadius(2)
              .backgroundColor(previewInk)
              .opacity(0.45)
          }
          .width('100%')
          .height(48)
          .backgroundColor(previewBg)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 8 })
        }
      }
      .width('100%')
      .height(48)
      .borderRadius(10)
      .clip(true)
      .border({
        width: this.themeMode === mode ? 2 : 0.8,
        color: this.themeMode === mode ? this.colors.accent : this.colors.border
      })

      Text(title)
        .fontSize(12)
        .fontWeight(this.themeMode === mode ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.themeMode === mode ? this.colors.accent : this.colors.textPrimary)
    }
    .layoutWeight(1)
    .onClick(() => {
      this.onChangeTheme(mode);
    })
  }

  private proxyStatusColor(): string {
    if (!this.proxyEnabled) {
      return this.colors.textSecondary;
    }
    return this.proxyMounted ? this.colors.repost : this.colors.gold;
  }

  @Builder
  private renderInlineConfirm(title: string, detail: string, confirmLabel: string, onConfirm: () => void,
    onCancel: () => void) {
    Column({ space: 10 }) {
      Text(title)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors.textPrimary)
      Text(detail)
        .fontSize(13)
        .fontColor(this.colors.textSecondary)
      Row({ space: 10 }) {
        Button('取消', { type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.NORMAL, controlSize: ControlSize.SMALL })
          .fontSize(14)
          .fontColor(this.colors.textPrimary)
          .backgroundColor(this.colors.bgInput)
          .height(40)
          .layoutWeight(1)
          .onClick(() => onCancel())
        Button(confirmLabel, { type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.NORMAL, controlSize: ControlSize.SMALL })
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.colors.danger)
          .backgroundColor(this.colors.bgInput)
          .height(40)
          .layoutWeight(1)
          .onClick(() => onConfirm())
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private renderSettingsBody() {
    Scroll(this.settingsScroller) {
          Column({ space: 14 }) {
            // Appearance + Official UI Design Kit Immersive Material Card
            Column({ space: 12 }) {
              Text('外观与浅/深色模式')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.colors.textPrimary)

              Row({ space: 8 }) {
                this.renderThemeCard('system', '跟随系统', '#FFFFFF', '#0F1419', true)
                this.renderThemeCard('light', '纯白浅色', '#FFFFFF', '#0F1419', false)
                this.renderThemeCard('dim', '暗夜深蓝', '#15202B', '#F7F9F9', false)
                this.renderThemeCard('dark', '熄灯纯黑', '#000000', '#E7E9EA', false)
              }
              .width('100%')
            }
            .width('100%')
            .padding(16)
            .borderRadius(16)
            .backgroundColor(this.colors.bgElevated)
            .alignItems(HorizontalAlign.Start)

            // Official HdsListItemCard / ArkUI native switches & nav cards
            Column({ space: 8 }) {
              XHdsListCard({
                colors: this.colors,
                hasPrefixIcon: true,
                prefixIcon: $r('sys.symbol.wand_and_stars_fill'),
                primaryText: 'HarmonyOS 沉浸光感材质',
                secondaryText: getImmersiveMaterialStatusText(),
                suffixKind: 'switch',
                switchChecked: this.immersiveEnabled,
                switchSelectedColor: this.colors.repost,
                onSwitchChange: (isOn: boolean) => {
                  this.onToggleImmersive(isOn);
                }
              })

              XHdsListCard({
                colors: this.colors,
                hasPrefixIcon: true,
                prefixIcon: $r('sys.symbol.wifi'),
                prefixIconColor: this.proxyStatusColor(),
                primaryText: '应用内 Clash 代理',
                secondaryText: this.proxyStatusText.length > 0 ? this.proxyStatusText : '仅作用于本应用',
                secondaryTextColor: this.proxyStatusColor(),
                suffixKind: 'arrow',
                // Same layout as the switch card above it (the HDS card brings its own side margins).
                preferArkUI: true,
                onCardClick: () => {
                  this.onOpenProxy();
                }
              })
            }
            .width('100%')

          // X account
          Column({ space: 12 }) {
            Text('X 账号')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.colors.textPrimary)

            Row({ space: 12 }) {
              XAvatar({
                avatarUrl: this.currentUser.avatarUrl,
                displayName: this.currentUser.name,
                screenName: this.currentUser.screenName,
                avatarSize: 44
              })
              Column({ space: 2 }) {
                Text(this.session.isLoggedIn ? this.currentUser.name : '访客')
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.colors.textPrimary)
                Text(this.session.isLoggedIn
                  ? (this.currentUser.screenName ? `@${this.currentUser.screenName} · 已授权` : '已登录 · 正在同步资料')
                  : '未登录 · 体验预览模式')
                  .fontSize(13)
                  .fontColor(this.session.isLoggedIn ? this.colors.repost : this.colors.textSecondary)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')

            Column({ space: 6 }) {
              Text(this.session.isLoggedIn ? this.session.accountStatusText :
                '授权后可读取关注时间线。')
                .fontSize(13)
                .fontColor(this.colors.textSecondary)
              if (this.session.lastError.length > 0) {
                Text(`• 最近错误：${this.session.lastError}`)
                  .fontSize(12)
                  .fontColor(this.colors.danger)
              }
            }
            .width('100%')
            .padding(12)
            .borderRadius(12)
            .backgroundColor(this.colors.bg)
            .alignItems(HorizontalAlign.Start)

            Row({ space: 10 }) {
              XLuminousButton({
                label: this.session.isLoggedIn ? '管理 X 授权' : '授权 X 账号',
                variant: 'accent',
                colors: this.colors,
                immersiveEnabled: this.immersiveEnabled,
                btnHeight: 42,
                fontSizeVal: 14,
                fullWidth: true,
                onPress: () => {
                  this.onOpenLogin();
                }
              })
                .layoutWeight(1)

            }
            .width('100%')

            if (this.session.isLoggedIn && this.confirmLogout) {
              this.renderInlineConfirm('退出 X 账号？', '本机的登录状态和缓存的资料会被清除，之后需要重新登录。', '退出',
                () => {
                  this.confirmLogout = false;
                  this.onLogout();
                },
                () => {
                  this.confirmLogout = false;
                })
            } else if (this.session.isLoggedIn) {
              Button('退出 X 账号', {
                type: ButtonType.Capsule,
                buttonStyle: ButtonStyleMode.TEXTUAL,
                controlSize: ControlSize.SMALL
              })
                .fontSize(14)
                .fontColor(this.colors.danger)
                .width('100%')
                .onClick(() => {
                  this.confirmLogout = true;
                })
            }
          }
          .width('100%')
          .padding(16)
          .borderRadius(16)
          .backgroundColor(this.colors.bgElevated)
          .alignItems(HorizontalAlign.Start)

          // X Extended Services using official HdsListItemCard / ArkUI native cards
          Column({ space: 8 }) {
            Text('X 扩展服务与数据')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.colors.textPrimary)
              .padding({ left: 4, bottom: 2 })

            XHdsListCard({
              colors: this.colors,
              hasPrefixIcon: true,
              prefixIcon: $r('sys.symbol.wand_and_stars_fill'),
              primaryText: '打开 Grok AI 助手',
              secondaryText: 'x.com/i/grok',
              suffixKind: 'arrow',
              onCardClick: () => {
                this.onOpenWebUrl('Grok AI', 'https://x.com/i/grok');
              }
            })

            XHdsListCard({
              colors: this.colors,
              hasPrefixIcon: true,
              prefixIcon: $r('sys.symbol.lock_fill'),
              primaryText: 'X 账号安全与隐私设置',
              secondaryText: 'x.com/settings/account',
              suffixKind: 'arrow',
              onCardClick: () => {
                this.onOpenWebUrl('账号设置', 'https://x.com/settings/account');
              }
            })

            XHdsListCard({
              colors: this.colors,
              hasPrefixIcon: true,
              prefixIcon: $r('sys.symbol.trash'),
              primaryText: '清空本地搜索历史',
              secondaryText: '立即清除',
              suffixKind: 'arrow',
              onCardClick: () => {
                this.confirmClearHistory = true;
              }
            })
            if (this.confirmClearHistory) {
              Column() {
                this.renderInlineConfirm('清空本地搜索历史？', '探索页的最近搜索会全部删除，无法恢复。', '清空',
                  () => {
                    this.confirmClearHistory = false;
                    this.onClearSearchHistory();
                  },
                  () => {
                    this.confirmClearHistory = false;
                  })
              }
              .width('100%')
              .padding(14)
              .borderRadius(16)
              .backgroundColor(this.colors.bgElevated)
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          Text('XHarmony v1.0.0 · HarmonyOS UI Design Kit 原生驱动')
            .fontSize(12)
            .fontColor(this.colors.textTertiary)
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding({ top: 6, bottom: 24 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: this.headerOffset + 10, bottom: this.bottomInset })
      }
      .width(LayoutPolicy.matchParent)
      .height(LayoutPolicy.matchParent)
      .align(Alignment.TopStart)
      .fadingEdge(this.immersiveEnabled)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .nestedScroll({ scrollForward: NestedScrollMode.SELF_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })
  }

  build() {
    XHdsPageScaffold({
      colors: this.colors,
      immersiveEnabled: this.immersiveEnabled,
      scrollers: [this.settingsScroller],

      mainTitle: '设置与隐私',
      hideBackButton: false,

      onBack: () => {
        this.onClose();
      },
      onHeaderLayout: (height: number, inset: number) => {
        this.headerOffset = height;
        this.bottomInset = inset;
      },
      content: (): void => { this.renderSettingsBody(); }
    })
  }
}

/**
 * SideBar Drawer content powered by official Huawei UI Design Kit HdsListItemCard inside native SideBarContainer.
 */
@Component
export struct SideDrawerPanel {
  @Prop @Watch('onMaterialInputsChanged') immersiveEnabled: boolean = true;
  @State private itemMaterial: uiMaterial.Material | undefined = undefined;
  // Set once a horizontal drag starts in this touch sequence: the drag closes the drawer (Index), so the row
  // under the finger must not also receive the click.
  private swipeInProgress: boolean = false;
  @Prop colors: XColors = LIGHT_COLORS;
  @Prop proxyEnabled: boolean = false;
  @Prop proxyMounted: boolean = true;
  @Prop currentUser: XUser;
  @Prop session: XSessionState;
  @Prop themeMode: XThemeMode = 'system';

  onClose: () => void = () => {};
  onOpenProfile: () => void = () => {};
  onOpenBookmarks: () => void = () => {};
  onOpenGrok: () => void = () => {};
  onOpenProxy: () => void = () => {};
  onOpenSettings: () => void = () => {};
  onOpenLogin: () => void = () => {};
  onOpenAccount: () => void = () => {};
  onCycleTheme: () => void = () => {};

  aboutToAppear(): void {
    this.onMaterialInputsChanged();
  }

  onMaterialInputsChanged(): void {
    this.itemMaterial = createLitMaterial(this.immersiveEnabled);
  }

  @Builder
  private menuItem(icon: Resource, label: string, action: () => void, detail: string = '') {
    // Each entry is a lit glass row: the immersive light follows the finger when pressed.
    // The material supplies the press feedback; without it (no hardware support or effects off) keep the
    // default pressed state.
    Button({ type: ButtonType.Normal, stateEffect: !(this.itemMaterial instanceof uiMaterial.ImmersiveMaterial) }) {
      Row({ space: 14 }) {
        SymbolGlyph(icon).fontSize(21).fontColor([this.colors.textPrimary])
        Text(label).layoutWeight(1).fontSize(16).fontColor(this.colors.textPrimary)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (detail) {
          Text(detail).fontSize(12).fontColor(this.colors.textSecondary)
        }
      }
      .width('100%').constraintSize({ minHeight: 48 }).alignItems(VerticalAlign.Center)
      .borderRadius(14).padding({ left: 12, right: 12, top: 6, bottom: 6 })
      // A plain pressed tint that does not depend on the material's light (the Button's own colour is cleared
      // by the material).
      .stateStyles({
        normal: { .backgroundColor(Color.Transparent) },
        pressed: { .backgroundColor(this.colors.isDark ? '#24FFFFFF' : '#170F1419') }
      })
    }
    .width('100%').constraintSize({ minHeight: 48 })
    .borderRadius(14)
    .margin({ top: 2, bottom: 2 })
    .backgroundColor(Color.Transparent)
    .systemMaterial(this.itemMaterial)
    .accessibilityText(detail ? `${label}，${detail}` : label)
    .onClick(() => {
      if (this.swipeInProgress) return;
      this.onClose();
      action();
    })
  }

  build() {
    Column() {
      Scroll() {
        Column() {
          Row({ space: 12 }) {
            if (this.session.isLoggedIn) {
              XAvatar({
                avatarUrl: this.currentUser.avatarUrl,
                displayName: this.currentUser.name,
                screenName: this.currentUser.screenName,
                avatarSize: 44
              })
            } else {
              SymbolGlyph($r('sys.symbol.person_crop_circle_fill_1'))
                .fontSize(42).fontColor([this.colors.textSecondary])
            }
            Column({ space: 2 }) {
              Text(this.session.isLoggedIn ? this.currentUser.name : '访客')
                .fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.colors.textPrimary)
                .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(this.session.isLoggedIn ? (this.currentUser.screenName ? `@${this.currentUser.screenName}` : '已登录') : '预览模式')
                .fontSize(14).fontColor(this.colors.textSecondary)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .layoutWeight(1).alignItems(HorizontalAlign.Start)
          }
          .width('100%').padding({ top: 12, bottom: 12, left: 12, right: 12 })
          .accessibilityText(this.session.isLoggedIn ? '查看个人资料' : '账号入口')
          .onClick(() => {
            if (this.swipeInProgress) return;
            this.onClose();
            if (this.session.isLoggedIn) this.onOpenProfile();
            else this.onOpenAccount();
          })
          if (this.session.isLoggedIn) {
            Text(`${formatCountOrZero(this.currentUser.followingCount)} 正在关注    ${formatCountOrZero(this.currentUser.followersCount)} 关注者`)
              .fontSize(14).fontColor(this.colors.textSecondary).width('100%')
              .padding({ left: 12, right: 12, bottom: 12 })
          }
          Divider().strokeWidth(0.5).color(this.colors.border).margin({ top: 4, bottom: 8 })
          this.menuItem($r('sys.symbol.person_crop_circle_fill_1'), '个人资料', this.onOpenProfile)
          this.menuItem($r('sys.symbol.bookmark'), '书签', this.onOpenBookmarks)
          this.menuItem($r('sys.symbol.wand_and_stars_fill'), 'Grok', this.onOpenGrok)
          Divider().strokeWidth(0.5).color(this.colors.border).margin({ top: 8, bottom: 8 })
          this.menuItem($r('sys.symbol.gearshape'), '设置与隐私', this.onOpenSettings)
          this.menuItem($r('sys.symbol.wifi'), '网络与代理', this.onOpenProxy, this.proxyEnabled ? (this.proxyMounted ? '已开启' : '未挂载') : '')
          this.menuItem($r('sys.symbol.person_crop_circle_fill_1'), this.session.isLoggedIn ? '管理 X 授权' : '授权 X 账号',
            this.onOpenLogin)
        }
        .width('100%').padding({ left: 12, right: 12, top: 48, bottom: 12 })
      }
      .width('100%').layoutWeight(1).align(Alignment.TopStart).scrollBar(BarState.Auto)
      Row() {
        Button({ type: ButtonType.Capsule }) {
          Row({ space: 8 }) {
            SymbolGlyph(this.colors.isDark ? $r('sys.symbol.moon_fill') : $r('sys.symbol.sun_max_fill'))
              .fontSize(18).fontColor([this.colors.textPrimary])
            Text(this.themeMode === 'system' ? '跟随系统' :
              this.themeMode === 'light' ? '浅色' : this.themeMode === 'dim' ? '深蓝' : '深色')
              .fontSize(14).fontColor(this.colors.textPrimary)
          }
        }
        .height(48).padding({ left: 12, right: 12 }).backgroundColor(Color.Transparent)
        .accessibilityText('切换外观').onClick(() => {
          if (!this.swipeInProgress) this.onCycleTheme();
        })
        Blank()
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(18).fontColor([this.colors.textSecondary])
        }
        .width(48).height(48).backgroundColor(Color.Transparent)
        .accessibilityText('收起侧栏').onClick(this.onClose)
      }
      .width('100%').padding({ left: 12, right: 8, bottom: 4 })
    }
    .width('100%').height('100%')
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) this.swipeInProgress = false;
    })
    .parallelGesture(PanGesture({ direction: PanDirection.Horizontal, distance: 8 })
      .onActionStart(() => {
        this.swipeInProgress = true;
      }))
  }
}
