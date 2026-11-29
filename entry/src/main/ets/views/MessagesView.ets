import { XDMConversation, XDMMessage } from '../models/XModels';
import { DARK_COLORS, XColors } from '../theme/XTheme';
import { XAvatar } from '../components/XAvatar';
import { XHdsPageScaffold } from '../components/XHdsAdapters';
import { XLuminousIconButton } from '../components/XLuminousEffects';
import { XTapGuard } from '../components/XTapGuard';
import { window } from '@kit.ArkUI';

@Component
export struct DMChatOverlay {
  @State private headerOffset: number = 44;
  @State private bottomInset: number = 0;
  @State private footerHeight: number = 60;
  @Prop colors: XColors = DARK_COLORS;
  @Prop immersiveEnabled: boolean = true;
  @Prop @Watch('onMessagesChanged') conversation: XDMConversation;

  @State private draftMessage: string = '';
  // The input bar sits on the keyboard while it is up, so it drops the navigation bar inset then.
  @State private keyboardShown: boolean = false;
  private chatScroller: Scroller = new Scroller();
  private shownMessageCount: number = 0;
  private keyboardWindow?: window.Window;
  private keyboardListener: (height: number) => void = (height: number) => {
    this.keyboardShown = height > 0;
  };

  onClose: () => void = () => {};
  onSendMessage: (conversationId: string, text: string) => void = () => {};

  aboutToAppear(): void {
    this.shownMessageCount = this.conversation.messages.length;
    this.keyboardWindow = AppStorage.get<window.Window>('mainWindow');
    try {
      this.keyboardWindow?.on('keyboardHeightChange', this.keyboardListener);
    } catch (_err) {
    }
  }

  aboutToDisappear(): void {
    try {
      this.keyboardWindow?.off('keyboardHeightChange', this.keyboardListener);
    } catch (_err) {
    }
  }

  // A sent or received message scrolls the conversation to its newest entry.
  onMessagesChanged(): void {
    const count = this.conversation.messages.length;
    if (count === this.shownMessageCount) {
      return;
    }
    this.shownMessageCount = count;
    if (count > 0) {
      this.chatScroller.scrollToIndex(count - 1, true, ScrollAlign.END);
    }
  }

  private sendDraft(): void {
    if (this.draftMessage.trim().length > 0) {
      this.onSendMessage(this.conversation.id, this.draftMessage);
      this.draftMessage = '';
    }
  }

  @Builder
  private renderChatBody() {
    Stack({ alignContent: Alignment.Bottom }) {
      // Opens on the newest message.
      List({ space: 10, scroller: this.chatScroller,
        initialIndex: Math.max(0, this.conversation.messages.length - 1) }) {
        ForEach(this.conversation.messages, (msg: XDMMessage) => {
          ListItem() {
            Column({ space: 4 }) {
              Row() {
                if (msg.isMine) {
                  Blank()
                }
                Text(msg.text)
                  .fontSize(15)
                  .lineHeight(21)
                  .fontColor(msg.isMine ? this.colors.accentOnText : this.colors.textPrimary)
                  .backgroundColor(msg.isMine ? this.colors.accent : this.colors.bgInput)
                  .padding({ left: 14, right: 14, top: 10, bottom: 10 })
                  .borderRadius(18)
                  .constraintSize({ maxWidth: '78%' })
                if (!msg.isMine) {
                  Blank()
                }
              }
              .width('100%')

              Row() {
                if (msg.isMine) {
                  Blank()
                }
                Text(msg.createdAt)
                  .fontSize(11)
                  .fontColor(this.colors.textTertiary)
                  .padding({ left: 6, right: 6 })
                if (!msg.isMine) {
                  Blank()
                }
              }
              .width('100%')
            }
            .width('100%')
          }
        }, (msg: XDMMessage) => `${msg.id}_${this.colors.mode}`)
      }
      .width('100%')
      .height('100%')
      .padding({ left: 14, right: 14 })
      .contentStartOffset(this.headerOffset + 12)
      .contentEndOffset(this.footerHeight + 12)
      .fadingEdge(this.immersiveEnabled)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .nestedScroll({ scrollForward: NestedScrollMode.SELF_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })

      Row({ space: 10 }) {
        TextInput({ text: this.draftMessage, placeholder: '发送私信…' })
          .placeholderColor(this.colors.textSecondary)
          .fontColor(this.colors.textPrimary)
          .fontSize(15)
          .backgroundColor(this.colors.bgInput)
          .borderRadius(20)
          .padding({ left: 14, right: 14 })
          .height(40)
          .layoutWeight(1)
          .onChange((val: string) => {
            this.draftMessage = val;
          })
          .onSubmit(() => {
            this.sendDraft();
          })

        XLuminousIconButton({
          label: '发送私信',
          iconRes: $r('sys.symbol.paperplane_fill'),
          colors: this.colors,
          immersiveEnabled: this.immersiveEnabled,
          circleSize: 40,
          iconSize: 17,
          accentFilled: this.draftMessage.trim().length > 0,
          onPress: () => {
            this.sendDraft();
          }
        })
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 10, bottom: (this.keyboardShown ? 0 : this.bottomInset) + 10 })
      .onAreaChange((_old: Area, area: Area) => { this.footerHeight = Number(area.height); })
      .backgroundColor(this.immersiveEnabled ? Color.Transparent : this.colors.bg)
      .backgroundBlurStyle(
        this.immersiveEnabled ? BlurStyle.BACKGROUND_THIN : BlurStyle.NONE,
        {
          colorMode: this.colors.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
          adaptiveColor: AdaptiveColor.DEFAULT,
          scale: 1.0,
          policy: BlurStyleActivePolicy.FOLLOWS_WINDOW_ACTIVE_STATE
        }
      )
      .border({ width: { top: 0.5 }, color: this.colors.border })
    }
    .width(LayoutPolicy.matchParent)
    .height(LayoutPolicy.matchParent)
  }

  build() {
    XHdsPageScaffold({
      colors: this.colors,
      immersiveEnabled: this.immersiveEnabled,
      scrollers: [this.chatScroller],

      mainTitle: this.conversation.peer.name,
      subTitle: `@${this.conversation.peer.screenName}`,
      hideBackButton: false,

      onBack: () => {
        this.onClose();
      },
      onHeaderLayout: (height: number, inset: number) => {
        this.headerOffset = height;
        this.bottomInset = inset;
      },
      content: (): void => { this.renderChatBody(); }
    })
  }
}

@Component
export struct MessagesView {
  @Consume('xReadOnlyTimeline') private oauthTimelineOnly: boolean = false;
  @State private headerOffset: number = 44;
  @State private tabBottomInset: number = 0;
  @Prop colors: XColors = DARK_COLORS;
  @Prop immersiveEnabled: boolean = true;
  @Prop conversations: XDMConversation[] = [];

  @State private filterText: string = '';
  private inboxScroller: Scroller = new Scroller();
  // The inbox has no horizontal gesture, so a sideways swipe over a conversation would end as its click.
  private tapGuard: XTapGuard = new XTapGuard();

  onOpenConversation: (conversationId: string) => void = () => {};
  onOpenWebDM: () => void = () => {};
  onScrollerReady: (scroller: Scroller) => void = () => {};

  aboutToAppear(): void {
    this.onScrollerReady(this.inboxScroller);
  }

  private filteredConversations(): XDMConversation[] {
    const q = this.filterText.trim().toLowerCase();
    if (q.length === 0) {
      return this.conversations;
    }
    return this.conversations.filter((c: XDMConversation) =>
      c.peer.name.toLowerCase().includes(q) ||
      c.peer.screenName.toLowerCase().includes(q) ||
      c.lastMessageText.toLowerCase().includes(q)
    );
  }

  @Builder
  private renderConvAvatar(conv: XDMConversation) {
    XAvatar({
      avatarUrl: conv.peer.avatarUrl,
      displayName: conv.peer.name,
      screenName: conv.peer.screenName,
      avatarSize: 44
    })
  }

  @Builder
  private renderInboxSearchBar() {
    Row() {
      Search({ value: this.filterText, placeholder: '搜索私信联系人或消息' })
        .height(40)
        .margin(0)
        .width('100%')
        .backgroundColor(this.colors.bgInput)
        .placeholderColor(this.colors.textSecondary)
        .fontColor(this.colors.textPrimary)
        .searchIcon({ color: this.colors.textSecondary })
        .cancelButton({ style: CancelButtonStyle.INPUT, icon: { color: this.colors.textSecondary } })
        .onChange((val: string) => {
          this.filterText = val;
        })
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 4, bottom: 8 })
  }

  @Builder
  private renderInboxBody() {
    List({ scroller: this.inboxScroller }) {
      // HDS large titles snap the bound list to offset 0 when a drag ends, so the space under the title is
      // a real first item (offset 0 = top) instead of contentStartOffset (top at a negative offset).
      ListItem() {
        Column().width('100%').height(this.headerOffset)
      }
      .accessibilityLevel('no-hide-descendants')
      if (this.filteredConversations().length === 0) {
        ListItem() {
          Column({ space: 10 }) {
            SymbolGlyph($r('sys.symbol.envelope'))
              .fontSize(36)
              .fontColor([this.colors.textTertiary])
            Text(this.oauthTimelineOnly ? '当前 OAuth 模式提供关注时间线。请在 X 中查看私信。' :
              '暂无私信会话')
              .fontSize(15)
              .fontColor(this.colors.textSecondary)
              .textAlign(TextAlign.Center)
              .padding({ left: 32, right: 32 })
          }
          .width('100%')
          .padding({ top: 96 })
          .alignItems(HorizontalAlign.Center)
        }
      } else {
        ForEach(this.filteredConversations(), (conv: XDMConversation) => {
          ListItem() {
            Button({ type: ButtonType.Normal, stateEffect: true }) {
              Row({ space: 12 }) {
                this.renderConvAvatar(conv)
                Column({ space: 4 }) {
                  Row({ space: 6 }) {
                    Text(conv.peer.name).fontSize(16).fontWeight(FontWeight.Bold)
                      .fontColor(this.colors.textPrimary).layoutWeight(1)
                      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(conv.lastMessageTime).fontSize(12).fontColor(this.colors.textSecondary)
                    if (conv.unreadCount > 0) {
                      Text(`${conv.unreadCount}`).fontSize(12).fontWeight(FontWeight.Bold)
                        .fontColor(this.colors.accentOnText).backgroundColor(this.colors.accent)
                        .borderRadius(10).padding({ left: 6, right: 6 })
                    }
                  }
                  .width('100%')
                  Text(`@${conv.peer.screenName}`).fontSize(13).fontColor(this.colors.textSecondary)
                    .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(conv.lastMessageText).fontSize(14)
                    .fontColor(conv.unreadCount > 0 ? this.colors.textPrimary : this.colors.textSecondary)
                    .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .layoutWeight(1).alignItems(HorizontalAlign.Start)
              }
              .width('100%').alignItems(VerticalAlign.Top)
            }
            .width('100%').constraintSize({ minHeight: 64 }).borderRadius(0)
            .padding({ left: 16, right: 16, top: 12, bottom: 12 }).backgroundColor(Color.Transparent)
            // Row separators belong to the conversations: a List divider would also draw under the header
            // placeholder item, i.e. a hard line along the blurred title bar.
            .border({ width: { bottom: 0.5 }, color: this.colors.border })
            .accessibilityText(`${conv.peer.name}，${conv.unreadCount} 条未读，${conv.lastMessageTime}，${conv.lastMessageText}`)
            .onClick(() => {
              if (!this.tapGuard.swiped()) this.onOpenConversation(conv.id);
            })
          }
        }, (conv: XDMConversation) => `${conv.id}_${conv.messages.length}_${conv.lastMessageText}_${conv.unreadCount}_${this.colors.mode}`)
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

  build() {
    XHdsPageScaffold({
      colors: this.colors,
      immersiveEnabled: this.immersiveEnabled,
      scrollers: [this.inboxScroller],
      bottomBarHeight: 52,

      mainTitle: '私信',
      hideBackButton: true,
      largeTitle: true,
      hasBottomBar: true,


      menus: [
        {
          icon: $r('sys.symbol.paperplane'),
          label: '打开 X 聊天',
          action: () => {
            this.onOpenWebDM();
          }
        }
      ],
      bottomBar: (): void => {
        this.renderInboxSearchBar();
      },
      onHeaderLayout: (height: number, inset: number) => {
        this.headerOffset = height;
        this.tabBottomInset = inset;
      },
      content: (): void => { this.renderInboxBody(); }
    })
  }
}
