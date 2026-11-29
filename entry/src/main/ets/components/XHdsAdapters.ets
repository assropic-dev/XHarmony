import { LengthMetrics, SymbolGlyphModifier, TextModifier, UIContext, uiMaterial } from '@kit.ArkUI';
import {
  BlurStrategy,
  BottomBuilderShowType,
  DividerShowType,
  HdsListItemCard,
  HdsNavigation,
  HdsNavigationMenuItemOptions,
  HdsNavigationTitleMode,
  HideMode,
  hdsMaterial,
  ScrollEffectType,
  HdsRadioIndicatorType,
  IconSize,
  PrefixCustomBuilder,
  PrefixIcon,
  SuffixArrow,
  SuffixBadgeAndArrow,
  SuffixRadio,
  SuffixSwitch,
  SuffixText,
  SuffixTextAndArrow
} from '@kit.UIDesignKit';
import { ConfigurationConstant } from '@kit.AbilityKit';
import {
  isHdsKitRuntimeReady,
  isHdsListCardRuntimeReady,
  isImmersiveHardwareSupported,
  isSystemDarkMode,
  LIGHT_COLORS,
  themeVeilColor,
  XColors
} from '../theme/XTheme';

export interface XNavActionItem {
  icon: Resource;
  label: string;
  action: () => void;
}

export type XListCardSuffixKind = 'none' | 'arrow' | 'switch' | 'radio' | 'badge_arrow' | 'text_arrow' | 'text';

@Builder
function emptyAdapterBuilder(): void {
}

export function windowInsetVp(context: UIContext, edge?: Length): number {
  if (typeof edge === 'number') return Number.isFinite(edge) ? edge : 0;
  if (typeof edge !== 'string') return 0;
  const value = parseFloat(edge);
  if (!Number.isFinite(value)) return 0;
  return edge.endsWith('px') ? context.px2vp(value) : value;
}

const HDS_MINI_TITLE_HEIGHT: number = 56;
const HDS_LARGE_TITLE_HEIGHT: number = 112;

@Component
export struct XHdsPageScaffold {
  @StorageProp('xWindowInsets') @Watch('onInsetsChanged') private windowInsets: Padding = { top: 0, bottom: 0 };
  @StorageProp('systemColorMode') private systemColorMode: number = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
  @State private headerVeilHeight: number = 0;
  private measuredHeaderHeight: number = 0;
  private navigationOriginY?: number;
  private contentOriginY?: number;
  private primaryBarEndY?: number;
  private lowerBarEndY?: number;
  private readonly hdsAvailable: boolean = isHdsKitRuntimeReady();
  scrollers: Scroller[] = [];
  @Prop immersiveEnabled: boolean = true;
  @State private headerMeasured: boolean = false;
  private readonly controlMaterial: uiMaterial.ImmersiveMaterial | undefined = isImmersiveHardwareSupported()
    ? new uiMaterial.ImmersiveMaterial({ style: uiMaterial.ImmersiveStyle.THIN, interactive: true })
    : undefined;
  @Prop colors: XColors = LIGHT_COLORS;
  @Prop mainTitle: string = '';
  @Prop subTitle: string = '';
  @Prop hideBackButton: boolean = false;
  // Top-level tab pages: HDS draws a large left-aligned title that collapses to the mini bar on scroll,
  // with native round menu buttons, like HarmonyOS system apps (Settings, Gallery, MeeTime).
  @Prop largeTitle: boolean = false;
  // Home: slide the bottom builder (feed tabs) away while scrolling down; the title row stays.
  @Prop hideBottomBarOnScroll: boolean = false;
  @Prop hasCustomHeader: boolean = false;
  @Prop hasBottomBar: boolean = false;
  @Prop @Watch('onBottomBarHeightChanged') bottomBarHeight: number = 52;
  @Prop mediaHeader: boolean = false;
  @Prop activeScrollerIndex: number = 0;
  @State private scrollerContentMounted: boolean = false;
  @Prop menus: XNavActionItem[] = [];
  onBack: () => void = () => {};
  @BuilderParam customHeader: () => void = emptyAdapterBuilder;
  @BuilderParam bottomBar: () => void = emptyAdapterBuilder;
  @BuilderParam content: () => void = emptyAdapterBuilder;
  onHeaderLayout: (height: number, bottomInset: number) => void = () => {};

  onBottomBarHeightChanged(): void {
    this.publishNativeLayout();
  }

  onInsetsChanged(): void {
    if (this.hdsAvailable && this.contentOriginY !== undefined) {
      this.publishNativeLayout();
      return;
    }
    if (this.measuredHeaderHeight > 0 || this.headerMeasured) {
      this.onHeaderLayout(this.measuredHeaderHeight, windowInsetVp(this.getUIContext(), this.windowInsets.bottom));
    }
  }

  @Builder
  private headerAction(icon: Resource, label: string, action: () => void) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      SymbolGlyph(icon).fontSize(20).fontColor([this.colors.textPrimary])
    }
    .width(44)
    .height(44)
    .backgroundColor(Color.Transparent)
    .systemMaterial(this.immersiveEnabled ? this.controlMaterial : uiMaterial.Material.empty)
    .accessibilityText(label)
    .onClick(action)
  }

  @Builder
  private controls() {
    if (this.hasCustomHeader) {
      this.customHeader()
    } else {
      Row({ space: 4 }) {
        if (!this.hideBackButton) {
          this.headerAction($r('sys.symbol.chevron_left'), '返回', this.onBack)
        }
        Column({ space: 1 }) {
          Text(this.mainTitle)
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.colors.textPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.subTitle.length > 0) {
            Text(this.subTitle)
              .fontSize(12)
              .fontColor(this.colors.textSecondary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        ForEach(this.menus, (item: XNavActionItem) => {
          this.headerAction(item.icon, item.label, item.action)
        }, (item: XNavActionItem) => item.label)
      }
      .width('100%')
      .constraintSize({ minHeight: 44 })
      .padding({ left: this.hideBackButton ? 16 : 4, right: 4 })
    }
  }

  // The same array instance is handed to bindToScrollable until the bound scroller really changes, so a
  // re-render does not rebind HDS and restart its scroll effect from zero mid-fling.
  private boundScrollers: Scroller[] = [];

  private boundScrollerList(): Scroller[] {
    const ready = this.scrollerContentMounted && this.activeScrollerIndex >= 0 &&
      this.activeScrollerIndex < this.scrollers.length;
    const target = ready ? this.scrollers[this.activeScrollerIndex] : undefined;
    const current = this.boundScrollers.length > 0 ? this.boundScrollers[0] : undefined;
    if (target !== current) this.boundScrollers = target ? [target] : [];
    return this.boundScrollers;
  }

  private useLargeTitle(): boolean {
    return this.largeTitle && this.hideBackButton && this.hasBottomBar && !this.hasCustomHeader;
  }

  private nativeMenuItems(): HdsNavigationMenuItemOptions[] {
    return this.menus.map((item: XNavActionItem): HdsNavigationMenuItemOptions => {
      const option: HdsNavigationMenuItemOptions = {
        content: { icon: item.icon, label: item.label, action: () => item.action() }
      };
      return option;
    });
  }

  // HDS title slots have fixed heights: 56vp for the mini bar, 112vp for the expanded large title. Measuring
  // the live bars is unreliable — the large title stretches past its resting height on overscroll and moves
  // while it collapses, and a dynamically hidden bottom builder slides away — so the content offset is
  // computed from the navigation origin, the status bar and these fixed heights.
  private publishNativeLayout(): void {
    if (this.contentOriginY === undefined || this.navigationOriginY === undefined) return;
    const titleHeight = this.useLargeTitle() ? HDS_LARGE_TITLE_HEIGHT : HDS_MINI_TITLE_HEIGHT;
    const endY = this.navigationOriginY + windowInsetVp(this.getUIContext(), this.windowInsets.top) + titleHeight +
      (this.hasBottomBar ? this.bottomBarHeight : 0);
    this.measuredHeaderHeight = Math.max(0, endY - this.contentOriginY);
    this.onHeaderLayout(this.measuredHeaderHeight, windowInsetVp(this.getUIContext(), this.windowInsets.bottom));
    this.headerVeilHeight = this.measuredHeaderHeight;
    this.headerMeasured = true;
  }

  // Content scrolls under the HDS bar, whose gradient blur does not darken (or lighten) what it blurs. This
  // page-coloured fade sits above the content and below the bar, so the bar's icons stay legible over images.
  // Large titles collapse while scrolling, so a fixed-height fade would hang below them; they get none.
  @Builder
  private headerVeil() {
    if (this.immersiveEnabled && !this.mediaHeader && !this.useLargeTitle() && this.headerVeilHeight > 0) {
      Column()
        .width('100%')
        .height(this.headerVeilHeight)
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [[themeVeilColor(this.colors, 'B3'), 0], [themeVeilColor(this.colors, '80'), 0.6],
            [themeVeilColor(this.colors, '00'), 1]]
        })
        .hitTestBehavior(HitTestMode.None)
        .accessibilityLevel('no')
    }
  }

  @Builder
  private nativeTitle() {
    Column() {
      this.controls()
    }
    .width('100%').height(56) // HDS MINI title slot
    .justifyContent(FlexAlign.Center)
    .id('xhPageHeader')
    .onAreaChange((_old: Area, area: Area) => {
      this.primaryBarEndY = windowInsetVp(this.getUIContext(), area.globalPosition.y) + windowInsetVp(this.getUIContext(), area.height);
      this.publishNativeLayout();
    })
  }

  @Builder
  private nativeLowerBar() {
    Column() {
      this.bottomBar()
    }
    .width('100%').height(this.bottomBarHeight)
    .id('xhHdsSubheader')
    .onAreaChange((_old: Area, area: Area) => {
      this.lowerBarEndY = windowInsetVp(this.getUIContext(), area.globalPosition.y) +
        windowInsetVp(this.getUIContext(), area.height);
      this.publishNativeLayout();
    })
  }

  @Builder
  private nativePage() {
    HdsNavigation() {
      Column() {
        if (this.headerMeasured) {
          Stack({ alignContent: Alignment.Top }) {
            Column() { this.content() }.width('100%').height('100%')
              .onAreaChange((_old: Area, area: Area) => {
                if (windowInsetVp(this.getUIContext(), area.height) > 0) this.scrollerContentMounted = true;
              })
            this.headerVeil()
          }
          .width('100%').height('100%')
        }
      }
      .width('100%').height('100%')
      .onAreaChange((_old: Area, area: Area) => {
        this.contentOriginY = windowInsetVp(this.getUIContext(), area.globalPosition.y);
        this.publishNativeLayout();
      })
    }
    .width('100%').height('100%')
    .backgroundColor(this.colors.bg)
    .onAreaChange((_old: Area, area: Area) => {
      this.navigationOriginY = windowInsetVp(this.getUIContext(), area.globalPosition.y);
      this.publishNativeLayout();
    })
    .mode(NavigationMode.Stack)
    .titleMode(this.useLargeTitle() ? HdsNavigationTitleMode.FREE : HdsNavigationTitleMode.MINI)
    .hideToolBar(true)
    .hideBackButton(true)
    .titleBar({
      avoidLayoutSafeArea: true,
      enableComponentSafeArea: false,
      // The custom mini header draws its own insets; the native large title uses HDS default margins.
      padding: this.useLargeTitle() ? undefined : { start: LengthMetrics.vp(0), end: LengthMetrics.vp(0) },
      content: this.useLargeTitle() ? {
        title: { mainTitle: this.mainTitle, subTitle: this.subTitle.length > 0 ? this.subTitle : undefined },
        menu: { value: this.nativeMenuItems(), maxCount: 3 },
        bottomBuilder: {
          builder: (): void => { this.nativeLowerBar(); },
          height: this.bottomBarHeight,
          showType: BottomBuilderShowType.DIRECTLY_SHOW
        },
        divider: { showType: DividerShowType.OFF }
      } : {
        title: { mainTitle: '' },
        stackBuilder: (): void => { this.nativeTitle(); },
        bottomBuilder: this.hasBottomBar ? {
          builder: (): void => { this.nativeLowerBar(); },
          height: this.bottomBarHeight,
          showType: BottomBuilderShowType.DIRECTLY_SHOW
        } : undefined,
        divider: { showType: DividerShowType.OFF }
      },
      style: {
        // ADAPTIVE lets the system drop the blur under load, which showed as the top blur vanishing during
        // fast flings. Keep it on whenever immersive effects are enabled.
        blurStrategy: this.immersiveEnabled ? BlurStrategy.ENABLE : BlurStrategy.DISABLE,
        scrollEffectOpts: {
          enableScrollEffect: this.immersiveEnabled,
          // Blur builds up with the finger over this distance instead of snapping in within 8vp.
          blurEffectiveStartOffset: LengthMetrics.vp(0),
          blurEffectiveEndOffset: LengthMetrics.vp(this.useLargeTitle() ? 96 : 48),
          scrollEffectType: !this.immersiveEnabled ? ScrollEffectType.COMMON_BLUR :
            this.mediaHeader ? ScrollEffectType.IMMERSIVE_GRADIENT_BLUR : ScrollEffectType.GRADIENT_BLUR
        },
        originalStyle: {
          backgroundStyle: this.immersiveEnabled ? undefined : { backgroundColor: this.colors.bg },
          contentStyle: { titleStyle: { mainTitleColor: this.colors.textPrimary } }
        },
        scrollEffectStyle: this.immersiveEnabled ? {
          backgroundStyle: {
            // HDS's default gray follows the device. Match explicit app appearance without replacing its gradient.
            backgroundColor: this.colors.isDark || isSystemDarkMode(this.systemColorMode) ? this.colors.bgElevated :
              undefined,
            // How far the gradient reaches below the header; kept short so the soft edge stays close to the bar.
            maskExtraHeight: this.hasBottomBar && !this.mediaHeader ? 28 : undefined,
            blurRadius: this.hasBottomBar && !this.mediaHeader ? 24 : undefined
          },
          contentStyle: { titleStyle: { mainTitleColor: this.colors.textPrimary } }
        } : undefined,
        systemMaterialEffect: {
          materialType: this.immersiveEnabled ? hdsMaterial.MaterialType.ADAPTIVE : hdsMaterial.MaterialType.NONE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        }
      }
    })
    .bindToScrollable(this.boundScrollerList())
    .dynamicHideTitleBar({
      hideTitleArea: false,
      hideBottomBuilder: this.hideBottomBarOnScroll,
      hideStatusBar: false,
      mode: HideMode.SCROLL_UP
    })
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
    .id('xhHdsGradientNavigation')
  }

  @Builder
  private fallbackPage() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.headerMeasured) {
        Column() { this.content() }.width('100%').height('100%')
      }
      Column() {
        this.controls()
        if (this.hasBottomBar) this.bottomBar()
        Divider().strokeWidth(0.5).color(this.colors.border)
      }
      .width('100%').padding({ top: this.windowInsets.top })
      .backgroundColor(this.colors.bg)
      .onAreaChange((_old: Area, area: Area) => {
        const height = Number(area.height);
        if (height > 0) {
          this.measuredHeaderHeight = height;
          this.onInsetsChanged();
          this.headerMeasured = true;
        }
      })
      .id('xhFallbackHeader')
    }
    .width('100%').height('100%').backgroundColor(this.colors.bg)
  }

  build() {
    if (this.hdsAvailable) {
      this.nativePage()
    } else {
      this.fallbackPage()
    }
  }
}

/**
 * Dual-runtime official Huawei list item card with deep luminous rim, ambient shadow, and tactile spring press.
 */
@Component
export struct XHdsListCard {
  @Prop colors: XColors = LIGHT_COLORS;
  @Prop immersiveEnabled: boolean = true;
  @Prop primaryText: string = '';
  @Prop secondaryText: string = '';
  @Prop descriptionText: string = '';
  @Prop hasPrefixIcon: boolean = false;
  prefixIcon: Resource = $r('sys.symbol.circle');
  @Prop prefixIconColor: string = '';
  @Prop primaryTextColor: string = '';
  @Prop secondaryTextColor: string = '';
  @Prop switchSelectedColor: string = '';
  @Prop hasCustomPrefix: boolean = false;
  @Prop suffixKind: XListCardSuffixKind = 'none';
  @Prop switchChecked: boolean = false;
  @Prop radioChecked: boolean = false;
  @Prop radioGroup: string = 'xhds_radio_group';
  @Prop badgeCount: number = 0;
  @Prop suffixText: string = '';
  @Prop suffixTextColor: string = '';
  @Prop cardBorderRadius: number = 16;
  @Prop useSurfaceBg: boolean = true;
  // Draw the ArkUI card even where the HDS card is available, to line up with switch / radio cards.
  @Prop preferArkUI: boolean = false;
  onCardClick: () => void = () => {};
  onSwitchChange: (checked: boolean) => void = () => {};
  onRadioChange: (checked: boolean) => void = () => {};
  @BuilderParam customPrefix: () => void = emptyAdapterBuilder;

  private resolvedPrefixColor(): string {
    return this.prefixIconColor.length > 0 ? this.prefixIconColor : this.colors.textPrimary;
  }

  private resolvedPrimaryColor(): string {
    return this.primaryTextColor.length > 0 ? this.primaryTextColor : this.colors.textPrimary;
  }

  private resolvedSecondaryColor(): string {
    return this.secondaryTextColor.length > 0 ? this.secondaryTextColor : this.colors.textSecondary;
  }

  private resolvedSwitchColor(): string {
    return this.switchSelectedColor.length > 0 ? this.switchSelectedColor : this.colors.accent;
  }

  private resolvedCardBg(): ResourceColor {
    return this.useSurfaceBg ? this.colors.bgElevated : Color.Transparent;
  }

  private buildHdsPrefix(): PrefixIcon | PrefixCustomBuilder | undefined {
    if (this.hasCustomPrefix) {
      return new PrefixCustomBuilder((): void => {
        this.customPrefix();
      });
    }
    if (this.hasPrefixIcon) {
      return new PrefixIcon({
        iconSize: IconSize.SYSTEM_ICON,
        iconValue: {
          symbol: new SymbolGlyphModifier(this.prefixIcon).fontColor([this.resolvedPrefixColor()])
        }
      });
    }
    return undefined;
  }

  private buildHdsSuffix(): SuffixArrow | SuffixSwitch | SuffixRadio | SuffixBadgeAndArrow | SuffixTextAndArrow | SuffixText | undefined {
    if (this.suffixKind === 'arrow') {
      return new SuffixArrow({ color: this.colors.textTertiary });
    }
    if (this.suffixKind === 'switch') {
      return new SuffixSwitch({
        isCheck: this.switchChecked,
        selectColor: this.resolvedSwitchColor(),
        onChange: (checked: boolean) => {
          this.onSwitchChange(checked);
        }
      });
    }
    if (this.suffixKind === 'radio') {
      return new SuffixRadio({
        isCheck: this.radioChecked,
        selectColor: this.colors.accent,
        radioStyle: {
          indicatorType: HdsRadioIndicatorType.CHECK_MARK
        },
        onChange: (checked: boolean) => {
          this.onRadioChange(checked);
        }
      });
    }
    if (this.suffixKind === 'badge_arrow') {
      return new SuffixBadgeAndArrow(
        {
          badgeValue: this.badgeCount,
          badgeColor: this.colors.accent,
          textColor: this.colors.accentOnText
        },
        { color: this.colors.textTertiary }
      );
    }
    if (this.suffixKind === 'text_arrow') {
      return new SuffixTextAndArrow(
        {
          text: this.suffixText,
          modifier: new TextModifier().fontColor(
            this.suffixTextColor.length > 0 ? this.suffixTextColor : this.colors.textTertiary
          )
        },
        { color: this.colors.textTertiary }
      );
    }
    if (this.suffixKind === 'text' && this.suffixText.length > 0) {
      return new SuffixText({
        text: this.suffixText,
        modifier: new TextModifier().fontColor(
          this.suffixTextColor.length > 0 ? this.suffixTextColor : this.colors.textSecondary
        )
      });
    }
    return undefined;
  }

  build() {
    if (isHdsListCardRuntimeReady() && !this.preferArkUI && this.suffixKind !== 'switch' && this.suffixKind !== 'radio') {
      HdsListItemCard({
        prefixItem: this.buildHdsPrefix(),
        textItem: {
          primaryText: {
            text: this.primaryText,
            modifier: new TextModifier().fontColor(this.resolvedPrimaryColor())
          },
          secondaryText: this.secondaryText.length > 0
            ? {
                text: this.secondaryText,
                modifier: new TextModifier().fontColor(this.resolvedSecondaryColor())
              }
            : undefined,
          description: this.descriptionText.length > 0
            ? {
                text: this.descriptionText,
                modifier: new TextModifier().fontColor(this.colors.textSecondary)
              }
            : undefined
        },
        suffixItem: this.buildHdsSuffix(),
        cardBackgroundColor: this.resolvedCardBg(),
        cardBorderRadius: this.cardBorderRadius,
        onClick: () => {
          this.onCardClick();
        }
      })
    } else {
      Row({ space: 12 }) {
        if (this.hasCustomPrefix) {
          this.customPrefix()
        } else if (this.hasPrefixIcon) {
          SymbolGlyph(this.prefixIcon)
            .fontSize(22)
            .fontColor([this.resolvedPrefixColor()])
        }

        Column({ space: 3 }) {
          Text(this.primaryText)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.resolvedPrimaryColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          if (this.secondaryText.length > 0) {
            Text(this.secondaryText)
              .fontSize(12.5)
              .fontColor(this.resolvedSecondaryColor())
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }

          if (this.descriptionText.length > 0) {
            Text(this.descriptionText)
              .fontSize(13)
              .fontColor(this.colors.textSecondary)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (this.suffixKind === 'switch') {
          Toggle({ type: ToggleType.Switch, isOn: this.switchChecked })
            .selectedColor(this.resolvedSwitchColor())
            .switchPointColor('#FFFFFF')
            .hitTestBehavior(HitTestMode.None)
        } else if (this.suffixKind === 'radio') {
          Radio({ value: `${this.radioGroup}_${this.primaryText}`, group: this.radioGroup })
            .checked(this.radioChecked)
            .radioStyle({
              checkedBackgroundColor: this.colors.accent
            })
            .hitTestBehavior(HitTestMode.None)
        } else if (this.suffixKind === 'badge_arrow') {
          Row({ space: 6 }) {
            if (this.badgeCount > 0) {
              Text(`${this.badgeCount}`)
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.colors.accentOnText)
                .backgroundColor(this.colors.accent)
                .borderRadius(999)
                .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            }
            SymbolGlyph($r('sys.symbol.chevron_right'))
              .fontSize(16)
              .fontColor([this.colors.textTertiary])
          }
          .alignItems(VerticalAlign.Center)
        } else if (this.suffixKind === 'text_arrow') {
          Row({ space: 6 }) {
            if (this.suffixText.length > 0) {
              Text(this.suffixText)
                .fontSize(12)
                .fontColor(this.colors.textTertiary)
            }
            SymbolGlyph($r('sys.symbol.chevron_right'))
              .fontSize(16)
              .fontColor([this.colors.textTertiary])
          }
          .alignItems(VerticalAlign.Center)
        } else if (this.suffixKind === 'text' && this.suffixText.length > 0) {
          Text(this.suffixText)
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.suffixTextColor.length > 0 ? this.suffixTextColor : this.colors.textSecondary)
        } else if (this.suffixKind === 'arrow') {
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(16)
            .fontColor([this.colors.textTertiary])
        }
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 12, bottom: 12 })
      .borderRadius(this.cardBorderRadius)
      .backgroundColor(this.resolvedCardBg())
      .border(
        this.useSurfaceBg
          ? {
              width: 0.7,
              color: this.colors.isDark ? '#24FFFFFF' : '#120F1419',
              radius: this.cardBorderRadius
            }
          : { width: 0, color: Color.Transparent }
      )
      .alignItems(VerticalAlign.Center)
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
      .onClick(() => {
        if (this.suffixKind === 'switch') {
          this.onSwitchChange(!this.switchChecked);
          return;
        }
        if (this.suffixKind === 'radio') {
          if (!this.radioChecked) {
            this.onRadioChange(true);
          }
          this.onCardClick();
          return;
        }
        this.onCardClick();
      })
    }
  }
}
