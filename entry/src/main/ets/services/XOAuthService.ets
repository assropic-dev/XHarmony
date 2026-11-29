import { common } from '@kit.AbilityKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { rcp } from '@kit.RemoteCommunicationKit';
import { url, util } from '@kit.ArkTS';
import { XUser } from '../models/XModels';
import { xPrefs } from './XPrefsService';
import { xProxy } from './XProxyService';
import { XOAuthVault } from './XOAuthVault';
import { X_NATIVE_RETURN_URI, X_OAUTH_SCOPE } from './XOAuthRegistration';

const TOKEN_ENDPOINT = 'https://api.x.com/2/oauth2/token';
const REVOKE_ENDPOINT = 'https://api.x.com/2/oauth2/revoke';
const PENDING_LIFETIME_MS = 10 * 60 * 1000;
const CODE_LIFETIME_MS = 30 * 1000;

interface PendingGrant {
  clientId: string;
  redirectUri: string;
  state: string;
  verifier: string;
  createdAt: number;
  code?: string;
  receivedAt?: number;
}

interface OAuthSession {
  clientId: string;
  access: string;
  refresh: string;
  expiresAt: number;
  scopes: string;
  viewer?: XUser;
  grantState?: string;
}

interface TokenReply {
  access_token?: string;
  refresh_token?: string;
  token_type?: string;
  expires_in?: number;
  scope?: string;
  error?: string;
}

interface HttpReply {
  status: number;
  body: string;
}

type OAuthPhase = 'idle' | 'waiting' | 'exchanging' | 'authorized' | 'error';

function randomUrlToken(byteLength: number): string {
  if (canIUse('SystemCapability.Security.CryptoFramework.Rand')) {
    try {
      return base64url(cryptoFramework.createRandom().generateRandomSync(byteLength).data);
    } catch (_err) { throw new Error('无法生成 PKCE 随机数，请重试。'); }
  }
  throw new Error('当前设备无法生成安全随机数。');
}

function base64url(value: Uint8Array): string {
  return new util.Base64Helper().encodeToStringSync(value).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

export function pkceChallenge(verifier: string): string {
  if (canIUse('SystemCapability.Security.CryptoFramework.MessageDigest')) {
    try {
      const digest = cryptoFramework.createMd('SHA256');
      digest.updateSync({ data: util.TextEncoder.create('utf-8').encodeInto(verifier) });
      return base64url(digest.digestSync().data);
    } catch (_err) { throw new Error('无法生成 PKCE 校验值，请重试。'); }
  }
  throw new Error('当前设备缺少 SHA-256 能力。');
}

function form(fields: string[][]): string {
  return fields.map((pair: string[]) => encodeURIComponent(pair[0]) + '=' + encodeURIComponent(pair[1])).join('&');
}

function authorizationAddress(grant: PendingGrant): string {
  return 'https://x.com/i/oauth2/authorize?' + form([
    ['response_type', 'code'], ['client_id', grant.clientId], ['redirect_uri', grant.redirectUri],
    ['scope', X_OAUTH_SCOPE], ['state', grant.state], ['code_challenge', pkceChallenge(grant.verifier)],
    ['code_challenge_method', 'S256']
  ]);
}

export async function openXSystemBrowser(context: common.UIAbilityContext, address: string): Promise<void> {
  try {
    await context.startAbility({
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.browsable'],
      uri: address,
      bundleName: 'com.huawei.hmos.browser',
      abilityName: 'MainAbility'
    });
  } catch (_err) {
    await context.openLink(address, { appLinkingOnly: false });
  }
}

export function validXRedirect(address: string): boolean {
  if (!address || address.length > 2048 || /[\s\\]/.test(address) || address.includes('?') || address.includes('#')) return false;
  try {
    const parsed = new url.URL(address);
    return parsed.protocol === 'https:' && !!parsed.hostname && !parsed.username && !parsed.password;
  } catch (_err) { return false; }
}

function apiError(status: number): string {
  if (status === 401) return 'X 授权已失效，请重新授权（HTTP 401）。';
  if (status === 402) return 'X API 需要可用额度，请在开发者控制台核对（HTTP 402）。';
  if (status === 403) return 'X 未授予该接口访问权限，请检查应用权限与 API 访问资格（HTTP 403）。';
  if (status === 429) return 'X API 已达到请求频率限制，请稍后再试（HTTP 429）。';
  return `X 服务返回 HTTP ${status}，请稍后再试。`;
}

export class XOAuthService {
  public phase: OAuthPhase = 'idle';
  public notice: string = '';
  public revision: number = 0;
  public sessionVersion: number = 0;
  public returnCount: number = 0;
  private vault: XOAuthVault = new XOAuthVault();
  private initialized: boolean = false;
  private session?: OAuthSession;
  private pending?: PendingGrant;
  private queuedCallback: string = '';
  private exchangeState: string = '';
  private refreshing?: Promise<void>;

  private announce(phase: OAuthPhase, notice: string): void {
    this.phase = phase;
    this.notice = notice;
    AppStorage.setOrCreate<number>('xOAuthRevision', ++this.revision);
  }

  initialize(): void {
    if (this.initialized) return;
    try {
      const saved = this.vault.read('session');
      if (saved) {
        const restored = JSON.parse(saved) as OAuthSession;
        if (!restored.access || !restored.clientId || !Number.isFinite(restored.expiresAt)) {
          throw new Error('系统安全存储中的授权信息不完整，请重新授权。');
        }
        this.session = restored;
        this.sessionVersion++;
      }
      const held = this.vault.read('authorization');
      if (held) {
        const grant = JSON.parse(held) as PendingGrant;
        if (grant.state && grant.state === this.session?.grantState) {
          this.vault.remove('authorization');
        } else if (grant.state && grant.verifier && grant.clientId === this.clientId() && grant.redirectUri === this.redirectUri() && validXRedirect(grant.redirectUri) &&
          Date.now() - grant.createdAt < PENDING_LIFETIME_MS && grant.createdAt <= Date.now()) {
          this.pending = grant;
        } else {
          this.vault.remove('authorization');
        }
      }
      this.initialized = true;
      this.announce(this.session ? 'authorized' : this.pending ? 'waiting' : 'idle', this.pending ? '等待 X 授权返回。' : '');
      const callback = this.queuedCallback;
      this.queuedCallback = '';
      if (callback) this.receiveCallback(callback);
      else if (this.pending?.code) this.exchange(this.pending);
    } catch (err) {
      this.announce('error', err instanceof Error ? err.message : '无法读取系统安全存储。');
    }
  }

  hasSession(): boolean { return this.session !== undefined; }

  cachedViewer(): XUser | undefined { return this.session?.viewer; }

  rememberViewer(viewer: XUser, version: number): void {
    if (!this.session || version !== this.sessionVersion) return;
    const updated: OAuthSession = { clientId: this.session.clientId, access: this.session.access,
      refresh: this.session.refresh, expiresAt: this.session.expiresAt, scopes: this.session.scopes, viewer: viewer, grantState: this.session.grantState };
    this.vault.write('session', JSON.stringify(updated));
    this.session = updated;
  }

  clientId(): string { return xPrefs.getOAuthRegistration().clientId; }

  redirectUri(): string { return xPrefs.getOAuthRegistration().redirectUri; }

  canRetryExchange(): boolean { return !!this.pending?.code && !this.exchangeState; }

  async begin(context: common.UIAbilityContext, enteredClientId: string,
    enteredRedirect: string = this.redirectUri()): Promise<void> {
    this.initialize();
    if (!this.initialized) throw new Error(this.notice || '系统安全存储尚未就绪。');
    const clientId = enteredClientId.trim();
    if (!/^[\x21-\x7E]{1,512}$/.test(clientId)) throw new Error('请填写 X 开发者控制台生成的公开 Client ID。');
    const redirectUri = enteredRedirect.trim();
    if (!validXRedirect(redirectUri)) throw new Error('请填写开发者控制台登记的完整 HTTPS 回调地址，使用不带查询参数的页面地址。');
    if (this.exchangeState) throw new Error('X 授权交换正在进行。');
    if (this.pending && !this.pending.code && this.pending.clientId === clientId && this.pending.redirectUri === redirectUri &&
      Date.now() - this.pending.createdAt < PENDING_LIFETIME_MS) {
      return this.reopenBrowser(context);
    }
    const pending: PendingGrant = { clientId: clientId, redirectUri: redirectUri,
      state: randomUrlToken(32), verifier: randomUrlToken(48), createdAt: Date.now() };
    const address = authorizationAddress(pending);
    xPrefs.setOAuthRegistration({ clientId: clientId, redirectUri: redirectUri });
    this.vault.write('authorization', JSON.stringify(pending));
    this.pending = pending;
    this.exchangeState = '';
    this.announce('waiting', '请在系统浏览器完成 X 授权，然后返回 XHarmony。');
    try {
      await openXSystemBrowser(context, address);
    } catch (_err) {
      if (this.pending?.state === pending.state) this.cancelPending();
      throw new Error('未能打开系统浏览器。请返回后重新发起授权。');
    }
  }

  cancelPending(): void {
    this.vault.remove('authorization');
    this.pending = undefined;
    this.exchangeState = '';
    this.announce(this.session ? 'authorized' : 'idle', '已取消本次授权。');
  }

  receiveCallback(address: string): boolean {
    if (!address.toLowerCase().startsWith('com.xharmony.opensource:')) return false;
    if (address.length > 12288) return true;
    try {
      const parsed = new url.URL(address);
      if (parsed.protocol + '//' + parsed.host + parsed.pathname !== X_NATIVE_RETURN_URI || parsed.hash ||
        parsed.username || parsed.password || parsed.port) return true;
      if (!this.initialized) {
        this.queuedCallback = address;
        return true;
      }
      const grant = this.pending;
      if (!grant) {
        if (!this.session) {
          this.returnCount++;
          this.announce('error', '本机没有匹配的授权请求，请从 XHarmony 发起授权。');
        }
        return true;
      }
      const query = parsed.params;
      if (query.getAll('state').length !== 1 || query.get('state') !== grant.state) {
        this.announce('error', '这个回调与当前授权请求不匹配。可以返回原授权页面继续。');
        return true;
      }
      this.returnCount++;
      if (Date.now() - grant.createdAt >= PENDING_LIFETIME_MS) {
        this.cancelPending();
        this.announce('error', '授权请求已过期，请重新发起。');
        return true;
      }
      const errors = query.getAll('error');
      const codes = query.getAll('code');
      if (errors.length === 1 && codes.length === 0) {
        this.cancelPending();
        this.announce('error', errors[0] === 'access_denied' ? '你已取消 X 授权。' : 'X 未完成授权，请重试。');
        return true;
      }
      if (errors.length || codes.length !== 1 || !codes[0] || codes[0].length > 8192) {
        this.announce('error', 'X 授权回调格式有误，请重新授权。');
        return true;
      }
      if (grant.code && grant.code !== codes[0]) return true;
      if (this.exchangeState === grant.state) return true;
      if (!grant.code) grant.receivedAt = Date.now();
      grant.code = codes[0];
      this.vault.write('authorization', JSON.stringify(grant));
      this.exchange(grant);
    } catch (_err) {
      this.announce('error', '无法处理本次回调，请解锁设备并重试。');
    }
    return true;
  }

  async reopenBrowser(context: common.UIAbilityContext): Promise<void> {
    const grant = this.pending;
    if (!grant || grant.code || Date.now() - grant.createdAt >= PENDING_LIFETIME_MS) {
      this.cancelPending();
      throw new Error('本次授权已结束，请重新发起。');
    }
    await openXSystemBrowser(context, authorizationAddress(grant));
    this.announce('waiting', '等待 X 授权返回。');
  }

  retryExchange(): void {
    if (this.pending?.code && !this.exchangeState) this.exchange(this.pending);
  }

  private async exchange(grant: PendingGrant): Promise<void> {
    if (!grant.code || this.exchangeState === grant.state) return;
    if (!grant.receivedAt || Date.now() - grant.receivedAt >= CODE_LIFETIME_MS || Date.now() - grant.createdAt >= PENDING_LIFETIME_MS) {
      this.cancelPending();
      this.announce('error', '授权请求已过期，请重新发起。');
      return;
    }
    this.exchangeState = grant.state;
    this.announce('exchanging', '正在向 X 确认授权。');
    try {
      const answer = await this.request(TOKEN_ENDPOINT, 'POST', form([
        ['grant_type', 'authorization_code'], ['client_id', grant.clientId], ['redirect_uri', grant.redirectUri],
        ['code', grant.code], ['code_verifier', grant.verifier]
      ]), undefined, () => this.pending?.state === grant.state && this.exchangeState === grant.state);
      if (this.pending?.state !== grant.state) return;
      if (answer.status !== 200) {
        if (answer.status === 400 || answer.status === 401) {
          this.vault.remove('authorization');
          this.pending = undefined;
        }
        let rejected = '';
        try { rejected = (JSON.parse(answer.body) as TokenReply).error || ''; } catch (_err) {}
        if (rejected === 'invalid_client' || rejected === 'unauthorized_client') {
          throw new Error('X 未认可此客户端，请核对 Native App 类型和公开 Client ID。');
        }
        if (rejected === 'invalid_scope') throw new Error('X 未允许当前请求的读取权限。');
        throw new Error(answer.status === 400 ? 'X 拒绝了授权码，请核对回调地址并重新授权。' : apiError(answer.status));
      }
      const next = this.parseTokens(answer.body, grant.clientId, undefined);
      next.grantState = grant.state;
      this.vault.write('session', JSON.stringify(next));
      this.session = next;
      this.sessionVersion++;
      this.refreshing = undefined;
      this.pending = undefined;
      try { this.vault.remove('authorization'); } catch (_cleanup) {}
      this.announce('authorized', 'X 已授权，正在读取账号。');
    } catch (err) {
      if (this.exchangeState === grant.state) {
        this.announce('error', err instanceof Error ? err.message : 'X 授权交换失败。');
      }
    } finally {
      if (this.exchangeState === grant.state) this.exchangeState = '';
    }
  }

  private parseTokens(body: string, clientId: string, previous?: OAuthSession): OAuthSession {
    let reply: TokenReply;
    try { reply = JSON.parse(body) as TokenReply; } catch (_err) { throw new Error('X 返回了无法识别的授权响应。'); }
    if (!reply || typeof reply.access_token !== 'string' || !reply.access_token ||
      reply.token_type?.toLowerCase() !== 'bearer' || !reply.expires_in || !Number.isFinite(reply.expires_in) || reply.expires_in <= 0) {
      throw new Error('X 授权响应缺少必要的令牌信息。');
    }
    const scopes = reply.scope || previous?.scopes || X_OAUTH_SCOPE;
    if (!['tweet.read', 'users.read'].every((s: string) => scopes.split(' ').includes(s))) {
      throw new Error('X 授权未包含读取账号和帖子的权限。');
    }
    return { clientId: clientId, access: reply.access_token, refresh: reply.refresh_token || previous?.refresh || '',
      expiresAt: Date.now() + reply.expires_in * 1000, scopes: scopes, viewer: previous?.viewer, grantState: previous?.grantState };
  }

  private expire(): void {
    this.vault.remove('session');
    this.session = undefined;
    this.sessionVersion++;
    this.announce('error', 'X 授权已过期，请重新授权。');
  }

  private async refresh(session: OAuthSession, version: number): Promise<void> {
    if (!session.refresh) {
      if (this.sessionVersion === version) this.expire();
      throw new Error('X 授权已过期，请重新授权。');
    }
    const reply = await this.request(TOKEN_ENDPOINT, 'POST', form([
      ['grant_type', 'refresh_token'], ['refresh_token', session.refresh], ['client_id', session.clientId]
    ]), undefined, () => this.sessionVersion === version);
    if (this.sessionVersion !== version || !this.session) throw new Error('账号已更改。');
    if (reply.status !== 200) {
      let errorCode = '';
      try { errorCode = (JSON.parse(reply.body) as TokenReply).error || ''; } catch (_err) {}
      if (errorCode === 'invalid_grant') {
        this.expire();
        throw new Error('X 刷新授权已失效，请重新授权。');
      }
      throw new Error(apiError(reply.status));
    }
    const next = this.parseTokens(reply.body, session.clientId, this.session);
    this.vault.write('session', JSON.stringify(next));
    this.session = next;
  }

  private async accessToken(forceToken?: string): Promise<string> {
    const current = this.session;
    if (!current) throw new Error('请先授权 XHarmony 读取 X 账号。');
    if (current.expiresAt - Date.now() > 30000 && (!forceToken || forceToken !== current.access)) return current.access;
    const version = this.sessionVersion;
    if (!this.refreshing) {
      const running = this.refresh(current, version);
      this.refreshing = running;
      // A replacement session may already have begun its own refresh.
      running.then(() => {
        if (this.refreshing === running) this.refreshing = undefined;
      }, () => {
        if (this.refreshing === running) this.refreshing = undefined;
      });
    }
    await this.refreshing;
    if (this.sessionVersion !== version || !this.session) throw new Error('账号已更改。');
    return this.session.access;
  }

  async getApiJson(path: string): Promise<string> {
    const route = path.split('?')[0];
    if (route !== '/2/users/me' && !/^\/2\/users\/[0-9]+\/timelines\/reverse_chronological$/.test(route)) {
      throw new Error('该接口不在当前只读授权范围内。');
    }
    if (path.includes('#') || path.includes('\\')) throw new Error('X API 请求地址无效。');
    const version = this.sessionVersion;
    let token = await this.accessToken();
    let answer = await this.request('https://api.x.com' + path, 'GET', undefined, token, () => this.sessionVersion === version);
    if (this.sessionVersion !== version) throw new Error('账号已更改。');
    if (answer.status === 401) {
      token = await this.accessToken(token);
      answer = await this.request('https://api.x.com' + path, 'GET', undefined, token, () => this.sessionVersion === version);
    }
    if (this.sessionVersion !== version) throw new Error('账号已更改。');
    if (answer.status !== 200) throw new Error(apiError(answer.status));
    return answer.body;
  }

  async signOut(): Promise<void> {
    const old = this.session;
    this.vault.remove('authorization');
    this.pending = undefined;
    this.exchangeState = '';
    this.vault.remove('session');
    this.session = undefined;
    this.refreshing = undefined;
    this.sessionVersion++;
    this.announce('idle', '本机已退出 X 授权账号。');
    if (!old) return;
    try {
      const reply = await this.request(REVOKE_ENDPOINT, 'POST', form([
        ['token', old.refresh || old.access], ['token_type_hint', old.refresh ? 'refresh_token' : 'access_token'], ['client_id', old.clientId]
      ]));
      if (reply.status < 200 || reply.status >= 300) throw new Error();
    } catch (_err) {
      throw new Error('本机已退出。X 端撤销未确认，可在 X 的已连接应用中撤销。');
    }
  }

  private async request(endpoint: string, method: 'GET' | 'POST', body?: string, token?: string,
    stillCurrent?: () => boolean): Promise<HttpReply> {
    const headers: rcp.RequestHeaders = { 'accept': 'application/json' };
    if (body !== undefined) headers['content-type'] = 'application/x-www-form-urlencoded';
    if (token) headers['authorization'] = 'Bearer ' + token;
    let proxy: rcp.ProxyConfiguration = 'system';
    if (xProxy.getConfig().enabled) {
      const endpointInfo = await xProxy.getNativeHttpProxyAsync();
      if (!endpointInfo) throw new Error('应用代理尚未就绪，请检查网络与代理后重试。');
      const host = endpointInfo.host;
      const server = host.includes(':') && !host.startsWith('[') ? '[' + host + ']' : host;
      const rule = xProxy.getStatus().effectiveEndpoint;
      const protocol = rule.startsWith('https://') ? 'https' : 'http';
      const config: rcp.WebProxy = { url: protocol + '://' + server + ':' + endpointInfo.port };
      const credentials = xProxy.getActiveAuthCredentials(host);
      if (credentials) config.security = { serverAuthentication: { credential: credentials } };
      proxy = config;
    }
    if (stillCurrent && !stillCurrent()) throw new Error('授权或账号已更改。');
    let remote: rcp.Session | undefined;
    try {
      remote = rcp.createSession();
      const request = new rcp.Request(endpoint, method, headers, body);
      request.configuration = { proxy: proxy, transfer: { autoRedirect: false, timeout: { connectMs: 9000, transferMs: 20000 } } };
      const response = await remote.fetch(request);
      return { status: response.statusCode, body: response.toString() || '' };
    } catch (_err) {
      throw new Error('无法连接 X，请检查应用代理或网络后重试。');
    } finally {
      try { remote?.close(); } catch (_err) {}
    }
  }
}

export const xOAuth = new XOAuthService();
