import { LIGHT_COLORS, XColors } from '../theme/XTheme';
import {
  hasEmbeddedMihomoCore,
  isDirectSupportedProtocol,
  XProxyApplyResult,
  XProxyConfig,
  XProxyNode,
  XProxyProtocol,
  XProxyRoutingMode,
  XProxyTestResult
} from '../services/XProxyService';
import { XHdsListCard, XHdsPageScaffold } from '../components/XHdsAdapters';
import { XLuminousButton } from '../components/XLuminousEffects';
import { XTapGuard } from '../components/XTapGuard';

// The switch only records the choice; the core is mounted by an apply (at launch only with auto-mount on).
// A switched-on proxy that is not mounted says so instead of repeating the "not enabled" text of the core.
export function proxyStatusLabel(enabled: boolean, status: XProxyApplyResult): string {
  if (!enabled) {
    return status.applied ? '代理未开启（直连网络）' : status.statusText;
  }
  if (status.applied) {
    return status.statusText;
  }
  return status.statusText.includes('直连') ? '未挂载 · 当前直连网络' : `未挂载 · ${status.statusText}`;
}

@Component
export struct ProxyOverlay {
  @State private headerOffset: number = 44;
  @State private bottomInset: number = 0;
  @Prop colors: XColors = LIGHT_COLORS;
  @Prop immersiveEnabled: boolean = true;
  @Prop proxyConfig: XProxyConfig;
  @Prop proxyStatus: XProxyApplyResult;

  @State private activeSubTab: 'nodes' | 'import' | 'manual' = 'nodes';
  @State private subUrlInput: string = '';
  @State private yamlInput: string = '';
  @State private manualName: string = '';
  @State private manualProtocol: XProxyProtocol = 'http';
  @State private manualHost: string = '127.0.0.1';
  @State private manualPort: string = '7897';
  @State private manualUser: string = '';
  @State private manualPass: string = '';
  @State private gatewayHostInput: string = '127.0.0.1';
  @State private gatewayPortInput: string = '7897';
  @State private isTesting: boolean = false;
  @State private isAutoSelecting: boolean = false;
  @State private isImporting: boolean = false;
  @State private lastTestMessage: string = '';
  @State private lastTestOk: boolean = false;

  private proxyScroller: Scroller = new Scroller();
  // A horizontal swipe over a node row (which has no swipe action for preset nodes) must not switch nodes.
  private nodeTapGuard: XTapGuard = new XTapGuard();

  onClose: () => void = () => {};
  onToggleEnabled: (enabled: boolean) => void = () => {};
  onToggleAutoConnect: (auto: boolean) => void = () => {};
  onChangeRoutingMode: (mode: XProxyRoutingMode) => void = () => {};
  onSelectNode: (nodeId: string) => void = () => {};
  onDeleteNode: (nodeId: string) => void = () => {};
  onUpdateGateway: (host: string, port: number) => void = () => {};
  onImportSubUrl: (url: string) => Promise<number> = async () => 0;
  onImportYaml: (yaml: string) => number = () => 0;
  onAddManualNode: (
    name: string,
    protocol: XProxyProtocol,
    host: string,
    port: number,
    user: string,
    pass: string
  ) => void = () => {};
  onTestConnectivity: () => Promise<XProxyTestResult> = async () => ({
    reachable: false,
    latencyMs: -1,
    httpCode: 0,
    message: ''
  });
  onAutoSelectFastest: () => Promise<XProxyTestResult> = async () => ({
    reachable: false,
    latencyMs: -1,
    httpCode: 0,
    message: ''
  });

  aboutToAppear(): void {
    this.subUrlInput = this.proxyConfig.subscriptionUrl;
    this.gatewayHostInput = this.proxyConfig.gatewayHost;
    this.gatewayPortInput = `${this.proxyConfig.gatewayPort}`;
  }

  private proxyStatusColor(): string {
    if (!this.proxyConfig.enabled) {
      return this.colors.textSecondary;
    }
    return this.proxyStatus.applied ? this.colors.repost : this.colors.gold;
  }

  private nodeSubtitle(node: XProxyNode): string {
    const modeTag = isDirectSupportedProtocol(node.protocol)
      ? '原生直挂'
      : (hasEmbeddedMihomoCore() ? '内置 Mihomo 直连' : '桌面网关转发');
    const latency = node.latencyMs > 0 ? ` · ${node.latencyMs}ms` : '';
    return `${node.protocol.toUpperCase()} · ${node.host}:${node.port} · ${modeTag}${latency}`;
  }

  @Builder
  private renderSwipeDeleteButton(nodeId: string) {
    Button({ type: ButtonType.Circle }) {
      SymbolGlyph($r('sys.symbol.trash'))
        .fontSize(18)
        .fontColor(['#FFFFFF'])
    }
    .width(40)
    .height(40)
    .backgroundColor(this.colors.danger)
    .margin({ left: 10, right: 6 })
    .onClick(() => {
      this.onDeleteNode(nodeId);
    })
  }

  @Builder
  private renderProxyBody() {
    Scroll(this.proxyScroller) {
          Column({ space: 12 }) {
            // 1. Official Huawei HdsListItemCard / ArkUI native switches for App-Scoped Proxy
            Column({ space: 8 }) {
              XHdsListCard({
                colors: this.colors,
                hasPrefixIcon: true,
                prefixIcon: $r('sys.symbol.wifi'),
                prefixIconColor: this.proxyStatusColor(),
                primaryText: '应用内 Clash 代理',
                secondaryText: proxyStatusLabel(this.proxyConfig.enabled, this.proxyStatus),
                secondaryTextColor: this.proxyStatusColor(),
                suffixKind: 'switch',
                switchChecked: this.proxyConfig.enabled,
                switchSelectedColor: this.colors.repost,
                onSwitchChange: (isOn: boolean) => {
                  this.onToggleEnabled(isOn);
                }
              })

              XHdsListCard({
                colors: this.colors,
                hasPrefixIcon: true,
                prefixIcon: $r('sys.symbol.bolt_fill'),
                prefixIconColor: this.proxyConfig.autoConnectOnLaunch ? this.colors.repost : this.colors.textSecondary,
                primaryText: '打开 X 自动挂载代理',
                secondaryText: '仅作用于本应用及内置网页，不影响系统 VPN 与其他应用',
                suffixKind: 'switch',
                switchChecked: this.proxyConfig.autoConnectOnLaunch,
                switchSelectedColor: this.colors.repost,
                onSwitchChange: (isOn: boolean) => {
                  this.onToggleAutoConnect(isOn);
                }
              })
            }
            .width('100%')

          if (this.proxyStatus.warningText.length > 0) {
            Text(this.proxyStatus.warningText)
              .fontSize(12)
              .lineHeight(18)
              .fontColor(this.colors.gold)
              .width('100%')
              .padding({ left: 6, right: 6 })
          }

          // Routing mode + connectivity test card
          Column({ space: 10 }) {
            Row({ space: 8 }) {
              XLuminousButton({
                label: '本应用与网页',
                variant: this.proxyConfig.routingMode === 'global' ? 'accent' : 'glass',
                colors: this.colors,
                immersiveEnabled: this.immersiveEnabled,
                btnHeight: 38,
                fontSizeVal: 13,
                horizontalPad: 8,
                fullWidth: true,
                onPress: () => {
                  this.onChangeRoutingMode('global');
                }
              })
                .layoutWeight(1)

              XLuminousButton({
                label: 'X 与登录服务',
                variant: this.proxyConfig.routingMode === 'x_only' ? 'accent' : 'glass',
                colors: this.colors,
                immersiveEnabled: this.immersiveEnabled,
                btnHeight: 38,
                fontSizeVal: 13,
                horizontalPad: 8,
                fullWidth: true,
                onPress: () => {
                  this.onChangeRoutingMode('x_only');
                }
              })
                .layoutWeight(1)
            }
            .width('100%')

            Row({ space: 8 }) {
              XLuminousButton({
                label: this.isTesting ? '正在测速…' : '测速当前节点',
                iconRes: $r('sys.symbol.wifi'),
                iconSizeVal: 14,
                variant: 'primary',
                colors: this.colors,
                immersiveEnabled: this.immersiveEnabled,
                btnHeight: 42,
                fontSizeVal: 13,
                horizontalPad: 10,
                fullWidth: true,
                onPress: async () => {
                  if (this.isTesting || this.isAutoSelecting) {
                    return;
                  }
                  this.isTesting = true;
                  const res = await this.onTestConnectivity();
                  this.lastTestOk = res.reachable;
                  this.lastTestMessage = res.message;
                  this.isTesting = false;
                }
              })
                .layoutWeight(1)

              XLuminousButton({
                label: this.isAutoSelecting ? '正在全量优选…' : '一键优选最快节点',
                iconRes: $r('sys.symbol.bolt_fill'),
                iconSizeVal: 14,
                variant: 'outline',
                colors: this.colors,
                immersiveEnabled: this.immersiveEnabled,
                btnHeight: 42,
                fontSizeVal: 13,
                horizontalPad: 10,
                fullWidth: true,
                onPress: async () => {
                  if (this.isAutoSelecting || this.isTesting) {
                    return;
                  }
                  this.isAutoSelecting = true;
                  const res = await this.onAutoSelectFastest();
                  this.lastTestOk = res.reachable;
                  this.lastTestMessage = res.message;
                  this.isAutoSelecting = false;
                }
              })
                .layoutWeight(1)
            }
            .width('100%')

            if (this.lastTestMessage.length > 0) {
              Text(this.lastTestMessage)
                .fontSize(12)
                .fontColor(this.lastTestOk ? this.colors.repost : this.colors.danger)
                .width('100%')
            }
          }
          .width('100%')
          .padding(14)
          .borderRadius(16)
          .backgroundColor(this.colors.bgElevated)

          // 2. Sub-tab switcher using native Capsule Buttons
          Row({ space: 8 }) {
            ForEach(['nodes', 'import', 'manual'] as ('nodes' | 'import' | 'manual')[],
              (tab: 'nodes' | 'import' | 'manual') => {
                Button(
                  tab === 'nodes' ? `节点 (${this.proxyConfig.nodes.length})` : tab === 'import' ? '订阅导入' : '手动添加',
                  {
                    type: ButtonType.Capsule,
                    buttonStyle: this.activeSubTab === tab ? ButtonStyleMode.EMPHASIZED : ButtonStyleMode.NORMAL,
                    controlSize: ControlSize.SMALL
                  }
                )
                  .fontSize(13)
                  .fontWeight(this.activeSubTab === tab ? FontWeight.Bold : FontWeight.Medium)
                  .fontColor(this.activeSubTab === tab ? this.colors.accentOnText : this.colors.textPrimary)
                  .backgroundColor(this.activeSubTab === tab ? this.colors.accent : this.colors.bgElevated)
                  .height(40)
                  .layoutWeight(1)
                  .onClick(() => {
                    this.activeSubTab = tab;
                  })
              }, (tab: string) => `${tab}_${this.activeSubTab}_${this.proxyConfig.nodes.length}_${this.colors.mode}`)
          }
          .width('100%')

          // 3. Tab content
          if (this.activeSubTab === 'nodes') {
            List({ space: 8 }) {
              ForEach(this.proxyConfig.nodes, (node: XProxyNode) => {
                ListItem() {
                  XHdsListCard({
                    colors: this.colors,
                    hasPrefixIcon: true,
                    prefixIcon: isDirectSupportedProtocol(node.protocol) ? $r('sys.symbol.wifi') : $r('sys.symbol.lock_fill'),
                    prefixIconColor: this.proxyConfig.activeNodeId === node.id ? this.colors.repost : this.colors.textSecondary,
                    primaryText: node.name,
                    secondaryText: this.nodeSubtitle(node),
                    suffixKind: 'radio',
                    radioChecked: this.proxyConfig.activeNodeId === node.id,
                    radioGroup: 'clash_proxy_nodes',
                    // The card reports a tap through both callbacks; only the click selects.
                    onCardClick: () => {
                      if (this.nodeTapGuard.swiped()) return;
                      this.onSelectNode(node.id);
                    }
                  })
                }
                .swipeAction(!node.id.startsWith('preset_')
                  ? {
                      end: {
                        builder: (): void => {
                          this.renderSwipeDeleteButton(node.id);
                        }
                      }
                    }
                  : undefined)
              }, (node: XProxyNode) => `${node.id}_${this.proxyConfig.activeNodeId}_${node.latencyMs}_${this.colors.mode}`)
            }
            .width('100%')
            .scrollBar(BarState.Off)
            .enableScrollInteraction(false)
            .onTouch((event: TouchEvent) => this.nodeTapGuard.track(event))
          } else if (this.activeSubTab === 'import') {
            Column({ space: 12 }) {
              Text('导入 Clash 订阅链接')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.colors.textPrimary)

              TextInput({ text: this.subUrlInput, placeholder: '粘贴 Clash 订阅 URL (https://...)' })
                .placeholderColor(this.colors.textSecondary)
                .fontColor(this.colors.textPrimary)
                .backgroundColor(this.colors.bgInput)
                .borderRadius(12)
                .height(44)
                .padding({ left: 12, right: 12 })
                .onChange((v: string) => { this.subUrlInput = v; })

              XLuminousButton({
                label: this.isImporting ? '正在拉取并解析订阅…' : '拉取 Clash 订阅节点',
                variant: 'accent',
                colors: this.colors,
                immersiveEnabled: this.immersiveEnabled,
                btnHeight: 42,
                fontSizeVal: 14,
                fullWidth: true,
                onPress: async () => {
                  if (this.isImporting || this.subUrlInput.trim().length === 0) {
                    return;
                  }
                  this.isImporting = true;
                  const count = await this.onImportSubUrl(this.subUrlInput);
                  this.isImporting = false;
                  if (count > 0) {
                    this.activeSubTab = 'nodes';
                  }
                }
              })

              Divider().strokeWidth(0.5).color(this.colors.border).margin({ top: 4, bottom: 4 })

              Text('或直接粘贴 Clash YAML / 代理链接')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.colors.textPrimary)

              TextArea({
                text: this.yamlInput,
                placeholder: '支持粘贴 Clash YAML（proxies: 区块）或 http:// / socks5:// 节点链接，每行一条'
              })
                .placeholderColor(this.colors.textSecondary)
                .fontColor(this.colors.textPrimary)
                .backgroundColor(this.colors.bgInput)
                .borderRadius(12)
                .height(120)
                .padding(12)
                .onChange((v: string) => { this.yamlInput = v; })

              XLuminousButton({
                label: '解析并导入节点',
                variant: 'primary',
                colors: this.colors,
                immersiveEnabled: this.immersiveEnabled,
                btnHeight: 42,
                fontSizeVal: 14,
                fullWidth: true,
                onPress: () => {
                  const count = this.onImportYaml(this.yamlInput);
                  if (count > 0) {
                    this.yamlInput = '';
                    this.activeSubTab = 'nodes';
                  }
                }
              })
            }
            .width('100%')
            .padding(16)
            .borderRadius(16)
            .backgroundColor(this.colors.bgElevated)
            .alignItems(HorizontalAlign.Start)
          } else {
            Column({ space: 12 }) {
              Text('添加 HTTP / HTTPS / SOCKS5 代理节点')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.colors.textPrimary)
              Text('这类节点由 HarmonyOS 官方 ProxyController 与 setAppHttpProxy 原生直挂，仅对本应用及应用内打开的网页生效，打开 X 自动连接，无需专门开启系统 VPN。')
                .fontSize(12)
                .lineHeight(18)
                .fontColor(this.colors.textSecondary)

              Row({ space: 8 }) {
                ForEach(['http', 'https', 'socks5'] as XProxyProtocol[], (proto: XProxyProtocol) => {
                  Button(proto.toUpperCase(), {
                    type: ButtonType.Capsule,
                    buttonStyle: this.manualProtocol === proto ? ButtonStyleMode.EMPHASIZED : ButtonStyleMode.NORMAL,
                    controlSize: ControlSize.SMALL
                  })
                    .fontSize(13)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.manualProtocol === proto ? this.colors.accentOnText : this.colors.textPrimary)
                    .backgroundColor(this.manualProtocol === proto ? this.colors.accent : this.colors.bgInput)
                    .height(40)
                    .layoutWeight(1)
                    .onClick(() => {
                      this.manualProtocol = proto;
                    })
                }, (p: string) => `${p}_${this.manualProtocol}_${this.colors.mode}`)
              }
              .width('100%')

              TextInput({ text: this.manualName, placeholder: '节点名称（如：香港住宅 HTTP / 软路由 Clash）' })
                .placeholderColor(this.colors.textSecondary)
                .fontColor(this.colors.textPrimary)
                .backgroundColor(this.colors.bgInput)
                .borderRadius(12)
                .height(42)
                .padding({ left: 12, right: 12 })
                .onChange((v: string) => { this.manualName = v; })

              Row({ space: 8 }) {
                TextInput({ text: this.manualHost, placeholder: '服务器 IP 或域名' })
                  .placeholderColor(this.colors.textSecondary)
                  .fontColor(this.colors.textPrimary)
                  .backgroundColor(this.colors.bgInput)
                  .borderRadius(12)
                  .height(42)
                  .padding({ left: 12, right: 12 })
                  .layoutWeight(2)
                  .onChange((v: string) => { this.manualHost = v; })

                TextInput({ text: this.manualPort, placeholder: '端口' })
                  .type(InputType.Number)
                  .placeholderColor(this.colors.textSecondary)
                  .fontColor(this.colors.textPrimary)
                  .backgroundColor(this.colors.bgInput)
                  .borderRadius(12)
                  .height(42)
                  .padding({ left: 12, right: 12 })
                  .layoutWeight(1)
                  .onChange((v: string) => { this.manualPort = v; })
              }
              .width('100%')

              Row({ space: 8 }) {
                TextInput({ text: this.manualUser, placeholder: '用户名(选填)' })
                  .fontSize(13)
                  .placeholderColor(this.colors.textSecondary)
                  .fontColor(this.colors.textPrimary)
                  .backgroundColor(this.colors.bgInput)
                  .borderRadius(12)
                  .height(42)
                  .padding({ left: 12, right: 12 })
                  .layoutWeight(1)
                  .onChange((v: string) => { this.manualUser = v; })

                TextInput({ text: this.manualPass, placeholder: '密码(选填)' })
                  .type(InputType.Password)
                  .showPasswordIcon(false)
                  .fontSize(13)
                  .placeholderColor(this.colors.textSecondary)
                  .fontColor(this.colors.textPrimary)
                  .backgroundColor(this.colors.bgInput)
                  .borderRadius(12)
                  .height(42)
                  .padding({ left: 12, right: 12 })
                  .layoutWeight(1)
                  .onChange((v: string) => { this.manualPass = v; })
              }
              .width('100%')

              XLuminousButton({
                label: '保存并立即启用该节点',
                variant: 'accent',
                colors: this.colors,
                immersiveEnabled: this.immersiveEnabled,
                btnHeight: 44,
                fontSizeVal: 14,
                fullWidth: true,
                onPress: () => {
                  const p = parseInt(this.manualPort, 10) || 7897;
                  if (this.manualHost.trim().length > 0 && p > 0 && p <= 65535) {
                    this.onAddManualNode(
                      this.manualName,
                      this.manualProtocol,
                      this.manualHost,
                      p,
                      this.manualUser,
                      this.manualPass
                    );
                    this.manualName = '';
                    this.activeSubTab = 'nodes';
                  }
                }
              })

              Divider().strokeWidth(0.5).color(this.colors.border).margin({ top: 6, bottom: 4 })

              Text('加密协议 Clash 混合网关（用于转发 SS/VMess/VLESS/Trojan）')
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.colors.textPrimary)

              Row({ space: 8 }) {
                TextInput({ text: this.gatewayHostInput, placeholder: '网关 IP (如 127.0.0.1)' })
                  .placeholderColor(this.colors.textSecondary)
                  .fontColor(this.colors.textPrimary)
                  .backgroundColor(this.colors.bgInput)
                  .borderRadius(12)
                  .height(40)
                  .padding({ left: 12, right: 12 })
                  .layoutWeight(2)
                  .onChange((v: string) => { this.gatewayHostInput = v; })

                TextInput({ text: this.gatewayPortInput, placeholder: '端口' })
                  .type(InputType.Number)
                  .placeholderColor(this.colors.textSecondary)
                  .fontColor(this.colors.textPrimary)
                  .backgroundColor(this.colors.bgInput)
                  .borderRadius(12)
                  .height(40)
                  .padding({ left: 12, right: 12 })
                  .layoutWeight(1)
                  .onChange((v: string) => { this.gatewayPortInput = v; })

                XLuminousButton({
                  label: '保存',
                  variant: 'glass',
                  colors: this.colors,
                  immersiveEnabled: this.immersiveEnabled,
                  btnHeight: 40,
                  fontSizeVal: 13,
                  horizontalPad: 14,
                  onPress: () => {
                    const gp = parseInt(this.gatewayPortInput, 10) || 7897;
                    this.onUpdateGateway(this.gatewayHostInput, gp);
                  }
                })
              }
              .width('100%')
            }
            .width('100%')
            .padding(16)
            .borderRadius(16)
            .backgroundColor(this.colors.bgElevated)
            .alignItems(HorizontalAlign.Start)
          }

          Column().height(40)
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
      scrollers: [this.proxyScroller],

      mainTitle: '应用内 Clash 代理',
      hideBackButton: false,

      onBack: () => {
        this.onClose();
      },
      onHeaderLayout: (height: number, inset: number) => {
        this.headerOffset = height;
        this.bottomInset = inset;
      },
      content: (): void => { this.renderProxyBody(); }
    })
  }
}
