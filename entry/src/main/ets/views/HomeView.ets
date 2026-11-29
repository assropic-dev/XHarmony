import { ComponentContent, curves, LengthMetrics } from '@kit.ArkUI';
import {
  XMediaItem,
  XQuotedTweet,
  XSessionState,
  XFeedPhase,
  XTweet,
  XUser
} from '../models/XModels';
import { LIGHT_COLORS, XColors } from '../theme/XTheme';
import { XAvatar } from '../components/XAvatar';
import { XTweetCard } from '../components/XTweetCard';
import { XHdsPageScaffold } from '../components/XHdsAdapters';
import { XLuminousButton } from '../components/XLuminousEffects';

// Logo ⇄ refresh glyph morph: the outgoing mark spins and shrinks away while the incoming one grows in.
const LOGO_MORPH_IN: TransitionEffect = TransitionEffect.OPACITY
  .combine(TransitionEffect.scale({ x: 0.3, y: 0.3 }))
  .combine(TransitionEffect.rotate({ z: 1, angle: -120 }))
  .animation({ duration: 320, curve: curves.springMotion(0.42, 0.82) });

// Home uses the HDS title bar (avatar + logo, gradient blur, no hard edge). The feed tabs are the first row of
// the feed itself, so they scroll away with the posts instead of floating over them; the Dock and compose
// button follow the scroll direction.
const HOME_TABS_ROW: number = 40;
const HOME_SCROLL_TOGGLE_DISTANCE: number = 24;
const FEED_TAB_WIDTH: number = 120;
const FEED_TAB_GAP: number = 28;
const FEED_INDICATOR_WIDTH: number = 56;
// Swipes starting this close to the left screen edge belong to the system back gesture.
const EDGE_SWIPE_EXCLUSION: number = 28;

// First visible row of a feed and how far it is scrolled past the list top, to restore the feed's position.
interface FeedAnchor {
  index: number;
  offset: number;
}

// Empty, zero-height content replaces Refresh's built-in spinner: the header logo shows the only
// (system LoadingProgress) loading indicator.
@Builder
function emptyRefreshContent() {
  Column().width('100%').height(0)
}

@Component
export struct HomeView {
  @State private headerOffset: number = 96;
  @State private tabBottomInset: number = 0;
  @State private pullRefreshing: boolean = false;
  private scrollAccumulated: number = 0;
  private panStartX: number = 0;
  private firstVisibleIndex: number = 0;
  private forYouAnchor: FeedAnchor = { index: 0, offset: 0 };
  private followingAnchor: FeedAnchor = { index: 0, offset: 0 };
  private refreshContent?: ComponentContent<Object>;
  @Prop colors: XColors = LIGHT_COLORS;
  @Prop immersiveEnabled: boolean = true;
  @Prop proxyEnabled: boolean = false;
  @Prop @Watch('onSessionChanged') session: XSessionState;
  @Prop currentUser: XUser;
  @Prop forYouTweets: XTweet[] = [];
  @Prop followingTweets: XTweet[] = [];
  @Prop @Watch('onFeedPhaseChanged') forYouPhase: XFeedPhase = 'idle';
  @Prop @Watch('onFeedPhaseChanged') followingPhase: XFeedPhase = 'idle';
  @Prop loadingMoreFeeds: boolean[] = [false, false];
  private accountKey: string = '';
  private idleCheckPending: boolean = false;

  @State private activeFeed: 'forYou' | 'following' = 'forYou';
  private listScroller: Scroller = new Scroller();

  onOpenDrawer: () => void = () => {};
  onOpenLogin: () => void = () => {};
  onOpenGrok: () => void = () => {};
  onOpenProxy: () => void = () => {};
  onQuickToggleTheme: () => void = () => {};
  onScrollDirectionChange: (scrollingDown: boolean) => void = () => {};
  onScrollerReady: (scroller: Scroller) => void = () => {};
  onRefreshFeed: (feed: 'forYou' | 'following') => void = () => {};
  onLoadMoreFeed: (feed: 'forYou' | 'following') => void = () => {};
  onTapTweet: (tweet: XTweet) => void = () => {};
  onTapAuthor: (user: XUser) => void = () => {};
  onTapReply: (tweet: XTweet) => void = () => {};
  onTapRepost: (tweet: XTweet) => void = () => {};
  onTapLike: (tweet: XTweet) => void = () => {};
  onTapBookmark: (tweet: XTweet) => void = () => {};
  onTapShare: (tweet: XTweet) => void = () => {};
  onTapMenu: (tweet: XTweet) => void = () => {};
  onTapMedia: (media: XMediaItem[], index: number) => void = () => {};
  onTapVideo: (media: XMediaItem, tweet: XTweet) => void = () => {};
  onTapPollVote: (tweet: XTweet, optionIndex: number) => void = () => {};
  onTapHashtag: (tag: string) => void = () => {};
  onTapMention: (handle: string) => void = () => {};
  onTapUrl: (url: string) => void = () => {};
  onTapQuoted: (quoted: XQuotedTweet) => void = () => {};

  aboutToAppear(): void {
    this.refreshContent = new ComponentContent(this.getUIContext(), wrapBuilder(emptyRefreshContent));
    this.onScrollerReady(this.listScroller);
    this.accountKey = this.currentAccountKey();
  }

  aboutToDisappear(): void {
    this.refreshContent?.dispose();
  }

  private currentAccountKey(): string {
    return `${this.session.isLoggedIn}|${this.session.userId}`;
  }

  // Signing in, out or into another account starts again on 为你推荐 (the feed the store loads first); saved
  // positions belong to the previous account's posts.
  private onSessionChanged(): void {
    const key = this.currentAccountKey();
    if (key === this.accountKey) return;
    this.accountKey = key;
    this.activeFeed = 'forYou';
    this.forYouAnchor = { index: 0, offset: 0 };
    this.followingAnchor = { index: 0, offset: 0 };
  }

  // A live feed back to idle with nothing to show has no request in flight, so
  // it is fetched again rather than left on the progress view. Checked after the update so every prop is current.
  private onFeedPhaseChanged(): void {
    if (this.idleCheckPending) return;
    this.idleCheckPending = true;
    setTimeout(() => {
      this.idleCheckPending = false;
      if (this.session.mode === 'live' && this.currentPhase() === 'idle' && this.currentTweets().length === 0) {
        this.onRefreshFeed(this.displayedFeed());
      }
    }, 0);
  }

  // Horizontal swipe over the feed switches 为你推荐 / 正在关注 like X; a right swipe on 为你推荐 (or on the only
  // feed in OAuth mode) opens the drawer. Swipes that start at the left screen edge are left to the system back
  // gesture. The start is the touch-down point, recorded before the pan is recognised.
  private switchFeedBySwipe(offsetX: number): void {
    if (this.panStartX < EDGE_SWIPE_EXCLUSION || Math.abs(offsetX) < 60) return;
    if (offsetX > 0 && (this.session.authMethod === 'oauth' || this.activeFeed === 'forYou')) {
      this.onOpenDrawer();
      return;
    }
    if (this.session.authMethod === 'oauth') return;
    this.selectFeed(offsetX < 0 ? 'following' : 'forYou');
  }

  private captureAnchor(): FeedAnchor {
    let offset = 0;
    try {
      offset = this.listScroller.getItemRect(this.firstVisibleIndex).y;
    } catch (_err) {
    }
    return { index: this.firstVisibleIndex, offset: offset };
  }

  // Each feed keeps its own scroll position. A feed that already has posts is shown as it was; an empty feed, or
  // a live feed never requested yet (still idle), is fetched.
  private selectFeed(target: 'forYou' | 'following'): void {
    if (target === this.activeFeed) return;
    if (this.activeFeed === 'forYou') this.forYouAnchor = this.captureAnchor();
    else this.followingAnchor = this.captureAnchor();
    this.activeFeed = target;
    this.scrollAccumulated = 0;
    this.reportScrollDirection(false);
    const tweets = target === 'following' ? this.followingTweets : this.forYouTweets;
    if (tweets.length === 0) {
      this.listScroller.scrollToIndex(0);
      this.onRefreshFeed(target);
      return;
    }
    const anchor = target === 'following' ? this.followingAnchor : this.forYouAnchor;
    this.listScroller.scrollToIndex(anchor.index, false, ScrollAlign.START,
      { extraOffset: LengthMetrics.vp(-anchor.offset) });
    const phase = target === 'following' ? this.followingPhase : this.forYouPhase;
    if (this.session.mode === 'live' && phase === 'idle') this.onRefreshFeed(target);
  }

  private reportScrollDirection(down: boolean): void {
    // Always report: Index resets the Dock on tab switches without telling this view.
    this.onScrollDirectionChange(down);
  }

  private trackScroll(delta: number, state: ScrollState): void {
    if (this.listScroller.currentOffset().yOffset <= this.headerOffset) {
      this.scrollAccumulated = 0;
      this.reportScrollDirection(false);
      return;
    }
    if (state === ScrollState.Idle || delta === 0) return;
    if ((delta > 0) !== (this.scrollAccumulated > 0)) this.scrollAccumulated = 0;
    this.scrollAccumulated += delta;
    if (this.scrollAccumulated > HOME_SCROLL_TOGGLE_DISTANCE) this.reportScrollDirection(true);
    else if (this.scrollAccumulated < -HOME_SCROLL_TOGGLE_DISTANCE) this.reportScrollDirection(false);
  }

  private displayedFeed(): 'forYou' | 'following' {
    return this.session.authMethod === 'oauth' ? 'following' : this.activeFeed;
  }

  private currentPhase(): XFeedPhase {
    return this.displayedFeed() === 'following' ? this.followingPhase : this.forYouPhase;
  }

  private currentFeedError(): string {
    return (this.displayedFeed() === 'following' ? this.session.followingError : this.session.forYouError) || '';
  }

  // A live feed that has not started yet is about to load (startup requests For You at once), so it shows the
  // same progress as a loading feed rather than a connect / refresh prompt.
  private isFeedLoading(): boolean {
    const phase = this.currentPhase();
    return this.session.mode === 'live' && (phase === 'loading' || phase === 'idle');
  }

  private emptyFeedText(): string {
    if (this.session.mode === 'preview') return '暂无帖子';
    const phase = this.currentPhase();
    if (this.isFeedLoading()) return this.session.authMethod === 'oauth' ? '正在读取关注时间线…' : '正在刷新时间线…';
    if (phase === 'error') return '未能加载时间线';
    if (phase === 'empty') return 'X 暂未返回帖子';
    return '暂无帖子';
  }

  private currentTweets(): XTweet[] {
    return this.displayedFeed() === 'following' ? this.followingTweets : this.forYouTweets;
  }

  private tabIndicatorX(): number {
    const index = this.activeFeed === 'forYou' ? 0 : 1;
    return (FEED_TAB_WIDTH - FEED_INDICATOR_WIDTH) / 2 + index * (FEED_TAB_WIDTH + FEED_TAB_GAP);
  }

  @Builder
  private renderTitleBarStack() {
    Stack({ alignContent: Alignment.Center }) {
      Row() {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          if (this.session.isLoggedIn) {
            XAvatar({
              avatarUrl: this.currentUser.avatarUrl, displayName: this.currentUser.name,
              screenName: this.currentUser.screenName, avatarSize: 30
            })
          } else {
            SymbolGlyph($r('sys.symbol.person_crop_circle_fill_1')).fontSize(28).fontColor([this.colors.textSecondary])
          }
        }
        .width(44).height(44).margin({ left: 8 }).backgroundColor(Color.Transparent)
        .accessibilityGroup(true).accessibilityText('打开侧栏').onClick(this.onOpenDrawer)

        Blank()
      }
      .width('100%')
      .height(44)
      .alignItems(VerticalAlign.Center)

      Button({ type: ButtonType.Circle, stateEffect: true }) {
        // While the feed refreshes, the X logo turns into a spinning refresh glyph and back again.
        Stack() {
          if (this.currentPhase() === 'loading') {
            LoadingProgress()
              .width(22)
              .height(22)
              .color(this.colors.textPrimary)
              .transition(LOGO_MORPH_IN)
          } else {
            Image($r('app.media.ic_x_logo')).width(22).height(22).fillColor(this.colors.textPrimary)
              .transition(LOGO_MORPH_IN)
          }
        }
        .width(24).height(24)
      }
      .width(44).height(44).backgroundColor(Color.Transparent)
      .accessibilityGroup(true)
      .accessibilityText(this.currentPhase() === 'loading' ? '正在刷新时间线' : '刷新时间线')
      .onClick(() => {
        this.listScroller.scrollToIndex(0, true);
        this.reportScrollDirection(false);
        this.onRefreshFeed(this.displayedFeed());
      })
    }
    .width('100%')
    .height(44)
  }

  @Builder
  private renderFeedTabs() {
    if (this.session.authMethod === 'oauth') {
      Stack({ alignContent: Alignment.Bottom }) {
        Text('正在关注').fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.colors.textPrimary)
          .width('100%').height(40).textAlign(TextAlign.Center)
        Row().width(68).height(3.5).borderRadius(2).backgroundColor(this.colors.accent)
      }.width('100%').height(40)
    } else {
      // Two fixed-width tabs centred close together, like X.
      Row() {
        Stack({ alignContent: Alignment.BottomStart }) {
          Row({ space: FEED_TAB_GAP }) {
            this.renderFeedTab('forYou', '为你推荐')
            this.renderFeedTab('following', '正在关注')
          }
          Row()
            .width(FEED_INDICATOR_WIDTH)
            .height(3.5)
            .borderRadius(2)
            .backgroundColor(this.colors.accent)
            .translate({ x: this.tabIndicatorX() })
            .animation({ curve: curves.responsiveSpringMotion(0.30, 0.78) })
        }
        .width(FEED_TAB_WIDTH * 2 + FEED_TAB_GAP)
        .height(HOME_TABS_ROW)
      }
      .width('100%')
      .height(HOME_TABS_ROW)
      .justifyContent(FlexAlign.Center)
    }
  }

  @Builder
  private renderFeedTab(feed: 'forYou' | 'following', label: string) {
    Column() {
      Text(label)
        .fontSize(15)
        .fontWeight(this.activeFeed === feed ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.activeFeed === feed ? this.colors.textPrimary : this.colors.textSecondary)
    }
    .width(FEED_TAB_WIDTH)
    .height(HOME_TABS_ROW)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
    .accessibilityText(label)
    .accessibilitySelected(this.activeFeed === feed)
    .onClick(() => {
      this.selectFeed(feed);
    })
  }

  @Builder
  private renderFeedBody() {
    // refreshing is released right away: the logo shows progress, the list does not stay pushed down.
    Refresh({ refreshing: $$this.pullRefreshing, refreshingContent: this.refreshContent }) {
      List({ scroller: this.listScroller }) {
        ListItem() {
          Column().width('100%').height(this.headerOffset).accessibilityLevel('no-hide-descendants')
        }
        ListItem() {
          Column() {
            this.renderFeedTabs()
          }
          .width('100%')
          .border({ width: { bottom: 0.5 }, color: this.colors.border })
        }
        if (this.session.mode !== 'live') {
          ListItem() {
            Row({ space: 8 }) {
              SymbolGlyph($r('sys.symbol.wifi'))
                .fontSize(13)
                .fontColor([this.colors.textPrimary])
              Text('正在浏览预览内容')
                .fontSize(12)
                .fontColor(this.colors.textSecondary)
                .layoutWeight(1)
              Text('登录 X')
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.colors.textPrimary)
            }
            .width('100%')
            .constraintSize({ minHeight: 40 })
            .padding({ left: 16, right: 16, top: 6, bottom: 6 })
            .backgroundColor(this.colors.bgElevated)
            .border({ width: { bottom: 0.5 }, color: this.colors.border })
            .onClick(() => {
              this.onOpenLogin();
            })
          }
        } else if (this.currentFeedError().length > 0) {
          ListItem() {
            Row({ space: 8 }) {
              SymbolGlyph($r('sys.symbol.exclamationmark_triangle_fill'))
                .fontSize(14)
                .fontColor([this.colors.danger])
              Text(this.currentFeedError())
                .fontSize(12)
                .fontColor(this.colors.textSecondary)
                .maxLines(2)
                .layoutWeight(1)
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .backgroundColor(this.colors.bgElevated)
            .border({ width: { bottom: 0.5 }, color: this.colors.border })
          }
        }

        if (this.currentTweets().length === 0) {
          ListItem() {
            Column({ space: 12 }) {
              if (this.isFeedLoading()) {
                LoadingProgress()
                  .width(32)
                  .height(32)
                  .color(this.colors.textSecondary)
              } else {
                SymbolGlyph($r('sys.symbol.arrow_clockwise'))
                  .fontSize(32)
                  .fontColor([this.colors.textSecondary])
              }
              Text(this.emptyFeedText())
                .fontSize(15)
                .fontColor(this.colors.textSecondary)
              if (!this.isFeedLoading()) {
                XLuminousButton({
                  label: '点击刷新',
                  variant: 'accent',
                  colors: this.colors,
                  immersiveEnabled: this.immersiveEnabled,
                  btnHeight: 40,
                  fontSizeVal: 14,
                  horizontalPad: 24,
                  onPress: () => {
                    this.onRefreshFeed(this.displayedFeed());
                  }
                })
              }
            }
            .width('100%')
            .padding({ top: 96, bottom: 96 })
            .alignItems(HorizontalAlign.Center)
          }
        } else {
          ForEach(this.currentTweets(), (tweet: XTweet) => {
            ListItem() {
              XTweetCard({
                tweet: tweet,
                colors: this.colors,
                immersiveEnabled: this.immersiveEnabled,
                onTapTweet: this.onTapTweet,
                onTapAuthor: this.onTapAuthor,
                onTapReply: this.onTapReply,
                onTapRepost: this.onTapRepost,
                onTapLike: this.onTapLike,
                onTapBookmark: this.onTapBookmark,
                onTapShare: this.onTapShare,
                onTapMenu: this.onTapMenu,
                onTapMedia: this.onTapMedia,
                onTapVideo: this.onTapVideo,
                onTapPollVote: this.onTapPollVote,
                onTapHashtag: this.onTapHashtag,
                onTapMention: this.onTapMention,
                onTapUrl: this.onTapUrl,
                onTapQuoted: this.onTapQuoted
              })
              .id(this.session.isLoggedIn ? 'liveTimelinePost' : 'previewTimelinePost')
            }
          }, (tweet: XTweet) => `${tweet.id}_${this.colors.mode}_${this.immersiveEnabled}_${tweet.isLiked}_${tweet.isReposted}_${tweet.isBookmarked}_${tweet.likeCount}_${tweet.repostCount}_${tweet.replyCount}_${tweet.poll ? tweet.poll.votedIndex : -1}`)

          ListItem() {
            Row({ space: 8 }) {
              if (this.loadingMoreFeeds[this.displayedFeed() === 'forYou' ? 0 : 1]) {
                LoadingProgress()
                  .width(20)
                  .height(20)
                  .color(this.colors.accent)
                Text('正在加载更多…')
                  .fontSize(13)
                  .fontColor(this.colors.textSecondary)
              } else {
                Text(this.session.mode === 'live' ? '下拉刷新或继续滚动加载更多' : '已显示全部预览帖子')
                  .fontSize(12)
                  .fontColor(this.colors.textTertiary)
              }
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
            .padding({ top: 20, bottom: 82 + this.tabBottomInset })
          }
        }
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .nestedScroll({ scrollForward: NestedScrollMode.SELF_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down && event.touches.length > 0) this.panStartX = event.touches[0].windowX;
      })
      .gesture(
        PanGesture({ direction: PanDirection.Horizontal, distance: 24 })
          .onActionEnd((event: GestureEvent) => this.switchFeedBySwipe(event.offsetX))
      )
      .onScrollIndex((start: number) => {
        this.firstVisibleIndex = start;
      })
      .onDidScroll((scrollOffset: number, scrollState: ScrollState) => this.trackScroll(scrollOffset, scrollState))
      .onReachStart(() => {
        this.scrollAccumulated = 0;
        this.reportScrollDirection(false);
      })
      .onReachEnd(() => {
        this.onLoadMoreFeed(this.displayedFeed());
      })
    }
    .onRefreshing(() => {
      this.onRefreshFeed(this.displayedFeed());
      setTimeout(() => { this.pullRefreshing = false; }, 0);
    })
    .width(LayoutPolicy.matchParent)
    .height(LayoutPolicy.matchParent)
  }

  build() {
    XHdsPageScaffold({
      colors: this.colors,
      immersiveEnabled: this.immersiveEnabled,
      scrollers: [this.listScroller],
      hideBackButton: true,
      hasCustomHeader: true,
      customHeader: (): void => {
        this.renderTitleBarStack();
      },
      onHeaderLayout: (height: number, inset: number) => {
        this.headerOffset = height;
        this.tabBottomInset = inset;
      },
      content: (): void => { this.renderFeedBody(); }
    })
  }
}
