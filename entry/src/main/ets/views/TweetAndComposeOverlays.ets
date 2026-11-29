import { curves, LengthMetrics, uiMaterial, uiObserver } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import {
  ComposeTarget,
  formatCountOrZero,
  LightboxPayload,
  MAX_TWEET_LENGTH,
  weightedTweetLength,
  XMediaItem,
  XQuotedTweet,
  XTweet,
  XUser,
  XRect
} from '../models/XModels';
import { isImmersiveHardwareSupported, LIGHT_COLORS, XColors } from '../theme/XTheme';
import { XAvatar } from '../components/XAvatar';
import { XTweetCard } from '../components/XTweetCard';
import { windowInsetVp, XHdsListCard, XHdsPageScaffold } from '../components/XHdsAdapters';
import { xProxy } from '../services/XProxyService';
import { XTapGuard } from '../components/XTapGuard';

const REPLY_PANEL_HEIGHT: number = 52;
// Capsule ends like the floating Dock; the avatar panel becomes a circle.
const REPLY_PANEL_RADIUS: number = REPLY_PANEL_HEIGHT / 2;

@Component
export struct TweetDetailOverlay {
  @Consume('xReadOnlyTimeline') private oauthTimelineOnly: boolean = false;
  @State private headerOffset: number = 44;
  @State private bottomInset: number = 0;
  @Prop colors: XColors = LIGHT_COLORS;
  @Prop immersiveEnabled: boolean = true;
  @Prop tweet: XTweet;
  @Prop replies: XTweet[] = [];
  @Prop isLoading: boolean = false;
  @Prop currentUser: XUser;
  // False in the read-only OAuth mode: no reply bar.
  @Prop canReply: boolean = true;
  // The focal post was deleted while this page was open.
  @Prop deleted: boolean = false;

  @State private quickReplyText: string = '';
  @State private quickReplySending: boolean = false;
  @State private replyBarAtReplies: boolean = false;
  @State private quickReplyFocused: boolean = false;
  private visibleStart: number = 0;
  private visibleEnd: number = 0;
  private detailScroller: Scroller = new Scroller();

  onClose: () => void = () => {};
  // Resolves true once the reply is published; the field is cleared only then.
  onQuickReply: (text: string, target: XTweet) => Promise<boolean> = async () => false;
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

  // Floating capsule with the HarmonyOS immersive light material. Tabs (the Dock) has a built-in light
  // feedback; plain containers do not, so lightEffect is enabled explicitly and materialColor tints the
  // material so post text behind it stays unreadable. Without immersive hardware: component blur under
  // a tint; immersive effects off: solid elevated colour.
  private replyMaterialKey: string = '';
  private replyMaterial: uiMaterial.Material | undefined = undefined;

  private replyPanelMaterial(): uiMaterial.Material | undefined {
    const key = `${this.colors.mode}_${this.immersiveEnabled}`;
    if (key === this.replyMaterialKey) return this.replyMaterial;
    this.replyMaterialKey = key;
    this.replyMaterial = undefined;
    if (isImmersiveHardwareSupported()) {
      if (!this.immersiveEnabled) {
        this.replyMaterial = uiMaterial.Material.empty;
      } else {
        try {
          this.replyMaterial = new uiMaterial.ImmersiveMaterial({
            style: uiMaterial.ImmersiveStyle.THIN,
            interactive: true,
            colorInvert: false,
            lightEffect: { color: Color.White }
          });
        } catch (_err) {
          this.replyMaterial = undefined;
        }
      }
    }
    return this.replyMaterial;
  }

  // Layers of each capsule: frostedBase() keeps post text behind it unreadable (an ImmersiveMaterial tint
  // cannot: its filter keeps content visible unless the colour is fully opaque); capsuleLight() on the
  // content node adds the immersive material with explicit light feedback; capsuleShell() shapes and
  // shadows the whole capsule.
  @Styles
  capsuleShell() {
    .borderRadius(REPLY_PANEL_RADIUS)
    .shadow({ radius: 18, color: this.colors.isDark ? '#73000000' : '#24000000', offsetY: 4 })
  }

  @Styles
  capsuleLight() {
    .borderRadius(REPLY_PANEL_RADIUS)
    .systemMaterial(this.replyPanelMaterial())
  }

  @Builder
  private frostedBase() {
    Column()
      .width('100%')
      .height('100%')
      .borderRadius(REPLY_PANEL_RADIUS)
      // 55% tint over an ultra-thick blur: the glass and blurred content stay visible, the field stays readable.
      .backgroundColor(this.immersiveEnabled ? '#8C' + this.colors.bgElevated.slice(1) : this.colors.bgElevated)
      .backgroundBlurStyle(this.immersiveEnabled ? BlurStyle.COMPONENT_ULTRA_THICK : BlurStyle.NONE, {
        colorMode: this.colors.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
        adaptiveColor: AdaptiveColor.DEFAULT,
        scale: 1.0
      })
      .border({ width: 0.5, color: this.colors.border, radius: REPLY_PANEL_RADIUS })
      .hitTestBehavior(HitTestMode.None)
  }

  // The reply bar appears once the reader reaches the replies, and stays while it is being used.
  private updateReplyBar(start: number, end: number): void {
    this.visibleStart = start;
    this.visibleEnd = end;
    const atReplies = start >= 1 || (end >= 1 && this.detailScroller.isAtEnd());
    if (atReplies !== this.replyBarAtReplies) {
      this.getUIContext().animateTo({ duration: 260, curve: Curve.FastOutSlowIn }, () => {
        this.replyBarAtReplies = atReplies;
      });
    }
  }

  private replyAllowed(): boolean {
    return this.canReply && !this.deleted;
  }

  private showReplyBar(): boolean {
    return this.replyAllowed() && (this.replyBarAtReplies || this.quickReplyFocused || this.hasQuickReplyText());
  }

  private hasQuickReplyText(): boolean {
    return this.quickReplyText.trim().length > 0;
  }

  private canSendQuickReply(): boolean {
    return this.hasQuickReplyText() && !this.quickReplySending;
  }

  private async submitQuickReply(): Promise<void> {
    if (!this.canSendQuickReply()) return;
    const text = this.quickReplyText;
    this.quickReplySending = true;
    let ok = false;
    try {
      ok = await this.onQuickReply(text, this.tweet);
    } catch (_err) {
      ok = false;
    }
    this.quickReplySending = false;
    // Text typed while the reply was being sent stays in the field.
    if (ok && this.quickReplyText === text) {
      this.quickReplyText = '';
    }
  }

  @Builder
  private renderDetailBody() {
    Stack({ alignContent: Alignment.Bottom }) {
        List({ scroller: this.detailScroller }) {
          // A post deleted while its page is open is replaced by a notice.
          if (this.deleted) {
            ListItem() {
              Column() {
                Text('这条帖子已被删除')
                  .fontSize(15)
                  .fontColor(this.colors.textSecondary)
                  .width('100%')
                  .padding({ left: 16, right: 16, top: 14, bottom: 14 })
                  .borderRadius(14)
                  .backgroundColor(this.colors.bgInput)
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 12, bottom: 12 })
              .border({ width: { bottom: 0.5 }, color: this.colors.border })
            }
          }

          ListItem() {
            Column() {
              XTweetCard({
                tweet: this.tweet,
                colors: this.colors,
                immersiveEnabled: this.immersiveEnabled,
                isDetailFocal: true,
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

              Row({ space: 16 }) {
                Row({ space: 4 }) {
                  Text(formatCountOrZero(this.tweet.repostCount))
                    .fontSize(14)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.colors.textPrimary)
                  Text('转帖')
                    .fontSize(13)
                    .fontColor(this.colors.textSecondary)
                }
                Row({ space: 4 }) {
                  Text(formatCountOrZero(this.tweet.likeCount))
                    .fontSize(14)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.colors.textPrimary)
                  Text('喜欢')
                    .fontSize(13)
                    .fontColor(this.colors.textSecondary)
                }
                Row({ space: 4 }) {
                  Text(formatCountOrZero(this.tweet.bookmarkCount))
                    .fontSize(14)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.colors.textPrimary)
                  Text('书签')
                    .fontSize(13)
                    .fontColor(this.colors.textSecondary)
                }
                Row({ space: 4 }) {
                  Text(formatCountOrZero(this.tweet.viewCount))
                    .fontSize(14)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.colors.textPrimary)
                  Text('查看')
                    .fontSize(13)
                    .fontColor(this.colors.textSecondary)
                }
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 12, bottom: 12 })
              .border({ width: { bottom: 0.5 }, color: this.colors.border })
            }
          }
          .visibility(this.deleted ? Visibility.None : Visibility.Visible)

          if (this.isLoading) {
            ListItem() {
              Row({ space: 8 }) {
                LoadingProgress()
                  .width(22)
                  .height(22)
                  .color(this.colors.accent)
                Text('正在加载回复…')
                  .fontSize(13)
                  .fontColor(this.colors.textSecondary)
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
              .padding({ top: 32, bottom: 32 })
            }
          } else if (this.replies.length === 0) {
            ListItem() {
              Text(this.oauthTimelineOnly ? '完整回复可在 X 中查看。' : '还没有回复，抢先说点什么吧')
                .fontSize(14)
                .fontColor(this.colors.textSecondary)
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding({ top: 36, bottom: 36 })
            }
          } else {
            ForEach(this.replies, (rep: XTweet) => {
              ListItem() {
                XTweetCard({
                  tweet: rep,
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
            }, (rep: XTweet) => `${rep.id}_${this.colors.mode}_${this.immersiveEnabled}_${rep.isLiked}_${rep.isReposted}_${rep.isBookmarked}_${rep.likeCount}_${rep.repostCount}_${rep.replyCount}_${rep.poll ? rep.poll.votedIndex : -1}`)
          }

        }
        .width('100%')
        .height('100%')
        .contentStartOffset(this.headerOffset)
        .contentEndOffset(this.replyAllowed() ? REPLY_PANEL_HEIGHT + 18 + this.bottomInset + 12 : 28 + this.bottomInset)
        .onScrollIndex((start: number, end: number) => this.updateReplyBar(start, end))
        // A tall focal post can reach the bottom without any visible index changing.
        .onReachEnd(() => this.updateReplyBar(this.visibleStart, this.visibleEnd))
        .onScrollStop(() => this.updateReplyBar(this.visibleStart, this.visibleEnd))
        .fadingEdge(this.immersiveEnabled)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .nestedScroll({ scrollForward: NestedScrollMode.SELF_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })

        // Two independent floating capsules (avatar, reply field), shown only at the replies.
        if (this.showReplyBar()) {
          Row({ space: 10 }) {
            Stack() {
              this.frostedBase()
              Stack() {
                XAvatar({
                  avatarUrl: this.currentUser.avatarUrl,
                  displayName: this.currentUser.name,
                  screenName: this.currentUser.screenName,
                  avatarSize: 38
                })
              }
              .width('100%')
              .height('100%')
              .alignContent(Alignment.Center)
              .capsuleLight()
            }
            .width(REPLY_PANEL_HEIGHT)
            .height(REPLY_PANEL_HEIGHT)
            .accessibilityText(`当前账号 ${this.currentUser.name}`)
            .capsuleShell()

            Stack() {
              this.frostedBase()
              Row({ space: 6 }) {
                TextInput({ text: this.quickReplyText, placeholder: `回复 @${this.tweet.author.screenName}` })
                  .placeholderColor(this.colors.textSecondary)
                  .fontColor(this.colors.textPrimary)
                  .caretColor(this.colors.accent)
                  .fontSize(15)
                  .backgroundColor(Color.Transparent)
                  .borderRadius(0)
                  .padding({ left: 4, right: 4 })
                  .height(REPLY_PANEL_HEIGHT)
                  .layoutWeight(1)
                  .enterKeyType(EnterKeyType.Send)
                  .onChange((val: string) => {
                    this.quickReplyText = val;
                  })
                  .onFocus(() => { this.quickReplyFocused = true; })
                  .onBlur(() => { this.quickReplyFocused = false; })
                  .onSubmit(() => { this.submitQuickReply(); })
                Button(this.quickReplySending ? '发送中…' : '回复', { type: ButtonType.Capsule, stateEffect: true })
                  .height(36)
                  .padding({ left: 14, right: 14 })
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.canSendQuickReply() ? this.colors.accentOnText : this.colors.textTertiary)
                  .backgroundColor(this.canSendQuickReply() ? this.colors.accent : Color.Transparent)
                  .enabled(this.canSendQuickReply())
                  .onClick(() => { this.submitQuickReply(); })
              }
              .width('100%')
              .height('100%')
              .padding({ left: 18, right: 8 })
              .alignItems(VerticalAlign.Center)
              .capsuleLight()
            }
            .height(REPLY_PANEL_HEIGHT)
            .layoutWeight(1)
            .capsuleShell()
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .padding({ left: 16, right: 16, top: 8, bottom: this.bottomInset + 10 })
          .transition(TransitionEffect.move(TransitionEdge.BOTTOM).combine(TransitionEffect.OPACITY))
        }
      }
      .width(LayoutPolicy.matchParent)
      .height(LayoutPolicy.matchParent)
  }

  build() {
    XHdsPageScaffold({
      colors: this.colors,
      immersiveEnabled: this.immersiveEnabled,
      scrollers: [this.detailScroller],

      mainTitle: '帖子',
      hideBackButton: false,

      onBack: () => {
        this.onClose();
      },
      onHeaderLayout: (height: number, inset: number) => {
        this.headerOffset = height;
        this.bottomInset = inset;
      },
      content: (): void => { this.renderDetailBody(); }
    })
  }
}

@Component
export struct ComposeOverlay {
  @StorageProp('xWindowInsets') private windowInsets: Padding = { top: 0, bottom: 0 };
  @State private headerHeight: number = 56;
  private composeScroller: Scroller = new Scroller();
  @State private footerHeight: number = 60;
  @Prop colors: XColors = LIGHT_COLORS;
  @Prop immersiveEnabled: boolean = true;
  @Prop currentUser: XUser;
  @Prop target: ComposeTarget = { mode: 'new' };
  // False when the current sign-in cannot publish images or polls: those entries are hidden.
  @Prop attachmentsSupported: boolean = true;

  @State private text: string = '';
  @State private pickedImages: string[] = [];
  @State private showPollEditor: boolean = false;
  @State private pollOpt1: string = '';
  @State private pollOpt2: string = '';
  @State private pollOpt3: string = '';
  @State private isSubmitting: boolean = false;
  @State private showDiscardSheet: boolean = false;
  // Set once the page is gone (e.g. back pressed while sending), so a late result does not pop another page.
  private disposed: boolean = false;
  // Bumped by the page's back handler (when wired) so leaving with a draft asks first, like “取消”.
  @StorageProp('xComposeCloseRequest') @Watch('onCloseRequested') private closeRequest: number = 0;

  onClose: () => void = () => {};
  onSubmit: (
    text: string,
    mediaUris: string[],
    pollOptions: string[],
    replyTo?: XTweet,
    quoteTweet?: XTweet
  ) => Promise<boolean> = async () => false;

  aboutToAppear(): void {
    if (this.target.initialText && this.target.initialText.length > 0 && this.text.length === 0) {
      this.text = this.target.initialText;
    }
  }

  aboutToDisappear(): void {
    this.disposed = true;
  }

  onCloseRequested(): void {
    this.requestClose();
  }

  private hasDraft(): boolean {
    return this.text.trim().length > 0 || this.hasAttachments() || (this.attachmentsSupported && this.showPollEditor &&
      (this.pollOpt1.trim().length > 0 || this.pollOpt2.trim().length > 0 || this.pollOpt3.trim().length > 0));
  }

  // Leaving with a draft asks first; a post already being sent is left to finish.
  private requestClose(): void {
    if (this.showDiscardSheet) return;
    if (!this.isSubmitting && this.hasDraft()) {
      this.showDiscardSheet = true;
      return;
    }
    this.onClose();
  }

  private focusEditor(): void {
    // After the page transition, so the keyboard opens on the new page.
    setTimeout(() => {
      if (this.disposed) return;
      try {
        this.getUIContext().getFocusController().requestFocus('xhComposeInput');
      } catch (_err) {
      }
    }, 350);
  }

  private async pickPhotos(): Promise<void> {
    try {
      const picker = new photoAccessHelper.PhotoViewPicker();
      const opts = new photoAccessHelper.PhotoSelectOptions();
      opts.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      opts.maxSelectNumber = Math.max(1, 4 - this.pickedImages.length);
      const res = await picker.select(opts);
      if (res && res.photoUris && res.photoUris.length > 0) {
        const merged: string[] = [...this.pickedImages];
        for (let i = 0; i < res.photoUris.length && merged.length < 4; i++) {
          merged.push(res.photoUris[i]);
        }
        this.pickedImages = merged;
      }
    } catch (_err) {
    }
  }

  private removeImage(index: number): void {
    const next: string[] = [];
    for (let i = 0; i < this.pickedImages.length; i++) {
      if (i !== index) {
        next.push(this.pickedImages[i]);
      }
    }
    this.pickedImages = next;
  }

  private hasAttachments(): boolean {
    return this.attachmentsSupported && this.pickedImages.length > 0;
  }

  private textLength(): number {
    return weightedTweetLength(this.text);
  }

  private canPublish(): boolean {
    return !this.isSubmitting && this.textLength() <= MAX_TWEET_LENGTH &&
      (this.text.trim().length > 0 || this.hasAttachments());
  }

  private async handlePublish(): Promise<void> {
    if (!this.canPublish()) {
      return;
    }
    this.isSubmitting = true;
    const pollOpts: string[] = [];
    if (this.attachmentsSupported && this.showPollEditor) {
      if (this.pollOpt1.trim().length > 0) pollOpts.push(this.pollOpt1.trim());
      if (this.pollOpt2.trim().length > 0) pollOpts.push(this.pollOpt2.trim());
      if (this.pollOpt3.trim().length > 0) pollOpts.push(this.pollOpt3.trim());
    }
    const ok = await this.onSubmit(
      this.text,
      this.attachmentsSupported ? this.pickedImages : [],
      pollOpts,
      this.target.mode === 'reply' ? this.target.targetTweet : undefined,
      this.target.mode === 'quote' ? this.target.targetTweet : undefined
    );
    if (this.disposed) {
      return;
    }
    this.isSubmitting = false;
    if (ok) {
      this.onClose();
    }
  }

  @Builder
  private composeHeader() {
    Row() {
      Button('取消', { type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL, controlSize: ControlSize.SMALL })
        .height(40).fontSize(15)
        .fontColor(this.colors.textPrimary)
        .onClick(() => {
          this.requestClose();
        })

      Blank()

      Button(
        this.isSubmitting ? '发布中…' : (this.target.mode === 'reply' ? '回复' : '发布'),
        {
          type: ButtonType.Capsule,
          buttonStyle: this.canPublish() ? ButtonStyleMode.EMPHASIZED : ButtonStyleMode.NORMAL,
          controlSize: ControlSize.SMALL
        }
      )
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.canPublish() ? this.colors.accentOnText : this.colors.textTertiary)
        .backgroundColor(this.canPublish() ? this.colors.accent : this.colors.bgInput)
        .enabled(this.canPublish())
        .height(40)
        .padding({ left: 16, right: 16 })
        .onClick(() => {
          this.handlePublish();
        })
    }
    .width('100%')
    .height(44).padding({ left: 12, right: 16 })
    .id('xhComposeHeader')
  }

  @Builder
  private composeBody() {
    RelativeContainer() {
      Scroll(this.composeScroller) {
        Column() {
          if (this.target.mode === 'reply' && this.target.targetTweet) {
            Row({ space: 6 }) {
              Text('回复给')
                .fontSize(13)
                .fontColor(this.colors.textSecondary)
              Text(`@${this.target.targetTweet.author.screenName}`)
                .fontSize(13)
                .fontColor(this.colors.linkColor)
            }
            .width('100%')
            .padding({ left: 64, top: 10, bottom: 4 })
          }

          Row({ space: 12 }) {
            XAvatar({
              avatarUrl: this.currentUser.avatarUrl,
              displayName: this.currentUser.name,
              screenName: this.currentUser.screenName,
              avatarSize: 40
            })

            Column({ space: 12 }) {
              TextArea({
                text: this.text,
                placeholder: this.target.mode === 'reply' ? '发布你的回复' : '有什么新鲜事？'
              })
                .placeholderColor(this.colors.textSecondary)
                .fontColor(this.colors.textPrimary)
                .fontSize(18)
                .lineHeight(26)
                .backgroundColor(Color.Transparent)
                .width('100%')
                .constraintSize({ minHeight: 130 })
                .id('xhComposeInput')
                .defaultFocus(true)
                .onAppear(() => this.focusEditor())
                .onChange((val: string) => {
                  this.text = val;
                })

              if (this.hasAttachments()) {
                Scroll() {
                  Row({ space: 8 }) {
                    ForEach(this.pickedImages, (uri: string, idx: number) => {
                      Stack({ alignContent: Alignment.TopEnd }) {
                        Image(uri)
                          .width(120)
                          .height(120)
                          .borderRadius(12)
                          .objectFit(ImageFit.Cover)
                        Button({ type: ButtonType.Circle }) {
                          SymbolGlyph($r('sys.symbol.xmark'))
                            .fontSize(12)
                            .fontColor(['#FFFFFF'])
                        }
                        .width(40)
                        .height(40)
                        .accessibilityText('移除图片')
                        .backgroundColor('#B3000000')
                        .margin(6)
                        .onClick(() => {
                          this.removeImage(idx);
                        })
                      }
                    }, (uri: string, idx: number) => `${idx}_${uri}`)
                  }
                }
                .scrollable(ScrollDirection.Horizontal)
                .scrollBar(BarState.Off)
                .width('100%')
              }

              if (this.attachmentsSupported && this.showPollEditor) {
                Column({ space: 8 }) {
                  Row() {
                    Text('投票选项')
                      .fontSize(13)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.colors.textPrimary)
                    Blank()
                    Text('移除投票')
                      .fontSize(12)
                      .fontColor(this.colors.danger)
                      .onClick(() => {
                        this.showPollEditor = false;
                      })
                  }
                  .width('100%')

                  TextInput({ text: this.pollOpt1, placeholder: '选项 1（必填）' })
                    .placeholderColor(this.colors.textSecondary)
                    .fontColor(this.colors.textPrimary)
                    .backgroundColor(this.colors.bgInput)
                    .borderRadius(10)
                    .height(40)
                    .padding({ left: 12, right: 12 })
                    .onChange((v: string) => { this.pollOpt1 = v; })

                  TextInput({ text: this.pollOpt2, placeholder: '选项 2（必填）' })
                    .placeholderColor(this.colors.textSecondary)
                    .fontColor(this.colors.textPrimary)
                    .backgroundColor(this.colors.bgInput)
                    .borderRadius(10)
                    .height(40)
                    .padding({ left: 12, right: 12 })
                    .onChange((v: string) => { this.pollOpt2 = v; })

                  TextInput({ text: this.pollOpt3, placeholder: '选项 3（可选）' })
                    .placeholderColor(this.colors.textSecondary)
                    .fontColor(this.colors.textPrimary)
                    .backgroundColor(this.colors.bgInput)
                    .borderRadius(10)
                    .height(40)
                    .padding({ left: 12, right: 12 })
                    .onChange((v: string) => { this.pollOpt3 = v; })
                }
                .width('100%')
                .padding(12)
                .borderRadius(12)
                .border({ width: 0.7, color: this.colors.border })
              }

              if (this.target.mode === 'quote' && this.target.targetTweet) {
                Column({ space: 6 }) {
                  Row({ space: 6 }) {
                    XAvatar({
                      avatarUrl: this.target.targetTweet.author.avatarUrl,
                      displayName: this.target.targetTweet.author.name,
                      screenName: this.target.targetTweet.author.screenName,
                      avatarSize: 20
                    })
                    Text(this.target.targetTweet.author.name)
                      .fontSize(13)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.colors.textPrimary)
                    Text(`@${this.target.targetTweet.author.screenName}`)
                      .fontSize(12)
                      .fontColor(this.colors.textSecondary)
                  }
                  Text(this.target.targetTweet.text)
                    .fontSize(13)
                    .lineHeight(19)
                    .fontColor(this.colors.textSecondary)
                    .maxLines(3)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .width('100%')
                .padding(12)
                .borderRadius(12)
                .border({ width: 0.8, color: this.colors.border })
                .backgroundColor(this.colors.bgCard)
                .alignItems(HorizontalAlign.Start)
              }
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(16)
          .alignItems(VerticalAlign.Top)
        }
        .padding({ top: this.headerHeight, bottom: this.footerHeight + 12 })
      }
      .id('xhComposeScroll')
      .alignRules({ top: { anchor: '__container__', align: VerticalAlign.Top } })
      .height('100%')
      .width('100%')
      .align(Alignment.TopStart)
      .fadingEdge(this.immersiveEnabled)
      .scrollBar(BarState.Off)

      // Composer toolbar
      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center,
        space: { main: LengthMetrics.vp(4), cross: LengthMetrics.vp(4) } }) {
        if (this.attachmentsSupported) {
          SymbolGlyph($r('sys.symbol.picture'))
            .fontSize(22)
            .fontColor([this.pickedImages.length < 4 ? this.colors.accent : this.colors.textTertiary])
            .width(40).height(40).accessibilityText('添加图片')
            .onClick(() => {
              if (this.pickedImages.length < 4) {
                this.pickPhotos();
              }
            })
        }

        Text('#')
          .width(40).height(40).textAlign(TextAlign.Center).accessibilityText('添加话题')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.colors.accent)
          .onClick(() => {
            this.text = `${this.text}${this.text.length > 0 && !this.text.endsWith(' ') ? ' ' : ''}#`;
          })

        Text('@')
          .width(40).height(40).textAlign(TextAlign.Center).accessibilityText('提及用户')
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.colors.accent)
          .onClick(() => {
            this.text = `${this.text}${this.text.length > 0 && !this.text.endsWith(' ') ? ' ' : ''}@`;
          })

        if (this.attachmentsSupported) {
          Button('投票', {
            type: ButtonType.Capsule,
            buttonStyle: this.showPollEditor ? ButtonStyleMode.EMPHASIZED : ButtonStyleMode.NORMAL,
            controlSize: ControlSize.SMALL
          })
            .fontSize(12)
            .fontColor(this.showPollEditor ? this.colors.accentOnText : this.colors.accent)
            .backgroundColor(this.showPollEditor ? this.colors.accent : this.colors.accentSoft)
            .height(40)
            .onClick(() => {
              this.showPollEditor = !this.showPollEditor;
            })
        }

        Blank().flexBasis(0).flexGrow(1)

        // X's weighted count: CJK characters and emoji count 2, links 23.
        Text(`${this.textLength()} / ${MAX_TWEET_LENGTH}`)
          .fontSize(12)
          .fontColor(this.textLength() > MAX_TWEET_LENGTH ? this.colors.danger : this.colors.textSecondary)
      }
      .width('100%')
      .id('xhComposeFooter')
      .alignRules({ bottom: { anchor: '__container__', align: VerticalAlign.Bottom } })
      .zIndex(1)
      .padding({ left: 18, right: 18, top: 10, bottom: windowInsetVp(this.getUIContext(), this.windowInsets.bottom) + 10 })
      .onAreaChange((_old: Area, area: Area) => { this.footerHeight = Number(area.height); })
      .border({ width: { top: 0.5 }, color: this.colors.border })
      .backgroundColor(this.immersiveEnabled ? Color.Transparent : this.colors.bg)
      .backgroundBlurStyle(this.immersiveEnabled ? BlurStyle.BACKGROUND_THIN : BlurStyle.NONE,
        { colorMode: this.colors.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
          policy: BlurStyleActivePolicy.FOLLOWS_WINDOW_ACTIVE_STATE })

      // Anchor of the “discard draft?” sheet, styled like the app's repost and menu sheets.
      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.showDiscardSheet, this.discardSheetContent(), {
          height: SheetSize.FIT_CONTENT,
          dragBar: true,
          showClose: false,
          backgroundColor: Color.Transparent,
          blurStyle: BlurStyle.NONE,
          preferType: SheetType.BOTTOM
        })
    }
    .width(LayoutPolicy.matchParent)
    .height(LayoutPolicy.matchParent)
    .backgroundColor(this.colors.bg)
  }

  @Builder
  private discardSheetContent() {
    Column({ space: 10 }) {
      XHdsListCard({
        colors: this.colors,
        immersiveEnabled: this.immersiveEnabled,
        hasPrefixIcon: true,
        prefixIcon: $r('sys.symbol.trash'),
        prefixIconColor: this.colors.danger,
        primaryText: '放弃这条帖子',
        primaryTextColor: this.colors.danger,
        secondaryText: '已输入的内容不会保存',
        onCardClick: () => {
          this.showDiscardSheet = false;
          this.onClose();
        }
      })

      XHdsListCard({
        colors: this.colors,
        immersiveEnabled: this.immersiveEnabled,
        hasPrefixIcon: true,
        prefixIcon: $r('sys.symbol.square_and_pencil'),
        primaryText: '继续编辑',
        onCardClick: () => {
          this.showDiscardSheet = false;
        }
      })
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

  build() {
    XHdsPageScaffold({
      colors: this.colors,
      immersiveEnabled: this.immersiveEnabled,
      scrollers: [this.composeScroller],
      hasCustomHeader: true,
      customHeader: (): void => { this.composeHeader(); },
      onHeaderLayout: (height: number) => { this.headerHeight = height; },
      content: (): void => { this.composeBody(); }
    })
  }

}

@Component
export struct BookmarksOverlay {
  @Consume('xReadOnlyTimeline') private oauthTimelineOnly: boolean = false;
  @State private headerOffset: number = 44;
  @State private bottomInset: number = 0;
  @Prop colors: XColors = LIGHT_COLORS;
  @Prop immersiveEnabled: boolean = true;
  @Prop bookmarks: XTweet[] = [];

  @State private filterQuery: string = '';
  private bookmarkScroller: Scroller = new Scroller();

  onClose: () => void = () => {};
  onRefresh: () => void = () => {};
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
    this.onRefresh();
  }

  private filtered(): XTweet[] {
    const q = this.filterQuery.trim().toLowerCase();
    if (q.length === 0) {
      return this.bookmarks;
    }
    return this.bookmarks.filter((t: XTweet) =>
      t.text.toLowerCase().includes(q) || t.author.name.toLowerCase().includes(q)
    );
  }

  @Builder
  private renderBookmarkSearch() {
    Row() {
      Search({ value: this.filterQuery, placeholder: '搜索已收藏的书签' })
        .height(40)
        .margin(0)
        .width('100%')
        .backgroundColor(this.colors.bgInput)
        .placeholderColor(this.colors.textSecondary)
        .fontColor(this.colors.textPrimary)
        .searchIcon({ color: this.colors.textSecondary })
        .cancelButton({ style: CancelButtonStyle.INPUT, icon: { color: this.colors.textSecondary } })
        .onChange((v: string) => {
          this.filterQuery = v;
        })
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 4, bottom: 8 })
  }

  @Builder
  private renderBookmarksBody() {
    List({ scroller: this.bookmarkScroller }) {
      if (this.filtered().length === 0) {
        ListItem() {
          Column({ space: 10 }) {
            SymbolGlyph($r('sys.symbol.bookmark'))
              .fontSize(38)
              .fontColor([this.colors.textTertiary])
            Text(this.oauthTimelineOnly ? '当前 OAuth 模式提供关注时间线。请在 X 中查看书签。' : '还没有收藏帖子')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.colors.textPrimary)
            Text('点击任意帖子右下角的书签图标即可保存稍后阅读')
              .fontSize(13)
              .fontColor(this.colors.textSecondary)
          }
          .width('100%')
          .padding({ top: 96 })
          .alignItems(HorizontalAlign.Center)
        }
      } else {
        ForEach(this.filtered(), (tweet: XTweet) => {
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

    .contentStartOffset(this.headerOffset)
    .contentEndOffset(28 + this.bottomInset)
    .fadingEdge(this.immersiveEnabled)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .nestedScroll({ scrollForward: NestedScrollMode.SELF_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })
  }

  build() {
    XHdsPageScaffold({
      colors: this.colors,
      immersiveEnabled: this.immersiveEnabled,
      scrollers: [this.bookmarkScroller],
      bottomBarHeight: 52,

      mainTitle: '书签',
      subTitle: `${this.bookmarks.length} 条`,
      hideBackButton: false,
      hasBottomBar: true,


      onBack: () => {
        this.onClose();
      },
      bottomBar: (): void => {
        this.renderBookmarkSearch();
      },
      onHeaderLayout: (height: number, inset: number) => {
        this.headerOffset = height;
        this.bottomInset = inset;
      },
      content: (): void => { this.renderBookmarksBody(); }
    })
  }
}

// Share of the screen height an image may take at 1x; the rest keeps the controls clear.
const LIGHTBOX_IMAGE_HEIGHT_RATIO: number = 0.8;
const LIGHTBOX_MAX_ZOOM: number = 4;

interface LightboxSize {
  width: number;
  height: number;
}

@Component
export struct MediaLightboxOverlay {
  @Prop payload: LightboxPayload = { media: [], initialIndex: 0 };

  @State private currentIndex: number = 0;
  @State private scaleVal: number = 1.0;
  @State private panX: number = 0;
  @State private panY: number = 0;
  // Opening/closing transform: 0 = at the tapped image, 1 = full screen.
  @State private openScale: number = 1;
  @State private openX: number = 0;
  @State private openY: number = 0;
  // Clip box (before openScale) of the current image while it sits on its thumbnail; 0 = whole screen.
  @State private clipW: number = 0;
  @State private clipH: number = 0;
  @State private contentOpacity: number = 1;
  // Hidden until the first frame already sits on the thumbnail.
  @State private shown: boolean = false;
  @State private backdrop: number = 0;
  @State private viewport: XRect = { x: 0, y: 0, width: 0, height: 0 };
  private closing: boolean = false;
  private opened: boolean = false;
  private pinchBase: number = 1;
  private panBaseX: number = 0;
  private panBaseY: number = 0;
  // A drag of the zoomed image ends inside the clip box, which ArkUI would also count as a tap (and reset the zoom).
  private tapGuard: XTapGuard = new XTapGuard();

  onClose: () => void = () => {};
  onCopyUrl: (url: string) => void = () => {};

  aboutToAppear(): void {
    this.currentIndex = this.payload.initialIndex;
  }

  // Size of the image at 1x: ImageFit.Contain inside the full width and 80% of the height.
  private fittedSize(item: XMediaItem | undefined): LightboxSize {
    const boxW = this.viewport.width;
    const boxH = this.viewport.height * LIGHTBOX_IMAGE_HEIGHT_RATIO;
    if (!item || item.width <= 0 || item.height <= 0 || boxW <= 0 || boxH <= 0) {
      return { width: boxW, height: boxH };
    }
    const ratio = item.width / item.height;
    return ratio > boxW / boxH ? { width: boxW, height: boxW / ratio } : { width: boxH * ratio, height: boxH };
  }

  // Puts the current image onto the tapped thumbnail: scaled to cover it (like the thumbnail's ImageFit.Cover)
  // and clipped to its box. Without a thumbnail it falls back to a slight shrink.
  private applyOriginTransform(): boolean {
    const o = this.payload.origin;
    const v = this.viewport;
    const fit = this.fittedSize(this.payload.media[this.currentIndex]);
    if (!o || v.width <= 0 || v.height <= 0 || o.width <= 0 || o.height <= 0 || fit.width <= 0 || fit.height <= 0) {
      this.openScale = 0.92;
      this.openX = 0;
      this.openY = 0;
      this.clipW = 0;
      this.clipH = 0;
      return false;
    }
    const s = Math.max(0.05, Math.max(o.width / fit.width, o.height / fit.height));
    this.openScale = s;
    this.clipW = Math.min(fit.width, o.width / s);
    this.clipH = Math.min(fit.height, o.height / s);
    this.openX = (o.x + o.width / 2) - (v.x + v.width / 2);
    this.openY = (o.y + o.height / 2) - (v.y + v.height / 2);
    return true;
  }

  @StorageProp('xWindowInsets') private windowInsets: Padding = { top: 0, bottom: 0, left: 0, right: 0 };
  @StorageProp('xLightboxCloseRequest') @Watch('onCloseRequested') private closeRequest: number = 0;

  onCloseRequested(): void {
    this.close();
  }

  private topInset(): number {
    return windowInsetVp(this.getUIContext(), this.windowInsets.top);
  }

  private bottomInset(): number {
    return windowInsetVp(this.getUIContext(), this.windowInsets.bottom);
  }

  private open(): void {
    if (this.opened) return;
    this.opened = true;
    this.applyOriginTransform();
    this.backdrop = 0;
    this.shown = true;
    this.getUIContext().animateTo({ curve: curves.responsiveSpringMotion(0.38, 0.88) }, () => {
      this.openScale = 1;
      this.openX = 0;
      this.openY = 0;
      this.clipW = 0;
      this.clipH = 0;
      this.backdrop = 1;
    });
  }

  // Shrinks back into the tapped image, then leaves. Zoom and pan reset inside the same animation.
  private close(): void {
    if (this.closing) return;
    this.closing = true;
    if (!this.opened) {
      this.onClose();
      return;
    }
    const toOrigin = this.currentIndex === this.payload.initialIndex;
    this.getUIContext().animateTo({
      duration: 260,
      curve: Curve.FastOutSlowIn,
      onFinish: () => this.onClose()
    }, () => {
      this.scaleVal = 1.0;
      this.panX = 0;
      this.panY = 0;
      // Other pages have no thumbnail rectangle: they shrink a little and fade.
      if (!toOrigin || !this.applyOriginTransform()) {
        this.openScale = 0.92;
        this.openX = 0;
        this.openY = 0;
        this.clipW = 0;
        this.clipH = 0;
        this.contentOpacity = 0;
      }
      this.backdrop = 0;
    });
  }

  // Keeps a zoomed image covering the screen edge it was dragged towards.
  private clampPan(x: number, y: number): void {
    const fit = this.fittedSize(this.payload.media[this.currentIndex]);
    const maxX = Math.max(0, (fit.width * this.scaleVal - this.viewport.width) / 2);
    const maxY = Math.max(0, (fit.height * this.scaleVal - this.viewport.height) / 2);
    this.panX = Math.max(-maxX, Math.min(maxX, x));
    this.panY = Math.max(-maxY, Math.min(maxY, y));
  }

  private resetZoom(): void {
    this.getUIContext().animateTo({ duration: 220, curve: Curve.FastOutSlowIn }, () => {
      this.scaleVal = 1.0;
      this.panX = 0;
      this.panY = 0;
    });
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#F5000000')
        .opacity(this.backdrop)
      Swiper() {
        ForEach(this.payload.media, (item: XMediaItem, idx: number) => {
          Stack({ alignContent: Alignment.Center }) {
            Stack({ alignContent: Alignment.Center }) {
              Image(item.url || item.previewUrl)
                .width(this.fittedSize(item).width)
                .height(this.fittedSize(item).height)
                .objectFit(ImageFit.Contain)
                .scale({ x: idx === this.currentIndex ? this.scaleVal : 1, y: idx === this.currentIndex ? this.scaleVal : 1 })
                .translate({ x: idx === this.currentIndex ? this.panX : 0, y: idx === this.currentIndex ? this.panY : 0 })
            }
            .width(idx === this.currentIndex && this.clipW > 0 ? this.clipW : this.viewport.width)
            .height(idx === this.currentIndex && this.clipH > 0 ? this.clipH : this.viewport.height)
            .clip(true)
            // Gestures sit on the full-screen box, not on the fitted image, so a pinch can start beside a wide image.
            .gesture(
              PinchGesture()
                .onActionStart(() => {
                  // event.scale is relative to the start of this pinch.
                  this.pinchBase = this.scaleVal;
                })
                .onActionUpdate((event: GestureEvent) => {
                  this.scaleVal = Math.max(1.0, Math.min(LIGHTBOX_MAX_ZOOM, this.pinchBase * event.scale));
                  this.clampPan(this.panX, this.panY);
                })
                .onActionEnd(() => {
                  if (this.scaleVal < 1.15) {
                    this.resetZoom();
                  }
                })
            )
            .parallelGesture(
              PanGesture()
                .onActionStart(() => {
                  this.panBaseX = this.panX;
                  this.panBaseY = this.panY;
                })
                .onActionUpdate((event: GestureEvent) => {
                  this.clampPan(this.panBaseX + event.offsetX, this.panBaseY + event.offsetY);
                })
            )
            // Dragging moves a zoomed image only; at 1x the drag belongs to the Swiper.
            .onGestureJudgeBegin((info: GestureInfo, _event: BaseGestureEvent) => {
              if (info.type === GestureControl.GestureType.PAN_GESTURE && this.scaleVal <= 1.0) {
                return GestureJudgeResult.REJECT;
              }
              return GestureJudgeResult.CONTINUE;
            })
            .onTouch((event: TouchEvent) => this.tapGuard.track(event))
            .onClick(() => {
              if (this.tapGuard.swiped()) return;
              if (this.scaleVal > 1.2) {
                this.resetZoom();
              } else {
                this.getUIContext().animateTo({ duration: 220, curve: Curve.FastOutSlowIn }, () => {
                  this.scaleVal = 2.0;
                });
              }
            })
          }
          .width('100%')
          .height('100%')
        }, (item: XMediaItem, idx: number) => `${idx}_${item.id}`)
      }
      // Bound to the page shown now: re-applying the initial index on a later update jumped back to it.
      .index(this.currentIndex)
      .indicator(false)
      .disableSwipe(this.scaleVal > 1.0)
      .loop(false)
      .width('100%')
      .height('100%')
      .onChange((idx: number) => {
        this.currentIndex = idx;
        this.scaleVal = 1.0;
        this.panX = 0;
        this.panY = 0;
      })
      .scale({ x: this.openScale, y: this.openScale })
      .translate({ x: this.openX, y: this.openY })
      .opacity(this.shown ? this.contentOpacity : 0)

      // Page dots on the black backdrop, fading with it.
      if (this.payload.media.length > 1) {
        Row({ space: 6 }) {
          ForEach(this.payload.media, (dot: XMediaItem, idx: number) => {
            Column()
              .width(idx === this.currentIndex ? 14 : 6)
              .height(6)
              .borderRadius(3)
              .backgroundColor(idx === this.currentIndex ? '#FFFFFF' : '#66FFFFFF')
          }, (item: XMediaItem, idx: number) => `${idx}_${item.id}`)
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .position({ left: 0, bottom: 24 + this.bottomInset() })
        .opacity(this.backdrop)
        .hitTestBehavior(HitTestMode.None)
      }

      Row() {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(18)
            .fontColor(['#FFFFFF'])
        }
        .width(44)
        .height(44)
        .accessibilityText('关闭')
        .backgroundColor('#80000000')
        .onClick(() => {
          this.close();
        })

        Blank()

        if (this.payload.media.length > 1) {
          Text(`${this.currentIndex + 1} / ${this.payload.media.length}`)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .borderRadius(14)
            .backgroundColor('#80000000')
        }

        Blank()

        Button('复制图片链接', { type: ButtonType.Capsule, controlSize: ControlSize.SMALL })
          .constraintSize({ minWidth: 40, minHeight: 40 })
          .fontSize(12)
          .fontColor('#FFFFFF')
          .backgroundColor('#80000000')
          .onClick(() => {
            const item = this.payload.media[this.currentIndex];
            const url = item ? (item.url || item.previewUrl) : '';
            if (url.length > 0) {
              this.onCopyUrl(url);
            }
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10 + this.topInset() })
      .opacity(this.backdrop)
    }
    .width(LayoutPolicy.matchParent)
    .height(LayoutPolicy.matchParent)
    .onAreaChange((_old: Area, area: Area) => {
      this.viewport = {
        x: Number(area.globalPosition.x), y: Number(area.globalPosition.y),
        width: Number(area.width), height: Number(area.height)
      };
      this.open();
    })
  }
}

function escapeHtmlAttr(value: string): string {
  return value.replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}

@Component
export struct VideoPlayerOverlay {
  @Prop media: XMediaItem;
  @Prop caption: string = '';

  @State private muted: boolean = false;
  @State private failed: boolean = false;
  // The system player behind Video downloads outside the app, so it bypasses the in-app proxy. With the proxy
  // on, a minimal ArkWeb page plays the video instead: ArkWeb traffic follows the proxy override.
  private useWeb: boolean = false;
  private videoCtrl: VideoController = new VideoController();
  private webCtrl: webview.WebviewController = new webview.WebviewController();
  private navDestinationId: string = '';
  private stopped: boolean = false;
  private playerRequested: boolean = false;
  // Back key and swipe-back pop the page directly; playback stops as soon as the page starts leaving.
  private navListener = (info: uiObserver.NavDestinationInfo): void => {
    if (info.navDestinationId !== this.navDestinationId) return;
    if (info.state === uiObserver.NavDestinationState.ON_WILL_DISAPPEAR) {
      this.stopPlayback();
    } else if (info.state === uiObserver.NavDestinationState.ON_WILL_HIDE ||
      info.state === uiObserver.NavDestinationState.ON_HIDDEN) {
      this.pausePlayback();
    }
  };

  onClose: () => void = () => {};

  aboutToAppear(): void {
    this.useWeb = xProxy.getConfig().enabled;
    this.navDestinationId = this.queryNavDestinationInfo()?.navDestinationId ?? '';
    if (this.navDestinationId.length > 0) {
      try {
        this.getUIContext().getUIObserver().on('navDestinationUpdate', this.navListener);
      } catch (_err) {
        this.navDestinationId = '';
      }
    }
  }

  aboutToDisappear(): void {
    if (this.navDestinationId.length > 0) {
      try {
        this.getUIContext().getUIObserver().off('navDestinationUpdate', this.navListener);
      } catch (_err) {
      }
    }
    this.stopPlayback();
  }

  private hasSource(): boolean {
    return this.media.url.length > 0;
  }

  private runPlayerScript(script: string): void {
    try {
      this.webCtrl.runJavaScript(script).catch(() => {
      });
    } catch (_err) {
    }
  }

  private pausePlayback(): void {
    if (this.useWeb) {
      this.runPlayerScript('var v=document.getElementById("v");if(v)v.pause();');
    } else {
      try {
        this.videoCtrl.pause();
      } catch (_err) {
      }
    }
  }

  private stopPlayback(): void {
    if (this.stopped) return;
    this.stopped = true;
    if (this.useWeb) {
      this.runPlayerScript('var v=document.getElementById("v");if(v){v.pause();v.removeAttribute("src");v.load();}');
    } else {
      try {
        this.videoCtrl.stop();
      } catch (_err) {
      }
    }
  }

  private playerHtml(): string {
    const loop = this.media.type === 'gif' ? ' loop' : '';
    const muted = this.muted ? ' muted' : '';
    return '<!DOCTYPE html><html><head><meta charset="utf-8">' +
      '<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">' +
      '<style>html,body{margin:0;width:100%;height:100%;background:#000;overflow:hidden}' +
      'video{width:100%;height:100%;object-fit:contain;background:#000}' +
      '#e{display:none;position:absolute;left:0;right:0;top:50%;transform:translateY(-50%);padding:0 24px;' +
      'color:#D0D5DA;font:15px/1.5 sans-serif;text-align:center}' +
      // Buffering spinner over the centre play button; it never takes touches.
      '#s{position:absolute;left:50%;top:50%;width:64px;height:64px;margin:-32px 0 0 -32px;border-radius:50%;' +
      'background:rgba(0,0,0,.6);pointer-events:none}#s:after{content:"";position:absolute;left:16px;top:16px;' +
      'width:26px;height:26px;border:3px solid rgba(255,255,255,.3);border-top-color:#fff;border-radius:50%;' +
      'animation:r .8s linear infinite}@keyframes r{to{transform:rotate(360deg)}}</style></head><body>' +
      `<video id="v" src="${escapeHtmlAttr(this.media.url)}" poster="${escapeHtmlAttr(this.media.previewUrl)}" ` +
      `controls autoplay playsinline${loop}${muted} controlslist="nodownload nofullscreen noremoteplayback" ` +
      'disablepictureinpicture></video><div id="s"></div><div id="e">视频加载失败，请检查网络或代理后重试</div>' +
      '<script>var v=document.getElementById("v"),s=document.getElementById("s"),started=false,bad=false;' +
      // Until the first frame plays (autoplay waits for enough data), and later while playback waits for data.
      'function u(){s.style.display=(!bad&&!v.ended&&(!started||(!v.paused&&v.readyState<3)))?"block":"none";}' +
      'v.addEventListener("playing",function(){started=true;u();});' +
      '["waiting","stalled","canplay","pause","ended","seeked","timeupdate"].forEach(function(t){' +
      'v.addEventListener(t,u);});v.addEventListener("error",function(){bad=true;u();' +
      'v.style.visibility="hidden";document.getElementById("e").style.display="block";});u();</script></body></html>';
  }

  @Builder
  private renderNotice(text: string) {
    Text(text)
      .fontSize(15)
      .lineHeight(22)
      .fontColor('#D0D5DA')
      .textAlign(TextAlign.Center)
      .padding({ left: 24, right: 24 })
  }

  build() {
    Column() {
      Row() {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(18)
            .fontColor(['#FFFFFF'])
        }
        .width(44)
        .height(44)
        .accessibilityText('关闭')
        .backgroundColor('#40FFFFFF')
        .onClick(() => {
          this.stopPlayback();
          this.onClose();
        })

        Blank()

        Button(this.muted ? '已静音' : '声音开', { type: ButtonType.Capsule, controlSize: ControlSize.SMALL })
          .constraintSize({ minWidth: 40, minHeight: 40 })
          .fontSize(13)
          .fontColor('#FFFFFF')
          .backgroundColor('#40FFFFFF')
          .onClick(() => {
            this.muted = !this.muted;
            if (this.useWeb) {
              this.runPlayerScript(`var v=document.getElementById("v");if(v)v.muted=${this.muted};`);
            }
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 10 })

      Stack({ alignContent: Alignment.Center }) {
        if (!this.hasSource()) {
          // No playable variant: the cover with a note instead of a black screen.
          if (this.media.previewUrl.length > 0) {
            Image(this.media.previewUrl)
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Contain)
              .opacity(0.45)
          }
          this.renderNotice('这个视频暂时无法播放')
        } else if (this.useWeb) {
          Web({ src: 'about:blank', controller: this.webCtrl })
            .width('100%')
            .height('100%')
            .backgroundColor('#000000')
            .javaScriptAccess(true)
            .domStorageAccess(false)
            .fileAccess(false)
            .onlineImageAccess(true)
            .mixedMode(MixedMode.None)
            .mediaPlayGestureAccess(false)
            // The player page loads once src has finished: loading it earlier could be replaced by that navigation.
            .onPageEnd((event) => {
              if (this.playerRequested || this.stopped || !event || !event.url.startsWith('about:blank')) return;
              this.playerRequested = true;
              try {
                // An https base keeps the page a normal origin (a data: page would need the markup URL-encoded).
                this.webCtrl.loadData(this.playerHtml(), 'text/html', 'UTF-8', 'https://video.twimg.com/');
              } catch (_err) {
                this.failed = true;
              }
            })
            .onHttpAuthRequest((event) => {
              const creds = event ? xProxy.getActiveAuthCredentials(event.host) : undefined;
              if (event && creds) {
                return event.handler.confirm(creds.username, creds.password);
              }
              return false;
            })
          if (this.failed) {
            this.renderNotice('视频加载失败，请检查网络或代理后重试')
          }
        } else {
          Video({
            src: this.media.url,
            previewUri: this.media.previewUrl,
            controller: this.videoCtrl
          })
            .muted(this.muted)
            .autoPlay(true)
            .controls(true)
            .loop(this.media.type === 'gif')
            .objectFit(ImageFit.Contain)
            .width('100%')
            .height('100%')
            .onError(() => {
              this.failed = true;
            })
          if (this.failed) {
            this.renderNotice('视频加载失败，请检查网络或代理后重试')
          }
        }
      }
      .width('100%')
      .layoutWeight(1)

      if (this.caption.length > 0) {
        Text(this.caption)
          .fontSize(13)
          .lineHeight(19)
          .fontColor('#D0D5DA')
          .maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .padding({ left: 16, right: 16, top: 10, bottom: 12 })
      }
    }
    .width(LayoutPolicy.matchParent)
    .height(LayoutPolicy.matchParent)
    .backgroundColor('#000000')
  }
}
