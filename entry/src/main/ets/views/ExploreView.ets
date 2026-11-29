import {
  formatCompactCount,
  XLoadPhase,
  XMediaItem,
  XQuotedTweet,
  XTrendItem,
  XTweet,
  XUser
} from '../models/XModels';
import { createLitMaterial, DARK_COLORS, isImmersiveHardwareSupported, XColors } from '../theme/XTheme';
import { XAvatar, XVerifiedBadge } from '../components/XAvatar';
import { XTweetCard } from '../components/XTweetCard';
import { XHdsPageScaffold } from '../components/XHdsAdapters';
import { XLuminousButton } from '../components/XLuminousEffects';
import { XTapGuard } from '../components/XTapGuard';
import { curves, uiMaterial } from '@kit.ArkUI';

@Component
export struct ExploreView {
  @Consume('xReadOnlyTimeline') private oauthTimelineOnly: boolean = false;
  @State private headerOffset: number = 44;
  @State private tabBottomInset: number = 0;
  @Prop colors: XColors = DARK_COLORS;
  @Prop @Watch('onSearchMaterialInputs') immersiveEnabled: boolean = true;
  // Dock-style immersive light material on the search field (Search has no light feedback by default).
  private searchMaterial: uiMaterial.Material | undefined = undefined;

  aboutToDisappear(): void {
    clearTimeout(this.refreshTimer);
  }

  private stopExploreRefresh(): void {
    clearTimeout(this.refreshTimer);
    this.refreshTimer = -1;
    this.exploreRefreshing = false;
  }

  onSearchMaterialInputs(): void {
    this.searchMaterial = createLitMaterial(this.immersiveEnabled);
  }
  @Prop trends: XTrendItem[] = [];
  @Prop explorePhase: XLoadPhase = 'idle';
  @State private exploreRefreshing: boolean = false;
  private refreshTimer: number = -1;
  @Prop searchHistory: string[] = [];
  @Prop searchTweets: XTweet[] = [];
  @Prop searchUsers: XUser[] = [];
  // `${seq}#${query}` from a hashtag or search link; the sequence makes a repeated query a new request.
  @Prop @Watch('onExternalQueryChanged') externalSearchRequest: string = '';
  private handledExternalRequest: string = '';

  @State private queryText: string = '';
  @State private submittedQuery: string = '';
  @State private selectedCategory: number = 0;
  @State private resultTab: 'Top' | 'Latest' | 'People' | 'Media' = 'Top';
  @State private searchFocused: boolean = false;
  private searchController: SearchController = new SearchController();

  private exploreScroller: Scroller = new Scroller();
  private searchScroller: Scroller = new Scroller();
  // Explore has no horizontal gesture, so a sideways swipe over a trend, a recent search or a user row would end
  // as its click (and submit a search). Fed by the trends Scroll and the user results List.
  private tapGuard: XTapGuard = new XTapGuard();
  private readonly categories: string[] = ['为你推荐', '热门', '科技', 'AI 与算力', '娱乐', '体育'];

  onRefreshExplore: () => Promise<void> = () => Promise.resolve();
  // Loads trends only if the store is still idle; this view's explorePhase can lag a request just made.
  onSearch: (query: string, tab: 'Top' | 'Latest' | 'People' | 'Media') => void = () => {};
  onClearHistory: () => void = () => {};
  onToggleFollow: (user: XUser) => void = () => {};
  onScrollerReady: (scroller: Scroller) => void = () => {};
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
    this.onSearchMaterialInputs();
    this.onScrollerReady(this.exploreScroller);
    // Trends load even when the page opens on a search, so cancelling it does not leave an empty list.
    this.onRefreshExplore();
    this.applyExternalSearchRequest();
  }

  private onExternalQueryChanged(): void {
    this.applyExternalSearchRequest();
  }

  // Index only switches to this tab; the search itself runs here, once, always on the 热门 results.
  private applyExternalSearchRequest(): void {
    const request = this.externalSearchRequest;
    if (request.length === 0 || request === this.handledExternalRequest) {
      return;
    }
    this.handledExternalRequest = request;
    const sep = request.indexOf('#');
    const q = sep >= 0 ? request.substring(sep + 1) : request;
    if (q.trim().length > 0) {
      this.triggerSearch(q, 'Top');
    }
  }

  private triggerSearch(q: string, tab: 'Top' | 'Latest' | 'People' | 'Media'): void {
    const clean = q.trim();
    this.queryText = clean;
    this.submittedQuery = clean;
    this.resultTab = tab;
    if (clean.length > 0) {
      this.onSearch(clean, tab);
    }
  }

  private filteredTrends(): XTrendItem[] {
    if (this.selectedCategory === 0 || this.selectedCategory === 1) {
      return this.trends;
    }
    const kw = this.categories[this.selectedCategory];
    // Matching is local; a category with no match shows its own empty state rather than every trend.
    return this.trends.filter((item: XTrendItem) =>
      item.category.includes(kw.substring(0, 2)) || item.topic.toLowerCase().includes(kw.toLowerCase())
    );
  }

  @Builder
  private renderTrendsPlaceholder() {
    if (this.trends.length > 0) {
      Text('该分类暂无趋势')
        .fontSize(14).fontColor(this.colors.textSecondary).width('100%').textAlign(TextAlign.Center)
        .padding({ top: 40, bottom: 40 })
    } else if (this.explorePhase === 'error') {
      Column({ space: 12 }) {
        Text('趋势加载失败')
          .fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.colors.textPrimary)
        Button('点击重试', { type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.NORMAL, controlSize: ControlSize.SMALL })
          .fontSize(13)
          .fontColor(this.colors.accent)
          .backgroundColor(this.colors.bgInput)
          .onClick(() => {
            this.onRefreshExplore();
          })
      }
      .width('100%')
      .padding({ top: 40, bottom: 40 })
      .alignItems(HorizontalAlign.Center)
    } else if (this.explorePhase === 'ready' || this.oauthTimelineOnly) {
      Text(this.oauthTimelineOnly ? '当前 OAuth 模式提供关注时间线。' : '暂时没有趋势')
        .fontSize(14).fontColor(this.colors.textSecondary).width('100%').textAlign(TextAlign.Center)
        .padding({ top: 40, bottom: 40 })
    } else {
      Column({ space: 12 }) {
        LoadingProgress().width(30).height(30).color(this.colors.accent)
        Text('正在加载趋势…').fontSize(14).fontColor(this.colors.textSecondary)
      }
      .width('100%')
      .padding({ top: 40, bottom: 40 })
      .alignItems(HorizontalAlign.Center)
      .onAppear(() => {
        this.onRefreshExplore();
      })
    }
  }

  @Builder
  private renderSearchBottomBar() {
    Column() {
      Row({ space: 8 }) {
        Search({ value: this.queryText, placeholder: '搜索 X 帖子、话题或用户', controller: this.searchController })
          .id('explore_search_box')
          .height(40)
          .margin(0)
          .layoutWeight(1)
          .borderRadius(20)
          // With the immersive material active the system clears background and border, so focus is
          // shown with an outline; these colours remain the fallback without material support.
          .backgroundColor(this.searchFocused ? this.colors.bg : this.colors.bgInput)
          .border({
            width: this.immersiveEnabled && isImmersiveHardwareSupported() ? 0 : (this.searchFocused ? 1.5 : 0.5),
            color: this.searchFocused ? '#1D9BF0' : this.colors.border
          })
          .systemMaterial(this.searchMaterial)
          .outline({ width: this.searchFocused ? 1.5 : 0, color: '#1D9BF0', radius: 20 })
          .caretStyle({ color: '#1D9BF0', width: 2 })
          .selectedBackgroundColor(this.colors.isDark ? '#551D9BF0' : '#331D9BF0')
          .placeholderColor(this.colors.textSecondary)
          .fontColor(this.colors.textPrimary)
          .searchIcon({ color: this.searchFocused ? '#1D9BF0' : this.colors.textSecondary })
          .cancelButton({ style: CancelButtonStyle.INPUT, icon: { color: this.colors.textSecondary } })
          .enterKeyType(EnterKeyType.Search)
          .animation({ curve: curves.responsiveSpringMotion(0.32, 0.86) })
          .onFocus(() => {
            this.searchFocused = true;
          })
          .onBlur(() => {
            this.searchFocused = false;
          })
          .onChange((val: string) => {
            this.queryText = val;
            if (val.trim().length === 0) {
              this.submittedQuery = '';
            }
          })
          .onSubmit((val: string) => {
            this.triggerSearch(val, this.resultTab);
            this.searchController.stopEditing();
          })

        if (this.searchFocused || this.submittedQuery.length > 0) {
          Text('取消')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor('#1D9BF0')
            .height(40)
            .padding({ left: 4, right: 4 })
            .onClick(() => {
              this.queryText = '';
              this.submittedQuery = '';
              this.searchController.stopEditing();
              this.searchFocused = false;
            })
            .transition(
              TransitionEffect.OPACITY.combine(TransitionEffect.translate({ x: 24 }))
                .animation({ curve: curves.responsiveSpringMotion(0.32, 0.86) })
            )
        }
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 4, bottom: 8 })

      if (this.submittedQuery.length > 0) {
        Row() {
          ForEach(['Top', 'Latest', 'People', 'Media'] as ('Top' | 'Latest' | 'People' | 'Media')[],
            (tab: 'Top' | 'Latest' | 'People' | 'Media') => {
              Column() {
                Text(tab === 'Top' ? '热门' : tab === 'Latest' ? '最新' : tab === 'People' ? '用户' : '媒体')
                  .fontSize(14)
                  .fontWeight(this.resultTab === tab ? FontWeight.Bold : FontWeight.Medium)
                  .fontColor(this.resultTab === tab ? this.colors.textPrimary : this.colors.textSecondary)
                  .margin({ top: 6, bottom: 8 })
                Row()
                  .width(42)
                  .height(3)
                  .borderRadius(1.5)
                  .backgroundColor(this.resultTab === tab ? this.colors.accent : Color.Transparent)
              }
              .layoutWeight(1)
              .height(40)
              .justifyContent(FlexAlign.Center)
              .alignItems(HorizontalAlign.Center)
              .onClick(() => {
                this.triggerSearch(this.submittedQuery, tab);
              })
            }, (tab: string) => `${tab}_${this.resultTab}_${this.colors.mode}`)
        }
        .width('100%').height(40)
        .border({ width: { bottom: 0.5 }, color: this.colors.border })
      }
    }
    .width('100%')
  }

  @Builder
  private searchResultsTopInset() {
    ListItem() {
      Column().width('100%').height(this.headerOffset).accessibilityLevel('no-hide-descendants')
    }
  }

  @Builder
  private renderExploreBody() {
    if (this.submittedQuery.length > 0) {
        if (this.resultTab === 'People') {
          List({ scroller: this.searchScroller }) {
            this.searchResultsTopInset()
            if (this.searchUsers.length === 0) {
              ListItem() {
                Text(this.oauthTimelineOnly ? '当前 OAuth 模式仅接入关注时间线。' : '未找到相关用户')
                  .fontSize(14)
                  .fontColor(this.colors.textSecondary)
                  .width('100%')
                  .textAlign(TextAlign.Center)
                  .padding({ top: 80 })
              }
            } else {
              ForEach(this.searchUsers, (user: XUser) => {
                ListItem() {
                  Row({ space: 12 }) {
                    XAvatar({
                      avatarUrl: user.avatarUrl,
                      displayName: user.name,
                      screenName: user.screenName,
                      avatarSize: 44
                    })
                    Column({ space: 3 }) {
                      Row() {
                        Text(user.name)
                          .fontSize(15)
                          .fontWeight(FontWeight.Bold)
                          .fontColor(this.colors.textPrimary)
                          .maxLines(1)
                        XVerifiedBadge({ verifiedType: user.verifiedType, badgeSize: 14, colors: this.colors })
                      }
                      Text(`@${user.screenName} · ${formatCompactCount(user.followersCount)} 关注者`)
                        .fontSize(13)
                        .fontColor(this.colors.textSecondary)
                        .maxLines(1)
                      if (user.bio.length > 0) {
                        Text(user.bio)
                          .fontSize(13)
                          .fontColor(this.colors.textPrimary)
                          .maxLines(2)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                      }
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)

                    XLuminousButton({
                      label: user.isFollowing ? '正在关注' : '关注',
                      variant: user.isFollowing ? 'outline' : 'primary',
                      colors: this.colors,
                      immersiveEnabled: this.immersiveEnabled,
                      btnHeight: 32,
                      fontSizeVal: 12,
                      horizontalPad: 14,
                      onPress: () => {
                        this.onToggleFollow(user);
                      }
                    })
                  }
                  .width('100%')
                  .padding({ left: 16, right: 16, top: 14, bottom: 14 })
                  .border({ width: { bottom: 0.5 }, color: this.colors.border })
                  .onClick(() => {
                    if (this.tapGuard.swiped()) return;
                    this.onTapAuthor(user);
                  })
                }
              }, (user: XUser) => `${user.id}_${user.isFollowing}_${this.colors.mode}`)
            }
          }
          .width(LayoutPolicy.matchParent)
          .height(LayoutPolicy.matchParent)

          .contentEndOffset(82 + this.tabBottomInset)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .nestedScroll({ scrollForward: NestedScrollMode.SELF_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })
          .onTouch((event: TouchEvent) => this.tapGuard.track(event))
        } else {
          List({ scroller: this.searchScroller }) {
            this.searchResultsTopInset()
            if (this.searchTweets.length === 0) {
              ListItem() {
                Text(this.oauthTimelineOnly ? '当前 OAuth 模式仅接入关注时间线。' : `暂无与 "${this.submittedQuery}" 匹配的帖子`)
                  .fontSize(14)
                  .fontColor(this.colors.textSecondary)
                  .width('100%')
                  .textAlign(TextAlign.Center)
                  .padding({ top: 80 })
              }
            } else {
              ForEach(this.searchTweets, (tweet: XTweet) => {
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
                }
              }, (tweet: XTweet) => `${tweet.id}_${this.colors.mode}_${this.immersiveEnabled}_${tweet.isLiked}_${tweet.isReposted}_${tweet.isBookmarked}_${tweet.likeCount}_${tweet.repostCount}_${tweet.replyCount}_${tweet.poll ? tweet.poll.votedIndex : -1}`)
            }
          }
          .width(LayoutPolicy.matchParent)
          .height(LayoutPolicy.matchParent)

          .contentEndOffset(82 + this.tabBottomInset)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .nestedScroll({ scrollForward: NestedScrollMode.SELF_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })
        }
      } else {
        // Pull to refresh replaces the header button. The Refresh sits below the title bar so its spinner is
        // not covered; the Scroll does not clip, so trends still scroll up under the blurred header.
        Refresh({ refreshing: $$this.exploreRefreshing }) {
        Scroll(this.exploreScroller) {
          Column() {
            // Category filter pills using native Capsule Buttons
            Scroll() {
              Row({ space: 8 }) {
                ForEach(this.categories, (cat: string, idx: number) => {
                  Button(cat, {
                    type: ButtonType.Capsule,
                    buttonStyle: this.selectedCategory === idx ? ButtonStyleMode.EMPHASIZED : ButtonStyleMode.NORMAL,
                    controlSize: ControlSize.SMALL
                  })
                    .fontSize(13)
                    .fontWeight(this.selectedCategory === idx ? FontWeight.Bold : FontWeight.Medium)
                    .fontColor(this.selectedCategory === idx ? this.colors.buttonPrimaryText : this.colors.textPrimary)
                    .backgroundColor(this.selectedCategory === idx ? this.colors.buttonPrimaryBg : this.colors.bgInput)
                    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
                    .onClick(() => {
                      this.selectedCategory = idx;
                    })
                }, (cat: string, idx: number) => `${idx}_${cat}_${this.selectedCategory}_${this.colors.mode}`)
              }
              .padding({ left: 16, right: 16, top: 10, bottom: 10 })
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .width('100%')

            // Recent search history
            if (this.searchHistory.length > 0) {
              Column({ space: 10 }) {
                Row() {
                  Text('最近搜索')
                    .fontSize(15)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.colors.textPrimary)
                  Blank()
                  Button('清除', { type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL, controlSize: ControlSize.SMALL })
                    .fontSize(13)
                    .fontColor(this.colors.textSecondary)
                    .onClick(() => {
                      if (this.tapGuard.swiped()) return;
                      this.onClearHistory();
                    })
                }
                .width('100%')

                Flex({ wrap: FlexWrap.Wrap }) {
                  ForEach(this.searchHistory, (item: string) => {
                    Button(item, {
                      type: ButtonType.Capsule,
                      buttonStyle: ButtonStyleMode.NORMAL,
                      controlSize: ControlSize.SMALL
                    })
                      .fontSize(13)
                      .fontColor(this.colors.textPrimary)
                      .backgroundColor(this.colors.bgInput)
                      .margin({ right: 8, bottom: 8 })
                      .onClick(() => {
                        if (this.tapGuard.swiped()) return;
                        this.triggerSearch(item, 'Top');
                      })
                  }, (item: string) => `${item}_${this.colors.mode}`)
                }
                .width('100%')
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 8, bottom: 6 })
            }

            // Section header
            Row() {
              Text('此刻正在发生')
                .fontSize(17)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.colors.textPrimary)
              Blank()
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 10, bottom: 8 })

            Divider().strokeWidth(0.5).color(this.colors.border)
            if (this.oauthTimelineOnly) {
              Text('当前 OAuth 模式提供关注时间线。请在 X 中查看趋势。')
                .fontSize(14).fontColor(this.colors.textSecondary).width('100%')
                .padding({ left: 16, right: 16, top: 12, bottom: 12 })
            }
            ForEach(this.filteredTrends(), (trend: XTrendItem) => {
              Button({ type: ButtonType.Normal, stateEffect: true }) {
                Column({ space: 3 }) {
                  Text(`${trend.rank} · ${trend.category}${trend.isHot && !/热门|流行/.test(trend.category) ? ' · 热门' : ''}`)
                    .fontSize(13).fontColor(this.colors.textSecondary)
                  Text(trend.topic)
                    .fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.colors.textPrimary)
                  if (trend.postVolumeLabel) {
                    Text(trend.postVolumeLabel).fontSize(13).fontColor(this.colors.textSecondary)
                  }
                }
                .width('100%').alignItems(HorizontalAlign.Start)
              }
              .width('100%').constraintSize({ minHeight: 64 }).borderRadius(0)
              .padding({ left: 16, right: 16, top: 10, bottom: 10 }).backgroundColor(Color.Transparent)
              .accessibilityText(`${trend.topic}，${trend.category}，${trend.postVolumeLabel}`)
              .onClick(() => {
                if (!this.tapGuard.swiped()) this.triggerSearch(trend.query, 'Top');
              })
              Divider().strokeWidth(0.5).color(this.colors.border)
            }, (trend: XTrendItem) => `${trend.id}_${trend.rank}_${trend.postVolumeLabel}_${this.colors.mode}`)
            if (!this.oauthTimelineOnly && this.filteredTrends().length === 0) {
              this.renderTrendsPlaceholder()
            }

            Column().height(82 + this.tabBottomInset)
          }
          .width('100%')

        }
        .width(LayoutPolicy.matchParent)
        .height(LayoutPolicy.matchParent)
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .clip(false)
        .nestedScroll({ scrollForward: NestedScrollMode.SELF_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })
        .onTouch((event: TouchEvent) => this.tapGuard.track(event))
        }
        .onRefreshing(() => {
          clearTimeout(this.refreshTimer);
          this.refreshTimer = setTimeout(() => this.stopExploreRefresh(), 15000);
          // Ends with the load itself (also in preview/OAuth mode or on failure, where trends stay unchanged).
          this.onRefreshExplore().finally(() => this.stopExploreRefresh());
        })
        .width(LayoutPolicy.matchParent)
        .height(LayoutPolicy.matchParent)
        .padding({ top: this.headerOffset })
        .clip(false)
      }
  }

  build() {
    XHdsPageScaffold({
      colors: this.colors,
      immersiveEnabled: this.immersiveEnabled,
      scrollers: [this.exploreScroller, this.searchScroller],
      activeScrollerIndex: this.submittedQuery ? 1 : 0,
      bottomBarHeight: this.submittedQuery.length > 0 ? 92 : 52,

      mainTitle: '探索',
      hideBackButton: true,
      largeTitle: true,
      hasBottomBar: true,


      bottomBar: (): void => {
        this.renderSearchBottomBar();
      },
      onHeaderLayout: (height: number, inset: number) => {
        this.headerOffset = height;
        this.tabBottomInset = inset;
      },
      content: (): void => { this.renderExploreBody(); }
    })
  }
}
