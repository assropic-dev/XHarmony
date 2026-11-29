import {
  cloneTweet,
  createEmptyUser,
  XDetailState,
  XDMConversation,
  XDMMessage,
  XFeedPhase,
  XLoadPhase,
  XMediaItem,
  XNotification,
  XPollOption,
  XProfileState,
  XProfileTab,
  XQuotedTweet,
  XSessionState,
  XTrendItem,
  XTweet,
  XUser
} from '../models/XModels';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  applyWindowSystemBarTheme,
  detectSystemIsDark,
  LIGHT_COLORS,
  resolveThemeColors,
  XColors,
  XThemeMode
} from '../theme/XTheme';
import { xPrefs } from '../services/XPrefsService';
import {
  createDefaultProxyConfig,
  xProxy,
  XProxyApplyResult,
  XProxyConfig,
  XProxyProtocol,
  XProxyRoutingMode,
  XProxyTestResult
} from '../services/XProxyService';
import { xPublicApi, unresolvedPublicProfile } from '../services/XPublicApiService';
import {
  buildPreviewDMs,
  buildPreviewNotifications,
  buildPreviewReplies,
  buildPreviewTrends,
  buildPreviewTweets,
  buildPreviewUsers
} from './XPreviewData';

export type StoreListener = () => void;

export class XStore {
  public themeMode: XThemeMode = 'system';
  public systemIsDark: boolean = false;
  public immersiveEnabled: boolean = true;
  public colors: XColors = LIGHT_COLORS;
  public proxyConfig: XProxyConfig = createDefaultProxyConfig();
  public proxyStatus: XProxyApplyResult = xProxy.getStatus();

  public session: XSessionState = {
    isLoggedIn: false,
    mode: 'preview',
    userId: '',
    accountStatusText: '未登录（体验预览模式）',
    lastError: ''
  };

  public showWelcomeGateway: boolean = true;
  public currentUser: XUser = createEmptyUser();
  public previewUsers: XUser[] = [];

  public forYouTweets: XTweet[] = [];
  public followingTweets: XTweet[] = [];
  public followingCursor: string = '';
  public isRefreshingFeed: boolean = false;
  public forYouPhase: XFeedPhase = 'idle';
  public followingPhase: XFeedPhase = 'idle';
  private feedRequests: number[] = [0, 0];
  private accountGeneration: number = 0;
  public loadingMoreFeeds: boolean[] = [false, false];
  public trends: XTrendItem[] = [];
  public explorePhase: XLoadPhase = 'idle';
  public searchHistory: string[] = [];
  public searchTweets: XTweet[] = [];
  public searchUsers: XUser[] = [];

  public notifications: XNotification[] = [];
  public notificationsPhase: XLoadPhase = 'idle';
  public dmConversations: XDMConversation[] = [];
  public bookmarks: XTweet[] = [];
  public bookmarksPhase: XLoadPhase = 'idle';

  // Open detail pages by focal post ID and open profile pages by profileKey(). Each page reads its own
  // entry, so a page further down the stack keeps its data. Refs count the pages showing an entry.
  private detailStates: Map<string, XDetailState> = new Map<string, XDetailState>();
  private detailRefs: Map<string, number> = new Map<string, number>();
  private profileStates: Map<string, XProfileState> = new Map<string, XProfileState>();
  private profileRefs: Map<string, number> = new Map<string, number>();

  public toastMessage: string = '';

  private listeners: StoreListener[] = [];
  private toastTimer: number = -1;
  private initialized: boolean = false;

  init(hostContext?: common.Context): void {
    if (this.initialized) {
      this.syncSystemColorMode(detectSystemIsDark(hostContext));
      return;
    }
    this.initialized = true;

    this.themeMode = xPrefs.getThemeMode();
    this.immersiveEnabled = xPrefs.getImmersiveEnabled();
    this.systemIsDark = detectSystemIsDark(hostContext);
    this.colors = resolveThemeColors(this.themeMode, this.systemIsDark);
    applyWindowSystemBarTheme(this.colors.isDark, this.colors.bg);
    this.searchHistory = xPrefs.getSearchHistory();

    xProxy.loadConfig();
    this.proxyConfig = xProxy.getConfig();
    this.proxyStatus = xProxy.getStatus();
    if (this.proxyConfig.enabled && this.proxyConfig.autoConnectOnLaunch) {
      xProxy.applyCurrentConfigAsync().then(() => {
        this.refreshProxySnapshot();
      });
    } else if (this.proxyConfig.subscriptionUrl.length > 0) {
      xProxy.hydrateSubscriptionIfNeeded().then((updated: boolean) => {
        if (updated) {
          this.refreshProxySnapshot();
        }
      });
    }

    this.loadPreviewDataset();
    this.showWelcomeGateway = !xPrefs.getSkipWelcome();
    this.notify();
  }

  syncSystemColorMode(isDark: boolean): void {
    if (this.systemIsDark === isDark && this.colors.isDark === resolveThemeColors(this.themeMode, isDark).isDark) {
      return;
    }
    this.systemIsDark = isDark;
    this.colors = resolveThemeColors(this.themeMode, this.systemIsDark);
    applyWindowSystemBarTheme(this.colors.isDark, this.colors.bg);
    this.notify();
  }

  setImmersiveEnabled(enabled: boolean): void {
    this.immersiveEnabled = enabled;
    xPrefs.saveImmersiveEnabled(enabled);
    this.showToast(enabled ? '已开启 HarmonyOS 沉浸光感材质' : '已关闭沉浸光感材质');
    this.notify();
  }

  private refreshProxySnapshot(): void {
    this.proxyConfig = xProxy.getConfig();
    this.proxyStatus = xProxy.getStatus();
    this.notify();
  }

  setProxyEnabled(enabled: boolean): void {
    const cfg = xProxy.getConfig();
    cfg.enabled = enabled;
    xProxy.saveConfig(cfg);
    this.proxyConfig = xProxy.getConfig();
    this.notify();
    xProxy.applyCurrentConfigAsync().then((res: XProxyApplyResult) => {
      this.refreshProxySnapshot();
      if (enabled) {
        this.showToast(res.applied ? `已启动内置 Mihomo 代理` : (res.warningText || res.statusText));
      } else {
        this.showToast('已关闭应用内代理');
      }
    });
  }

  setProxyAutoConnect(auto: boolean): void {
    const cfg = xProxy.getConfig();
    cfg.autoConnectOnLaunch = auto;
    xProxy.saveConfig(cfg);
    this.refreshProxySnapshot();
    this.showToast(auto ? '已开启启动自动挂载代理' : '已关闭启动自动挂载');
  }

  setProxyRoutingMode(mode: XProxyRoutingMode): void {
    const cfg = xProxy.getConfig();
    if (cfg.routingMode === mode) {
      return;
    }
    cfg.routingMode = mode;
    xProxy.saveConfig(cfg);
    this.refreshProxySnapshot();
    if (cfg.enabled) {
      xProxy.applyCurrentConfigAsync().then(() => {
        this.refreshProxySnapshot();
      });
    }
    this.showToast(mode === 'global' ? '已切换：本应用及内置网页全代理' : '已切换：仅本应用 X 域名分流');
  }

  selectProxyNode(nodeId: string): void {
    const cfg = xProxy.getConfig();
    // Tapping the node already in effect (or being applied) restarts nothing; one tap can also report twice.
    if (cfg.activeNodeId === nodeId && (!cfg.enabled || xProxy.getStatus().applied || xProxy.isApplyPending())) {
      return;
    }
    cfg.activeNodeId = nodeId;
    xProxy.saveConfig(cfg);
    this.refreshProxySnapshot();
    if (cfg.enabled) {
      xProxy.applyCurrentConfigAsync().then((res: XProxyApplyResult) => {
        this.refreshProxySnapshot();
        const applied = xProxy.getActiveNode();
        if (applied) {
          this.showToast(res.applied ? `已切换并挂载：${applied.name}` : (res.warningText || res.statusText));
        }
      });
    } else {
      const active = xProxy.getActiveNode();
      if (active) this.showToast(`已选择节点：${active.name}`);
    }
  }

  deleteProxyNode(nodeId: string): void {
    xProxy.deleteNode(nodeId);
    this.refreshProxySnapshot();
    if (xProxy.getConfig().enabled) {
      xProxy.applyCurrentConfigAsync().then(() => {
        this.refreshProxySnapshot();
      });
    }
    this.showToast('已删除代理节点');
  }

  updateProxyGateway(host: string, port: number): void {
    const cleanHost = host.trim() || '127.0.0.1';
    const cleanPort = port > 0 && port <= 65535 ? port : 7897;
    const cfg = xProxy.getConfig();
    cfg.gatewayHost = cleanHost;
    cfg.gatewayPort = cleanPort;
    xProxy.saveConfig(cfg);
    this.refreshProxySnapshot();
    if (cfg.enabled) {
      xProxy.applyCurrentConfigAsync().then(() => {
        this.refreshProxySnapshot();
      });
    }
    this.showToast(`已保存网关：${cleanHost}:${cleanPort}`);
  }

  async importProxySubscription(url: string): Promise<number> {
    try {
      const nodes = await xProxy.importSubscriptionUrl(url);
      if (xProxy.getConfig().enabled) {
        await xProxy.applyCurrentConfigAsync();
      }
      this.refreshProxySnapshot();
      this.showToast(`已成功导入 ${nodes.length} 个 Clash 节点`);
      return nodes.length;
    } catch (err) {
      this.showToast((err as Error).message || '订阅拉取失败');
      return 0;
    }
  }

  importProxyYaml(yamlText: string): number {
    const nodes = xProxy.importFromYamlText(yamlText);
    if (nodes.length === 0) {
      this.showToast('未识别到有效节点，请检查 Clash YAML 或代理链接格式');
      return 0;
    }
    this.refreshProxySnapshot();
    if (xProxy.getConfig().enabled) {
      xProxy.applyCurrentConfigAsync().then(() => {
        this.refreshProxySnapshot();
      });
    }
    this.showToast(`已导入 ${nodes.length} 个代理节点`);
    return nodes.length;
  }

  addManualProxyNode(
    name: string,
    protocol: XProxyProtocol,
    host: string,
    port: number,
    username: string,
    password: string
  ): void {
    const node = xProxy.addManualNode(name, protocol, host, port, username, password);
    const cfg = xProxy.getConfig();
    cfg.enabled = true;
    xProxy.saveConfig(cfg);
    this.refreshProxySnapshot();
    xProxy.applyCurrentConfigAsync().then(() => {
      this.refreshProxySnapshot();
      this.showToast(`已添加并启用：${node.name}`);
    });
  }

  async testProxyConnectivity(): Promise<XProxyTestResult> {
    const res = await xProxy.testXConnectivity();
    this.refreshProxySnapshot();
    return res;
  }

  async autoSelectFastestProxyNode(): Promise<XProxyTestResult> {
    const best = await xProxy.testAllNodesAndPickFastest();
    this.refreshProxySnapshot();
    if (best) {
      const msg = `已自动优选最快节点：${best.name} (${best.latencyMs} ms)`;
      this.showToast(msg);
      return {
        reachable: true,
        latencyMs: best.latencyMs,
        httpCode: 200,
        message: msg
      };
    }
    const failMsg = '全部订阅节点均未连通 x.com，请检查订阅有效性或更新订阅';
    this.showToast(failMsg);
    return {
      reachable: false,
      latencyMs: -1,
      httpCode: 0,
      message: failMsg
    };
  }

  subscribe(listener: StoreListener): void {
    this.listeners.push(listener);
  }

  unsubscribe(listener: StoreListener): void {
    const idx = this.listeners.indexOf(listener);
    if (idx >= 0) {
      this.listeners.splice(idx, 1);
    }
  }

  private notify(): void {
    for (let i = 0; i < this.listeners.length; i++) {
      try {
        this.listeners[i]();
      } catch (_err) {
      }
    }
  }

  showToast(msg: string): void {
    this.toastMessage = msg;
    if (this.toastTimer >= 0) {
      clearTimeout(this.toastTimer);
    }
    this.notify();
    this.toastTimer = setTimeout(() => {
      this.toastMessage = '';
      this.toastTimer = -1;
      this.notify();
    }, 2400);
  }

  setThemeMode(mode: XThemeMode): void {
    this.themeMode = mode;
    this.colors = resolveThemeColors(mode, this.systemIsDark);
    xPrefs.saveThemeMode(mode);
    applyWindowSystemBarTheme(this.colors.isDark, this.colors.bg);
    this.notify();
  }

  enterPreviewMode(): void {
    this.showWelcomeGateway = false;
    xPrefs.setSkipWelcome(true);
    if (!this.session.isLoggedIn) {
      this.session.mode = 'preview';
      this.session.accountStatusText = '演示模式';
      this.loadPreviewDataset();
    }
    this.notify();
  }

  private loadPreviewDataset(): void {
    this.previewUsers = buildPreviewUsers();
    this.currentUser = this.previewUsers[0];
    const allTweets = buildPreviewTweets(this.previewUsers);
    this.forYouTweets = allTweets;
    this.followingTweets = allTweets.filter((t: XTweet) => t.author.isFollowing || t.author.isMe);
    this.trends = buildPreviewTrends();
    this.notifications = buildPreviewNotifications(this.previewUsers);
    this.dmConversations = buildPreviewDMs(this.previewUsers);
    this.bookmarks = allTweets.filter((t: XTweet) => t.isBookmarked);
    this.explorePhase = 'ready';
    this.notificationsPhase = 'ready';
    this.bookmarksPhase = 'ready';
  }

  private resetAccountData(): void {
    this.accountGeneration++;
    this.forYouPhase = 'idle';
    this.followingPhase = 'idle';
    this.isRefreshingFeed = false;
    this.loadingMoreFeeds = [false, false];
    this.followingCursor = '';
    this.detailStates.clear();
    this.detailRefs.clear();
    this.profileStates.clear();
    this.profileRefs.clear();
    this.searchTweets = [];
    this.searchUsers = [];
    this.currentUser = createEmptyUser();
    this.previewUsers = [];
    this.forYouTweets = [];
    this.followingTweets = [];
    this.trends = [];
    this.notifications = [];
    this.dmConversations = [];
    this.bookmarks = [];
    this.explorePhase = 'idle';
    this.notificationsPhase = 'idle';
    this.bookmarksPhase = 'idle';
  }

  activateOAuthAccount(viewer: XUser, newGrant: boolean = false): void {
    if (!newGrant && this.session.authMethod === 'oauth' && this.session.userId === viewer.id) {
      this.currentUser = viewer;
      this.notify();
      if (this.followingPhase === 'error' || this.followingPhase === 'idle') this.refreshFeed('following', 'initial');
      return;
    }
    this.resetAccountData();
    this.currentUser = viewer;
    this.session = {
      authMethod: 'oauth', isLoggedIn: true, mode: 'live', userId: viewer.id,
      accountStatusText: '已通过 X 官方 OAuth 授权，可读取关注时间线', lastError: ''
    };
    this.showWelcomeGateway = false;
    xPrefs.setSkipWelcome(true);
    hilog.info(0x0001, 'XHarmonyFeed', 'session=%{public}s', 'authenticated');
    this.notify();
    this.refreshFeed('following', 'initial');
  }

  deactivateOAuthAccount(): void {
    if (this.session.authMethod !== 'oauth') return;
    this.resetAccountData();
    this.loadPreviewDataset();
    this.session = {
      isLoggedIn: false, mode: 'preview', userId: '', accountStatusText: '未登录（体验预览模式）', lastError: ''
    };
    hilog.info(0x0001, 'XHarmonyFeed', 'session=%{public}s', 'preview');
    this.notify();
  }

  private oauthReadOnly(action: string): boolean {
    if (this.session.authMethod !== 'oauth') return false;
    this.showToast(`当前 OAuth 模式仅接入关注时间线，请在 X 中${action}。`);
    return true;
  }

  private setFeedPhase(feed: 'forYou' | 'following', phase: XFeedPhase): void {
    if (feed === 'following') this.followingPhase = phase;
    else this.forYouPhase = phase;
    this.isRefreshingFeed = this.forYouPhase === 'loading' || this.followingPhase === 'loading';
  }

  private setFeedError(feed: 'forYou' | 'following', message: string): void {
    if (feed === 'following') this.session.followingError = message;
    else this.session.forYouError = message;
    this.session.lastError = message || this.session.forYouError || this.session.followingError || '';
  }

  private logFeed(source: string, feed: string, result: string, count: number): void {
    hilog.info(0x0001, 'XHarmonyFeed', 'source=%{public}s feed=%{public}s result=%{public}s items=%{public}d',
      source, feed, result, count);
  }

  private timelineError(err: Error): string {
    const rawMessage = err.message || '';
    const status = /\b(401|402|403|429|5\d\d)\b/.exec(rawMessage)?.[1];
    if (status === '401') return 'X 授权已失效，请重新授权（HTTP 401）';
    if (status === '402') return 'X API 额度不足，请检查开发者账户余额（HTTP 402）';
    if (status === '403') return 'X 拒绝读取关注时间线，请检查应用访问权限（HTTP 403）';
    if (status === '429') return 'X 时间线请求过于频繁，请稍后刷新（HTTP 429）';
    return status ? `X 时间线请求失败（HTTP ${status}）` :
      /timeout|超时/i.test(rawMessage) ? 'X 时间线请求超时' : '暂时无法读取 X 时间线';
  }

  async refreshFeed(feed: 'forYou' | 'following', source: 'initial' | 'refresh' = 'refresh'): Promise<void> {
    if (this.session.authMethod === 'oauth' && feed !== 'following') return;
    const index = feed === 'forYou' ? 0 : 1;
    const request = ++this.feedRequests[index];
    const generation = this.accountGeneration;
    this.setFeedPhase(feed, 'loading');
    this.notify();

    if (this.session.mode !== 'live') {
      setTimeout(() => {
        if (generation === this.accountGeneration && request === this.feedRequests[index]) {
          this.setFeedPhase(feed, 'idle');
          this.notify();
        }
      }, 320);
      return;
    }

    try {
      const result = await xPublicApi.getFollowingTimeline(this.session.userId);
      if (generation !== this.accountGeneration || request !== this.feedRequests[index]) return;
      this.followingTweets = result.tweets;
      this.followingCursor = result.nextCursor || '';
      const phase: XFeedPhase = result.tweets.length > 0 ? 'ready' : 'empty';
      this.setFeedPhase(feed, phase);
      this.setFeedError(feed, '');
      this.logFeed(source, feed, phase, result.tweets.length);
    } catch (err) {
      if (generation !== this.accountGeneration || request !== this.feedRequests[index]) return;
      const message = this.timelineError(err as Error);
      const status = /HTTP (\d{3})/.exec(message);
      this.setFeedError(feed, message);
      this.setFeedPhase(feed, 'error');
      this.logFeed(source, feed, status ? 'error_' + status[1] : 'error', 0);
      this.showToast(message);
    }
    this.notify();
  }

  async loadMoreFeed(feed: 'forYou' | 'following'): Promise<void> {
    const index = 1;
    const cursor = this.followingCursor;
    if (feed !== 'following' || this.session.authMethod !== 'oauth' ||
      !cursor || this.followingPhase === 'loading' || this.loadingMoreFeeds[index]) return;

    const generation = this.accountGeneration;
    const revision = this.feedRequests[index];
    this.loadingMoreFeeds[index] = true;
    this.notify();
    try {
      const result = await xPublicApi.getFollowingTimeline(this.session.userId, cursor);
      if (generation !== this.accountGeneration || revision !== this.feedRequests[index]) return;
      this.followingTweets = this.mergeUniqueTweets(this.followingTweets, result.tweets);
      this.followingCursor = result.nextCursor && result.nextCursor !== cursor ? result.nextCursor : '';
      this.setFeedError(feed, '');
    } catch (err) {
      if (generation === this.accountGeneration && revision === this.feedRequests[index]) {
        this.setFeedError(feed, this.timelineError(err as Error));
      }
    } finally {
      if (generation === this.accountGeneration) {
        this.loadingMoreFeeds[index] = false;
        this.notify();
      }
    }
  }

  private mergeUniqueTweets(existing: XTweet[], incoming: XTweet[]): XTweet[] {
    const ids: Set<string> = new Set<string>();
    const out: XTweet[] = [];
    for (let i = 0; i < existing.length; i++) {
      ids.add(existing[i].id);
      out.push(existing[i]);
    }
    for (let j = 0; j < incoming.length; j++) {
      if (!ids.has(incoming[j].id)) {
        ids.add(incoming[j].id);
        out.push(incoming[j]);
      }
    }
    return out;
  }

  private updateTweetAcrossLists(tweetId: string, updater: (t: XTweet) => XTweet): void {
    const applyList = (arr: XTweet[]): XTweet[] => {
      let changed = false;
      const next: XTweet[] = [];
      for (let i = 0; i < arr.length; i++) {
        if (arr[i].id === tweetId) {
          next.push(updater(cloneTweet(arr[i])));
          changed = true;
        } else {
          next.push(arr[i]);
        }
      }
      return changed ? next : arr;
    };

    this.forYouTweets = applyList(this.forYouTweets);
    this.followingTweets = applyList(this.followingTweets);
    this.searchTweets = applyList(this.searchTweets);
    this.bookmarks = applyList(this.bookmarks);
    this.detailStates.forEach((state: XDetailState, key: string) => {
      const replies = applyList(state.replies);
      const ancestors = applyList(state.ancestors);
      const isFocal = state.tweet.id === tweetId;
      if (isFocal || replies !== state.replies || ancestors !== state.ancestors) {
        const next = this.copyDetail(state);
        next.replies = replies;
        next.ancestors = ancestors;
        if (isFocal) next.tweet = updater(cloneTweet(state.tweet));
        this.detailStates.set(key, next);
      }
    });
    this.profileStates.forEach((state: XProfileState, key: string) => {
      const tweets = applyList(state.tweets);
      if (tweets !== state.tweets) {
        const next = this.copyProfile(state);
        next.tweets = tweets;
        this.profileStates.set(key, next);
      }
    });
  }

  private copyDetail(s: XDetailState): XDetailState {
    return {
      tweetId: s.tweetId,
      tweet: s.tweet,
      replies: s.replies,
      ancestors: s.ancestors,
      isLoading: s.isLoading,
      deleted: s.deleted
    };
  }

  private copyProfile(s: XProfileState): XProfileState {
    return {
      key: s.key,
      user: s.user,
      tweets: s.tweets,
      tab: s.tab,
      isLoading: s.isLoading,
      notFound: s.notFound
    };
  }

  private copyUser(u: XUser): XUser {
    return {
      id: u.id,
      name: u.name,
      screenName: u.screenName,
      avatarUrl: u.avatarUrl,
      bannerUrl: u.bannerUrl,
      bio: u.bio,
      location: u.location,
      website: u.website,
      joinedDate: u.joinedDate,
      verified: u.verified,
      verifiedType: u.verifiedType,
      followersCount: u.followersCount,
      followingCount: u.followingCount,
      postsCount: u.postsCount,
      isFollowing: u.isFollowing,
      isMe: u.isMe
    };
  }

  // Puts a new reply on top of the detail page of the post it answers, if that page is open.
  private prependDetailReply(parentId: string, reply: XTweet): void {
    const state = this.detailStates.get(parentId);
    if (!state) return;
    const next = this.copyDetail(state);
    next.replies = [reply, ...state.replies.filter((t: XTweet) => t.id !== reply.id)];
    this.detailStates.set(parentId, next);
  }

  private removeTweetEverywhere(tweetId: string): void {
    const keep = (t: XTweet): boolean => t.id !== tweetId;
    this.forYouTweets = this.forYouTweets.filter(keep);
    this.followingTweets = this.followingTweets.filter(keep);
    this.bookmarks = this.bookmarks.filter(keep);
    this.searchTweets = this.searchTweets.filter(keep);
    this.detailStates.forEach((state: XDetailState, key: string) => {
      const next = this.copyDetail(state);
      next.replies = state.replies.filter(keep);
      next.ancestors = state.ancestors.filter(keep);
      if (state.tweet.id === tweetId) next.deleted = true;
      this.detailStates.set(key, next);
    });
    this.profileStates.forEach((state: XProfileState, key: string) => {
      const next = this.copyProfile(state);
      next.tweets = state.tweets.filter(keep);
      this.profileStates.set(key, next);
    });
  }

  async toggleLike(tweet: XTweet): Promise<void> {
    if (this.oauthReadOnly('点赞')) return;
    const targetLiked = !tweet.isLiked;
    this.updateTweetAcrossLists(tweet.id, (t: XTweet) => {
      t.isLiked = targetLiked;
      t.likeCount = Math.max(0, t.likeCount + (targetLiked ? 1 : -1));
      return t;
    });
    this.notify();

  }

  async toggleRepost(tweet: XTweet): Promise<void> {
    if (this.oauthReadOnly('转帖')) return;
    const targetReposted = !tweet.isReposted;
    this.updateTweetAcrossLists(tweet.id, (t: XTweet) => {
      t.isReposted = targetReposted;
      t.repostCount = Math.max(0, t.repostCount + (targetReposted ? 1 : -1));
      return t;
    });
    this.showToast(targetReposted ? '已转帖' : '已取消转帖');
    this.notify();

  }

  async toggleBookmark(tweet: XTweet): Promise<void> {
    if (this.oauthReadOnly('操作书签')) return;
    const targetBookmarked = !tweet.isBookmarked;
    this.updateTweetAcrossLists(tweet.id, (t: XTweet) => {
      t.isBookmarked = targetBookmarked;
      t.bookmarkCount = Math.max(0, t.bookmarkCount + (targetBookmarked ? 1 : -1));
      return t;
    });

    if (targetBookmarked) {
      const updated = cloneTweet(tweet);
      updated.isBookmarked = true;
      this.bookmarks = [updated, ...this.bookmarks.filter((b: XTweet) => b.id !== tweet.id)];
      this.showToast('已添加到书签');
    } else {
      this.bookmarks = this.bookmarks.filter((b: XTweet) => b.id !== tweet.id);
      this.showToast('已从书签移除');
    }
    this.notify();

  }

  votePoll(tweet: XTweet, optionIndex: number): void {
    if (this.oauthReadOnly('投票')) return;
    if (!tweet.poll || tweet.poll.votedIndex >= 0 || tweet.poll.closed) {
      return;
    }
    this.updateTweetAcrossLists(tweet.id, (t: XTweet) => {
      if (t.poll) {
        const nextOpts: XPollOption[] = [];
        for (let i = 0; i < t.poll.options.length; i++) {
          const opt = t.poll.options[i];
          nextOpts.push({
            index: opt.index,
            label: opt.label,
            votes: opt.index === optionIndex ? opt.votes + 1 : opt.votes
          });
        }
        t.poll = {
          id: t.poll.id,
          options: nextOpts,
          totalVotes: t.poll.totalVotes + 1,
          votedIndex: optionIndex,
          endsAtLabel: t.poll.endsAtLabel,
          closed: t.poll.closed
        };
      }
      return t;
    });
    this.showToast('投票已提交');
    this.notify();
  }

  async publishTweet(
    text: string,
    localMediaUris: string[],
    pollOptions: string[],
    replyTo?: XTweet,
    quoteTweet?: XTweet
  ): Promise<boolean> {
    if (this.oauthReadOnly('发布帖子')) return false;
    const cleanText = text.trim();
    if (cleanText.length === 0 && localMediaUris.length === 0) {
      this.showToast('请输入内容或选择图片');
      return false;
    }

    const mediaItems: XMediaItem[] = [];
    for (let i = 0; i < localMediaUris.length; i++) {
      mediaItems.push({
        id: `local_${Date.now()}_${i}`,
        type: 'photo',
        url: localMediaUris[i],
        previewUrl: localMediaUris[i],
        width: 1080,
        height: 1080,
        durationMs: 0,
        altText: ''
      });
    }

    let quotedPayload: XQuotedTweet | undefined = undefined;
    if (quoteTweet) {
      quotedPayload = {
        id: quoteTweet.id,
        author: quoteTweet.author,
        text: quoteTweet.text,
        createdAt: quoteTweet.createdAt,
        media: quoteTweet.media
      };
    }

    const newTweet: XTweet = {
      id: `local_${Date.now()}`,
      author: this.currentUser,
      text: cleanText,
      createdAt: '刚刚',
      createdAtIso: new Date().toISOString(),
      media: mediaItems,
      quotedTweet: quotedPayload,
      repostedBy: '',
      replyToHandle: replyTo ? replyTo.author.screenName : '',
      replyToTweetId: replyTo ? replyTo.id : '',
      replyCount: 0,
      repostCount: 0,
      likeCount: 0,
      bookmarkCount: 0,
      viewCount: 1,
      isLiked: false,
      isReposted: false,
      isBookmarked: false,
      isPinned: false,
      sourceUrl: `https://x.com/${this.currentUser.screenName}/status/${Date.now()}`
    };

    if (pollOptions.length >= 2) {
      const opts: XPollOption[] = [];
      for (let j = 0; j < pollOptions.length; j++) {
        opts.push({ index: j, label: pollOptions[j], votes: 0 });
      }
      newTweet.poll = {
        id: `poll_${Date.now()}`,
        options: opts,
        totalVotes: 0,
        votedIndex: -1,
        endsAtLabel: '剩余 1 天',
        closed: false
      };
    }

    if (replyTo) {
      this.updateTweetAcrossLists(replyTo.id, (t: XTweet) => {
        t.replyCount = t.replyCount + 1;
        return t;
      });
      this.prependDetailReply(replyTo.id, newTweet);
      this.showToast('回复已发布');
    } else {
      this.forYouTweets = [newTweet, ...this.forYouTweets];
      this.followingTweets = [newTweet, ...this.followingTweets];
      this.currentUser.postsCount = this.currentUser.postsCount + 1;
      this.showToast('帖子已发布');
    }
    this.notify();
    return true;
  }

  async deleteTweet(tweet: XTweet): Promise<void> {
    if (this.oauthReadOnly('删除帖子')) return;
    this.removeTweetEverywhere(tweet.id);
    this.showToast('已删除帖子');
  }

  detailFor(tweetId: string): XDetailState | undefined {
    return this.detailStates.get(tweetId);
  }

  // A fresh map on every call, so a page holding it in @State sees each change.
  detailSnapshot(): Map<string, XDetailState> {
    return new Map<string, XDetailState>(this.detailStates);
  }

  // Each call counts one detail page; pair it with closeTweetDetail(tweet.id) when that page leaves the stack.
  async openTweetDetail(tweet: XTweet): Promise<void> {
    const id = tweet.id;
    this.detailRefs.set(id, (this.detailRefs.get(id) ?? 0) + 1);
    const existing = this.detailStates.get(id);
    this.detailStates.set(id, {
      tweetId: id,
      tweet: cloneTweet(tweet),
      replies: existing ? existing.replies :
        this.session.authMethod === 'oauth' ? [] : buildPreviewReplies(this.previewUsers, id),
      ancestors: [],
      isLoading: false,
      deleted: false
    });
    this.notify();
  }

  // Called when a detail page leaves the stack. No notify: no page shows the entry any more, and a
  // re-render now could blank the page during its exit transition.
  closeTweetDetail(tweetId: string): void {
    const refs = (this.detailRefs.get(tweetId) ?? 0) - 1;
    if (refs > 0) {
      this.detailRefs.set(tweetId, refs);
      return;
    }
    this.detailRefs.delete(tweetId);
    this.detailStates.delete(tweetId);
  }

  async loadExplore(): Promise<void> {
    if (this.session.mode !== 'preview') return;
    this.trends = buildPreviewTrends();
    this.explorePhase = 'ready';
    this.notify();
  }

  async executeSearch(query: string, product: 'Top' | 'Latest' | 'People' | 'Media' = 'Top'): Promise<void> {
    const q = query.trim();
    if (q.length === 0) {
      this.searchTweets = [];
      this.searchUsers = [];
      this.notify();
      return;
    }

    if (this.oauthReadOnly('搜索')) {
      this.searchTweets = [];
      this.searchUsers = [];
      this.notify();
      return;
    }

    const updatedHistory = [q, ...this.searchHistory.filter((item: string) => item !== q)].slice(0, 12);
    this.searchHistory = updatedHistory;
    xPrefs.saveSearchHistory(updatedHistory);

    const lower = q.toLowerCase();
    const matchedTweets = this.forYouTweets.filter((t: XTweet) =>
      t.text.toLowerCase().includes(lower) ||
      t.author.name.toLowerCase().includes(lower) ||
      t.author.screenName.toLowerCase().includes(lower)
    );
    this.searchTweets = product === 'Media'
      ? matchedTweets.filter((t: XTweet) => t.media.length > 0)
      : matchedTweets;
    this.searchUsers = this.previewUsers.filter((u: XUser) =>
      u.name.toLowerCase().includes(lower) ||
      u.screenName.toLowerCase().includes(lower) ||
      u.bio.toLowerCase().includes(lower)
    );
    this.notify();
  }

  clearSearchHistory(): void {
    this.searchHistory = [];
    xPrefs.saveSearchHistory([]);
    this.showToast('已清空搜索历史');
    this.notify();
  }

  async sendDM(conversationId: string, text: string): Promise<boolean> {
    if (this.oauthReadOnly('发送私信')) return false;
    const clean = text.trim();
    if (clean.length === 0) {
      return false;
    }

    const now = new Date();
    const hh = now.getHours() < 10 ? `0${now.getHours()}` : `${now.getHours()}`;
    const mm = now.getMinutes() < 10 ? `0${now.getMinutes()}` : `${now.getMinutes()}`;
    const msg: XDMMessage = {
      id: `dm_msg_${Date.now()}`,
      senderId: this.currentUser.id,
      isMine: true,
      text: clean,
      createdAt: `${hh}:${mm}`
    };

    const updated: XDMConversation[] = [];
    for (let i = 0; i < this.dmConversations.length; i++) {
      const c = this.dmConversations[i];
      if (c.id === conversationId) {
        updated.push({
          id: c.id,
          peer: c.peer,
          messages: [...c.messages, msg],
          lastMessageText: clean,
          lastMessageTime: '刚刚',
          unreadCount: 0
        });
      } else {
        updated.push(c);
      }
    }
    this.dmConversations = updated;
    this.notify();

    return true;
  }

  // Key of a profile page: the lowercased handle, or the user ID when the handle is unknown.
  profileKey(userOrHandle: XUser | string): string {
    if (typeof userOrHandle === 'string') {
      return userOrHandle.replace(/^@/, '').trim().toLowerCase();
    }
    const handle = userOrHandle.screenName.replace(/^@/, '').trim().toLowerCase();
    return handle.length > 0 ? handle : `#${userOrHandle.id}`;
  }

  profileFor(key: string): XProfileState | undefined {
    return this.profileStates.get(key);
  }

  // A fresh map on every call, so a page holding it in @State sees each change.
  profileSnapshot(): Map<string, XProfileState> {
    return new Map<string, XProfileState>(this.profileStates);
  }

  // Counts one pushed profile page; pair it with releaseUserProfile(key) when that page leaves the stack.
  retainUserProfile(userOrHandle: XUser | string): string {
    const key = this.profileKey(userOrHandle);
    this.profileRefs.set(key, (this.profileRefs.get(key) ?? 0) + 1);
    return key;
  }

  // No notify, for the same reason as closeTweetDetail.
  releaseUserProfile(key: string): void {
    const refs = (this.profileRefs.get(key) ?? 0) - 1;
    if (refs > 0) {
      this.profileRefs.set(key, refs);
      return;
    }
    this.profileRefs.delete(key);
    // The signed-in user's entry also backs the profile tab.
    if (key === this.profileKey(this.currentUser)) return;
    this.profileStates.delete(key);
  }

  private setProfileState(key: string, user: XUser, tweets: XTweet[], tab: XProfileTab, isLoading: boolean,
    notFound: boolean): void {
    this.profileStates.set(key, {
      key: key,
      user: user,
      tweets: tweets,
      tab: tab,
      isLoading: isLoading,
      notFound: notFound
    });
  }

  async openUserProfile(userOrHandle: XUser | string, tab: XProfileTab = 'posts'): Promise<void> {
    const key = this.profileKey(userOrHandle);
    const existing = this.profileStates.get(key);
    if (this.session.authMethod === 'oauth') {
      let oauthUser: XUser;
      if (typeof userOrHandle === 'string') {
        const handle = userOrHandle.replace(/^@/, '');
        const name = handle.toLowerCase();
        oauthUser = this.currentUser.screenName.toLowerCase() === name ? this.currentUser :
          this.followingTweets.find((tweet: XTweet) => tweet.author.screenName.toLowerCase() === name)?.author ||
          unresolvedPublicProfile(handle);
      } else {
        oauthUser = userOrHandle;
      }
      this.setProfileState(key, oauthUser, [], tab, false, false);
      this.notify();
      return;
    }
    let resolvedUser: XUser | undefined = undefined;
    let handle = '';

    if (typeof userOrHandle === 'string') {
      handle = userOrHandle.replace(/^@/, '').trim();
      if (this.currentUser.screenName.toLowerCase() === handle.toLowerCase()) {
        resolvedUser = this.currentUser;
      } else {
        for (let i = 0; i < this.previewUsers.length; i++) {
          if (this.previewUsers[i].screenName.toLowerCase() === handle.toLowerCase()) {
            resolvedUser = this.previewUsers[i];
            break;
          }
        }
      }
      // A profile fetched earlier for this page (for example before a tab switch) is reused.
      if (!resolvedUser && existing && existing.user.id) {
        resolvedUser = existing.user;
      }
    } else {
      resolvedUser = userOrHandle;
      handle = userOrHandle.screenName;
    }

    const shownUser = resolvedUser ?? unresolvedPublicProfile(handle);
    this.setProfileState(key, shownUser, this.filterPreviewProfileTweets(shownUser, tab), tab, false, !shownUser.id);
    this.notify();
  }

  private filterPreviewProfileTweets(user: XUser, tab: XProfileTab): XTweet[] {
    if (tab === 'likes') {
      return this.forYouTweets.filter((t: XTweet) => t.isLiked);
    }
    const authored = this.forYouTweets.filter((t: XTweet) => t.author.id === user.id || t.author.screenName === user.screenName);
    if (tab === 'media') {
      return authored.filter((t: XTweet) => t.media.length > 0);
    }
    return authored;
  }

  async toggleFollow(user: XUser): Promise<void> {
    if (this.oauthReadOnly('关注或取消关注')) return;
    // A placeholder for a profile X did not return has no ID to follow.
    if (user.isMe || !user.id) {
      return;
    }
    const nextFollowing = !user.isFollowing;
    const previousFollowers = user.followersCount;
    user.isFollowing = nextFollowing;
    user.followersCount = Math.max(0, previousFollowers + (nextFollowing ? 1 : -1));
    this.setFollowStateInProfiles(user.id, nextFollowing, user.followersCount);
    this.showToast(nextFollowing ? `已关注 @${user.screenName}` : `已取消关注 @${user.screenName}`);
    this.notify();

  }

  // Profile pages hold their own user object; keep their follow button and count in step.
  private setFollowStateInProfiles(userId: string, following: boolean, followersCount: number): void {
    this.profileStates.forEach((state: XProfileState, key: string) => {
      if (state.user.id !== userId) return;
      const next = this.copyProfile(state);
      next.user = this.copyUser(state.user);
      next.user.isFollowing = following;
      next.user.followersCount = followersCount;
      this.profileStates.set(key, next);
    });
  }

  findTweetById(tweetId: string): XTweet | undefined {
    for (let i = 0; i < this.forYouTweets.length; i++) {
      if (this.forYouTweets[i].id === tweetId) {
        return this.forYouTweets[i];
      }
    }
    for (let j = 0; j < this.followingTweets.length; j++) {
      if (this.followingTweets[j].id === tweetId) {
        return this.followingTweets[j];
      }
    }
    return undefined;
  }
}

export const xStore = new XStore();
