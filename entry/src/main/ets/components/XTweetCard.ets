import { curves } from '@kit.ArkUI';
import {
  formatCompactCount,
  formatDurationMs,
  formatTweetAbsoluteTime,
  formatTweetTime,
  LIGHTBOX_ORIGIN_KEY,
  parseRichTextSegments,
  XMediaItem,
  XPoll,
  XPollOption,
  XQuotedTweet,
  XRect,
  XRichSegment,
  XTweet,
  XUser
} from '../models/XModels';
import { DARK_COLORS, XColors } from '../theme/XTheme';
import { XAvatar, XVerifiedBadge } from './XAvatar';
import { XTapGuard } from './XTapGuard';
const EXPANDED_POSTS_REVISION = 'xExpandedPostsRevision';
const expandedPosts: Set<string> = new Set<string>();

// Post typography measured from X's mobile layout (14px/19px, 38px avatar) and scaled to its 15pt default.
const TWEET_FONT_SIZE: number = 15;
const TWEET_LINE_HEIGHT: number = 20;
const TWEET_AVATAR_SIZE: number = 40;
const TWEET_AVATAR_GAP: number = 9;
const FOCAL_FONT_SIZE: number = 17;
const FOCAL_LINE_HEIGHT: number = 24;
// Timeline posts longer than six lines of body text collapse behind “显示全文”.
const COLLAPSED_LINES: number = 6;
// A single photo or video on the detail page keeps its own aspect ratio up to this height (vp); taller ones are
// letterboxed instead of cropped.
const FOCAL_SINGLE_MEDIA_MAX_HEIGHT: number = 520;
const FOCAL_SINGLE_MEDIA_MIN_HEIGHT: number = 100;

// Splits post text on blank lines (one or more) into paragraphs, keeping single line breaks.
function splitParagraphs(text: string): string[] {
  const paragraphs = text.replace(/\r\n?/g, '\n').split(/\n(?:[ \t\u3000]*\n)+/)
    .map((part: string) => part.replace(/[ \t]+$/gm, ''))
    .filter((part: string) => part.trim().length > 0);
  return paragraphs.length > 0 ? paragraphs : [text];
}

@Component
export struct XTweetCard {
  @Prop tweet: XTweet;
  @Prop colors: XColors = DARK_COLORS;
  @Prop immersiveEnabled: boolean = true;
  @Prop isDetailFocal: boolean = false;

  @State private likeBounce: number = 0;
  @State private repostBounce: number = 0;
  @State private bookmarkBounce: number = 0;
  @State private replyBounce: number = 0;
  @State private shareBounce: number = 0;
  @State private textFullHeight: number = 0;
  // Measured height (vp) of each paragraph, so the collapsed body ends on a whole line.
  @State private paragraphHeights: number[] = [];
  @State private textExpanded: boolean = false;
  @StorageProp(EXPANDED_POSTS_REVISION) @Watch('syncExpansion') expandedPostsRevision: number = 0;
  // Lists without a horizontal gesture (notifications, search, bookmarks, replies) let a sideways swipe over the card
  // end as a click; the opening clicks below ignore it.
  private tapGuard: XTapGuard = new XTapGuard();
  // Width (vp) of the single-media box on the detail page, for its aspect-ratio height.
  @State private focalMediaWidth: number = 0;

  aboutToAppear(): void {
    this.syncExpansion();
  }

  syncExpansion(): void {
    this.textExpanded = expandedPosts.has(this.tweet.id);
  }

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

  // Post body bound to this card's state (original or translation). A @Builder argument passed by value is
  // not tracked, so the text is read here rather than passed in.
  @Builder
  private renderBodyText(fontSize: number, lineHeight: number) {
    Column({ space: Math.round(fontSize * 0.45) }) {
      ForEach(splitParagraphs(this.tweet.text), (paragraph: string, pIdx: number) => {
        this.renderParagraph(paragraph, pIdx, fontSize, lineHeight)
      }, (paragraph: string, pIdx: number) => `${pIdx}_${paragraph}_${this.colors.mode}`)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  // Blank lines in a post become a half-line gap between paragraphs instead of a full empty line;
  // single line breaks stay inside a paragraph. Line height follows X's 15/20 ratio.
  @Builder
  private renderParagraph(paragraph: string, pIdx: number, fontSize: number, lineHeight: number) {
    Text() {
      ForEach(parseRichTextSegments(paragraph), (seg: XRichSegment) => {
        if (seg.type === 'plain') {
          Span(seg.text)
            .fontColor(this.colors.textPrimary)
            .fontSize(fontSize)
        } else {
          Span(seg.text)
            .fontColor(this.colors.linkColor)
            .fontSize(fontSize)
            .onClick(() => {
              if (this.tapGuard.swiped()) return;
              if (seg.type === 'hashtag') {
                this.onTapHashtag(seg.value);
              } else if (seg.type === 'mention') {
                this.onTapMention(seg.value);
              } else if (seg.type === 'url') {
                this.onTapUrl(seg.value);
              }
            })
        }
      }, (seg: XRichSegment, idx: number) => `${idx}_${seg.type}_${seg.text}_${this.colors.mode}`)
    }
    .lineHeight(lineHeight)
    .width('100%')
    .onAreaChange((_old: Area, area: Area) => this.setParagraphHeight(pIdx, Number(area.height)))
  }

  private setParagraphHeight(index: number, height: number): void {
    if (this.isDetailFocal || this.textExpanded || this.paragraphHeights[index] === height) return;
    const next: number[] = [...this.paragraphHeights];
    while (next.length <= index) next.push(0);
    next[index] = height;
    this.paragraphHeights = next;
  }

  // Height of the collapsed body: the bottom of the last whole line within six lines. Paragraph gaps are not a
  // multiple of the line height, so a fixed height would cut a line in half.
  private collapsedTextHeight(): number {
    const ctx = this.getUIContext();
    const line = ctx.px2vp(ctx.fp2px(TWEET_LINE_HEIGHT));
    const limit = COLLAPSED_LINES * line + 6;
    const gap = Math.round(TWEET_FONT_SIZE * 0.45);
    const count = splitParagraphs(this.tweet.text).length;
    let top = 0;
    let cut = 0;
    for (let p = 0; p < count; p++) {
      const h = p < this.paragraphHeights.length ? this.paragraphHeights[p] : 0;
      // Not measured yet: keep the plain limit for this frame.
      if (h <= 0) return limit;
      const lines = Math.max(1, Math.round(h / line));
      for (let k = 1; k <= lines; k++) {
        const bottom = top + h * k / lines;
        if (bottom > limit + 0.5) return cut > 0 ? Math.ceil(cut) : limit;
        cut = bottom;
      }
      top += h + gap;
    }
    return limit;
  }

  @Builder
  private renderSingleMedia(item: XMediaItem, index: number, heightVal: number) {
    Stack({ alignContent: Alignment.Center }) {
      Image(item.previewUrl || item.url)
        .width('100%')
        .height(this.mediaBoxHeight(item, heightVal))
        .objectFit(this.isFocalSingleMedia() ? ImageFit.Contain : ImageFit.Cover)
        .backgroundColor(this.colors.bgElevated)

      if (item.type === 'video' || item.type === 'gif') {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width(54)
            .height(54)
            .borderRadius(27)
            .backgroundColor('#CC0F1419')
            .border({ width: 1.5, color: '#E6FFFFFF' })
          SymbolGlyph($r('sys.symbol.play_fill'))
            .fontSize(22)
            .fontColor(['#FFFFFF'])
            .margin({ left: 3 })
        }
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.90 })

        Row() {
          Text(item.type === 'gif' ? 'GIF' : formatDurationMs(item.durationMs))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .padding({ left: 7, right: 7, top: 3, bottom: 3 })
            .borderRadius(6)
            .backgroundColor('#B3000000')
        }
        .position({ x: 10, y: this.mediaBoxHeight(item, heightVal) - 30 })
      }
    }
    .width('100%')
    .height(this.mediaBoxHeight(item, heightVal))
    .clip(true)
    .onClick((event: ClickEvent) => {
      if (this.tapGuard.swiped()) return;
      if (item.type === 'video' || item.type === 'gif') {
        this.onTapVideo(item, this.tweet);
      } else {
        const area = event.target.area;
        const origin: XRect = {
          x: Number(area.globalPosition.x), y: Number(area.globalPosition.y),
          width: Number(area.width), height: Number(area.height)
        };
        AppStorage.setOrCreate<XRect>(LIGHTBOX_ORIGIN_KEY, origin);
        // The viewer shows photos only; videos and GIFs in a mixed post open the player instead.
        const photos: XMediaItem[] = this.tweet.media.filter((m: XMediaItem) => m.type === 'photo');
        let photoIndex = 0;
        for (let i = 0; i < index && i < this.tweet.media.length; i++) {
          if (this.tweet.media[i].type === 'photo') photoIndex++;
        }
        this.onTapMedia(photos, Math.min(photoIndex, Math.max(0, photos.length - 1)));
      }
    })
  }

  private isFocalSingleMedia(): boolean {
    return this.isDetailFocal && this.tweet.media.length === 1;
  }

  // Read in the attributes themselves: a value passed into a @Builder by value would not follow the measured width.
  private mediaBoxHeight(item: XMediaItem, heightVal: number): number {
    return this.isFocalSingleMedia() ? this.singleMediaHeight(item) : heightVal;
  }

  // Timeline cards keep the fixed 210vp box. The detail page is wider, so the same box crops much more of the
  // image there; it follows the image's own ratio instead (within the limits above).
  private singleMediaHeight(item: XMediaItem): number {
    if (!this.isDetailFocal || item.width <= 0 || item.height <= 0 || this.focalMediaWidth <= 0) return 210;
    const h = this.focalMediaWidth * item.height / item.width;
    return Math.max(FOCAL_SINGLE_MEDIA_MIN_HEIGHT, Math.min(FOCAL_SINGLE_MEDIA_MAX_HEIGHT, h));
  }

  @Builder
  private renderMediaGrid(media: XMediaItem[]) {
    if (media.length === 1) {
      Column() {
        this.renderSingleMedia(media[0], 0, 210)
      }
      .width('100%')
      .onAreaChange((_old: Area, area: Area) => {
        if (this.isDetailFocal) this.focalMediaWidth = Number(area.width);
      })
      .borderRadius(14)
      .clip(true)
      .border({ width: 0.5, color: this.colors.border })
      .margin({ top: 10 })
    } else if (media.length === 2) {
      Row({ space: 2 }) {
        Column() {
          this.renderSingleMedia(media[0], 0, 175)
        }.layoutWeight(1)
        Column() {
          this.renderSingleMedia(media[1], 1, 175)
        }.layoutWeight(1)
      }
      .width('100%')
      .borderRadius(14)
      .clip(true)
      .border({ width: 0.5, color: this.colors.border })
      .margin({ top: 10 })
    } else if (media.length === 3) {
      Row({ space: 2 }) {
        Column() {
          this.renderSingleMedia(media[0], 0, 198)
        }.layoutWeight(1)
        Column({ space: 2 }) {
          this.renderSingleMedia(media[1], 1, 98)
          this.renderSingleMedia(media[2], 2, 98)
        }.layoutWeight(1)
      }
      .width('100%')
      .borderRadius(14)
      .clip(true)
      .border({ width: 0.5, color: this.colors.border })
      .margin({ top: 10 })
    } else if (media.length >= 4) {
      Column({ space: 2 }) {
        Row({ space: 2 }) {
          Column() {
            this.renderSingleMedia(media[0], 0, 110)
          }.layoutWeight(1)
          Column() {
            this.renderSingleMedia(media[1], 1, 110)
          }.layoutWeight(1)
        }
        Row({ space: 2 }) {
          Column() {
            this.renderSingleMedia(media[2], 2, 110)
          }.layoutWeight(1)
          Column() {
            this.renderSingleMedia(media[3], 3, 110)
          }.layoutWeight(1)
        }
      }
      .width('100%')
      .borderRadius(14)
      .clip(true)
      .border({ width: 0.5, color: this.colors.border })
      .margin({ top: 10 })
    }
  }

  @Builder
  private renderPoll(poll: XPoll) {
    Column({ space: 8 }) {
      ForEach(poll.options, (opt: XPollOption) => {
        if (poll.votedIndex >= 0 || poll.closed) {
          Stack({ alignContent: Alignment.Start }) {
            Row()
              .width(`${poll.totalVotes > 0 ? Math.max(4, Math.round((opt.votes / poll.totalVotes) * 100)) : 4}%`)
              .height(38)
              .borderRadius(10)
              .backgroundColor(poll.votedIndex === opt.index ? this.colors.accentSoft : this.colors.bgInput)
              .animation({ curve: curves.responsiveSpringMotion(0.38, 0.80) })

            Row() {
              Row({ space: 6 }) {
                Text(opt.label)
                  .fontSize(14)
                  .fontWeight(poll.votedIndex === opt.index ? FontWeight.Bold : FontWeight.Regular)
                  .fontColor(this.colors.textPrimary)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                if (poll.votedIndex === opt.index) {
                  SymbolGlyph($r('sys.symbol.checkmark_circle_fill_1'))
                    .fontSize(14)
                    .fontColor([this.colors.accent])
                }
              }
              .layoutWeight(1)

              Text(`${poll.totalVotes > 0 ? Math.round((opt.votes / poll.totalVotes) * 100) : 0}%`)
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.colors.textPrimary)
            }
            .width('100%')
            .height(38)
            .padding({ left: 12, right: 12 })
          }
          .width('100%')
          .height(38)
          .borderRadius(10)
          .clip(true)
        } else {
          Row() {
            Text(opt.label)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.colors.accent)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
          .constraintSize({ minHeight: 40 })
          .justifyContent(FlexAlign.Center)
          .borderRadius(19)
          .backgroundColor(this.immersiveEnabled ? this.colors.accentSoft : '#00000000')
          .border({ width: 1, color: this.colors.accent })

          .padding({ left: 14, right: 14 })
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
          .onClick(() => {
            if (this.tapGuard.swiped()) return;
            this.onTapPollVote(this.tweet, opt.index);
          })
        }
      }, (opt: XPollOption) => `${poll.id}_${opt.index}_${opt.votes}_${poll.votedIndex}_${this.colors.mode}`)

      Text(`${formatCompactCount(poll.totalVotes) || '0'} 票 · ${poll.endsAtLabel}`)
        .fontSize(12)
        .fontColor(this.colors.textSecondary)
        .margin({ top: 2 })
    }
    .width('100%')
    .margin({ top: 10 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private renderQuotedTweet(quoted: XQuotedTweet) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        XAvatar({
          avatarUrl: quoted.author.avatarUrl,
          displayName: quoted.author.name,
          screenName: quoted.author.screenName,
          avatarSize: 20
        })
        Text(quoted.author.name)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.colors.textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        XVerifiedBadge({ verifiedType: quoted.author.verifiedType, badgeSize: 13, colors: this.colors })
        Text(`@${quoted.author.screenName} · ${quoted.createdAt}`)
          .fontSize(12)
          .fontColor(this.colors.textSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(quoted.text)
        .fontSize(14)
        .lineHeight(20)
        .fontColor(this.colors.textPrimary)
        .maxLines(4)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      if (quoted.media.length > 0) {
        Image(quoted.media[0].previewUrl || quoted.media[0].url)
          .width('100%')
          .height(130)
          .borderRadius(10)
          .objectFit(ImageFit.Cover)
          .margin({ top: 4 })
      }
    }
    .width('100%')
    .padding(12)
    .borderRadius(14)
    .border({ width: 0.8, color: this.colors.border })
    .backgroundColor(this.colors.bgCard)
    .margin({ top: 10 })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.985 })
    .onClick(() => {
      if (this.tapGuard.swiped()) return;
      this.onTapQuoted(quoted);
    })
  }

  @Builder
  private renderActionBar() {
    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Center }) {
      // Reply
      Row({ space: 3 }) {
        SymbolGlyph($r('sys.symbol.ellipsis_message'))
          .fontSize(16)
          .fontColor([this.colors.textSecondary])
          .symbolEffect(new BounceSymbolEffect(EffectScope.LAYER, EffectDirection.UP), this.replyBounce)
        if (this.tweet.replyCount > 0) {
          Text(formatCompactCount(this.tweet.replyCount))
            .fontSize(12)
            .fontColor(this.colors.textSecondary)
            .maxLines(1)
        }
      }
      .padding({ left: 2, right: 4, top: 6, bottom: 6 })
      .borderRadius(12)
      .constraintSize({ minWidth: 40, minHeight: 40 })
      .justifyContent(FlexAlign.Center)
      .accessibilityText('回复')
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.88 })
      .onClick(() => {
        this.replyBounce = this.replyBounce + 1;
        this.onTapReply(this.tweet);
      })

      // Repost with luminous green glow & bounce
      Row({ space: 3 }) {
        SymbolGlyph($r('sys.symbol.repeat'))
          .fontSize(16)
          .fontColor([this.tweet.isReposted ? this.colors.repost : this.colors.textSecondary])
          .symbolEffect(new BounceSymbolEffect(EffectScope.LAYER, EffectDirection.UP), this.repostBounce)
        if (this.tweet.repostCount > 0) {
          Text(formatCompactCount(this.tweet.repostCount))
            .fontSize(12)
            .fontWeight(this.tweet.isReposted ? FontWeight.Bold : FontWeight.Regular)
            .fontColor(this.tweet.isReposted ? this.colors.repost : this.colors.textSecondary)
            .maxLines(1)
        }
      }
      .padding({ left: 4, right: 4, top: 6, bottom: 6 })
      .borderRadius(12)
      .constraintSize({ minWidth: 40, minHeight: 40 })
      .justifyContent(FlexAlign.Center)
      .accessibilityText('转帖')
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.88 })
      .onClick(() => {
        this.repostBounce = this.repostBounce + 1;
        this.onTapRepost(this.tweet);
      })

      // Like with luminous pink glow & bounce
      Row({ space: 3 }) {
        SymbolGlyph(this.tweet.isLiked ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'))
          .fontSize(16)
          .fontColor([this.tweet.isLiked ? this.colors.like : this.colors.textSecondary])
          .symbolEffect(new BounceSymbolEffect(EffectScope.LAYER, EffectDirection.UP), this.likeBounce)
        if (this.tweet.likeCount > 0) {
          Text(formatCompactCount(this.tweet.likeCount))
            .fontSize(12)
            .fontWeight(this.tweet.isLiked ? FontWeight.Bold : FontWeight.Regular)
            .fontColor(this.tweet.isLiked ? this.colors.like : this.colors.textSecondary)
            .maxLines(1)
        }
      }
      .padding({ left: 4, right: 4, top: 6, bottom: 6 })
      .borderRadius(12)
      .constraintSize({ minWidth: 40, minHeight: 40 })
      .justifyContent(FlexAlign.Center)
      .accessibilityText('喜欢')
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.88 })
      .onClick(() => {
        this.likeBounce = this.likeBounce + 1;
        this.onTapLike(this.tweet);
      })

      // Views
      Row({ space: 3 }) {
        SymbolGlyph($r('sys.symbol.eye'))
          .fontSize(15)
          .fontColor([this.colors.textSecondary])
        if (this.tweet.viewCount > 0) {
          Text(formatCompactCount(this.tweet.viewCount))
            .fontSize(12)
            .fontColor(this.colors.textSecondary)
            .maxLines(1)
        }
      }
      .padding({ left: 2, right: 2, top: 6, bottom: 6 })

      // Bookmark + Share with bounce & glow
      Row({ space: 4 }) {
        Row() {
          SymbolGlyph(this.tweet.isBookmarked ? $r('sys.symbol.bookmark_fill') : $r('sys.symbol.bookmark'))
            .fontSize(16)
            .fontColor([this.tweet.isBookmarked ? this.colors.linkColor : this.colors.textSecondary])
            .symbolEffect(new BounceSymbolEffect(EffectScope.LAYER, EffectDirection.UP), this.bookmarkBounce)
        }
        .padding(4)
        .borderRadius(12)
        .constraintSize({ minWidth: 40, minHeight: 40 })
        .justifyContent(FlexAlign.Center)
        .accessibilityText('收藏')
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.86 })
        .onClick(() => {
          this.bookmarkBounce = this.bookmarkBounce + 1;
          this.onTapBookmark(this.tweet);
        })

        Row() {
          SymbolGlyph($r('sys.symbol.share'))
            .fontSize(16)
            .fontColor([this.colors.textSecondary])
            .symbolEffect(new BounceSymbolEffect(EffectScope.LAYER, EffectDirection.UP), this.shareBounce)
        }
        .padding(4)
        .borderRadius(12)
        .constraintSize({ minWidth: 40, minHeight: 40 })
        .justifyContent(FlexAlign.Center)
        .accessibilityText('分享')
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.86 })
        .onClick(() => {
          this.shareBounce = this.shareBounce + 1;
          this.onTapShare(this.tweet);
        })
      }
    }
    .width('100%')
    .margin({ top: 6 })
  }

  @Builder
  private renderAvatar() {
    Column() {
      XAvatar({
        avatarUrl: this.tweet.author.avatarUrl,
        displayName: this.tweet.author.name,
        screenName: this.tweet.author.screenName,
        avatarSize: TWEET_AVATAR_SIZE
      })
    }
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
    .onClick(() => {
      if (this.tapGuard.swiped()) return;
      this.onTapAuthor(this.tweet.author);
    })
  }

  @Builder
  private renderAuthorName() {
    Text(this.tweet.author.name)
      .fontSize(TWEET_FONT_SIZE)
      .lineHeight(TWEET_LINE_HEIGHT)
      .fontWeight(FontWeight.Bold)
      .fontColor(this.colors.textPrimary)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      // The @handle after the name gives way first (flexShrink 100), then the name; the time never shrinks.
      .flexShrink(1)
      .constraintSize({ maxWidth: this.isDetailFocal ? '85%' : '70%' })
    XVerifiedBadge({
      verifiedType: this.tweet.author.verifiedType,
      badgeSize: 18,
      colors: this.colors
    })
  }

  // X keeps the overflow icon small and top-aligned; the touch area is enlarged instead.
  @Builder
  private renderMenuButton() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      SymbolGlyph($r('sys.symbol.dot_grid_1x2')).fontSize(16).fontColor([this.colors.textSecondary])
    }
    .width(TWEET_LINE_HEIGHT).height(TWEET_LINE_HEIGHT)
    .backgroundColor(Color.Transparent)
    .responseRegion({ x: -12, y: -12, width: TWEET_LINE_HEIGHT + 24, height: TWEET_LINE_HEIGHT + 24 })
    .accessibilityText('更多帖子操作')
    .onClick(() => this.onTapMenu(this.tweet))
  }

  @Builder
  private renderReplyingTo() {
    if (this.tweet.replyToHandle.length > 0) {
      Row({ space: 4 }) {
        Text('回复')
          .fontSize(TWEET_FONT_SIZE)
          .lineHeight(TWEET_LINE_HEIGHT)
          .fontColor(this.colors.textSecondary)
        Text(`@${this.tweet.replyToHandle}`)
          .fontSize(TWEET_FONT_SIZE)
          .lineHeight(TWEET_LINE_HEIGHT)
          .fontColor(this.colors.linkColor)
          .onClick(() => {
            if (this.tapGuard.swiped()) return;
            this.onTapMention(this.tweet.replyToHandle);
          })
      }
      .width('100%')
      .margin({ top: 2 })
    }
  }

  // X-style translation line under a post in another language.
  @Builder
  private renderTweetBody(fontSize: number, lineHeight: number, topGap: number) {
    if (this.tweet.text.length > 0) {
      if (this.isDetailFocal || this.textExpanded) {
        Column() {
          this.renderBodyText(fontSize, lineHeight)
        }
        .width('100%')
        .margin({ top: topGap })
      } else {
        // The Scroll measures the text at its full height while showing at most the collapsed height.
        Scroll() {
          Column() {
            this.renderBodyText(fontSize, lineHeight)
          }
          .width('100%')
          .onAreaChange((_old: Area, area: Area) => { this.textFullHeight = Number(area.height); })
        }
        .width('100%')
        .constraintSize({ maxHeight: this.collapsedTextHeight() })
        .scrollable(ScrollDirection.Vertical)
        .enableScrollInteraction(false)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.None)
        .margin({ top: topGap })
        if (this.textFullHeight > this.collapsedTextHeight() + 2) {
          Text('显示全文')
            .fontSize(TWEET_FONT_SIZE)
            .lineHeight(TWEET_LINE_HEIGHT)
            .fontColor(this.colors.linkColor)
            .margin({ top: 2 })
            .accessibilityText('显示全文')
            .onClick(() => {
              this.textExpanded = true;
              expandedPosts.add(this.tweet.id);
              AppStorage.setOrCreate<number>(EXPANDED_POSTS_REVISION,
                (AppStorage.get<number>(EXPANDED_POSTS_REVISION) ?? 0) + 1);
            })
        }
      }
    }

    if (this.tweet.media.length > 0) {
      this.renderMediaGrid(this.tweet.media)
    }

    if (this.tweet.poll !== undefined) {
      this.renderPoll(this.tweet.poll)
    }

    if (this.tweet.linkCard !== undefined) {
      Column({ space: 4 }) {
        if (this.tweet.linkCard.thumbnailUrl.length > 0) {
          Image(this.tweet.linkCard.thumbnailUrl)
            .width('100%')
            .height(140)
            .objectFit(ImageFit.Cover)
        }
        Column({ space: 3 }) {
          Text(this.tweet.linkCard.displayDomain)
            .fontSize(12)
            .fontColor(this.colors.textSecondary)
            .maxLines(1)
          Text(this.tweet.linkCard.title)
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.colors.textPrimary)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.tweet.linkCard.description.length > 0) {
            Text(this.tweet.linkCard.description)
              .fontSize(13)
              .fontColor(this.colors.textSecondary)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .width('100%')
        .padding(11)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .borderRadius(14)
      .clip(true)
      .border({ width: 0.7, color: this.colors.border })
      .backgroundColor(this.colors.bgCard)
      .margin({ top: 10 })
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.985 })
      .onClick(() => {
        if (this.tapGuard.swiped()) return;
        if (this.tweet.linkCard) {
          this.onTapUrl(this.tweet.linkCard.url);
        }
      })
    }

    if (this.tweet.quotedTweet !== undefined) {
      this.renderQuotedTweet(this.tweet.quotedTweet)
    }
  }

  build() {
    Column() {
      if (this.tweet.repostedBy.length > 0 || this.tweet.isPinned) {
        Row({ space: 6 }) {
          SymbolGlyph(this.tweet.isPinned ? $r('sys.symbol.pin_fill') : $r('sys.symbol.repeat'))
            .fontSize(13)
            .fontColor([this.colors.textSecondary])
          Text(this.tweet.isPinned ? '已置顶' : `${this.tweet.repostedBy} 转帖了`)
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.colors.textSecondary)
        }
        .width('100%')
        // Like X: icon sits under the avatar's right edge, the label starts at the name column.
        .padding({ left: TWEET_AVATAR_SIZE + TWEET_AVATAR_GAP - 13 - 6, bottom: 4 })
        .alignItems(VerticalAlign.Center)
      }

      if (this.isDetailFocal) {
        // X focal post: avatar with name / @handle stacked beside it, then full-width body.
        Row({ space: TWEET_AVATAR_GAP }) {
          this.renderAvatar()
          Column() {
            Row() {
              this.renderAuthorName()
            }
            .height(TWEET_LINE_HEIGHT)
            .alignItems(VerticalAlign.Center)
            Text(`@${this.tweet.author.screenName}`)
              .fontSize(TWEET_FONT_SIZE)
              .lineHeight(TWEET_LINE_HEIGHT)
              .fontColor(this.colors.textSecondary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .height(TWEET_AVATAR_SIZE)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Start)
          .accessibilityText(`查看${this.tweet.author.name}的资料`)
          .onClick(() => {
            if (this.tapGuard.swiped()) return;
            this.onTapAuthor(this.tweet.author);
          })
          this.renderMenuButton()
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)

        this.renderReplyingTo()
        this.renderTweetBody(FOCAL_FONT_SIZE, FOCAL_LINE_HEIGHT, 12)
        Text(formatTweetAbsoluteTime(this.tweet.createdAtIso, this.tweet.createdAt))
          .fontSize(TWEET_FONT_SIZE)
          .lineHeight(TWEET_LINE_HEIGHT)
          .fontColor(this.colors.textSecondary)
          .margin({ top: 12 })
        this.renderActionBar()
      } else {
        // X timeline post: name row top-aligned with the avatar, body directly beneath it.
        Row({ space: TWEET_AVATAR_GAP }) {
          this.renderAvatar()
          Column() {
            Row({ space: 4 }) {
              // Flex so the @handle and then the name can shrink (Row children do not by default) while the time
              // keeps its width; the clip keeps any remaining overflow off the menu button.
              Flex({ alignItems: ItemAlign.Center }) {
                this.renderAuthorName()
                Text(` @${this.tweet.author.screenName}`)
                  .fontSize(TWEET_FONT_SIZE)
                  .lineHeight(TWEET_LINE_HEIGHT)
                  .fontColor(this.colors.textSecondary)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .flexShrink(100)
                Text(` · ${formatTweetTime(this.tweet.createdAtIso, this.tweet.createdAt)}`)
                  .fontSize(TWEET_FONT_SIZE)
                  .lineHeight(TWEET_LINE_HEIGHT)
                  .fontColor(this.colors.textSecondary)
                  .maxLines(1)
                  .flexShrink(0)
              }
              .layoutWeight(1)
              .clip(true)
              .accessibilityText(`查看${this.tweet.author.name}的资料`)
              .onClick(() => {
                if (this.tapGuard.swiped()) return;
                this.onTapAuthor(this.tweet.author);
              })
              this.renderMenuButton()
            }
            .width('100%')
            .height(TWEET_LINE_HEIGHT)
            .alignItems(VerticalAlign.Center)

            this.renderReplyingTo()
            this.renderTweetBody(TWEET_FONT_SIZE, TWEET_LINE_HEIGHT, 2)
            this.renderActionBar()
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 16, right: 16, top: 12, bottom: 4 })
    .backgroundColor(this.colors.bg)
    .border({ width: { bottom: 0.5 }, color: this.colors.border })
    .onTouch((event: TouchEvent) => this.tapGuard.track(event))
    .onClick(() => {
      if (this.tapGuard.swiped()) return;
      if (!this.isDetailFocal) {
        this.onTapTweet(this.tweet);
      }
    })
  }
}
