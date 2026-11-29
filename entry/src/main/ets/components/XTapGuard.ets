// A finger that travels further than this (vp, from where it went down) is a swipe, not a tap. Natural jitter of a
// tap stays well below it.
export const TAP_SLOP_VP: number = 10;
// The row's click is dispatched on lift, either just before or just after onTouch sees the Up.
const LIFT_GRACE_MS: number = 300;

/**
 * Keeps a swipe from ending as a click.
 *
 * ArkUI fires onClick on lift whenever the finger is still inside the component, so on a full-width row a horizontal
 * swipe ends as a click unless the page has a horizontal gesture that claims it (Home and Profile do). Pass every
 * touch of the list (touch events bubble up from the row) or of the card to track(), and return early from onClick
 * while swiped() is true. It only observes touches: scrolling, pressed states and other gestures are unchanged.
 */
export class XTapGuard {
  private pointerId: number = -1;
  private startX: number = 0;
  private startY: number = 0;
  private moved: boolean = false;
  private active: boolean = false;
  private liftedAt: number = 0;

  track(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      // Only the first finger starts a new sequence; a second finger joining keeps the current one.
      if ((event.touches ?? []).length > 1) return;
      const down = XTapGuard.pointOf(event, -1);
      if (down === undefined) return;
      this.pointerId = down.id;
      this.startX = down.windowX;
      this.startY = down.windowY;
      this.moved = false;
      this.active = true;
      return;
    }
    if (!this.active) return;
    const point = XTapGuard.pointOf(event, this.pointerId);
    if (point === undefined) return;
    if (!this.moved) {
      const dx = point.windowX - this.startX;
      const dy = point.windowY - this.startY;
      this.moved = dx * dx + dy * dy > TAP_SLOP_VP * TAP_SLOP_VP;
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.active = false;
      this.liftedAt = Date.now();
    }
  }

  // True while the current touch, or one lifted a moment ago, has moved beyond the tap slop. A later click that
  // does not come from a touch (keyboard, accessibility) is not affected.
  swiped(): boolean {
    return this.moved && (this.active || Date.now() - this.liftedAt < LIFT_GRACE_MS);
  }

  // The touch point with the given id (-1: the changed one), looked up in changedTouches, then touches.
  private static pointOf(event: TouchEvent, id: number): TouchObject | undefined {
    const changed: TouchObject[] = event.changedTouches ?? [];
    for (const p of changed) {
      if (id < 0 || p.id === id) return p;
    }
    const all: TouchObject[] = event.touches ?? [];
    for (const p of all) {
      if (id < 0 || p.id === id) return p;
    }
    return undefined;
  }
}
