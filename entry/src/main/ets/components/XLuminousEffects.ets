import { uiMaterial } from '@kit.ArkUI';
import {
  createImmersiveGlass,
  isImmersiveHardwareSupported,
  LIGHT_COLORS,
  XColors
} from '../theme/XTheme';

export type LuminousButtonVariant = 'primary' | 'accent' | 'glass' | 'outline';

/**
 * Native ArkUI Capsule Button with crisp high-contrast primary/accent fills and authentic ImmersiveMaterial on glass variant.
 */
@Component
export struct XLuminousButton {
  @Prop label: string = '';
  @Prop variant: LuminousButtonVariant = 'primary';
  @Prop colors: XColors = LIGHT_COLORS;
  @Prop immersiveEnabled: boolean = true;
  @Prop btnHeight: number = 44;
  @Prop fontSizeVal: number = 15;
  @Prop horizontalPad: number = 18;
  @Prop fullWidth: boolean = false;
  @Prop iconRes: Resource | undefined = undefined;
  @Prop iconSizeVal: number = 15;

  onPress: () => void = () => {};

  private resolveBgColor(): ResourceColor {
    if (this.variant === 'primary') {
      return this.colors.buttonPrimaryBg;
    }
    if (this.variant === 'accent') {
      return this.colors.accent;
    }
    if (this.variant === 'glass') {
      return this.immersiveEnabled ? Color.Transparent : this.colors.bgElevated;
    }
    return Color.Transparent;
  }

  private resolveFgColor(): ResourceColor {
    if (this.variant === 'primary') {
      return this.colors.buttonPrimaryText;
    }
    if (this.variant === 'accent') {
      return this.colors.accentOnText;
    }
    return this.colors.textPrimary;
  }

  build() {
    Button({
      type: ButtonType.Capsule,
      stateEffect: true,
      buttonStyle: (this.variant === 'primary' || this.variant === 'accent')
        ? ButtonStyleMode.EMPHASIZED
        : ButtonStyleMode.NORMAL
    }) {
      Row({ space: 6 }) {
        if (this.iconRes !== undefined) {
          SymbolGlyph(this.iconRes)
            .fontSize(this.iconSizeVal)
            .fontColor([this.resolveFgColor()])
        }
        if (this.label.length > 0) {
          Text(this.label)
            .fontSize(this.fontSizeVal)
            .fontWeight((this.variant === 'primary' || this.variant === 'accent') ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.resolveFgColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(VerticalAlign.Center)
      .justifyContent(FlexAlign.Center)
    }
    .width(this.fullWidth ? '100%' : undefined)
    .height(Math.max(40, this.btnHeight))
    .borderRadius(this.btnHeight / 2)
    .padding({ left: this.horizontalPad, right: this.horizontalPad })
    .backgroundColor(this.resolveBgColor())
    .backgroundBlurStyle(this.variant === 'glass' && this.immersiveEnabled && !isImmersiveHardwareSupported()
      ? BlurStyle.COMPONENT_REGULAR : BlurStyle.NONE)
    .border({ width: this.variant === 'outline' ? 1 : 0, color: this.colors.border, radius: this.btnHeight / 2 })
    .systemMaterial(
      this.variant === 'glass'
        ? createImmersiveGlass(
            this.immersiveEnabled,
            uiMaterial.ImmersiveStyle.REGULAR,
            true
          )
        : undefined
    )
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
    .onClick(() => {
      this.onPress();
    })
  }
}

/**
 * Native ArkUI Circle Button with crisp solid FAB mode and authentic ImmersiveMaterial glass icon mode.
 */
@Component
export struct XLuminousIconButton {
  @Prop iconRes: Resource = $r('sys.symbol.plus');
  @Prop colors: XColors = LIGHT_COLORS;
  @Prop immersiveEnabled: boolean = true;
  @Prop label: string = '';
  @Prop circleSize: number = 44;
  @Prop iconSize: number = 17;
  @Prop accentFilled: boolean = false;

  onPress: () => void = () => {};

  build() {
    Button({
      type: ButtonType.Circle,
      stateEffect: true,
      buttonStyle: this.accentFilled ? ButtonStyleMode.EMPHASIZED : ButtonStyleMode.NORMAL
    }) {
      SymbolGlyph(this.iconRes)
        .fontSize(this.iconSize)
        .fontColor([this.accentFilled ? this.colors.accentOnText : this.colors.textPrimary])
        .symbolEffect(new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP))
    }
    .width(Math.max(40, this.circleSize))
    .height(Math.max(40, this.circleSize))
    .accessibilityText(this.label)
    .backgroundColor(
      this.accentFilled
        ? this.colors.accent
        : (this.immersiveEnabled ? Color.Transparent : this.colors.bgElevated)
    )
    .backgroundBlurStyle(!this.accentFilled && this.immersiveEnabled && !isImmersiveHardwareSupported()
      ? BlurStyle.COMPONENT_REGULAR : BlurStyle.NONE)
    .systemMaterial(
      !this.accentFilled
        ? createImmersiveGlass(
            this.immersiveEnabled,
            uiMaterial.ImmersiveStyle.REGULAR,
            true
          )
        : undefined
    )
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.90 })
    .onClick(() => {
      this.onPress();
    })
  }
}
