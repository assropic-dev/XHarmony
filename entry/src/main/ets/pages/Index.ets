import { common, Configuration, ConfigurationConstant, EnvironmentCallback } from '@kit.AbilityKit';
import {
  KeyboardAvoidMode as PageKeyboardAvoidMode,
  curves,
  promptAction,
  uiMaterial
} from '@kit.ArkUI';
import { HdsSideBar } from '@kit.UIDesignKit';
import { XOAuthAccountView } from '../views/XOAuthAccountView';
import { openXSystemBrowser, xOAuth } from '../services/XOAuthService';
import { xPublicApi } from '../services/XPublicApiService';
import { pasteboard } from '@kit.BasicServicesKit';
import {
  ComposeTarget,
  createEmptyUser,
  LIGHTBOX_ORIGIN_KEY,
  LightboxPayload,
  MainTabIndex,
  VideoPlayerPayload,
  XDetailState,
  XDMConversation,
  XFeedPhase,
  XLoadPhase,
  XMediaItem,
  XNotification,
  XProfileState,
  XProfileTab,
  XQuotedTweet,
  XSessionState,
  XTrendItem,
  XTweet,
  XUser,
  XRect
} from '../models/XModels';
import {
  applyWindowSystemBarTheme,
  buildXCustomTheme,
  createImmersiveMaterialInstance,
  detectSystemIsDark,
  LIGHT_COLORS,
  themeVeilColor,
  XColors,
  XThemeMode
} from '../theme/XTheme';
import {
  createDefaultProxyConfig,
  XProxyApplyResult,
  XProxyConfig
} from '../services/XProxyService';
import { StoreListener, xStore } from '../data/XStore';
import { windowInsetVp, XHdsListCard } from '../components/XHdsAdapters';
import { XLuminousIconButton } from '../components/XLuminousEffects';
import { HomeView } from '../views/HomeView';
import { ExploreView } from '../views/ExploreView';
import { isSystemNotificationActor, NotificationsView } from '../views/NotificationsView';
import { DMChatOverlay, MessagesView } from '../views/MessagesView';
import { ProfileView } from '../views/ProfileView';
import {
  BookmarksOverlay,
  ComposeOverlay,
  MediaLightboxOverlay,
  TweetDetailOverlay,
  VideoPlayerOverlay
} from '../views/TweetAndComposeOverlays';
import {
  SettingsOverlay,
  SideDrawerPanel,
  WelcomeGatewayOverlay
} from '../views/AccountAndSystemOverlays';
import { ProxyOverlay, proxyStatusLabel } from '../views/ProxyOverlay';

// Drawer glass: blur radius, saturation boost, opacity (hex) of the page colour laid over it, and the width (vp) of
// its edge highlight. HDS dims the content (scrim) under the drawer too, so the light glass lifts the blurred
// backdrop back towards white instead of laying a thicker veil.
const DRAWER_GLASS_BLUR_RADIUS: number = 24;
const DRAWER_GLASS_SATURATION: number = 1.8;
const DRAWER_GLASS_VEIL_ALPHA_LIGHT: string = '8C';
const DRAWER_GLASS_BRIGHTNESS_LIGHT: number = 1.18;
const DRAWER_GLASS_VEIL_ALPHA_DARK: string = 'A6';
const DRAWER_GLASS_RIM_WIDTH: number = 1;
const RESERVED_X_PATHS: string[] = [
  'home', 'explore', 'notifications', 'messages', 'settings',
  'i', 'intent', 'search', 'compose', 'bookmarks', 'login', 'logout', 'tos', 'privacy'
];

@Entry
@Component
struct Index {
  @StorageProp('xWindowInsets') private windowInsets: Padding = { top: 0, bottom: 0, left: 0, right: 0 };
  @StorageProp('systemColorMode') @Watch('onSystemColorModeChanged') systemColorMode: number =
    ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
  @StorageProp('xOAuthRevision') @Watch('onOAuthStateChanged') private oauthRevision: number = 0;
  @State private oauthProfileBusy: boolean = false;
  @State private oauthProfileError: string = '';
  private appliedOAuthVersion: number = -1;
  private displayedOAuthReturn: number = 0;
  private loadingOAuthVersion: number = -1;
  @StorageProp('deepLinkSeq') @Watch('onDeepLinkSeqChanged') deepLinkSeq: number = 0;

  @State private colors: XColors = LIGHT_COLORS;
  @State private themeMode: XThemeMode = 'system';
  @State private immersiveEnabled: boolean = true;
  @State private activeTab: MainTabIndex = 0;

  @State private showWelcome: boolean = true;
  @State private session: XSessionState = xStore.session;
  @Provide('xReadOnlyTimeline') private oauthTimelineOnly: boolean = false;
  @State private currentUser: XUser = xStore.currentUser;
  @State private forYouTweets: XTweet[] = [];
  @State private followingTweets: XTweet[] = [];
  @State private forYouPhase: XFeedPhase = 'idle';
  @State private followingPhase: XFeedPhase = 'idle';
  @State private loadingMoreFeeds: boolean[] = [false, false];

  @State private trends: XTrendItem[] = [];
  @State private searchHistory: string[] = [];
  @State private searchTweets: XTweet[] = [];
  @State private searchUsers: XUser[] = [];
  // `${seq}#${query}`: ExploreView runs the search, and the sequence lets the same query be sent again.
  @State private pendingExploreQuery: string = '';
  private exploreQuerySeq: number = 0;
  @State private explorePhase: XLoadPhase = 'idle';

  @State private notifications: XNotification[] = [];
  @State private notificationsPhase: XLoadPhase = 'idle';
  @State private notificationsRefreshSeq: number = 0;
  private notificationsVisited: boolean = false;
  @State private dmConversations: XDMConversation[] = [];
  @State private bookmarks: XTweet[] = [];

  // Each stacked detail / profile page reads its own entry (XStore.detailFor / profileFor).
  @State private detailStates: Map<string, XDetailState> = new Map<string, XDetailState>();
  @State private profileStates: Map<string, XProfileState> = new Map<string, XProfileState>();
  @State private myProfileTweets: XTweet[] = [];
  @State private isLoadingProfile: boolean = false;
  // Tab selected in the 我的 page, so returning to it reloads what it shows.
  private myProfileTab: XProfileTab = 'posts';

  @State private showDrawer: boolean = false;
  @State private availableWidth: number = 360;
  private readonly tabBarHeight: number = 56;
  @State @Watch('onDockVisibilityChanged') private fabHiddenByScroll: boolean = false;
  @State private dockMaskHidden: boolean = false;
  @State private proxyConfig: XProxyConfig = createDefaultProxyConfig();
  @State private proxyStatus: XProxyApplyResult = xStore.proxyStatus;

  @State private repostSheetTweet: XTweet | undefined = undefined;
  @State private showRepostSheet: boolean = false;
  @State private menuSheetTweet: XTweet | undefined = undefined;
  @State private showMenuSheet: boolean = false;
  @State private menuConfirmDelete: boolean = false;

  private navPathStack: NavPathStack = new NavPathStack();
  private priorEditorKeyboardMode?: PageKeyboardAvoidMode;
  private nativeTabsController: TabsController = new TabsController();
  private lastToastShown: string = '';
  private envCallbackId: number = -1;
  private cachedDockMaterialKey: string = '';
  private cachedDockMaterial: uiMaterial.ImmersiveMaterial | undefined = undefined;

  private bindTabScroller(_tabIndex: number, _scroller: Scroller): void {
  }

  // The fade behind the Dock is the opaque page colour: white in light, black in dark, the dim blue in dim.
  // It is drawn apart from the bar, so it is cleared while the Dock is scrolled away.
  private dockMaskColor(): ResourceColor {
    return themeVeilColor(this.colors, this.dockMaskHidden ? '00' : 'FF');
  }

  // Scrolling the feed down slides the floating Dock out (with the compose button), scrolling up or
  // switching tabs brings it back.
  onDockVisibilityChanged(): void {
    const hidden = this.fabHiddenByScroll;
    const distance = this.tabBarHeight + windowInsetVp(this.getUIContext(), this.windowInsets.bottom) + 24;
    const translate: TranslateOptions = { x: 0, y: hidden ? distance : 0 };
    this.getUIContext().animateTo({ duration: hidden ? 220 : 280, curve: hidden ? Curve.FastOutLinearIn :
      Curve.LinearOutSlowIn }, () => {
      this.dockMaskHidden = hidden;
      try {
        this.nativeTabsController.setTabBarTranslate(translate);
        this.nativeTabsController.setTabBarOpacity(hidden ? 0 : 1);
      } catch (_err) {
      }
    });
  }

  private getDockSystemMaterial(): uiMaterial.ImmersiveMaterial | undefined {
    const key = `${this.colors.mode}_${this.immersiveEnabled}`;
    if (this.cachedDockMaterialKey === key) {
      return this.cachedDockMaterial;
    }
    this.cachedDockMaterialKey = key;
    // No colour inversion: it re-tints icons and labels from whatever scrolls behind the Dock, which reads as
    // flicker. Instead the glass is tinted with the translucent page colour, so the theme's icon colours stay
    // legible over bright (or, in light, dark) content.
    this.cachedDockMaterial = createImmersiveMaterialInstance(
      this.immersiveEnabled,
      uiMaterial.ImmersiveStyle.THIN,
      true,
      false,
      themeVeilColor(this.colors, 'B3')
    );
    return this.cachedDockMaterial;
  }

  // The drawer panel is a thin glass like the Dock: a light blur with boosted saturation, tinted with the app theme's
  // page colour, so it follows the app theme rather than the system's light/dark (HDS's own sidebar blur follows the
  // system and is much thicker). A systemMaterial (the Dock's ImmersiveMaterial) does not render inside HdsSideBar.
  private drawerUsesGlass(): boolean {
    return this.immersiveEnabled;
  }

  private drawerGlassEffect(): BackgroundEffectOptions {
    if (!this.drawerUsesGlass()) return { radius: 0 };
    return {
      radius: DRAWER_GLASS_BLUR_RADIUS,
      saturation: DRAWER_GLASS_SATURATION,
      brightness: this.colors.isDark ? 1.0 : DRAWER_GLASS_BRIGHTNESS_LIGHT,
      color: themeVeilColor(this.colors, this.colors.isDark ? DRAWER_GLASS_VEIL_ALPHA_DARK : DRAWER_GLASS_VEIL_ALPHA_LIGHT)
    };
  }

  private storeListener: StoreListener = () => {
    this.syncFromStore();
  };

  onSystemColorModeChanged(): void {
    if (this.systemColorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK) {
      xStore.syncSystemColorMode(true);
    } else if (this.systemColorMode === ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT) {
      xStore.syncSystemColorMode(false);
    }
  }

  onOAuthStateChanged(): void {
    if (xOAuth.returnCount > this.displayedOAuthReturn) {
      this.displayedOAuthReturn = xOAuth.returnCount;
      this.pushUniqueSingletonRoute('oauth_account');
    }
    if (!xOAuth.hasSession()) {
      xStore.deactivateOAuthAccount();
      this.oauthProfileBusy = false;
      this.oauthProfileError = '';
      this.appliedOAuthVersion = -1;
      return;
    }
    if (xOAuth.phase === 'authorized') this.loadOAuthAccount(false);
  }

  private async loadOAuthAccount(force: boolean): Promise<void> {
    const version = xOAuth.sessionVersion;
    if (!xOAuth.hasSession() || this.loadingOAuthVersion === version || (!force && this.appliedOAuthVersion === version)) return;
    this.appliedOAuthVersion = version;
    this.loadingOAuthVersion = version;
    this.oauthProfileBusy = true;
    this.oauthProfileError = '';
    try {
      const saved = xOAuth.cachedViewer();
      const viewer = saved && !force ? saved : await xPublicApi.getViewer();
      if (xOAuth.sessionVersion !== version || !xOAuth.hasSession()) return;
      if (!saved || force) xOAuth.rememberViewer(viewer, version);
      xStore.activateOAuthAccount(viewer, !saved);
      if (this.topRouteName() === 'oauth_account') {
        this.navPathStack.clear();
        this.switchTab(0);
        xStore.showToast('X 已授权，正在读取关注时间线');
      }
    } catch (err) {
      if (xOAuth.sessionVersion !== version) return;
      this.oauthProfileError = err instanceof Error ? err.message : '暂时无法读取授权账号。';
      if (xStore.session.authMethod === 'oauth' && !xOAuth.cachedViewer()) xStore.deactivateOAuthAccount();
    } finally {
      if (this.loadingOAuthVersion === version) {
        this.loadingOAuthVersion = -1;
        this.oauthProfileBusy = false;
      }
    }
  }

  private async signOutAccount(): Promise<void> {
    try {
      await xOAuth.signOut();
      xStore.showToast('本机已退出 X 授权账号');
    } catch (err) {
      xStore.showToast(err instanceof Error ? err.message : '无法完成退出');
    } finally {
      if (!xOAuth.hasSession()) xStore.deactivateOAuthAccount();
    }
  }

  onDeepLinkSeqChanged(): void {
    this.consumePendingDeepLink();
  }

  aboutToAppear(): void {
    const hostCtx = this.getUIContext().getHostContext();
    xStore.init(hostCtx);
    xStore.syncSystemColorMode(detectSystemIsDark(hostCtx));
    xStore.subscribe(this.storeListener);
    this.syncFromStore();
    xOAuth.initialize();
    this.onOAuthStateChanged();
    if (!xOAuth.hasSession()) this.refreshMyProfileTweets('posts');

    try {
      const appCtx = hostCtx?.getApplicationContext();
      if (appCtx) {
        const callback: EnvironmentCallback = {
          onConfigurationUpdated: (config: Configuration): void => {
            if (config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK) {
              xStore.syncSystemColorMode(true);
            } else if (config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT) {
              xStore.syncSystemColorMode(false);
            }
          },
          onMemoryLevel: (_level): void => {
          }
        };
        this.envCallbackId = appCtx.on('environment', callback);
      }
    } catch (_err) {
    }

    setTimeout(() => {
      this.consumePendingDeepLink();
    }, 80);
  }

  aboutToDisappear(): void {
    this.restoreEditorKeyboardMode();
    xStore.unsubscribe(this.storeListener);
    try {
      const appCtx = this.getUIContext().getHostContext()?.getApplicationContext();
      if (appCtx && this.envCallbackId >= 0) {
        appCtx.off('environment', this.envCallbackId);
      }
    } catch (_err) {
    }
  }

  private showSystemToast(msg: string): void {
    if (msg.length === 0) {
      return;
    }
    try {
      this.getUIContext().getPromptAction().openToast({
        message: msg,
        duration: 2200,
        bottom: this.tabBarHeight + 44,
        // The image viewer is a dialog-mode page with a black backdrop that would cover an in-app toast.
        showMode: this.topRouteName() === 'media_lightbox' ? promptAction.ToastShowMode.TOP_MOST :
          promptAction.ToastShowMode.DEFAULT
      }).catch(() => {
      });
    } catch (_err) {
    }
  }

  private syncFromStore(): void {
    this.colors = xStore.colors;
    this.themeMode = xStore.themeMode;
    this.immersiveEnabled = xStore.immersiveEnabled;
    this.showWelcome = xStore.showWelcomeGateway;
    this.oauthTimelineOnly = xStore.session.authMethod === 'oauth';
    this.session = {
      authMethod: xStore.session.authMethod,
      isLoggedIn: xStore.session.isLoggedIn,
      mode: xStore.session.mode,
      userId: xStore.session.userId,
      accountStatusText: xStore.session.accountStatusText,
      forYouError: xStore.session.forYouError,
      followingError: xStore.session.followingError,
      lastError: xStore.session.lastError
    };
    this.currentUser = xStore.currentUser;
    this.forYouTweets = [...xStore.forYouTweets];
    this.followingTweets = [...xStore.followingTweets];
    this.forYouPhase = xStore.forYouPhase;
    this.followingPhase = xStore.followingPhase;
    this.loadingMoreFeeds = [...xStore.loadingMoreFeeds];
    this.trends = [...xStore.trends];
    this.explorePhase = xStore.explorePhase;
    this.searchHistory = [...xStore.searchHistory];
    this.searchTweets = [...xStore.searchTweets];
    this.searchUsers = [...xStore.searchUsers];
    this.notifications = [...xStore.notifications];
    this.notificationsPhase = xStore.notificationsPhase;
    this.dmConversations = [...xStore.dmConversations];
    this.bookmarks = [...xStore.bookmarks];
    this.detailStates = xStore.detailSnapshot();
    this.profileStates = xStore.profileSnapshot();
    const mine = xStore.profileFor(xStore.profileKey(xStore.currentUser));
    this.myProfileTweets = mine && mine.tweets.length > 0 ? [...mine.tweets] : this.computeMyTweets();
    this.isLoadingProfile = mine ? mine.isLoading : false;
    this.proxyConfig = xStore.proxyConfig;
    this.proxyStatus = xStore.proxyStatus;

    if (xStore.toastMessage.length > 0 && xStore.toastMessage !== this.lastToastShown) {
      this.lastToastShown = xStore.toastMessage;
      this.showSystemToast(xStore.toastMessage);
    } else if (xStore.toastMessage.length === 0) {
      this.lastToastShown = '';
    }
  }

  private computeMyTweets(): XTweet[] {
    return xStore.forYouTweets.filter((t: XTweet) =>
      t.author.id === xStore.currentUser.id || t.author.screenName === xStore.currentUser.screenName
    );
  }

  private refreshMyProfileTweets(tab: XProfileTab): void {
    xStore.openUserProfile(xStore.currentUser, tab);
  }

  private detailStateOf(param: Object): XDetailState | undefined {
    const id = param ? (param as XTweet).id : '';
    return id ? this.detailStates.get(id) : undefined;
  }

  private profileStateOf(param: Object): XProfileState | undefined {
    return param ? this.profileStates.get(xStore.profileKey(param as XUser)) : undefined;
  }

  // ---- Multi-Tier Navigation Helpers (Navigation + NavPathStack) ----

  private topRouteName(): string {
    const all = this.navPathStack.getAllPathName();
    return all.length > 0 ? all[all.length - 1] : '';
  }

  private restoreEditorKeyboardMode(): void {
    if (this.priorEditorKeyboardMode !== undefined) {
      this.getUIContext().setKeyboardAvoidMode(this.priorEditorKeyboardMode);
      this.priorEditorKeyboardMode = undefined;
    }
  }

  private syncEditorKeyboardMode(): void {
    const route = this.topRouteName();
    if (route !== 'compose' && route !== 'dm_chat' && route !== 'tweet_detail') {
      this.restoreEditorKeyboardMode();
    } else if (this.priorEditorKeyboardMode === undefined) {
      const ui = this.getUIContext();
      this.priorEditorKeyboardMode = ui.getKeyboardAvoidMode();
      ui.setKeyboardAvoidMode(PageKeyboardAvoidMode.RESIZE);
    }
  }

  private popCurrentRoute(): void {
    if (this.navPathStack.size() > 0) {
      this.navPathStack.pop();
    }
  }

  private pushUniqueSingletonRoute(routeName: string): void {
    if (this.topRouteName() === routeName) {
      return;
    }
    this.navPathStack.pushPathByName(routeName, null);
  }

  private pushProxyPage(): void {
    this.pushUniqueSingletonRoute('proxy');
  }

  private pushSettingsPage(): void {
    this.pushUniqueSingletonRoute('settings');
  }

  // BookmarksOverlay loads the list itself when it appears.
  private pushBookmarksPage(): void {
    this.pushUniqueSingletonRoute('bookmarks');
  }

  private pushLoginPage(): void {
    this.pushUniqueSingletonRoute('oauth_account');
  }

  private openWebPage(address: string): void {
    if (!/^https?:\/\//i.test(address)) return;
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    openXSystemBrowser(context, address).catch(() => xStore.showToast('无法打开系统浏览器'));
  }

  private pushComposePage(target: ComposeTarget): void {
    this.navPathStack.pushPathByName('compose', target);
  }

  private pushLightboxPage(media: XMediaItem[], initialIndex: number): void {
    const origin = AppStorage.get<XRect>(LIGHTBOX_ORIGIN_KEY);
    AppStorage.delete(LIGHTBOX_ORIGIN_KEY);
    const payload: LightboxPayload = { media: media, initialIndex: initialIndex, origin: origin };
    this.navPathStack.pushPathByName('media_lightbox', payload);
  }

  private pushVideoPage(media: XMediaItem, caption: string): void {
    const payload: VideoPlayerPayload = { media: media, caption: caption };
    this.navPathStack.pushPathByName('video_player', payload);
  }

  private pushDMConversationPage(conversationId: string): void {
    this.navPathStack.pushPathByName('dm_chat', conversationId);
  }

  private pushTweetDetailPage(tweet: XTweet): void {
    xStore.openTweetDetail(tweet);
    this.navPathStack.pushPathByName('tweet_detail', tweet);
  }

  private resolveSeedUserForHandle(handle: string): XUser {
    const clean = handle.replace(/^@/, '').trim();
    const lower = clean.toLowerCase();
    for (let i = 0; i < xStore.previewUsers.length; i++) {
      if (xStore.previewUsers[i].screenName.toLowerCase() === lower) {
        return xStore.previewUsers[i];
      }
    }
    for (let j = 0; j < this.forYouTweets.length; j++) {
      if (this.forYouTweets[j].author.screenName.toLowerCase() === lower) {
        return this.forYouTweets[j].author;
      }
    }
    // Placeholder until the profile resolves: not the viewer, and no ID (the handle is not one).
    const stub = createEmptyUser('');
    stub.isMe = false;
    stub.name = `@${clean}`;
    stub.screenName = clean;
    stub.bio = '';
    stub.location = '';
    stub.website = '';
    stub.joinedDate = '';
    return stub;
  }

  private openUserProfileOverlay(userOrHandle: XUser | string): void {
    if (typeof userOrHandle !== 'string' && userOrHandle.isMe && this.navPathStack.size() === 0) {
      this.switchTab(4);
      return;
    }
    const seed = typeof userOrHandle === 'string'
      ? this.resolveSeedUserForHandle(userOrHandle)
      : userOrHandle;
    xStore.retainUserProfile(userOrHandle);
    xStore.openUserProfile(userOrHandle, 'posts');
    this.navPathStack.pushPathByName('user_profile', seed);
  }

  // ---- Browser Deep Link / Scheme Wakeup Router (twitter://, x://, https://x.com/...) ----

  private consumePendingDeepLink(): void {
    const rawUri = AppStorage.get<string>('pendingDeepLinkUri') ?? '';
    if (rawUri.trim().length === 0) {
      return;
    }
    AppStorage.setOrCreate<string>('pendingDeepLinkUri', '');
    this.routeDeepLinkUri(rawUri.trim());
  }

  private extractQueryParam(queryStr: string, key: string): string {
    const pairs = queryStr.split('&');
    for (let i = 0; i < pairs.length; i++) {
      const eq = pairs[i].indexOf('=');
      if (eq > 0) {
        const k = pairs[i].substring(0, eq).trim();
        if (k === key) {
          try {
            return decodeURIComponent(pairs[i].substring(eq + 1).replace(/\+/g, ' '));
          } catch (_e) {
            return pairs[i].substring(eq + 1);
          }
        }
      }
    }
    return '';
  }

  private openTweetByIdFromLink(tweetId: string, screenName: string, fullUrl: string): void {
    const found = xStore.findTweetById(tweetId);
    if (found) {
      this.pushTweetDetailPage(found);
      return;
    }
    const author = screenName.length > 0 ? this.resolveSeedUserForHandle(screenName) : this.currentUser;
    const synthetic: XTweet = {
      id: tweetId,
      author: author,
      text: this.session.isLoggedIn ? '请在 X 中查看此帖子的完整内容。' : `来自外部唤醒链接的帖子 #${tweetId}`,
      createdAt: '刚刚',
      createdAtIso: '',
      media: [],
      repostedBy: '',
      replyToHandle: '',
      replyToTweetId: '',
      replyCount: 0,
      repostCount: 0,
      likeCount: 0,
      bookmarkCount: 0,
      viewCount: 0,
      isLiked: false,
      isReposted: false,
      isBookmarked: false,
      isPinned: false,
      sourceUrl: fullUrl.startsWith('http') ? fullUrl : `https://x.com/${author.screenName || 'i'}/status/${tweetId}`
    };
    this.pushTweetDetailPage(synthetic);
  }

  private routeDeepLinkUri(uri: string): void {
    if (uri.toLowerCase() === 'xharmony-open://authorize') {
      this.pushUniqueSingletonRoute('oauth_account');
      return;
    }
    if (this.showWelcome) {
      xStore.enterPreviewMode();
      this.showWelcome = false;
    }
    this.showDrawer = false;

    const qPos = uri.indexOf('?');
    const basePart = qPos >= 0 ? uri.substring(0, qPos) : uri;
    const queryPart = qPos >= 0 ? uri.substring(qPos + 1) : '';
    const lowUri = uri.toLowerCase();

    // 1. Custom schemes: twitter://... , x://... , xharmony-open://...
    if (lowUri.startsWith('twitter://') || lowUri.startsWith('x://') || lowUri.startsWith('xharmony-open://')) {
      const schemeIdx = basePart.indexOf('://');
      const actionPath = schemeIdx >= 0 ? basePart.substring(schemeIdx + 3).replace(/^\/+|\/+$/g, '').toLowerCase() : '';

      if (actionPath === 'status' || actionPath === 'tweet') {
        const id = this.extractQueryParam(queryPart, 'id') || this.extractQueryParam(queryPart, 'status_id');
        if (id.length > 0) {
          this.openTweetByIdFromLink(id, '', uri);
          return;
        }
      }
      if (actionPath === 'user' || actionPath === 'profile') {
        const sn = this.extractQueryParam(queryPart, 'screen_name') || this.extractQueryParam(queryPart, 'handle');
        if (sn.length > 0) {
          this.openUserProfileOverlay(sn);
          return;
        }
      }
      if (actionPath === 'post' || actionPath === 'compose' || actionPath === 'intent/tweet') {
        const msg = this.extractQueryParam(queryPart, 'message') || this.extractQueryParam(queryPart, 'text');
        this.pushComposePage({ mode: 'new', initialText: msg });
        return;
      }
      if (actionPath === 'search') {
        const q = this.extractQueryParam(queryPart, 'query') || this.extractQueryParam(queryPart, 'q');
        this.openExploreSearch(q);
        return;
      }
      if (actionPath === 'messages' || actionPath === 'dm') {
        this.navPathStack.clear();
        this.switchTab(3);
        return;
      }
      if (actionPath === 'proxy') {
        this.pushProxyPage();
        return;
      }
      this.navPathStack.clear();
      this.switchTab(0);
      return;
    }

    // 2. HTTPS links: https://x.com/... , https://twitter.com/... , https://t.co/...
    const httpsMatch = basePart.match(/^https?:\/\/([^/]+)(\/.*)?$/i);
    if (!httpsMatch) {
      return;
    }
    const host = httpsMatch[1].toLowerCase();
    const pathStr = (httpsMatch[2] || '/').replace(/\/+$/, '');
    if (host === 't.co') {
      this.openWebPage(uri);
      return;
    }

    const statusMatch = pathStr.match(/^\/([^/]+)\/status\/(\d+)/i);
    if (statusMatch) {
      this.openTweetByIdFromLink(statusMatch[2], statusMatch[1], uri);
      return;
    }
    if (pathStr === '/i/grok') {
      this.openWebPage('https://x.com/i/grok');
      return;
    }
    if (pathStr === '/i/oauth2/authorize') {
      this.pushUniqueSingletonRoute('oauth_account');
      return;
    }
    if (pathStr === '/i/flow/signup' || pathStr === '/signup') {
      this.openWebPage('https://x.com/i/flow/signup');
      return;
    }
    if (pathStr === '/i/flow/login' || pathStr === '/login') {
      this.pushLoginPage();
      return;
    }
    if (pathStr === '/intent/tweet' || pathStr === '/intent/post' || pathStr === '/compose/post') {
      const txt = this.extractQueryParam(queryPart, 'text');
      const linkUrl = this.extractQueryParam(queryPart, 'url');
      const combined = linkUrl.length > 0 ? `${txt} ${linkUrl}`.trim() : txt;
      this.pushComposePage({ mode: 'new', initialText: combined });
      return;
    }
    if (pathStr === '/search' || pathStr === '/explore') {
      const q = this.extractQueryParam(queryPart, 'q');
      this.openExploreSearch(q);
      return;
    }
    if (pathStr.startsWith('/messages')) {
      this.navPathStack.clear();
      this.switchTab(3);
      return;
    }
    if (pathStr === '/i/bookmarks' || pathStr === '/bookmarks') {
      this.pushBookmarksPage();
      return;
    }

    const singleSeg = pathStr.match(/^\/([A-Za-z0-9_]{1,30})$/);
    if (singleSeg) {
      const candidate = singleSeg[1];
      if (!RESERVED_X_PATHS.includes(candidate.toLowerCase())) {
        this.openUserProfileOverlay(candidate);
        return;
      }
    }

    if (pathStr.length > 1 && pathStr !== '/home') {
      this.openWebPage(uri);
    }
  }

  onBackPress(): boolean {
    if (this.showRepostSheet) {
      this.showRepostSheet = false;
      this.repostSheetTweet = undefined;
      return true;
    }
    if (this.showMenuSheet) {
      this.showMenuSheet = false;
      this.menuSheetTweet = undefined;
      this.menuConfirmDelete = false;
      return true;
    }
    if (this.showDrawer) {
      this.showDrawer = false;
      return true;
    }
    if (this.navPathStack.size() > 0) {
      this.navPathStack.pop();
      return true;
    }
    if (!this.showWelcome && this.activeTab !== 0) {
      this.switchTab(0);
      return true;
    }
    return false;
  }

  private copyToClipboard(text: string, hint: string): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboard.getSystemPasteboard().setDataSync(data);
      xStore.showToast(hint);
    } catch (_err) {
      xStore.showToast('复制失败，请重试');
    }
  }

  private quickToggleLightDark(): void {
    const next: XThemeMode = this.colors.isDark ? 'light' : 'dark';
    xStore.setThemeMode(next);
    xStore.showToast(next === 'light' ? '已切换至纯白浅色模式' : '已切换至熄灯纯黑模式');
  }

  private cycleTheme(): void {
    const next: XThemeMode = this.themeMode === 'system'
      ? 'light'
      : this.themeMode === 'light'
        ? 'dim'
        : this.themeMode === 'dim'
          ? 'dark'
          : 'system';
    xStore.setThemeMode(next);
  }

  private switchTab(tabIdx: MainTabIndex): void {
    this.activeTab = tabIdx;
    this.fabHiddenByScroll = false;
    // A real tab change reaches handleTabIndexChanged, which does the per-tab loading once.
    try {
      this.nativeTabsController.changeIndex(tabIdx);
    } catch (_err) {
    }
  }

  private handleHashtagTap(tag: string): void {
    this.openExploreSearch(tag);
  }

  private openExploreSearch(q: string): void {
    this.navPathStack.clear();
    if (q.trim().length > 0) {
      this.exploreQuerySeq++;
      this.pendingExploreQuery = `${this.exploreQuerySeq}#${q}`;
    }
    this.switchTab(1);
  }

  private handleQuotedTap(quoted: XQuotedTweet): void {
    const existing = xStore.findTweetById(quoted.id);
    if (existing) {
      this.pushTweetDetailPage(existing);
    } else {
      const synthetic: XTweet = {
        id: quoted.id,
        author: quoted.author,
        text: quoted.text,
        createdAt: quoted.createdAt,
        createdAtIso: '',
        media: quoted.media,
        repostedBy: '',
        replyToHandle: '',
        replyToTweetId: '',
        replyCount: 0,
        repostCount: 0,
        likeCount: 0,
        bookmarkCount: 0,
        viewCount: 0,
        isLiked: false,
        isReposted: false,
        isBookmarked: false,
        isPinned: false,
        sourceUrl: `https://x.com/${quoted.author.screenName}/status/${quoted.id}`
      };
      this.pushTweetDetailPage(synthetic);
    }
  }

  private openRepostSheet(tweet: XTweet): void {
    this.repostSheetTweet = tweet;
    this.showRepostSheet = true;
  }

  private openMenuSheet(tweet: XTweet): void {
    this.menuSheetTweet = tweet;
    this.menuConfirmDelete = false;
    this.showMenuSheet = true;
  }

  // Black media pages (video player, image viewer) need light status bar content whatever the theme.
  private setDarkPageStatusBar(onDarkPage: boolean): void {
    applyWindowSystemBarTheme(onDarkPage || this.colors.isDark, this.colors.bg);
  }

  private drawerWidth(): number {
    return Math.max(1, Math.min(280, this.availableWidth - 56));
  }

  // Clear under the drawer's own glass (drawerGlassEffect); opaque when immersive effects are off.
  private drawerSurfaceColor(): ResourceColor {
    return this.drawerUsesGlass() ? Color.Transparent : this.colors.bg;
  }

  private drawerType(): SideBarContainerType {
    return this.availableWidth >= 840 ? SideBarContainerType.Embed : SideBarContainerType.Overlay;
  }

  private finishDrawerSwipe(event: GestureEvent): void {
    if (event.offsetX < -48 || event.velocityX < -500) this.showDrawer = false;
  }

  // The OAuth session is read-only, so it gets no compose button. An embedded (wide window) drawer leaves the
  // content usable and keeps the button.
  private shouldShowFloatingActionBar(): boolean {
    return (this.activeTab === 0 || this.activeTab === 4) &&
      !this.showWelcome &&
      !this.oauthTimelineOnly &&
      !(this.showDrawer && this.drawerType() === SideBarContainerType.Overlay);
  }

  private findDMConversation(convId: string): XDMConversation | undefined {
    for (let i = 0; i < this.dmConversations.length; i++) {
      if (this.dmConversations[i].id === convId) {
        return this.dmConversations[i];
      }
    }
    return this.dmConversations.length > 0 ? this.dmConversations[0] : undefined;
  }

  @Builder
  private renderRepostSheetContent() {
    Column({ space: 10 }) {
      if (this.repostSheetTweet !== undefined) {
        XHdsListCard({
          colors: this.colors,
          hasPrefixIcon: true,
          prefixIcon: $r('sys.symbol.repeat'),
          prefixIconColor: this.repostSheetTweet.isReposted ? this.colors.repost : this.colors.textPrimary,
          primaryText: this.repostSheetTweet.isReposted ? '撤销转帖' : '直接转帖',
          primaryTextColor: this.repostSheetTweet.isReposted ? this.colors.repost : this.colors.textPrimary,
          secondaryText: '转发至你的个人时间线',
          onCardClick: () => {
            const target = this.repostSheetTweet;
            this.showRepostSheet = false;
            this.repostSheetTweet = undefined;
            if (target) {
              xStore.toggleRepost(target);
            }
          }
        })

        XHdsListCard({
          colors: this.colors,
          hasPrefixIcon: true,
          prefixIcon: $r('sys.symbol.square_and_pencil'),
          primaryText: '引用帖子',
          secondaryText: '附上你的评论并转发',
          onCardClick: () => {
            const target = this.repostSheetTweet;
            this.showRepostSheet = false;
            this.repostSheetTweet = undefined;
            if (target) {
              this.pushComposePage({ mode: 'quote', targetTweet: target });
            }
          }
        })
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 22, bottom: 24 })
    .backgroundColor(this.immersiveEnabled ? Color.Transparent : this.colors.bgCard)
    .backgroundBlurStyle(
      this.immersiveEnabled ? BlurStyle.COMPONENT_THICK : BlurStyle.NONE,
      {
        colorMode: this.colors.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
        adaptiveColor: AdaptiveColor.DEFAULT,
        policy: BlurStyleActivePolicy.FOLLOWS_WINDOW_ACTIVE_STATE
      }
    )
    .border({
      width: { top: 0.8 },
      color: this.colors.isDark ? this.colors.glassRim : this.colors.glassRimBottom,
      radius: { topLeft: 28, topRight: 28 }
    })
  }

  @Builder
  private renderMenuSheetContent() {
    Column({ space: 8 }) {
      if (this.menuSheetTweet !== undefined && this.menuConfirmDelete) {
        // Deleting cannot be undone, so the sheet asks once more instead of acting on the first tap.
        Text('删除这条帖子？')
          .fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.colors.textPrimary)
          .width('100%').padding({ left: 4, right: 4 })
        Text('删除后无法恢复，帖子会从你的个人资料和 X 上移除。')
          .fontSize(14).fontColor(this.colors.textSecondary)
          .width('100%').padding({ left: 4, right: 4, bottom: 6 })
        XHdsListCard({
          colors: this.colors,
          hasPrefixIcon: true,
          prefixIcon: $r('sys.symbol.trash'),
          prefixIconColor: this.colors.danger,
          primaryText: '删除',
          primaryTextColor: this.colors.danger,
          onCardClick: () => {
            const target = this.menuSheetTweet;
            this.showMenuSheet = false;
            this.menuSheetTweet = undefined;
            this.menuConfirmDelete = false;
            if (target) {
              xStore.deleteTweet(target);
            }
          }
        })
        XHdsListCard({
          colors: this.colors,
          primaryText: '取消',
          onCardClick: () => {
            this.showMenuSheet = false;
            this.menuSheetTweet = undefined;
            this.menuConfirmDelete = false;
          }
        })
      } else if (this.menuSheetTweet !== undefined) {
        XHdsListCard({
          colors: this.colors,
          hasPrefixIcon: true,
          prefixIcon: $r('sys.symbol.link'),
          primaryText: '复制帖子链接',
          onCardClick: () => {
            const url = this.menuSheetTweet?.sourceUrl || '';
            this.showMenuSheet = false;
            this.menuSheetTweet = undefined;
            this.copyToClipboard(url, '已复制帖子链接');
          }
        })

        XHdsListCard({
          colors: this.colors,
          hasPrefixIcon: true,
          prefixIcon: $r('sys.symbol.square_and_pencil'),
          primaryText: '复制帖子正文',
          onCardClick: () => {
            const txt = this.menuSheetTweet?.text || '';
            this.showMenuSheet = false;
            this.menuSheetTweet = undefined;
            this.copyToClipboard(txt, '已复制帖子正文');
          }
        })

        XHdsListCard({
          colors: this.colors,
          hasPrefixIcon: true,
          prefixIcon: $r('sys.symbol.globe_badge_heart'),
          primaryText: '在 X 原网页打开',
          onCardClick: () => {
            const url = this.menuSheetTweet?.sourceUrl || 'https://x.com';
            this.showMenuSheet = false;
            this.menuSheetTweet = undefined;
            this.openWebPage(url);
          }
        })

        if (this.menuSheetTweet.author.isMe) {
          XHdsListCard({
            colors: this.colors,
            hasPrefixIcon: true,
            prefixIcon: $r('sys.symbol.trash'),
            prefixIconColor: this.colors.danger,
            primaryText: '删除帖子',
            primaryTextColor: this.colors.danger,
            onCardClick: () => {
              this.menuConfirmDelete = true;
            }
          })
        }
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 22, bottom: 24 })
    .backgroundColor(this.immersiveEnabled ? Color.Transparent : this.colors.bgCard)
    .backgroundBlurStyle(
      this.immersiveEnabled ? BlurStyle.COMPONENT_THICK : BlurStyle.NONE,
      {
        colorMode: this.colors.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
        adaptiveColor: AdaptiveColor.DEFAULT,
        policy: BlurStyleActivePolicy.FOLLOWS_WINDOW_ACTIVE_STATE
      }
    )
    .border({
      width: { top: 0.8 },
      color: this.colors.isDark ? this.colors.glassRim : this.colors.glassRimBottom,
      radius: { topLeft: 28, topRight: 28 }
    })
  }

  @Builder
  private renderDrawerRim() {
    // Glass edge: a fine highlight along the drawer's open side (borders are dropped once a material applies).
    Column()
      .width(DRAWER_GLASS_RIM_WIDTH)
      .height('100%')
      .backgroundColor(this.colors.glassRim)
      .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  private renderSideBarPanel() {
    Column() {
      this.renderSideBarPanelContent()
    }
    .width('100%').height('100%')
    .padding({ top: this.windowInsets.top, bottom: this.windowInsets.bottom, left: this.windowInsets.left })
    .backgroundEffect(this.drawerGlassEffect())
    .overlay(this.drawerUsesGlass() ? this.renderDrawerRim() : undefined, { align: Alignment.End })
    .accessibilityLevel(this.showDrawer ? 'auto' : 'no-hide-descendants')
    .parallelGesture(PanGesture({ direction: PanDirection.Left, distance: 12 })
      .onActionEnd((event: GestureEvent) => this.finishDrawerSwipe(event)))
  }

  @Builder
  private renderSideBarPanelContent() {
    SideDrawerPanel({
      immersiveEnabled: this.immersiveEnabled,
      colors: this.colors,
      proxyEnabled: this.proxyConfig.enabled,
      proxyMounted: this.proxyStatus.applied,
      currentUser: this.currentUser,
      session: this.session,
      themeMode: this.themeMode,
      onClose: () => { this.showDrawer = false; },
      onOpenProfile: () => { this.switchTab(4); },
      onOpenBookmarks: () => { this.pushBookmarksPage(); },
      onOpenGrok: () => { this.openWebPage('https://x.com/i/grok'); },
      onOpenProxy: () => { this.pushProxyPage(); },
      onOpenSettings: () => { this.pushSettingsPage(); },
      onOpenLogin: () => { this.pushLoginPage(); },
      onOpenAccount: () => { this.pushUniqueSingletonRoute('account_welcome'); },
      onCycleTheme: () => { this.cycleTheme(); }
    })
  }

  @Builder
  private renderSafeTabs() {
    Column() { this.renderMainTabsShell() }
      .width('100%').height('100%')
      .accessibilityLevel(this.showWelcome || (this.showDrawer && this.drawerType() === SideBarContainerType.Overlay)
        ? 'no-hide-descendants' : 'auto')
      .padding({ left: this.showDrawer && this.drawerType() === SideBarContainerType.Embed ? 0 : this.windowInsets.left,
        right: this.windowInsets.right })
      .backgroundColor(this.colors.bg)
  }

  @Builder
  private renderAccountGateway() {
    WelcomeGatewayOverlay({
      colors: this.colors,
      proxyEnabled: this.proxyConfig.enabled,
      onStartLogin: () => { this.pushLoginPage(); },
      onCreateAccount: () => { this.openWebPage('https://x.com/i/flow/signup'); },
      onEnterPreview: () => {
        if (this.topRouteName() === 'account_welcome') this.popCurrentRoute();
        else xStore.enterPreviewMode();
      },
      onToggleTheme: () => { this.quickToggleLightDark(); },
      onOpenProxy: () => { this.pushProxyPage(); }
    })
  }

  @Builder
  private renderMainShell() {
    if (canIUse('SystemCapability.UIDesign.HDSPattern.Standard') &&
      AppStorage.get<boolean>('x_is_device_runtime') === true) {
      HdsSideBar({
        isShowSideBar: this.showDrawer,
        $isShowSideBar: (visible: boolean) => { this.showDrawer = visible; },
        onChange: (visible: boolean) => { this.showDrawer = visible; },
        sideBarPosition: SideBarPosition.Start,
        sideBarContainerType: this.drawerType(),
        sideBarWidth: this.drawerWidth(),
        minSideBarWidth: Math.min(200, this.drawerWidth()),
        maxSideBarWidth: 280,
        contentAreaMask: true,
        // The panel draws its own glass (renderSideBarPanel); HDS's blur would thicken it again.
        isSideBarBlur: false,
        sideBarColor: this.drawerSurfaceColor(),
        contentColor: this.colors.bg,
        scaleContentEnabled: false,
        // Home opens the drawer from its own feed swipe (and uses the swipe on 正在关注 to go back to 为你推荐),
        // so the HDS swipe stays off there to keep one swipe from doing both.
        swipeEnabled: this.activeTab !== 0,
        sideBarPanelBuilder: (): void => { this.renderSideBarPanel(); },
        contentPanelBuilder: (): void => { this.renderSafeTabs(); }
      })
      .width('100%').height('100%').id('accountSidebarHds')
    } else {
      SideBarContainer(this.drawerType()) {
        Column() { this.renderSideBarPanel() }
          .width('100%').height('100%').backgroundColor(this.colors.bg)
        Stack() {
          this.renderSafeTabs()
          if (this.showDrawer && this.drawerType() === SideBarContainerType.Overlay) {
            Column().width('100%').height('100%').backgroundColor(this.colors.overlayScrim)
          }
        }.width('100%').height('100%')
      }
      .width('100%').height('100%')
      .id('accountSidebarArkUI').showSideBar(this.showDrawer).showControlButton(false)
      .sideBarWidth(this.drawerWidth()).minSideBarWidth(Math.min(200, this.drawerWidth())).maxSideBarWidth(280)
      .onChange((visible: boolean) => { this.showDrawer = visible; })
    }
  }

  @Builder
  private renderHomeTab() {
    HomeView({
      colors: this.colors,
      immersiveEnabled: this.immersiveEnabled,
      proxyEnabled: this.proxyConfig.enabled,
      session: this.session,
      currentUser: this.currentUser,
      forYouTweets: this.forYouTweets,
      followingTweets: this.followingTweets,
      forYouPhase: this.forYouPhase,
      followingPhase: this.followingPhase,
      loadingMoreFeeds: this.loadingMoreFeeds,
      onOpenDrawer: () => { this.showDrawer = true; },
      onOpenLogin: () => { this.pushLoginPage(); },
      onOpenGrok: () => { this.openWebPage('https://x.com/i/grok'); },
      onOpenProxy: () => { this.pushProxyPage(); },
      onQuickToggleTheme: () => { this.quickToggleLightDark(); },
      onScrollDirectionChange: (hideFab: boolean) => { this.fabHiddenByScroll = hideFab; },
      onScrollerReady: (scroller: Scroller) => { this.bindTabScroller(0, scroller); },
      onRefreshFeed: (feed) => { xStore.refreshFeed(feed); },
      onLoadMoreFeed: (feed) => { xStore.loadMoreFeed(feed); },
      onTapTweet: (t) => { this.pushTweetDetailPage(t); },
      onTapAuthor: (u) => { this.openUserProfileOverlay(u); },
      onTapReply: (t) => { this.pushComposePage({ mode: 'reply', targetTweet: t }); },
      onTapRepost: (t) => { this.openRepostSheet(t); },
      onTapLike: (t) => { xStore.toggleLike(t); },
      onTapBookmark: (t) => { xStore.toggleBookmark(t); },
      onTapShare: (t) => { this.copyToClipboard(t.sourceUrl, '已复制帖子链接'); },
      onTapMenu: (t) => { this.openMenuSheet(t); },
      onTapMedia: (m, i) => { this.pushLightboxPage(m, i); },
      onTapVideo: (m, t) => { this.pushVideoPage(m, t.text); },
      onTapPollVote: (t, idx) => { xStore.votePoll(t, idx); },
      onTapHashtag: (tag) => { this.handleHashtagTap(tag); },
      onTapMention: (handle) => { this.openUserProfileOverlay(handle); },
      onTapUrl: (url) => { this.openWebPage(url); },
      onTapQuoted: (q) => { this.handleQuotedTap(q); }
    })
  }

  @Builder
  private renderExploreTab() {
    ExploreView({
      colors: this.colors,
      immersiveEnabled: this.immersiveEnabled,
      trends: this.trends,
      searchHistory: this.searchHistory,
      searchTweets: this.searchTweets,
      searchUsers: this.searchUsers,
      explorePhase: this.explorePhase,
      externalSearchRequest: this.pendingExploreQuery,
      onRefreshExplore: (): Promise<void> => xStore.loadExplore(),
      onSearch: (q, tab) => { xStore.executeSearch(q, tab); },
      onClearHistory: () => { xStore.clearSearchHistory(); },
      onToggleFollow: (u) => { xStore.toggleFollow(u); },
      onScrollerReady: (scroller: Scroller) => { this.bindTabScroller(1, scroller); },
      onTapTweet: (t) => { this.pushTweetDetailPage(t); },
      onTapAuthor: (u) => { this.openUserProfileOverlay(u); },
      onTapReply: (t) => { this.pushComposePage({ mode: 'reply', targetTweet: t }); },
      onTapRepost: (t) => { this.openRepostSheet(t); },
      onTapLike: (t) => { xStore.toggleLike(t); },
      onTapBookmark: (t) => { xStore.toggleBookmark(t); },
      onTapShare: (t) => { this.copyToClipboard(t.sourceUrl, '已复制帖子链接'); },
      onTapMenu: (t) => { this.openMenuSheet(t); },
      onTapMedia: (m, i) => { this.pushLightboxPage(m, i); },
      onTapVideo: (m, t) => { this.pushVideoPage(m, t.text); },
      onTapPollVote: (t, idx) => { xStore.votePoll(t, idx); },
      onTapHashtag: (tag) => { this.handleHashtagTap(tag); },
      onTapMention: (handle) => { this.openUserProfileOverlay(handle); },
      onTapUrl: (url) => { this.openWebPage(url); },
      onTapQuoted: (q) => { this.handleQuotedTap(q); }
    })
  }

  @Builder
  private renderNotificationsTab() {
    NotificationsView({
      colors: this.colors,
      immersiveEnabled: this.immersiveEnabled,
      notifications: this.notifications,
      isLoggedIn: this.session.isLoggedIn,
      currentUser: this.currentUser,
      phase: this.notificationsPhase,
      refreshSeq: this.notificationsRefreshSeq,
      onOpenDrawer: () => { this.showDrawer = true; },
      onScrollerReady: (scroller: Scroller) => { this.bindTabScroller(2, scroller); },
      onTapNotification: (n) => {
        // A post notification opens that post (fetched by ID if it is not cached); mentions, replies and
        // quotes are written by the actor, likes and reposts concern the viewer's own post.
        if (n.tweetId.length > 0) {
          const byActor = n.type === 'mention' || n.type === 'reply' || n.type === 'quote';
          this.openTweetByIdFromLink(n.tweetId, byActor ? n.actor.screenName : '', '');
          return;
        }
        if (!isSystemNotificationActor(n.actor)) this.openUserProfileOverlay(n.actor);
      },
      onTapActor: (u) => { this.openUserProfileOverlay(u); }
    })
  }

  @Builder
  private renderMessagesTab() {
    MessagesView({
      colors: this.colors,
      immersiveEnabled: this.immersiveEnabled,
      conversations: this.dmConversations,
      onOpenConversation: (convId: string) => { this.pushDMConversationPage(convId); },
      onOpenWebDM: () => { this.openWebPage('https://x.com/i/chat'); },
      onScrollerReady: (scroller: Scroller) => { this.bindTabScroller(3, scroller); }
    })
  }

  @Builder
  private renderProfileTab() {
    ProfileView({
      colors: this.colors,
      immersiveEnabled: this.immersiveEnabled,
      user: this.currentUser,
      tweets: this.myProfileTweets,
      isLoading: this.isLoadingProfile,
      showBackButton: false,
      onScrollDirectionChange: (hideFab: boolean) => { this.fabHiddenByScroll = hideFab; },
      onScrollerReady: (scroller: Scroller) => { this.bindTabScroller(4, scroller); },
      onSelectTab: (tab) => {
        this.myProfileTab = tab;
        this.refreshMyProfileTweets(tab);
      },
      onOpenEditProfile: () => {
        this.openWebPage('https://x.com/settings/profile');
      },
      onOpenSettings: () => { this.pushSettingsPage(); },
      onOpenBookmarks: () => { this.pushBookmarksPage(); },
      onTapTweet: (t) => { this.pushTweetDetailPage(t); },
      onTapAuthor: (u) => { this.openUserProfileOverlay(u); },
      onTapReply: (t) => { this.pushComposePage({ mode: 'reply', targetTweet: t }); },
      onTapRepost: (t) => { this.openRepostSheet(t); },
      onTapLike: (t) => { xStore.toggleLike(t); },
      onTapBookmark: (t) => { xStore.toggleBookmark(t); },
      onTapShare: (t) => { this.copyToClipboard(t.sourceUrl, '已复制帖子链接'); },
      onTapMenu: (t) => { this.openMenuSheet(t); },
      onTapMedia: (m, i) => { this.pushLightboxPage(m, i); },
      onTapVideo: (m, t) => { this.pushVideoPage(m, t.text); },
      onTapPollVote: (t, idx) => { xStore.votePoll(t, idx); },
      onTapHashtag: (tag) => { this.handleHashtagTap(tag); },
      onTapMention: (handle) => { this.openUserProfileOverlay(handle); },
      onTapUrl: (url) => { this.openWebPage(url); },
      onTapQuoted: (q) => { this.handleQuotedTap(q); }
    })
  }

  private handleTabIndexChanged(idx: number): void {
    const next = idx as MainTabIndex;
    this.activeTab = next;
    this.fabHiddenByScroll = false;
    if (next === 2) {
      // The page loads itself the first time it is built; later visits refresh it once.
      if (this.notificationsVisited) this.notificationsRefreshSeq++;
      this.notificationsVisited = true;
    }
    if (next === 4 && (this.session.isLoggedIn || this.myProfileTweets.length === 0)) {
      this.refreshMyProfileTweets(this.myProfileTab);
    }
  }

  @Builder
  private tabLabel(index: MainTabIndex, title: string, normalIcon: Resource, selectedIcon: Resource) {
    Column({ space: 1 }) {
      if (index === 1) {
        Image(this.activeTab === index ? $r('app.media.ic_x_search_selected') : $r('app.media.ic_x_search_stroke'))
          .width(24).height(24)
          .fillColor(this.activeTab === index ? (this.colors.isDark ? Color.White : Color.Black) : this.colors.textSecondary)
          .id(this.activeTab === index ? 'xhSelectedSearch' : 'xhSearch')
      } else {
        SymbolGlyph(this.activeTab === index ? selectedIcon : normalIcon).fontSize(24)
          .fontColor([this.activeTab === index ? this.colors.textPrimary : this.colors.textSecondary])
      }
      Text(title).fontSize(10).fontWeight(FontWeight.Medium)
        .fontColor(this.activeTab === index ? this.colors.textPrimary : this.colors.textSecondary)
    }
    .width('100%').height('100%').justifyContent(FlexAlign.Center)
    .accessibilityText(title)
    .accessibilitySelected(this.activeTab === index)
  }

  @Builder
  private renderMainTabsShell() {
    Tabs({
      barPosition: BarPosition.End,
      index: this.activeTab,
      controller: this.nativeTabsController
    }) {
      TabContent() {
        this.renderHomeTab()
      }
      .width(LayoutPolicy.matchParent)
      .height(LayoutPolicy.matchParent)
      .tabBar(this.tabLabel(0, '首页', $r('sys.symbol.house'), $r('sys.symbol.house_fill')))

      TabContent() {
        this.renderExploreTab()
      }
      .width(LayoutPolicy.matchParent)
      .height(LayoutPolicy.matchParent)
      .tabBar(this.tabLabel(1, '探索', $r('sys.symbol.magnifyingglass'), $r('sys.symbol.magnifyingglass')))

      TabContent() {
        this.renderNotificationsTab()
      }
      .width(LayoutPolicy.matchParent)
      .height(LayoutPolicy.matchParent)
      .tabBar(this.tabLabel(2, '通知', $r('sys.symbol.bell'), $r('sys.symbol.bell_fill')))

      TabContent() {
        this.renderMessagesTab()
      }
      .width(LayoutPolicy.matchParent)
      .height(LayoutPolicy.matchParent)
      .tabBar(this.tabLabel(3, '私信', $r('sys.symbol.envelope'), $r('sys.symbol.envelope_fill')))

      TabContent() {
        this.renderProfileTab()
      }
      .width(LayoutPolicy.matchParent)
      .height(LayoutPolicy.matchParent)
      .tabBar(this.tabLabel(4, '我的', $r('sys.symbol.person'), $r('sys.symbol.person_fill')))
    }
    .width(LayoutPolicy.matchParent)
    .height(LayoutPolicy.matchParent)
    .vertical(false)
    .scrollable(false)
    .barOverlap(true)
    .barPosition(BarPosition.End)
    .animationMode(AnimationMode.ACTION_FIRST)
    .animationDuration(280)
    .barHeight(this.tabBarHeight)
    .barBackgroundColor(this.immersiveEnabled ? Color.Transparent : this.colors.bgElevated)
    .barFloatingStyle({
      // ArkUI draws a gradient mask through the system gesture area. Its dark default (#99000000) lets post
      // colours show through; in dark themes the mask is a solid background colour instead.
      barBottomMargin: this.windowInsets.bottom ?? 0,
      maskColor: this.dockMaskColor(),
      // The mask normally reaches 16vp above the Dock; 6vp keeps the bottom fade shorter.
      maskHeight: windowInsetVp(this.getUIContext(), this.windowInsets.bottom) + this.tabBarHeight + 6,
      systemMaterial: this.getDockSystemMaterial()
    })
    .divider(null)
    // The Dock highlights the target tab as the switch starts, not after the page animation. With scrollable(false)
    // onAnimationStart may not fire, so a tap on the Dock sets it too; per-tab loading stays in onChange.
    .onTabBarClick((idx: number) => {
      this.activeTab = idx as MainTabIndex;
    })
    .onAnimationStart((_index: number, targetIndex: number) => {
      this.activeTab = targetIndex as MainTabIndex;
    })
    .onChange((idx: number) => {
      this.handleTabIndexChanged(idx);
    })
  }

  /**
   * Official HarmonyOS Multi-Tier Navigation Destination Factory:
   * Every secondary / tertiary screen sits on its own NavDestination layer so edge-swipe & Back pop one layer at a time.
   */
  @Builder
  private renderNavDestination(name: string, param: Object) {
    if (name === 'user_profile') {
      NavDestination() {
        ProfileView({
          colors: this.colors,
          immersiveEnabled: this.immersiveEnabled,
          user: this.profileStateOf(param)?.user ?? (param as XUser),
          tweets: this.profileStateOf(param)?.tweets ?? [],
          isLoading: this.profileStateOf(param)?.isLoading ?? false,
          notFound: this.profileStateOf(param)?.notFound ?? false,
          showBackButton: true,
          onBack: () => { this.popCurrentRoute(); },
          onSelectTab: (tab) => {
            xStore.openUserProfile(xStore.profileFor(xStore.profileKey(param as XUser))?.user ?? (param as XUser), tab);
          },
          onToggleFollow: (u) => { xStore.toggleFollow(u); },
          onTapTweet: (t) => { this.pushTweetDetailPage(t); },
          onTapAuthor: (u) => { this.openUserProfileOverlay(u); },
          onTapReply: (t) => { this.pushComposePage({ mode: 'reply', targetTweet: t }); },
          onTapRepost: (t) => { this.openRepostSheet(t); },
          onTapLike: (t) => { xStore.toggleLike(t); },
          onTapBookmark: (t) => { xStore.toggleBookmark(t); },
          onTapShare: (t) => { this.copyToClipboard(t.sourceUrl, '已复制帖子链接'); },
          onTapMenu: (t) => { this.openMenuSheet(t); },
          onTapMedia: (m, i) => { this.pushLightboxPage(m, i); },
          onTapVideo: (m, t) => { this.pushVideoPage(m, t.text); },
          onTapPollVote: (t, idx) => { xStore.votePoll(t, idx); },
          onTapHashtag: (tag) => { this.handleHashtagTap(tag); },
          onTapMention: (handle) => { this.openUserProfileOverlay(handle); },
          onTapUrl: (url) => { this.openWebPage(url); },
          onTapQuoted: (q) => { this.handleQuotedTap(q); }
        })
      }
      .padding({ left: this.windowInsets.left, right: this.windowInsets.right })
      .expandSafeArea([], [])
      .hideTitleBar(true)
      .backgroundColor(this.colors.bg)
      .width(LayoutPolicy.matchParent)
      .height(LayoutPolicy.matchParent)
      .onBackPressed(() => {
        this.popCurrentRoute();
        return true;
      })
      .onDisAppear(() => {
        if (param) xStore.releaseUserProfile(xStore.profileKey(param as XUser));
      })
    } else if (name === 'tweet_detail') {
      NavDestination() {
        if (param && (param as XTweet).id) {
          TweetDetailOverlay({
            colors: this.colors,
            immersiveEnabled: this.immersiveEnabled,
            tweet: this.detailStateOf(param)?.tweet ?? (param as XTweet),
            replies: this.detailStateOf(param)?.replies ?? [],
            isLoading: this.detailStateOf(param)?.isLoading ?? false,
            currentUser: this.currentUser,
            onClose: () => {
              this.popCurrentRoute();
            },
            canReply: !this.oauthTimelineOnly,
            deleted: this.detailStateOf(param)?.deleted ?? false,
            onQuickReply: (txt: string, target: XTweet): Promise<boolean> =>
              xStore.publishTweet(txt, [], [], target, undefined),
            onTapTweet: (t) => { this.pushTweetDetailPage(t); },
            onTapAuthor: (u) => { this.openUserProfileOverlay(u); },
            onTapReply: (t) => { this.pushComposePage({ mode: 'reply', targetTweet: t }); },
            onTapRepost: (t) => { this.openRepostSheet(t); },
            onTapLike: (t) => { xStore.toggleLike(t); },
            onTapBookmark: (t) => { xStore.toggleBookmark(t); },
            onTapShare: (t) => { this.copyToClipboard(t.sourceUrl, '已复制帖子链接'); },
            onTapMenu: (t) => { this.openMenuSheet(t); },
            onTapMedia: (m, i) => { this.pushLightboxPage(m, i); },
            onTapVideo: (m, t) => { this.pushVideoPage(m, t.text); },
            onTapPollVote: (t, idx) => { xStore.votePoll(t, idx); },
            onTapHashtag: (tag) => { this.handleHashtagTap(tag); },
            onTapMention: (handle) => { this.openUserProfileOverlay(handle); },
            onTapUrl: (url) => { this.openWebPage(url); },
            onTapQuoted: (q) => { this.handleQuotedTap(q); }
          })
        }
      }
      .padding({ left: this.windowInsets.left, right: this.windowInsets.right })
      .expandSafeArea([], [])
      .hideTitleBar(true)
      .backgroundColor(this.colors.bg)
      .width(LayoutPolicy.matchParent)
      .height(LayoutPolicy.matchParent)
      .onShown(() => { this.syncEditorKeyboardMode(); })
      .onHidden(() => { this.syncEditorKeyboardMode(); })
      .onBackPressed(() => {
        this.popCurrentRoute();
        return true;
      })
      // Every way off the stack (back, pop, clear) ends here, so each page releases its own entry once.
      .onDisAppear(() => {
        if (param) xStore.closeTweetDetail((param as XTweet).id);
      })
    } else if (name === 'dm_chat') {
      NavDestination() {
        if (this.findDMConversation(String(param || '')) !== undefined) {
          DMChatOverlay({
            colors: this.colors,
            immersiveEnabled: this.immersiveEnabled,
            conversation: this.findDMConversation(String(param || '')) as XDMConversation,
            onClose: () => { this.popCurrentRoute(); },
            onSendMessage: (convId, text) => { xStore.sendDM(convId, text); }
          })
        }
      }
      .padding({ left: this.windowInsets.left, right: this.windowInsets.right })
      .expandSafeArea([], [])
      .hideTitleBar(true)
      .backgroundColor(this.colors.bg)
      .width(LayoutPolicy.matchParent)
      .height(LayoutPolicy.matchParent)
      .onShown(() => { this.syncEditorKeyboardMode(); })
      .onHidden(() => { this.syncEditorKeyboardMode(); })
      .onBackPressed(() => {
        this.popCurrentRoute();
        return true;
      })
    } else if (name === 'bookmarks') {
      NavDestination() {
        BookmarksOverlay({
          colors: this.colors,
          immersiveEnabled: this.immersiveEnabled,
          bookmarks: this.bookmarks,
          onClose: () => { this.popCurrentRoute(); },
          onTapTweet: (t) => { this.pushTweetDetailPage(t); },
          onTapAuthor: (u) => { this.openUserProfileOverlay(u); },
          onTapReply: (t) => { this.pushComposePage({ mode: 'reply', targetTweet: t }); },
          onTapRepost: (t) => { this.openRepostSheet(t); },
          onTapLike: (t) => { xStore.toggleLike(t); },
          onTapBookmark: (t) => { xStore.toggleBookmark(t); },
          onTapShare: (t) => { this.copyToClipboard(t.sourceUrl, '已复制帖子链接'); },
          onTapMenu: (t) => { this.openMenuSheet(t); },
          onTapMedia: (m, i) => { this.pushLightboxPage(m, i); },
          onTapVideo: (m, t) => { this.pushVideoPage(m, t.text); },
          onTapPollVote: (t, idx) => { xStore.votePoll(t, idx); },
          onTapHashtag: (tag) => { this.handleHashtagTap(tag); },
          onTapMention: (handle) => { this.openUserProfileOverlay(handle); },
          onTapUrl: (url) => { this.openWebPage(url); },
          onTapQuoted: (q) => { this.handleQuotedTap(q); }
        })
      }
      .padding({ left: this.windowInsets.left, right: this.windowInsets.right })
      .expandSafeArea([], [])
      .hideTitleBar(true)
      .backgroundColor(this.colors.bg)
      .width(LayoutPolicy.matchParent)
      .height(LayoutPolicy.matchParent)
      .onBackPressed(() => {
        this.popCurrentRoute();
        return true;
      })
    } else if (name === 'settings') {
      NavDestination() {
        SettingsOverlay({
          colors: this.colors,
          themeMode: this.themeMode,
          immersiveEnabled: this.immersiveEnabled,
          proxyEnabled: this.proxyConfig.enabled,
          proxyMounted: this.proxyStatus.applied,
          proxyStatusText: proxyStatusLabel(this.proxyConfig.enabled, this.proxyStatus),
          session: this.session,
          currentUser: this.currentUser,
          onClose: () => { this.popCurrentRoute(); },
          onChangeTheme: (m) => { xStore.setThemeMode(m); },
          onToggleImmersive: (enabled) => { xStore.setImmersiveEnabled(enabled); },
          onOpenProxy: () => { this.pushProxyPage(); },
          onOpenLogin: () => { this.pushLoginPage(); },
          onLogout: () => { this.signOutAccount(); },
          onClearSearchHistory: () => { xStore.clearSearchHistory(); },
          onOpenWebUrl: (_title, url) => { this.openWebPage(url); }
        })
      }
      .padding({ left: this.windowInsets.left, right: this.windowInsets.right })
      .expandSafeArea([], [])
      .hideTitleBar(true)
      .backgroundColor(this.colors.bg)
      .width(LayoutPolicy.matchParent)
      .height(LayoutPolicy.matchParent)
      .onBackPressed(() => {
        this.popCurrentRoute();
        return true;
      })
    } else if (name === 'proxy') {
      NavDestination() {
        ProxyOverlay({
          colors: this.colors,
          immersiveEnabled: this.immersiveEnabled,
          proxyConfig: this.proxyConfig,
          proxyStatus: this.proxyStatus,
          onClose: () => { this.popCurrentRoute(); },
          onToggleEnabled: (enabled) => { xStore.setProxyEnabled(enabled); },
          onToggleAutoConnect: (auto) => { xStore.setProxyAutoConnect(auto); },
          onChangeRoutingMode: (mode) => { xStore.setProxyRoutingMode(mode); },
          onSelectNode: (nodeId) => { xStore.selectProxyNode(nodeId); },
          onDeleteNode: (nodeId) => { xStore.deleteProxyNode(nodeId); },
          onUpdateGateway: (host, port) => { xStore.updateProxyGateway(host, port); },
          onImportSubUrl: (url) => xStore.importProxySubscription(url),
          onImportYaml: (yaml) => xStore.importProxyYaml(yaml),
          onAddManualNode: (n, proto, host, port, user, pass) => {
            xStore.addManualProxyNode(n, proto, host, port, user, pass);
          },
          onTestConnectivity: () => xStore.testProxyConnectivity(),
          onAutoSelectFastest: () => xStore.autoSelectFastestProxyNode()
        })
      }
      .padding({ left: this.windowInsets.left, right: this.windowInsets.right })
      .expandSafeArea([], [])
      .hideTitleBar(true)
      .backgroundColor(this.colors.bg)
      .width(LayoutPolicy.matchParent)
      .height(LayoutPolicy.matchParent)
      .onBackPressed(() => {
        this.popCurrentRoute();
        return true;
      })
    } else if (name === 'account_welcome') {
      NavDestination() { this.renderAccountGateway() }
        .padding(this.windowInsets)
        .expandSafeArea([], [])
        .hideTitleBar(true)
        .backgroundColor(this.colors.bg)
    } else if (name === 'oauth_account') {
      NavDestination() {
        XOAuthAccountView({
          colors: this.colors, immersiveEnabled: this.immersiveEnabled,
          accountName: this.session.authMethod === 'oauth' ? this.currentUser.name : '',
          accountBusy: this.oauthProfileBusy, accountError: this.oauthProfileError,
          onClose: () => this.popCurrentRoute(),
          onReady: () => { this.navPathStack.clear(); this.switchTab(0); },
          onLoadAccount: () => this.loadOAuthAccount(true),
          onSignOut: () => this.signOutAccount(),
          onCopyCallback: (address: string) => this.copyToClipboard(address, '已复制 HTTPS 回调地址')
        })
      }
      .padding({ left: this.windowInsets.left, right: this.windowInsets.right })
      .expandSafeArea([], [])
      .hideTitleBar(true)
      .backgroundColor(this.colors.bg)
      .width('100%').height('100%')
      .onBackPressed(() => { this.popCurrentRoute(); return true; })
    } else if (name === 'compose') {
      NavDestination() {
        ComposeOverlay({
          colors: this.colors,
          immersiveEnabled: this.immersiveEnabled,
          currentUser: this.currentUser,
          target: (param as ComposeTarget) ?? { mode: 'new' },
          onClose: () => { this.popCurrentRoute(); },
          onSubmit: (txt, media, pollOpts, replyTo, quoteTweet) =>
            xStore.publishTweet(txt, media, pollOpts, replyTo, quoteTweet)
        })
      }
      .padding({ left: this.windowInsets.left, right: this.windowInsets.right })
      .expandSafeArea([], [])
      .hideTitleBar(true)
      .backgroundColor(this.colors.bg)
      .width(LayoutPolicy.matchParent)
      .height(LayoutPolicy.matchParent)
      .onShown(() => { this.syncEditorKeyboardMode(); })
      .onHidden(() => { this.syncEditorKeyboardMode(); })
      .onBackPressed(() => {
        // Like “取消”: ComposeOverlay asks before dropping a draft, then closes the page itself.
        AppStorage.setOrCreate<number>('xComposeCloseRequest', (AppStorage.get<number>('xComposeCloseRequest') ?? 0) + 1);
        return true;
      })
    } else if (name === 'media_lightbox') {
      NavDestination() {
        MediaLightboxOverlay({
          payload: (param as LightboxPayload) ?? { media: [], initialIndex: 0 },
          onClose: () => { this.popCurrentRoute(); },
          onCopyUrl: (url) => { this.copyToClipboard(url, '已复制图片链接'); }
        })
      }
      .mode(NavDestinationMode.DIALOG)
      // The viewer animates itself out of the tapped image; the page adds no slide and no backdrop of its own.
      .systemTransition(NavigationSystemTransitionType.NONE)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      .hideTitleBar(true)
      .backgroundColor(Color.Transparent)
      .width(LayoutPolicy.matchParent)
      .height(LayoutPolicy.matchParent)
      .onShown(() => { this.setDarkPageStatusBar(true); })
      .onHidden(() => { this.setDarkPageStatusBar(false); })
      .onBackPressed(() => {
        // Let the viewer shrink back into the image before the page is popped.
        AppStorage.setOrCreate<number>('xLightboxCloseRequest', (AppStorage.get<number>('xLightboxCloseRequest') ?? 0) + 1);
        return true;
      })
    } else if (name === 'video_player') {
      NavDestination() {
        if (param && (param as VideoPlayerPayload).media) {
          VideoPlayerOverlay({
            media: (param as VideoPlayerPayload).media,
            caption: (param as VideoPlayerPayload).caption || '',
            onClose: () => { this.popCurrentRoute(); }
          })
        }
      }
      .padding(this.windowInsets)
      .expandSafeArea([], [])
      .hideTitleBar(true)
      .backgroundColor('#000000')
      .width(LayoutPolicy.matchParent)
      .height(LayoutPolicy.matchParent)
      .onShown(() => { this.setDarkPageStatusBar(true); })
      .onHidden(() => { this.setDarkPageStatusBar(false); })
      .onBackPressed(() => {
        this.popCurrentRoute();
        return true;
      })
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      WithTheme({
        theme: buildXCustomTheme(this.colors),
        colorMode: this.colors.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT
      }) {
        Stack({ alignContent: Alignment.TopStart }) {
          // Official HarmonyOS Multi-Tier Navigation Stack
          Navigation(this.navPathStack) {
            Stack({ alignContent: Alignment.BottomEnd }) {
              this.renderMainShell()
              if (this.showDrawer && this.drawerType() === SideBarContainerType.Overlay) {
                // The HDS content mask is visual. Its uncovered area dismisses the modal drawer.
                Column().width(Math.max(0, this.availableWidth - this.drawerWidth())).height('100%')
                  .accessibilityLevel('no')
                  .onClick(() => { this.showDrawer = false; })
                  .gesture(PanGesture({ direction: PanDirection.Left, distance: 12 })
                    .onActionEnd((event: GestureEvent) => this.finishDrawerSwipe(event)))
              }

              // Floating Compose FAB on Root Home / Profile Tabs
              if (this.shouldShowFloatingActionBar()) {
                Column() {
                  XLuminousIconButton({
                    iconRes: $r('sys.symbol.plus'),
                    colors: this.colors,
                    immersiveEnabled: this.immersiveEnabled,
                    label: '发帖',
                    circleSize: 52,
                    iconSize: 23,
                    accentFilled: true,
                    onPress: () => {
                      this.pushComposePage({ mode: 'new' });
                    }
                  })
                }
                .padding({ right: this.windowInsets.right, bottom: this.windowInsets.bottom })
                .margin({ right: 18, bottom: this.tabBarHeight + 16 })
                .opacity(this.fabHiddenByScroll ? 0.0 : 1.0)
                .scale({ x: this.fabHiddenByScroll ? 0.72 : 1.0, y: this.fabHiddenByScroll ? 0.72 : 1.0 })
                .translate({ y: this.fabHiddenByScroll ? 28 : 0 })
                .hitTestBehavior(this.fabHiddenByScroll ? HitTestMode.None : HitTestMode.Default)
                .animation({ curve: curves.responsiveSpringMotion(0.30, 0.78) })
                .transition(
                  TransitionEffect.OPACITY.combine(TransitionEffect.scale({ x: 0.7, y: 0.7 }))
                    .animation({ curve: curves.springMotion(0.32, 0.80) })
                )
              }

              // Initial Welcome Gateway (First Launch Only)
              if (this.showWelcome) {
                Column() {
                  this.renderAccountGateway()
                }
                .padding(this.windowInsets)
                .backgroundColor(this.colors.bg)
                .width(LayoutPolicy.matchParent)
                .height(LayoutPolicy.matchParent)
                .transition(
                  TransitionEffect.OPACITY.combine(TransitionEffect.scale({ x: 0.96, y: 0.96 }))
                    .animation({ curve: curves.springMotion(0.32, 0.86) })
                )
              }
            }
            .width(LayoutPolicy.matchParent)
            .height(LayoutPolicy.matchParent)
          }
          .mode(NavigationMode.Stack)
          .titleMode(NavigationTitleMode.Mini)
          .expandSafeArea([], [])
          .hideTitleBar(true)
          .hideToolBar(true)
          .navDestination(this.renderNavDestination)
          .width(LayoutPolicy.matchParent)
          .height(LayoutPolicy.matchParent)
          .backgroundColor(this.colors.bg)

          // Native ArkUI bindSheet anchors for Repost & Tweet Action Menus (Frosted Glass)
          Column()
            .width(0)
            .height(0)
            .bindSheet($$this.showRepostSheet, this.renderRepostSheetContent(), {
              height: SheetSize.FIT_CONTENT,
              dragBar: true,
              showClose: false,
              backgroundColor: Color.Transparent,
              blurStyle: BlurStyle.NONE,
              preferType: SheetType.BOTTOM,
              onDisappear: () => {
                this.repostSheetTweet = undefined;
              }
            })

          Column()
            .width(0)
            .height(0)
            .bindSheet($$this.showMenuSheet, this.renderMenuSheetContent(), {
              height: SheetSize.FIT_CONTENT,
              dragBar: true,
              showClose: false,
              backgroundColor: Color.Transparent,
              blurStyle: BlurStyle.NONE,
              preferType: SheetType.BOTTOM,
              onDisappear: () => {
                this.menuSheetTweet = undefined;
                this.menuConfirmDelete = false;
              }
            })
        }
        .width(LayoutPolicy.matchParent)
        .height(LayoutPolicy.matchParent)
        .backgroundColor(this.colors.bg)
      }

    }
    .width(LayoutPolicy.matchParent)
    .height(LayoutPolicy.matchParent)
    .backgroundColor(this.colors.bg)
    .onAreaChange((_old: Area, area: Area) => {
      const width = Number(area.width);
      if (width <= 0) return;
      const wasEmbedded = this.drawerType() === SideBarContainerType.Embed;
      this.availableWidth = width;
      // A drawer embedded beside the content would suddenly cover it once the window narrows; close it instead.
      if (wasEmbedded && this.showDrawer && this.drawerType() === SideBarContainerType.Overlay) {
        this.showDrawer = false;
      }
    })
  }
}
