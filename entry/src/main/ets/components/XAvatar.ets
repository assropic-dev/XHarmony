import { VerifiedType, XUser } from '../models/XModels';
import { DARK_COLORS, XColors } from '../theme/XTheme';

const AVATAR_PALETTE: string[] = [
  '#1D9BF0',
  '#7856FF',
  '#F91880',
  '#FF7A00',
  '#00BA7C',
  '#0F766E',
  '#2563EB',
  '#9333EA'
];

export function pickAvatarColor(seed: string): string {
  let hash = 0;
  for (let i = 0; i < seed.length; i++) {
    hash = ((hash << 5) - hash) + seed.charCodeAt(i);
    hash = hash & 0x7fffffff;
  }
  return AVATAR_PALETTE[hash % AVATAR_PALETTE.length];
}

export function pickInitialChar(name: string, screenName: string): string {
  const src = name.trim().length > 0 ? name.trim() : screenName.trim();
  if (src.length === 0) {
    return 'X';
  }
  return src.substring(0, 1).toUpperCase();
}

@Component
export struct XAvatar {
  @Prop @Watch('onAvatarUrlChange') avatarUrl: string = '';
  @Prop displayName: string = '';
  @Prop screenName: string = '';
  @Prop avatarSize: number = 42;
  @Prop borderColorStr: string = '#00000000';
  @Prop borderWidthVal: number = 0;
  @State private loadFailed: boolean = false;

  // A new address (account switch, network back) gets a fresh attempt instead of keeping the initial letter.
  onAvatarUrlChange(): void {
    this.loadFailed = false;
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.avatarUrl.length > 0 && !this.loadFailed) {
        Image(this.avatarUrl)
          .width(this.avatarSize)
          .height(this.avatarSize)
          .borderRadius(this.avatarSize / 2)
          .objectFit(ImageFit.Cover)
          .onError(() => {
            this.loadFailed = true;
          })
      } else {
        Column() {
          Text(pickInitialChar(this.displayName, this.screenName))
            .fontSize(Math.max(12, Math.floor(this.avatarSize * 0.42)))
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
        }
        .width(this.avatarSize)
        .height(this.avatarSize)
        .borderRadius(this.avatarSize / 2)
        .backgroundColor(pickAvatarColor(this.screenName || this.displayName))
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }
    }
    .width(this.avatarSize)
    .height(this.avatarSize)
    .borderRadius(this.avatarSize / 2)
    .border({
      width: this.borderWidthVal,
      color: this.borderColorStr
    })
    .clip(true)
  }
}

@Component
export struct XVerifiedBadge {
  @Prop verifiedType: VerifiedType = 'none';
  @Prop badgeSize: number = 16;
  @Prop colors: XColors = DARK_COLORS;

  private resolveColor(): string {
    if (this.verifiedType === 'gold') {
      return this.colors.gold;
    }
    if (this.verifiedType === 'gray') {
      return this.colors.textSecondary;
    }
    return this.colors.linkColor;
  }

  build() {
    if (this.verifiedType !== 'none') {
      SymbolGlyph($r('sys.symbol.checkmark_circle_fill_1'))
        .fontSize(this.badgeSize)
        .fontColor([this.resolveColor()])
        .margin({ left: 3 })
    }
  }
}

export function getUserDisplaySubtitle(user: XUser): string {
  return `@${user.screenName}`;
}
