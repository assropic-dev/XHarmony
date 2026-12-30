import { webview } from '@kit.ArkWeb';
import { connection, http } from '@kit.NetworkKit';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import xproxyCoreNapi from 'libxproxycore.so';

export type XProxyProtocol = 'http' | 'https' | 'socks5' | 'ss' | 'vmess' | 'vless' | 'trojan' | 'hysteria2' | 'other';
export type XProxyRoutingMode = 'x_only' | 'global';

export interface XProxyNode {
  id: string;
  name: string;
  protocol: XProxyProtocol;
  host: string;
  port: number;
  username: string;
  password: string;
  latencyMs: number;
  group: string;
  rawProxyJson?: string;
}

export interface XProxyConfig {
  enabled: boolean;
  autoConnectOnLaunch: boolean;
  routingMode: XProxyRoutingMode;
  subscriptionUrl: string;
  activeNodeId: string;
  gatewayHost: string;
  gatewayPort: number;
  nodes: XProxyNode[];
}

export interface XProxyApplyResult {
  applied: boolean;
  directNative: boolean;
  effectiveEndpoint: string;
  statusText: string;
  warningText: string;
}

export interface XProxyTestResult {
  reachable: boolean;
  latencyMs: number;
  httpCode: number;
  message: string;
}

export interface XProxyCredentials {
  username: string;
  password: string;
}

interface XNativeProxyCore {
  parseSubscription: (rawText: string) => string;
  startProxy: (homeDir: string, mixedPort: number, proxyJson: string) => Promise<string>;
  stopProxy: () => Promise<string>;
  urlTest: (url: string, timeoutMs: number) => Promise<string>;
  testSingleProxy: (proxyJson: string, url: string, timeoutMs: number) => Promise<string>;
  isRunning: () => number;
}

interface NativeParsedNodeDTO {
  name: string;
  protocol: string;
  host: string;
  port: number;
  rawProxyJson: string;
}

interface NativeParseRespDTO {
  ok: boolean;
  nodes?: NativeParsedNodeDTO[];
  error?: string;
}

interface NativeStartRespDTO {
  ok: boolean;
  port?: number;
  endpoint?: string;
  error?: string;
}

interface NativeUrlTestRespDTO {
  ok: boolean;
  latencyMs?: number;
  error?: string;
}

const PREF_STORE = 'xharmony_proxy_prefs';
const KEY_PROXY_CONFIG = 'clash_proxy_config_v1';
const LOCAL_MIHOMO_PORT = 17890;

const X_ONLY_PROXY_DOMAINS: string[] = [
  '*.x.com',
  'x.com',
  '*.twitter.com',
  'twitter.com',
  '*.twimg.com',
  '*.t.co',
  't.co',
  'images.unsplash.com',
  // X delegates sign-in to these identity providers and their sign-in assets.
  'accounts.google.com',
  'accounts.gstatic.com',
  'ssl.gstatic.com',
  'www.gstatic.com',
  'appleid.apple.com',
  'account.apple.com',
  'idmsa.apple.com',
  'appleid.cdn-apple.com'
];

const GLOBAL_BYPASS_RULES: string[] = [
  'localhost',
  '127.0.0.1',
  '192.168.*',
  '10.*',
  '*.local'
];

export function isDirectSupportedProtocol(protocol: XProxyProtocol): boolean {
  return protocol === 'http' || protocol === 'https' || protocol === 'socks5';
}

let cachedNativeCore: XNativeProxyCore | null | undefined = undefined;

export function getEmbeddedMihomoCore(): XNativeProxyCore | undefined {
  if (cachedNativeCore !== undefined) {
    return cachedNativeCore === null ? undefined : cachedNativeCore;
  }
  try {
    if (xproxyCoreNapi && typeof xproxyCoreNapi.startProxy === 'function') {
      cachedNativeCore = xproxyCoreNapi as XNativeProxyCore;
      return cachedNativeCore;
    }
    const maybeWrapped = xproxyCoreNapi as Object as Record<string, Object>;
    if (maybeWrapped && maybeWrapped['default']) {
      const inner = maybeWrapped['default'] as XNativeProxyCore;
      if (inner && typeof inner.startProxy === 'function') {
        cachedNativeCore = inner;
        return cachedNativeCore;
      }
    }
  } catch (_err) {
  }
  cachedNativeCore = null;
  return undefined;
}

export function hasEmbeddedMihomoCore(): boolean {
  return getEmbeddedMihomoCore() !== undefined;
}

export function createDefaultProxyConfig(): XProxyConfig {
  const defaultNodes: XProxyNode[] = [
    {
      id: 'preset_clash_7897',
      name: '本地 HTTP 代理端口 (7897)',
      protocol: 'http',
      host: '127.0.0.1',
      port: 7897,
      username: '',
      password: '',
      latencyMs: -1,
      group: '本地端口'
    },
    {
      id: 'preset_socks_7891',
      name: '本地 SOCKS5 代理端口 (7891)',
      protocol: 'socks5',
      host: '127.0.0.1',
      port: 7891,
      username: '',
      password: '',
      latencyMs: -1,
      group: '本地端口'
    }
  ];

  return {
    enabled: false,
    autoConnectOnLaunch: true,
    routingMode: 'global',
    subscriptionUrl: '',
    activeNodeId: 'preset_clash_7897',
    gatewayHost: '127.0.0.1',
    gatewayPort: 7897,
    nodes: defaultNodes
  };
}

export class XProxyService {
  private pref: preferences.Preferences | undefined = undefined;
  private config: XProxyConfig = createDefaultProxyConfig();
  private hydratingPromise: Promise<boolean> | undefined = undefined;
  // The apply in progress and the config it was started for; a second call for the same config joins it.
  private applyingPromise: Promise<XProxyApplyResult> | undefined = undefined;
  private applyingKey: string = '';
  private lastApplyResult: XProxyApplyResult = {
    applied: false,
    directNative: false,
    effectiveEndpoint: '',
    statusText: '代理未开启（直连网络）',
    warningText: ''
  };

  private ensurePref(): preferences.Preferences | undefined {
    if (this.pref) {
      return this.pref;
    }
    const ctx = AppStorage.get<common.UIAbilityContext>('appContext');
    if (!ctx) {
      return undefined;
    }
    try {
      this.pref = preferences.getPreferencesSync(ctx, { name: PREF_STORE });
      return this.pref;
    } catch (_err) {
      return undefined;
    }
  }

  private resolveMihomoHomeDir(): string {
    const ctx = AppStorage.get<common.UIAbilityContext>('appContext');
    if (ctx && ctx.filesDir) {
      return `${ctx.filesDir}/mihomo`;
    }
    return '/data/storage/el2/base/haps/entry/files/mihomo';
  }

  loadConfig(): XProxyConfig {
    const p = this.ensurePref();
    if (!p) {
      return this.config;
    }
    try {
      const raw = p.getSync(KEY_PROXY_CONFIG, '') as string;
      if (raw && raw.length > 2) {
        const parsed = JSON.parse(raw) as XProxyConfig;
        if (parsed && Array.isArray(parsed.nodes) && parsed.nodes.length > 0) {
          this.config = parsed;
        }
      }
    } catch (_err) {
    }
    return this.config;
  }

  saveConfig(next: XProxyConfig): void {
    this.config = next;
    const p = this.ensurePref();
    if (!p) {
      return;
    }
    try {
      p.putSync(KEY_PROXY_CONFIG, JSON.stringify(next));
      p.flush().catch((): void => {});
    } catch (_err) {
    }
  }

  getConfig(): XProxyConfig {
    return {
      enabled: this.config.enabled,
      autoConnectOnLaunch: this.config.autoConnectOnLaunch,
      routingMode: this.config.routingMode,
      subscriptionUrl: this.config.subscriptionUrl,
      activeNodeId: this.config.activeNodeId,
      gatewayHost: this.config.gatewayHost,
      gatewayPort: this.config.gatewayPort,
      nodes: [...this.config.nodes]
    };
  }

  getStatus(): XProxyApplyResult {
    return {
      applied: this.lastApplyResult.applied,
      directNative: this.lastApplyResult.directNative,
      effectiveEndpoint: this.lastApplyResult.effectiveEndpoint,
      statusText: this.lastApplyResult.statusText,
      warningText: this.lastApplyResult.warningText
    };
  }

  getActiveAuthCredentials(challengeHost: string): XProxyCredentials | undefined {
    if (!this.config.enabled) {
      return undefined;
    }
    if (hasEmbeddedMihomoCore()) {
      // Upstream credentials are handled transparently by embedded Mihomo on 127.0.0.1:17890
      return undefined;
    }
    const active = this.getActiveNode();
    if (active && (challengeHost.toLowerCase() === active.host.toLowerCase() ||
      challengeHost.toLowerCase() === `${active.host.toLowerCase()}:${active.port}`) &&
      isDirectSupportedProtocol(active.protocol) && active.username.length > 0 && active.password.length > 0) {
      return {
        username: active.username,
        password: active.password
      };
    }
    return undefined;
  }

  /**
   * HTTP proxy for native (non-WebView) requests that use the app proxy.
   * Ensures the embedded Mihomo core is running and returns its local mixed port.
   */
  async getNativeHttpProxyAsync(): Promise<http.HttpProxy | undefined> {
    if (!this.config.enabled) {
      return undefined;
    }
    const mihomo = getEmbeddedMihomoCore();
    if (mihomo) {
      if (mihomo.isRunning() <= 0 || !this.lastApplyResult.applied) {
        const res = await this.applyCurrentConfigAsync();
        if (!res.applied) {
          return undefined;
        }
      }
      return { host: '127.0.0.1', port: LOCAL_MIHOMO_PORT, exclusionList: [] };
    }
    const active = this.getActiveNode();
    if (active && active.protocol !== 'socks5' && active.host.length > 0 && active.port > 0) {
      return { host: active.host.trim(), port: active.port, exclusionList: [] };
    }
    return undefined;
  }

  getActiveNode(): XProxyNode | undefined {
    for (let i = 0; i < this.config.nodes.length; i++) {
      if (this.config.nodes[i].id === this.config.activeNodeId) {
        return this.config.nodes[i];
      }
    }
    return this.config.nodes.length > 0 ? this.config.nodes[0] : undefined;
  }

  private buildManualNodeMihomoJson(node: XProxyNode): string {
    if (node.rawProxyJson && node.rawProxyJson.length > 2) {
      return node.rawProxyJson;
    }
    const mapObj: Record<string, Object> = {
      'name': node.name || `${node.protocol.toUpperCase()}-${node.host}`,
      'type': node.protocol === 'https' ? 'http' : node.protocol,
      'server': node.host.trim(),
      'port': node.port,
      'udp': true
    };
    if (node.protocol === 'https') {
      mapObj['tls'] = true;
    }
    if (node.username.length > 0) {
      mapObj['username'] = node.username;
    }
    if (node.password.length > 0) {
      mapObj['password'] = node.password;
    }
    return JSON.stringify(mapObj);
  }

  /**
   * Automatically upgrades previously imported subscription nodes that lacked full rawProxyJson
   * (such as VLESS Reality / Hysteria2 / Trojan parameters) by silently re-fetching subscriptionUrl once.
   */
  async hydrateSubscriptionIfNeeded(): Promise<boolean> {
    const active = this.getActiveNode();
    if (!active) {
      return false;
    }
    if (active.rawProxyJson && active.rawProxyJson.length > 2) {
      return true;
    }
    if (isDirectSupportedProtocol(active.protocol)) {
      return true;
    }
    if (!this.config.subscriptionUrl || !this.config.subscriptionUrl.startsWith('http')) {
      return false;
    }
    if (this.hydratingPromise) {
      return this.hydratingPromise;
    }
    this.hydratingPromise = (async (): Promise<boolean> => {
      try {
        const prevName = active.name;
        const imported = await this.importSubscriptionUrl(this.config.subscriptionUrl, prevName);
        return imported.length > 0;
      } catch (_err) {
        return false;
      } finally {
        this.hydratingPromise = undefined;
      }
    })();
    return this.hydratingPromise;
  }

  private mountHarmonyAppProxyRules(proxyRuleUrl: string, localHost: string, localPort: number): boolean {
    let webApplied = false;
    let netApplied = false;

    try {
      const proxyCfg = new webview.ProxyConfig();
      proxyCfg.insertProxyRule(proxyRuleUrl);
      if (this.config.routingMode === 'x_only') {
        proxyCfg.enableReverseBypass(true);
        for (let i = 0; i < X_ONLY_PROXY_DOMAINS.length; i++) {
          proxyCfg.insertBypassRule(X_ONLY_PROXY_DOMAINS[i]);
        }
      } else {
        for (let j = 0; j < GLOBAL_BYPASS_RULES.length; j++) {
          proxyCfg.insertBypassRule(GLOBAL_BYPASS_RULES[j]);
        }
      }
      webview.ProxyController.applyProxyOverride(proxyCfg, () => {
      });
      webApplied = true;
    } catch (_err) {
      webApplied = false;
    }

    try {
      const appHttpProxy: connection.HttpProxy = {
        host: localHost,
        port: localPort,
        exclusionList: GLOBAL_BYPASS_RULES
      };
      connection.setAppHttpProxy(appHttpProxy);
      netApplied = true;
    } catch (_err) {
      netApplied = false;
    }

    return webApplied || netApplied;
  }

  private applyKeyOf(): string {
    const active = this.getActiveNode();
    return JSON.stringify([
      this.config.enabled, this.config.routingMode, this.config.activeNodeId,
      this.config.gatewayHost, this.config.gatewayPort,
      active ? `${active.protocol}|${active.host}|${active.port}|${active.rawProxyJson ?? ''}` : ''
    ]);
  }

  isApplyPending(): boolean {
    return this.applyingPromise !== undefined;
  }

  // Applies are serialized so two callers never run startProxy at the same time; a call for the config
  // already being applied shares that run, a call for a changed config runs after it.
  applyCurrentConfigAsync(): Promise<XProxyApplyResult> {
    const key = this.applyKeyOf();
    if (this.applyingPromise && this.applyingKey === key) {
      return this.applyingPromise;
    }
    const run = (): Promise<XProxyApplyResult> => this.applyConfigOnceAsync();
    const next: Promise<XProxyApplyResult> = this.applyingPromise ? this.applyingPromise.then(run, run) : run();
    this.applyingPromise = next;
    this.applyingKey = key;
    const settle = (): void => {
      if (this.applyingPromise === next) {
        this.applyingPromise = undefined;
        this.applyingKey = '';
      }
    };
    next.then(settle, settle);
    return next;
  }

  private async applyConfigOnceAsync(): Promise<XProxyApplyResult> {
    if (!this.config.enabled) {
      return await this.clearAppProxyAsync();
    }

    // A 127.0.0.1 preset stays selected when real nodes exist: importing a subscription already selects
    // its first node, and a later explicit choice of the preset is the user's.
    let active = this.getActiveNode();

    if (!active) {
      this.lastApplyResult = {
        applied: false,
        directNative: false,
        effectiveEndpoint: '',
        statusText: '未选择代理节点',
        warningText: '请先导入 Clash 订阅或手动添加代理节点'
      };
      return this.lastApplyResult;
    }

    if (!active.host || active.port <= 0 || active.port > 65535) {
      this.lastApplyResult = {
        applied: false,
        directNative: false,
        effectiveEndpoint: '',
        statusText: '代理地址或端口无效',
        warningText: '请检查主机名与端口范围（1-65535）'
      };
      return this.lastApplyResult;
    }

    const mihomo = getEmbeddedMihomoCore();
    const modeTag = this.config.routingMode === 'x_only' ? 'X 与登录服务' : '本应用与内置网页';

    if (mihomo) {
      // Ensure encrypted nodes imported in earlier versions get their full Clash YAML parameters hydrated
      if (!isDirectSupportedProtocol(active.protocol) && (!active.rawProxyJson || active.rawProxyJson.length < 3)) {
        this.lastApplyResult = {
          applied: false,
          directNative: true,
          effectiveEndpoint: '',
          statusText: '正在同步订阅完整协议参数…',
          warningText: ''
        };
        await this.hydrateSubscriptionIfNeeded();
        active = this.getActiveNode() ?? active;
      }

      if (!isDirectSupportedProtocol(active.protocol) && (!active.rawProxyJson || active.rawProxyJson.length < 3)) {
        this.lastApplyResult = {
          applied: false,
          directNative: false,
          effectiveEndpoint: '',
          statusText: `节点 ${active.name} 缺少加密握手参数`,
          warningText: '请点击下方「订阅导入」重新拉取一次订阅以补全 VLESS/Hysteria2 密钥参数'
        };
        return this.lastApplyResult;
      }

      if (active.host.trim() === '127.0.0.1' && active.port === LOCAL_MIHOMO_PORT) {
        this.lastApplyResult = {
          applied: false,
          directNative: false,
          effectiveEndpoint: '',
          statusText: '代理端口不能指向内置内核自身端口 17890',
          warningText: '请选择真实订阅节点或其他端口'
        };
        return this.lastApplyResult;
      }

      const proxyJson = this.buildManualNodeMihomoJson(active);
      try {
        const startRaw = await mihomo.startProxy(this.resolveMihomoHomeDir(), LOCAL_MIHOMO_PORT, proxyJson);
        const startRes = JSON.parse(startRaw) as NativeStartRespDTO;
        if (!startRes.ok) {
          this.lastApplyResult = {
            applied: false,
            directNative: false,
            effectiveEndpoint: '',
            statusText: `内置 Mihomo 启动失败`,
            warningText: startRes.error || '请检查节点配置是否有效'
          };
          return this.lastApplyResult;
        }

        const localEndpoint = `http://127.0.0.1:${LOCAL_MIHOMO_PORT}`;
        this.mountHarmonyAppProxyRules(localEndpoint, '127.0.0.1', LOCAL_MIHOMO_PORT);
        this.lastApplyResult = {
          applied: true,
          directNative: true,
          effectiveEndpoint: localEndpoint,
          statusText: `内置 Mihomo 运行中 · ${active.name} (${modeTag})`,
          warningText: ''
        };
        return this.lastApplyResult;
      } catch (err) {
        this.lastApplyResult = {
          applied: false,
          directNative: false,
          effectiveEndpoint: '',
          statusText: '内置 Mihomo 引擎异常',
          warningText: (err as Error).message || '启动本地代理监听失败'
        };
        return this.lastApplyResult;
      }
    }

    // Fallback for desktop Previewer (where arm64-v8a libxproxycore.so is not loaded)
    let scheme = 'http';
    let host = active.host.trim();
    let port = active.port;
    let directNative = true;
    let warning = '';

    if (active.protocol === 'https') {
      scheme = 'https';
    } else if (active.protocol === 'socks5') {
      scheme = 'socks';
    } else if (active.protocol === 'http') {
      scheme = 'http';
    } else {
      directNative = false;
      scheme = 'http';
      host = this.config.gatewayHost.trim() || '127.0.0.1';
      port = this.config.gatewayPort > 0 ? this.config.gatewayPort : 7897;
      warning = `当前为桌面预览器环境，真机运行将自动启用内置 Mihomo 原生内核直连 ${active.protocol.toUpperCase()}`;
    }

    const proxyRuleUrl = `${scheme}://${host}:${port}`;
    this.mountHarmonyAppProxyRules(proxyRuleUrl, host, port);
    this.lastApplyResult = {
      applied: true,
      directNative: directNative,
      effectiveEndpoint: proxyRuleUrl,
      statusText: `已配置 · ${active.name} (${modeTag})`,
      warningText: warning
    };
    return this.lastApplyResult;
  }

  async clearAppProxyAsync(): Promise<XProxyApplyResult> {
    const mihomo = getEmbeddedMihomoCore();
    if (mihomo) {
      try {
        await mihomo.stopProxy();
      } catch (_err) {
      }
    }
    try {
      webview.ProxyController.removeProxyOverride(() => {
      });
    } catch (_err) {
    }
    try {
      connection.setAppHttpProxy({
        host: '',
        port: 0,
        exclusionList: []
      });
    } catch (_err) {
    }
    this.lastApplyResult = {
      applied: false,
      directNative: false,
      effectiveEndpoint: '',
      statusText: '代理已关闭（直连网络）',
      warningText: ''
    };
    return this.lastApplyResult;
  }

  async testAllNodesAndPickFastest(): Promise<XProxyNode | undefined> {
    const mihomo = getEmbeddedMihomoCore();
    if (!mihomo) {
      return undefined;
    }
    await this.hydrateSubscriptionIfNeeded();
    const candidates = this.config.nodes.filter((n: XProxyNode) => !n.id.startsWith('preset_'));
    if (candidates.length === 0) {
      return undefined;
    }

    const batchSize = 8;
    for (let start = 0; start < candidates.length; start += batchSize) {
      const slice = candidates.slice(start, start + batchSize);
      const tasks: Promise<void>[] = slice.map(async (node: XProxyNode): Promise<void> => {
        const proxyJson = this.buildManualNodeMihomoJson(node);
        if (!proxyJson || proxyJson.length < 3) {
          node.latencyMs = -1;
          return;
        }
        try {
          const raw = await mihomo.testSingleProxy(proxyJson, 'https://x.com/robots.txt', 5500);
          const parsed = JSON.parse(raw) as NativeUrlTestRespDTO;
          node.latencyMs = (parsed.ok && (parsed.latencyMs ?? 0) > 0) ? (parsed.latencyMs ?? -1) : -1;
        } catch (_err) {
          node.latencyMs = -1;
        }
      });
      await Promise.all(tasks);
    }

    let bestNode: XProxyNode | undefined = undefined;
    for (let i = 0; i < candidates.length; i++) {
      const c = candidates[i];
      if (c.latencyMs > 0 && (bestNode === undefined || c.latencyMs < bestNode.latencyMs)) {
        bestNode = c;
      }
    }

    if (bestNode !== undefined) {
      this.config.activeNodeId = bestNode.id;
      this.config.enabled = true;
      this.saveConfig(this.config);
      await this.applyCurrentConfigAsync();
    } else {
      this.saveConfig(this.config);
    }
    return bestNode;
  }

  async testXConnectivity(): Promise<XProxyTestResult> {
    if (this.config.enabled) {
      const mihomo = getEmbeddedMihomoCore();
      if (mihomo) {
        if (mihomo.isRunning() <= 0 || !this.lastApplyResult.applied) {
          const applyRes = await this.applyCurrentConfigAsync();
          if (!applyRes.applied) {
            return {
              reachable: false,
              latencyMs: -1,
              httpCode: 0,
              message: applyRes.warningText || applyRes.statusText
            };
          }
        }
        try {
          const raw = await mihomo.urlTest('https://x.com/robots.txt', 8000);
          const parsed = JSON.parse(raw) as NativeUrlTestRespDTO;
          const active = this.getActiveNode();
          if (parsed.ok && (parsed.latencyMs ?? 0) > 0) {
            const delay = parsed.latencyMs ?? 1;
            if (active) {
              active.latencyMs = delay;
              this.saveConfig(this.config);
            }
            return {
              reachable: true,
              latencyMs: delay,
              httpCode: 200,
              message: `X 连通正常 · ${delay} ms（内置 Mihomo · ${active ? active.name : ''}）`
            };
          }
          return {
            reachable: false,
            latencyMs: -1,
            httpCode: 0,
            message: `节点连接失败：${parsed.error || '连接超时或远端不可达'}`
          };
        } catch (err) {
          return {
            reachable: false,
            latencyMs: -1,
            httpCode: 0,
            message: `测速异常：${(err as Error).message || '未知错误'}`
          };
        }
      }
    }

    const startMs = Date.now();
    const client = http.createHttp();
    try {
      const opts: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        connectTimeout: 8000,
        readTimeout: 8000,
        expectDataType: http.HttpDataType.STRING,
        usingProxy: false
      };
      if (this.config.enabled) {
        const active = this.getActiveNode();
        if (active && active.protocol !== 'socks5' && active.host.length > 0 && active.port > 0) {
          opts.usingProxy = {
            host: active.host.trim(),
            port: active.port,
            exclusionList: []
          };
        }
      }
      const resp = await client.request('https://x.com/robots.txt', opts);
      const elapsed = Math.max(1, Date.now() - startMs);
      const ok = resp.responseCode >= 200 && resp.responseCode < 400;
      const active = this.getActiveNode();
      if (active && ok && this.config.enabled) {
        active.latencyMs = elapsed;
        this.saveConfig(this.config);
      }
      return {
        reachable: ok,
        latencyMs: elapsed,
        httpCode: resp.responseCode,
        message: ok
          ? `X 直连正常 · ${elapsed} ms (HTTP ${resp.responseCode})`
          : `HTTP ${resp.responseCode} · ${elapsed} ms`
      };
    } catch (err) {
      const elapsed = Math.max(1, Date.now() - startMs);
      const msg = (err as Error).message || '当前网络直连无法访问 x.com，请开启上方应用内代理';
      return {
        reachable: false,
        latencyMs: -1,
        httpCode: 0,
        message: `连接失败 (${elapsed} ms)：${msg}`
      };
    } finally {
      client.destroy();
    }
  }

  async importSubscriptionUrl(url: string, preferredNodeName: string = ''): Promise<XProxyNode[]> {
    const cleanUrl = url.trim();
    if (!cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://')) {
      throw new Error('请输入有效的 http:// 或 https:// Clash 订阅链接');
    }
    const client = http.createHttp();
    try {
      const resp = await client.request(cleanUrl, {
        method: http.RequestMethod.GET,
        connectTimeout: 12000,
        readTimeout: 15000,
        usingProxy: false,
        header: {
          'User-Agent': 'clash-verge/v2.0.0 mihomo/1.19.15'
        },
        expectDataType: http.HttpDataType.STRING
      });
      if (resp.responseCode < 200 || resp.responseCode >= 300) {
        throw new Error(`订阅拉取失败：HTTP ${resp.responseCode}`);
      }
      const rawText = String(resp.result || '');
      const parsed = this.parseSubscriptionContent(rawText, 'Clash 订阅');
      if (parsed.length === 0) {
        throw new Error('订阅内容中未识别到可用代理节点');
      }
      this.config.subscriptionUrl = cleanUrl;
      this.mergeImportedNodes(parsed, preferredNodeName);
      return parsed;
    } catch (err) {
      throw new Error((err as Error).message || '订阅拉取失败');
    } finally {
      client.destroy();
    }
  }

  importFromYamlText(yamlText: string): XProxyNode[] {
    const parsed = this.parseSubscriptionContent(yamlText, 'Clash 导入');
    if (parsed.length === 0) {
      return [];
    }
    this.mergeImportedNodes(parsed, '');
    return parsed;
  }

  private parseSubscriptionContent(rawText: string, groupLabel: string): XProxyNode[] {
    const mihomo = getEmbeddedMihomoCore();
    if (mihomo) {
      try {
        const resStr = mihomo.parseSubscription(rawText);
        const res = JSON.parse(resStr) as NativeParseRespDTO;
        if (res.ok && res.nodes && res.nodes.length > 0) {
          const out: XProxyNode[] = [];
          const ts = Date.now();
          for (let i = 0; i < res.nodes.length; i++) {
            const dto = res.nodes[i];
            out.push({
              id: `mihomo_${ts}_${i}`,
              name: dto.name,
              protocol: this.normalizeProtocol(dto.protocol),
              host: dto.host,
              port: dto.port,
              username: '',
              password: '',
              latencyMs: -1,
              group: groupLabel,
              rawProxyJson: dto.rawProxyJson
            });
          }
          return out;
        }
      } catch (_err) {
      }
    }
    return this.parseFallbackTextOrBase64(rawText);
  }

  private mergeImportedNodes(imported: XProxyNode[], preferredNodeName: string): void {
    const keptManualAndPresets = this.config.nodes.filter(
      (n: XProxyNode) => n.id.startsWith('manual_') || n.id.startsWith('preset_')
    );
    const nextNodes: XProxyNode[] = [...imported, ...keptManualAndPresets];
    this.config.nodes = nextNodes;

    if (preferredNodeName.length > 0) {
      const matched = imported.find((n: XProxyNode) => n.name === preferredNodeName);
      if (matched) {
        this.config.activeNodeId = matched.id;
      } else if (imported.length > 0) {
        this.config.activeNodeId = imported[0].id;
      }
    } else if (imported.length > 0) {
      this.config.activeNodeId = imported[0].id;
    }
    this.saveConfig(this.config);
  }

  addManualNode(
    name: string,
    protocol: XProxyProtocol,
    host: string,
    port: number,
    username: string,
    password: string
  ): XProxyNode {
    const cleanName = name.trim().length > 0 ? name.trim() : `${protocol.toUpperCase()} ${host.trim()}:${port}`;
    const node: XProxyNode = {
      id: `manual_${Date.now()}`,
      name: cleanName,
      protocol: protocol,
      host: host.trim(),
      port: port,
      username: username.trim(),
      password: password.trim(),
      latencyMs: -1,
      group: '手动添加'
    };
    node.rawProxyJson = this.buildManualNodeMihomoJson(node);
    this.config.nodes = [node, ...this.config.nodes];
    this.config.activeNodeId = node.id;
    this.saveConfig(this.config);
    return node;
  }

  deleteNode(nodeId: string): void {
    this.config.nodes = this.config.nodes.filter((n: XProxyNode) => n.id !== nodeId);
    if (this.config.activeNodeId === nodeId) {
      this.config.activeNodeId = this.config.nodes.length > 0 ? this.config.nodes[0].id : '';
    }
    this.saveConfig(this.config);
  }

  private normalizeProtocol(raw: string): XProxyProtocol {
    const low = raw.trim().toLowerCase();
    if (low === 'http') return 'http';
    if (low === 'https') return 'https';
    if (low === 'socks5' || low === 'socks') return 'socks5';
    if (low === 'ss' || low === 'shadowsocks') return 'ss';
    if (low === 'vmess') return 'vmess';
    if (low === 'vless') return 'vless';
    if (low === 'trojan') return 'trojan';
    if (low === 'hysteria2' || low === 'hy2') return 'hysteria2';
    return 'other';
  }

  private parseFallbackTextOrBase64(rawText: string): XProxyNode[] {
    let text = rawText.trim();
    if (text.length === 0) {
      return [];
    }
    if (!text.includes('proxies:') && !text.includes('://') && /^[A-Za-z0-9+/=_\-\r\n]+$/.test(text)) {
      try {
        const helper = new util.Base64Helper();
        const bytes = helper.decodeSync(text.replace(/\s+/g, ''));
        const decoder = util.TextDecoder.create('utf-8');
        const decoded = decoder.decodeToString(bytes);
        if (decoded.includes('://') || decoded.includes('proxies:')) {
          text = decoded;
        }
      } catch (_err) {
      }
    }

    const nodes: XProxyNode[] = [];
    const lines = text.split(/\r?\n/);

    for (let i = 0; i < lines.length; i++) {
      const line = lines[i].trim();
      if (
        line.startsWith('http://') ||
        line.startsWith('https://') ||
        line.startsWith('socks5://') ||
        line.startsWith('trojan://') ||
        line.startsWith('vless://') ||
        line.startsWith('hysteria2://') ||
        line.startsWith('hy2://') ||
        line.startsWith('ss://')
      ) {
        const parsedUri = this.parseProxyUriLine(line, nodes.length);
        if (parsedUri) {
          nodes.push(parsedUri);
        }
      }
    }

    for (let i = 0; i < lines.length; i++) {
      const line = lines[i].trim();
      if (line.startsWith('- {') && line.includes('server') && line.includes('port')) {
        const nameM = line.match(/name\s*:\s*["']?([^,"'}]+)["']?/);
        const typeM = line.match(/type\s*:\s*["']?([^,"'}]+)["']?/);
        const srvM = line.match(/server\s*:\s*["']?([^,"'}]+)["']?/);
        const portM = line.match(/port\s*:\s*["']?(\d+)["']?/);
        if (srvM && portM) {
          const proto = this.normalizeProtocol(typeM ? typeM[1] : 'other');
          const host = srvM[1].trim();
          const port = parseInt(portM[1], 10);
          nodes.push({
            id: `clash_${Date.now()}_${nodes.length}`,
            name: nameM ? nameM[1].trim() : `${proto.toUpperCase()} ${host}`,
            protocol: proto,
            host: host,
            port: port,
            username: '',
            password: '',
            latencyMs: -1,
            group: 'Clash 订阅'
          });
        }
      }
    }
    return nodes;
  }

  private parseProxyUriLine(uri: string, idx: number): XProxyNode | undefined {
    try {
      const schemeEnd = uri.indexOf('://');
      if (schemeEnd <= 0) {
        return undefined;
      }
      const proto = this.normalizeProtocol(uri.substring(0, schemeEnd));
      let rest = uri.substring(schemeEnd + 3);
      let label = '';
      const hashIdx = rest.indexOf('#');
      if (hashIdx >= 0) {
        label = decodeURIComponent(rest.substring(hashIdx + 1));
        rest = rest.substring(0, hashIdx);
      }
      const queryIdx = rest.indexOf('?');
      if (queryIdx >= 0) {
        rest = rest.substring(0, queryIdx);
      }
      let username = '';
      let password = '';
      const atIdx = rest.lastIndexOf('@');
      let hostPort = rest;
      if (atIdx >= 0) {
        const auth = rest.substring(0, atIdx);
        hostPort = rest.substring(atIdx + 1);
        const cIdx = auth.indexOf(':');
        if (cIdx >= 0) {
          username = decodeURIComponent(auth.substring(0, cIdx));
          password = decodeURIComponent(auth.substring(cIdx + 1));
        } else {
          username = decodeURIComponent(auth);
        }
      }
      const slashIdx = hostPort.indexOf('/');
      if (slashIdx >= 0) {
        hostPort = hostPort.substring(0, slashIdx);
      }
      const lastColon = hostPort.lastIndexOf(':');
      if (lastColon <= 0) {
        return undefined;
      }
      const host = hostPort.substring(0, lastColon).replace(/^\[|\]$/g, '');
      const port = parseInt(hostPort.substring(lastColon + 1), 10);
      if (!host || port <= 0 || port > 65535) {
        return undefined;
      }
      return {
        id: `uri_${Date.now()}_${idx}`,
        name: label.length > 0 ? label : `${proto.toUpperCase()} ${host}:${port}`,
        protocol: proto,
        host: host,
        port: port,
        username: username,
        password: password,
        latencyMs: -1,
        group: '链接导入'
      };
    } catch (_err) {
      return undefined;
    }
  }
}

export const xProxy = new XProxyService();
