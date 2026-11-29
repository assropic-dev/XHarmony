import { ComponentContent, curves } from '@kit.ArkUI';
import { createEmptyUser, XLoadPhase, XNotification, XUser } from '../models/XModels';
import { DARK_COLORS, XColors } from '../theme/XTheme';
import { XAvatar } from '../components/XAvatar';
import { XHdsPageScaffold } from '../components/XHdsAdapters';
import { XLuminousButton } from '../components/XLuminousEffects';
import { XTapGuard } from '../components/XTapGuard';

// Same header as Home: HDS mini bar (avatar, centred title, gradient blur, no hard edge). The filter tabs are the
// first row of the list and scroll with the notifications. Refresh shows its progress next to the title, because
// the list top sits under the bar where Refresh's own spinner would be hidden.
@Builder
function emptyNotifRefreshContent() {
  Column().width('100%').height(0)
}

// System notifications may have no actor profile.
export function isSystemNotificationActor(user: XUser): boolean {
  return user.id === 'sys';
}

@Component
export struct NotificationsView {
  @Consume('xReadOnlyTimeline') private oauthTimelineOnly: boolean = false;
  @State private headerOffset: number = 96;
  @State private tabBottomInset: number = 0;
  @State private pullRefreshing: boolean = false;
  private refreshContent?: ComponentContent<Object>;
  @Prop colors: XColors = DARK_COLORS;
  @Prop immersiveEnabled: boolean = true;
  @Prop notifications: XNotification[] = [];
  @Prop isLoggedIn: boolean = false;
  @Prop currentUser: XUser = createEmptyUser();
  @Prop phase: XLoadPhase = 'idle';
  // Index bumps this each time the user comes back to the Notifications tab.
  @Prop @Watch('onRefreshSeqChanged') refreshSeq: number = 0;

  @State private activeTab: 'all' | 'verified' | 'mentions' = 'all';
  @State private tabRowWidth: number = 360;
  private notifScroller: Scroller = new Scroller();
  // The page has no horizontal gesture, so a sideways swipe over a row would end as its click.
  private tapGuard: XTapGuard = new XTapGuard();

  onRefreshNotifications: (tab: 'all' | 'mentions') => void = () => {};
  onOpenDrawer: () => void = () => {};
  onScrollerReady: (scroller: Scroller) => void = () => {};
  onTapNotification: (notif: XNotification) => void = () => {};
  onTapActor: (user: XUser) => void = () => {};

  aboutToAppear(): void {
    this.refreshContent = new ComponentContent(this.getUIContext(), wrapBuilder(emptyNotifRefreshContent));
    this.onScrollerReady(this.notifScroller);
    this.onRefreshNotifications('all');
  }

  aboutToDisappear(): void {
    this.refreshContent?.dispose();
  }

  onRefreshSeqChanged(): void {
    if (this.phase !== 'loading') this.refreshCurrentTab();
  }

  private refreshCurrentTab(): void {
    this.onRefreshNotifications(this.activeTab === 'mentions' ? 'mentions' : 'all');
  }

  private isLoadingList(): boolean {
    return this.phase === 'loading' || (this.phase === 'idle' && this.isLoggedIn && !this.oauthTimelineOnly);
  }

  private filteredNotifications(): XNotification[] {
    if (this.activeTab === 'verified') {
      return this.notifications.filter((n: XNotification) => n.actor.verified && !isSystemNotificationActor(n.actor));
    }
    if (this.activeTab === 'mentions') {
      return this.notifications.filter((n: XNotification) => n.type === 'mention' || n.type === 'reply' || n.type === 'quote');
    }
    return this.notifications;
  }

  private iconForType(type: string): Resource {
    if (type === 'like') {
      return $r('sys.symbol.heart_fill');
    }
    if (type === 'repost') {
      return $r('sys.symbol.repeat');
    }
    if (type === 'follow') {
      return $r('sys.symbol.person_crop_circle_fill_1');
    }
    return $r('sys.symbol.ellipsis_message_fill');
  }

  private colorForType(type: string): string {
    if (type === 'like') {
      return this.colors.like;
    }
    if (type === 'repost') {
      return this.colors.repost;
    }
    return this.colors.accent;
  }

  private notifIndicatorX(): number {
    const slot = this.tabRowWidth / 3;
    const idx = this.activeTab === 'all' ? 0 : (this.activeTab === 'verified' ? 1 : 2);
    return idx * slot + (slot - 48) / 2;
  }

  @Builder
  private renderTitleBarStack() {
    Stack({ alignContent: Alignment.Center }) {
      Row() {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          if (this.isLoggedIn) {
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

      Row({ space: 6 }) {
        Text('通知').fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.colors.textPrimary)
          .accessibilityLevel('yes')
        if (this.phase === 'loading') {
          LoadingProgress().width(18).height(18).color(this.colors.textPrimary)
            .accessibilityText('正在刷新通知')
        }
      }
      .height(44)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(44)
  }

  @Builder
  private renderNotifTabs() {
    Stack({ alignContent: Alignment.BottomStart }) {
      Row() {
        ForEach(['all', 'verified', 'mentions'] as ('all' | 'verified' | 'mentions')[],
          (tab: 'all' | 'verified' | 'mentions') => {
            Column() {
              Text(tab === 'all' ? '全部' : tab === 'verified' ? '已认证' : '提及')
                .fontSize(15)
                .fontWeight(this.activeTab === tab ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(this.activeTab === tab ? this.colors.textPrimary : this.colors.textSecondary)
            }
            .layoutWeight(1)
            .height(42)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
            .onClick(() => {
              this.getUIContext().animateTo(
                { curve: curves.responsiveSpringMotion(0.28, 0.78) },
                () => {
                  this.activeTab = tab;
                }
              );
              this.onRefreshNotifications(tab === 'mentions' ? 'mentions' : 'all');
            })
          }, (tab: string) => `${tab}_${this.activeTab}_${this.colors.mode}`)
      }
      .width('100%')
      .height(42)
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        const w = Number(newArea.width);
        if (w > 0) {
          this.tabRowWidth = w;
        }
      })

      Row()
        .width(48)
        .height(3.5)
        .borderRadius(2)
        .backgroundColor(this.colors.accent)
        .translate({ x: this.notifIndicatorX() })
        .animation({ curve: curves.responsiveSpringMotion(0.28, 0.78) })
    }
    .width('100%')
    .height(42)
  }

  @Builder
  private renderEmptyState() {
    Column({ space: 12 }) {
      if (!this.oauthTimelineOnly && this.isLoadingList()) {
        LoadingProgress().width(28).height(28).color(this.colors.textSecondary)
        Text('正在加载通知…')
          .fontSize(15)
          .fontColor(this.colors.textSecondary)
      } else if (!this.oauthTimelineOnly && this.phase === 'error') {
        SymbolGlyph($r('sys.symbol.exclamationmark_triangle_fill'))
          .fontSize(32)
          .fontColor([this.colors.textTertiary])
        Text('通知加载失败')
          .fontSize(15)
          .fontColor(this.colors.textSecondary)
        XLuminousButton({
          label: '点击重试',
          variant: 'accent',
          colors: this.colors,
          immersiveEnabled: this.immersiveEnabled,
          btnHeight: 40,
          fontSizeVal: 14,
          horizontalPad: 24,
          onPress: () => {
            this.refreshCurrentTab();
          }
        })
      } else {
        SymbolGlyph($r('sys.symbol.bell'))
          .fontSize(36)
          .fontColor([this.colors.textTertiary])
        Text(this.oauthTimelineOnly ? '当前 OAuth 模式提供关注时间线。请在 X 中查看通知。' : '暂时还没有新的通知')
          .fontSize(15)
          .fontColor(this.colors.textSecondary)
      }
    }
    .width('100%')
    .padding({ top: 96, bottom: 96 })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private renderNotifBody() {
    // refreshing is released right away: the title shows progress, the list does not stay pushed down.
    Refresh({ refreshing: $$this.pullRefreshing, refreshingContent: this.refreshContent }) {
      List({ scroller: this.notifScroller }) {
        ListItem() {
          Column().width('100%').height(this.headerOffset)
        }
        .accessibilityLevel('no-hide-descendants')
        ListItem() {
          Column() {
            this.renderNotifTabs()
          }
          .width('100%')
          .border({ width: { bottom: 0.5 }, color: this.colors.border })
        }
        if (this.filteredNotifications().length === 0) {
          ListItem() {
            this.renderEmptyState()
          }
        } else {
          ForEach(this.filteredNotifications(), (notif: XNotification) => {
            ListItem() {
              Row({ space: 12 }) {
                Column() {
                  SymbolGlyph(this.iconForType(notif.type))
                    .fontSize(22)
                    .fontColor([this.colorForType(notif.type)])
                }
                .width(34)
                .alignItems(HorizontalAlign.End)
                .padding({ top: 2 })

                Column({ space: 6 }) {
                  Row({ space: 8 }) {
                    XAvatar({
                      avatarUrl: notif.actor.avatarUrl,
                      displayName: notif.actor.name,
                      screenName: notif.actor.screenName,
                      avatarSize: 32
                    })
                    Blank()
                    Text(notif.createdAt)
                      .fontSize(12)
                      .fontColor(this.colors.textSecondary)
                    if (!notif.isRead) {
                      Column()
                        .width(7)
                        .height(7)
                        .borderRadius(3.5)
                        .backgroundColor(this.colors.accent)
                    }
                  }
                  .width('100%')
                  .onClick(() => {
                    if (this.tapGuard.swiped()) return;
                    if (!isSystemNotificationActor(notif.actor)) this.onTapActor(notif.actor);
                  })

                  Text(notif.summaryText)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.colors.textPrimary)
                    .width('100%')

                  if (notif.tweetSnippet.length > 0) {
                    Text(notif.tweetSnippet)
                      .fontSize(14)
                      .lineHeight(20)
                      .fontColor(this.colors.textSecondary)
                      .maxLines(3)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%')
                  }
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
              }
              .width('100%')
              .padding({ left: 14, right: 16, top: 14, bottom: 14 })
              .backgroundColor(notif.isRead ? this.colors.bg : this.colors.bgCard)
              .border({ width: { bottom: 0.5 }, color: this.colors.border })
              .alignItems(VerticalAlign.Top)
              .onClick(() => {
                if (this.tapGuard.swiped()) return;
                this.onTapNotification(notif);
              })
            }
          }, (notif: XNotification) => `${notif.id}_${notif.isRead}_${this.colors.mode}`)
        }
      }
      .width(LayoutPolicy.matchParent)
      .height(LayoutPolicy.matchParent)
      .contentEndOffset(82 + this.tabBottomInset)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .nestedScroll({ scrollForward: NestedScrollMode.SELF_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })
      .onTouch((event: TouchEvent) => this.tapGuard.track(event))
    }
    .onRefreshing(() => {
      if (!this.oauthTimelineOnly) this.refreshCurrentTab();
      setTimeout(() => { this.pullRefreshing = false; }, 0);
    })
    .width(LayoutPolicy.matchParent)
    .height(LayoutPolicy.matchParent)
  }

  build() {
    XHdsPageScaffold({
      colors: this.colors,
      immersiveEnabled: this.immersiveEnabled,
      scrollers: [this.notifScroller],
      hideBackButton: true,
      hasCustomHeader: true,
      customHeader: (): void => {
        this.renderTitleBarStack();
      },
      onHeaderLayout: (height: number, inset: number) => {
        this.headerOffset = height;
        this.tabBottomInset = inset;
      },
      content: (): void => { this.renderNotifBody(); }
    })
  }
}
