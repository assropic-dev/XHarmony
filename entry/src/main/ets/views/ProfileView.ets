import {
  formatCountOrZero,
  XMediaItem,
  XQuotedTweet,
  XTweet,
  XUser
} from '../models/XModels';
import { DARK_COLORS, XColors } from '../theme/XTheme';
import { XAvatar, XVerifiedBadge } from '../components/XAvatar';
import { XTweetCard } from '../components/XTweetCard';
import { XLuminousButton, XLuminousIconButton } from '../components/XLuminousEffects';
import { windowInsetVp, XHdsPageScaffold } from '../components/XHdsAdapters';

// Like the home feed: the Dock follows the scroll direction once the finger has moved this far one way, so a
// slow or medium swipe (a few vp per frame) still counts.
const PROFILE_SCROLL_TOGGLE_DISTANCE: number = 24;
// The back button over the banner sits on arbitrary imagery, so it uses a dark scrim with a white glyph in every
// theme (as X does) instead of the theme glass, which goes grey on bright banners.
const MEDIA_CONTROL_SCRIM: string = '#80000000';
const MEDIA_CONTROL_GLYPH: string = '#FFFFFF';

@Component
export struct ProfileView {
  @Consume('xReadOnlyTimeline') private oauthTimelineOnly: boolean = false;
  @StorageProp('xWindowInsets') private windowInsets: Padding = { top: 0, bottom: 0 };
  @Prop colors: XColors = DARK_COLORS;
  @Prop immersiveEnabled: boolean = true;
  @Prop user: XUser;
  @Prop tweets: XTweet[] = [];
  @Prop isLoading: boolean = false;
  @Prop showBackButton: boolean = false;
  // The handle did not resolve to an account: only the placeholder identity and an empty state are shown.
  @Prop notFound: boolean = false;

  @State private activeTab: 'posts' | 'replies' | 'media' | 'likes' = 'posts';
  private panStartX: number = 0;
  @State private bannerScrolledAway: boolean = false;
  private cumulativeScrollY: number = 0;
  private scrollAccumulated: number = 0;
  private profileScroller: Scroller = new Scroller();

  onBack: () => void = () => {};
  onScrollDirectionChange: (hideFab: boolean) => void = () => {};
  onScrollerReady: (scroller: Scroller) => void = () => {};
  onSelectTab: (tab: 'posts' | 'replies' | 'media' | 'likes') => void = () => {};

  private selectTab(tab: 'posts' | 'replies' | 'media' | 'likes'): void {
    if (tab === this.activeTab) return;
    this.activeTab = tab;
    this.onSelectTab(tab);
  }

  // Horizontal swipe over the profile switches 帖子 / 回复 / 媒体 / 喜欢 like X. Swipes that start at the left
  // screen edge are left alone for the side drawer.
  private switchTabBySwipe(offsetX: number): void {
    if (this.notFound || this.panStartX < 28 || Math.abs(offsetX) < 60) return;
    const tabs: ('posts' | 'replies' | 'media' | 'likes')[] = ['posts', 'replies', 'media', 'likes'];
    const index = tabs.indexOf(this.activeTab) + (offsetX < 0 ? 1 : -1);
    if (index >= 0 && index < tabs.length) this.selectTab(tabs[index]);
  }
  onToggleFollow: (user: XUser) => void = () => {};
  onOpenEditProfile: () => void = () => {};
  onOpenSettings: () => void = () => {};
  onOpenBookmarks: () => void = () => {};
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
    this.onScrollerReady(this.profileScroller);
  }

  @Builder
  private profileHeader() {
    Row({ space: 8 }) {
      if (this.showBackButton && !this.bannerScrolledAway) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(19).fontColor([MEDIA_CONTROL_GLYPH])
        }
        .width(44).height(44)
        .backgroundColor(MEDIA_CONTROL_SCRIM)
        .accessibilityText('返回')
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.90 })
        .onClick(() => this.onBack())
      } else if (this.showBackButton) {
        XLuminousIconButton({
          iconRes: $r('sys.symbol.chevron_left'), label: '返回', colors: this.colors,
          immersiveEnabled: this.immersiveEnabled, circleSize: 44, onPress: this.onBack
        })
      }
      if (this.bannerScrolledAway) {
        Column({ space: 1 }) {
          Text(this.user.name).fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.colors.textPrimary)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.user.screenName.length > 0) {
            Text(`@${this.user.screenName}`).fontSize(12).fontColor(this.colors.textSecondary)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      } else {
        Blank()
      }
      if (this.user.isMe) {
        if (!this.bannerScrolledAway) {
          XLuminousIconButton({
            iconRes: $r('sys.symbol.bookmark'), label: '书签', colors: this.colors,
            immersiveEnabled: this.immersiveEnabled, circleSize: 44, onPress: this.onOpenBookmarks
          })
        }
        XLuminousIconButton({
          iconRes: $r('sys.symbol.gearshape'), label: '设置与隐私', colors: this.colors,
          immersiveEnabled: this.immersiveEnabled, circleSize: 44, onPress: this.onOpenSettings
        })
      }
    }
    .width('100%').height(44).padding({ left: 12, right: 12 })
  }

  @Builder
  private profileBody() {
    Stack({ alignContent: Alignment.Top }) {
      List({ scroller: this.profileScroller }) {
        // Banner + Avatar + Bio Header
        ListItem() {
          Column() {
            Stack({ alignContent: Alignment.TopStart }) {
              if (this.user.bannerUrl.length > 0) {
                Image(this.user.bannerUrl)
                  .width('100%')
                  .height(124 + windowInsetVp(this.getUIContext(), this.windowInsets.top))
                  .objectFit(ImageFit.Cover)
              } else {
                Column()
                  .width('100%')
                  .height(124 + windowInsetVp(this.getUIContext(), this.windowInsets.top))
                  .backgroundColor(this.colors.bgElevated)
              }
          }
          .width('100%')

          // Avatar + Action Button Row
          Row() {
            Column() {
              XAvatar({
                avatarUrl: this.user.avatarUrl,
                displayName: this.user.name,
                screenName: this.user.screenName,
                avatarSize: 76,
                borderColorStr: this.colors.bg,
                borderWidthVal: 4
              })
            }
            .margin({ top: -38 })

            Blank()

            if (this.user.isMe) {
              Column() {
                XLuminousButton({
                  label: '编辑资料',
                  variant: 'glass',
                  colors: this.colors,
                  immersiveEnabled: this.immersiveEnabled,
                  btnHeight: 36,
                  fontSizeVal: 13,
                  horizontalPad: 16,
                  onPress: () => {
                    this.onOpenEditProfile();
                  }
                })
              }
              .margin({ top: 10 })
            } else if (!this.notFound) {
              Column() {
                XLuminousButton({
                  label: this.user.isFollowing ? '正在关注' : '关注',
                  variant: this.user.isFollowing ? 'glass' : 'primary',
                  colors: this.colors,
                  immersiveEnabled: this.immersiveEnabled,
                  btnHeight: 36,
                  fontSizeVal: 14,
                  horizontalPad: 18,
                  onPress: () => {
                    this.onToggleFollow(this.user);
                  }
                })
              }
              .margin({ top: 10 })
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16 })

          // Identity & Bio
          Column({ space: 6 }) {
            Row() {
              Text(this.user.name)
                .fontSize(21)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.colors.textPrimary)
              XVerifiedBadge({ verifiedType: this.user.verifiedType, badgeSize: 18, colors: this.colors })
            }

            // Empty until the signed-in profile has synced; a lone "@" would read as a glitch.
            if (this.user.screenName.length > 0) {
              Text(`@${this.user.screenName}`)
                .fontSize(14)
                .fontColor(this.colors.textSecondary)
            }

            if (!this.notFound && this.user.bio.length > 0) {
              Text(this.user.bio)
                .fontSize(14)
                .lineHeight(21)
                .fontColor(this.colors.textPrimary)
                .margin({ top: 4 })
            }

            // Meta details
            if (!this.notFound) {
              Flex({ wrap: FlexWrap.Wrap }) {
                if (this.user.location.length > 0) {
                  Row({ space: 4 }) {
                    SymbolGlyph($r('sys.symbol.mappin_and_rectangle'))
                      .fontSize(13)
                      .fontColor([this.colors.textSecondary])
                    Text(this.user.location)
                      .fontSize(13)
                      .fontColor(this.colors.textSecondary)
                  }
                  .margin({ right: 14, top: 4 })
                }
                if (this.user.website.length > 0) {
                  Row({ space: 4 }) {
                    SymbolGlyph($r('sys.symbol.link'))
                      .fontSize(13)
                      .fontColor([this.colors.linkColor])
                    Text(this.user.website.replace(/^https?:\/\//, ''))
                      .fontSize(13)
                      .fontColor(this.colors.linkColor)
                  }
                  .margin({ right: 14, top: 4 })
                  .onClick(() => {
                    this.onTapUrl(this.user.website);
                  })
                }
                if (this.user.joinedDate.length > 0) {
                  Row({ space: 4 }) {
                    SymbolGlyph($r('sys.symbol.calendar'))
                      .fontSize(13)
                      .fontColor([this.colors.textSecondary])
                    Text(this.user.joinedDate)
                      .fontSize(13)
                      .fontColor(this.colors.textSecondary)
                  }
                  .margin({ top: 4 })
                }
              }
              .width('100%')
              .margin({ top: 2 })

              // Following / Followers counts
              Row({ space: 18 }) {
                Row({ space: 4 }) {
                  Text(formatCountOrZero(this.user.followingCount))
                    .fontSize(14)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.colors.textPrimary)
                  Text('正在关注')
                    .fontSize(14)
                    .fontColor(this.colors.textSecondary)
                }
                Row({ space: 4 }) {
                  Text(formatCountOrZero(this.user.followersCount))
                    .fontSize(14)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.colors.textPrimary)
                  Text('关注者')
                    .fontSize(14)
                    .fontColor(this.colors.textSecondary)
                }
              }
              .margin({ top: 8, bottom: 6 })
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 8 })
          .alignItems(HorizontalAlign.Start)

          // Profile Tabs
          if (!this.notFound) {
            Row() {
              ForEach(['posts', 'replies', 'media', 'likes'] as ('posts' | 'replies' | 'media' | 'likes')[],
                (tab: 'posts' | 'replies' | 'media' | 'likes') => {
                  Column() {
                    Text(tab === 'posts' ? '帖子' : tab === 'replies' ? '回复' : tab === 'media' ? '媒体' : '喜欢')
                      .fontSize(14)
                      .fontWeight(this.activeTab === tab ? FontWeight.Bold : FontWeight.Medium)
                      .fontColor(this.activeTab === tab ? this.colors.textPrimary : this.colors.textSecondary)
                      .margin({ top: 12, bottom: 10 })
                    Row()
                      .width(44)
                      .height(3.5)
                      .borderRadius(2)
                      .backgroundColor(this.activeTab === tab ? this.colors.accent : '#00000000')
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Center)
                  .onClick(() => this.selectTab(tab))
                }, (tab: string) => `${tab}_${this.activeTab}_${this.colors.mode}`)
            }
            .width('100%')
            .border({ width: { bottom: 0.5 }, color: this.colors.border })
          }
        }
        .width('100%')
        .backgroundColor(this.colors.bg)
      }

      if (this.notFound) {
        ListItem() {
          Column({ space: 8 }) {
            Text('用户不存在或暂时无法查看')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.colors.textPrimary)
            Text('请检查用户名是否正确，或稍后再试。')
              .fontSize(14)
              .fontColor(this.colors.textSecondary)
          }
          .width('100%')
          .padding({ top: 48, bottom: 64, left: 32, right: 32 })
          .border({ width: { top: 0.5 }, color: this.colors.border })
          .alignItems(HorizontalAlign.Center)
        }
      } else if (this.isLoading) {
        ListItem() {
          Column() {
            LoadingProgress()
              .width(26)
              .height(26)
              .color(this.colors.accent)
          }
          .width('100%')
          .padding({ top: 48, bottom: 48 })
          .alignItems(HorizontalAlign.Center)
        }
      } else if (this.tweets.length === 0) {
        ListItem() {
          Column({ space: 8 }) {
            Text(this.oauthTimelineOnly ? '完整的个人帖子可在 X 中查看。' : '这里暂时还没有帖子')
              .fontSize(15)
              .fontColor(this.colors.textSecondary)
          }
          .width('100%')
          .padding({ top: 64, bottom: 64 })
          .alignItems(HorizontalAlign.Center)
        }
      } else {
        ForEach(this.tweets, (tweet: XTweet) => {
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
      .contentEndOffset((this.showBackButton ? 24 : 82) + windowInsetVp(this.getUIContext(), this.windowInsets.bottom))
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .nestedScroll({ scrollForward: NestedScrollMode.SELF_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })
      .gesture(
        PanGesture({ direction: PanDirection.Horizontal, distance: 24 })
          .onActionStart((event: GestureEvent) => {
            this.panStartX = event.fingerList.length > 0 ? event.fingerList[0].globalX : 0;
          })
          .onActionEnd((event: GestureEvent) => this.switchTabBySwipe(event.offsetX))
      )
      .onDidScroll((scrollOffset: number, scrollState: ScrollState) => {
        if (scrollState !== ScrollState.Idle) {
          this.cumulativeScrollY = Math.max(0, this.cumulativeScrollY + scrollOffset);
          const scrolledPast = this.cumulativeScrollY > 96;
          if (scrolledPast !== this.bannerScrolledAway) {
            this.bannerScrolledAway = scrolledPast;
          }
          if (!this.showBackButton && scrollOffset !== 0) {
            if ((scrollOffset > 0) !== (this.scrollAccumulated > 0)) this.scrollAccumulated = 0;
            this.scrollAccumulated += scrollOffset;
            if (this.scrollAccumulated > PROFILE_SCROLL_TOGGLE_DISTANCE) {
              this.onScrollDirectionChange(true);
            } else if (this.scrollAccumulated < -PROFILE_SCROLL_TOGGLE_DISTANCE) {
              this.onScrollDirectionChange(false);
            }
          }
        }
      })
      .onReachStart(() => {
        this.cumulativeScrollY = 0;
        this.scrollAccumulated = 0;
        this.bannerScrolledAway = false;
        if (!this.showBackButton) {
          this.onScrollDirectionChange(false);
        }
      })
    }
    .width(LayoutPolicy.matchParent)
    .height(LayoutPolicy.matchParent)
  }

  build() {
    XHdsPageScaffold({
      colors: this.colors,
      immersiveEnabled: this.immersiveEnabled,
      mediaHeader: this.user.bannerUrl.length > 0,
      scrollers: [this.profileScroller],
      hasCustomHeader: true,
      customHeader: (): void => { this.profileHeader(); },
      content: (): void => { this.profileBody(); }
    })
  }
}
