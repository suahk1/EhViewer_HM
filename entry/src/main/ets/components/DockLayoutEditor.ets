import { appSettingsStore } from '../services/AppSettingsStore';
import { getAbilityContext } from '../shared/AppRuntime';
import { DOCK_ALL_PAGES, DockPageDef, DOCK_SIZE, dockItemKeys, saveDockItemKeys, resetDockItems, bumpDockRevision } from '../services/DockLayoutStore';
import { uiText } from '../shared/AppStrings';
import { themePrimaryText, themeSecondaryText, themeSurfaceVariant, themePrimaryColor } from '../shared/AppPalette';
import { uiDialogSurfaceBackground, uiDialogSurfaceRadius, uiDialogSurfaceShadow, uiDialogBlurStyle, uiDialogBlurOptions, uiRadius } from '../shared/AppSurfaceStyle';
import { PopupScrim } from './PopupScrim';

// F-198：Dock 自定义编辑器。
// 8 个页面排成一条序列：前 4 项是底栏，其余在箭头菜单。两区共用同一套拖动逻辑，
// 拖动按插入避让（其他行实时让位），落位后前 4 项即底栏。
// 点击：底栏行点一下选中，再点另一行交换位置；菜单行点一下换进底栏末位。

const ROW_H: number = 52;
const ROW_GAP: number = 8;
const ROW_PITCH: number = ROW_H + ROW_GAP;
const LABEL_TOP_H: number = 26;
const LABEL_MID_H: number = 34;
// 槽位起点（相对列表顶部），必须与 build 里的布局常量一致。
const SLOT0_Y: number = LABEL_TOP_H + ROW_GAP;
const SLOT4_Y: number = SLOT0_Y + DOCK_SIZE * ROW_H + (DOCK_SIZE - 1) * ROW_GAP + ROW_GAP + LABEL_MID_H + ROW_GAP;
// 从底栏末位跨到箭头菜单首位的一格距离（中间隔着分区标题）。
const BRIDGE_VP: number = ROW_H + ROW_GAP + LABEL_MID_H + ROW_GAP;
const DRAG_START_VP: number = 10;
const DRAG_CLICK_GUARD_MS: number = 280;

@Component
export struct DockLayoutEditor {
  // 全部 8 项，顺序即最终顺序，前 DOCK_SIZE 项进底栏。
  @State private rows: DockPageDef[] = [];
  @State private selectedKey: string = '';
  @State private draggingKey: string = '';
  @State private dragIndex: number = -1;
  @State private dragTargetIndex: number = -1;
  @State private dragDy: number = 0;
  @State private resetPressed: boolean = false;
  private pressKey: string = '';
  private pressWindowY: number = 0;
  private pressLocalY: number = 0;
  private lastRowCenterY: number = 0;
  private dragStarted: boolean = false;
  private lastDragEnd: number = 0;
  // 每行的实际窗口 y（布局位置，不受 translate 影响），用于落点判定。
  private rowTops: number[] = [];
  private snapTops: number[] = [];
  onClose: () => void = () => {};

  aboutToAppear(): void {
    this.reloadRows();
  }

  private reloadRows(): void {
    const dock = dockItemKeys();
    const out: DockPageDef[] = [];
    for (let i = 0; i < dock.length; i++) {
      for (let p = 0; p < DOCK_ALL_PAGES.length; p++) {
        if (DOCK_ALL_PAGES[p].key === dock[i] && out.indexOf(DOCK_ALL_PAGES[p]) < 0) {
          out.push(DOCK_ALL_PAGES[p]);
        }
      }
    }
    for (let p = 0; p < DOCK_ALL_PAGES.length; p++) {
      if (out.indexOf(DOCK_ALL_PAGES[p]) < 0) {
        out.push(DOCK_ALL_PAGES[p]);
      }
    }
    this.rows = out;
  }

  private dockRows(): DockPageDef[] {
    return this.rows.slice(0, DOCK_SIZE);
  }

  private menuRows(): DockPageDef[] {
    return this.rows.slice(DOCK_SIZE);
  }

  private applyRows(next: DockPageDef[]): void {
    this.rows = next;
    const keys: string[] = [];
    for (let i = 0; i < DOCK_SIZE && i < next.length; i++) {
      keys.push(next[i].key);
    }
    saveDockItemKeys(keys);
    bumpDockRevision();
    // setValue 只改内存，必须显式落盘，否则重启/覆盖安装后顺序丢失。
    const context = getAbilityContext();
    if (context !== undefined) {
      appSettingsStore.save(context).catch(() => {
      });
    }
  }

  // 槽位纵坐标（相对列表顶部），仅在拿不到实测行位置时兜底。
  private slotY(index: number): number {
    if (index < DOCK_SIZE) {
      return SLOT0_Y + index * ROW_PITCH;
    }
    return SLOT4_Y + (index - DOCK_SIZE) * ROW_PITCH;
  }

  // 相邻两槽位的一格距离：同区是行距，跨分区标题是更宽的一段。
  private stepVp(fromIndex: number, toIndex: number): number {
    if ((fromIndex < DOCK_SIZE) !== (toIndex < DOCK_SIZE)) {
      return BRIDGE_VP;
    }
    return ROW_PITCH;
  }

  // 行在窗口中的 y。实测值缺失时以任一已知行做锚点按槽位差推算，避免两套基准混用。
  private topOf(index: number): number {
    for (let anchor = 0; anchor < this.rows.length; anchor++) {
      if (anchor < this.snapTops.length && this.snapTops[anchor] > 0) {
        return this.snapTops[anchor] + (this.slotY(index) - this.slotY(anchor));
      }
    }
    for (let anchor = 0; anchor < this.rows.length; anchor++) {
      if (anchor < this.rowTops.length && this.rowTops[anchor] > 0) {
        return this.rowTops[anchor] + (this.slotY(index) - this.slotY(anchor));
      }
    }
    return this.slotY(index);
  }

  private nearestIndex(rowCenterY: number): number {
    let best = 0;
    let bestDist = Number.MAX_VALUE;
    for (let i = 0; i < this.rows.length; i++) {
      const dist = Math.abs(this.topOf(i) + ROW_H / 2 - rowCenterY);
      if (dist < bestDist) {
        bestDist = dist;
        best = i;
      }
    }
    return best;
  }

  // 非拖动行的避让位移：只按相邻一格的距离移动，保证是一行一行顶开，不会跳格。
  private rowOffset(index: number): number {
    if (this.dragIndex < 0 || this.dragTargetIndex < 0 || this.draggingKey.length === 0) {
      return 0;
    }
    if (index === this.dragIndex) {
      return 0;
    }
    if (this.dragIndex < this.dragTargetIndex && index > this.dragIndex && index <= this.dragTargetIndex) {
      return -this.stepVp(index - 1, index);
    }
    if (this.dragIndex > this.dragTargetIndex && index >= this.dragTargetIndex && index < this.dragIndex) {
      return this.stepVp(index, index + 1);
    }
    return 0;
  }

  // 点击任意行：无选中则选中；点自己取消；点另一行则两行交换（跨分区同样交换）。
  private tapRow(page: DockPageDef): void {
    if (this.draggingKey.length > 0) {
      return;
    }
    if (Date.now() - this.lastDragEnd < DRAG_CLICK_GUARD_MS) {
      return;
    }
    if (this.selectedKey.length === 0) {
      this.selectedKey = page.key;
      return;
    }
    if (this.selectedKey === page.key) {
      this.selectedKey = '';
      return;
    }
    const from = this.selectedKey;
    this.selectedKey = '';
    this.swapRows(from, page.key);
  }

  private swapRows(a: string, b: string): void {
    const arr = this.rows.slice(0);
    const ia = arr.findIndex((p: DockPageDef) => p.key === a);
    const ib = arr.findIndex((p: DockPageDef) => p.key === b);
    if (ia < 0 || ib < 0 || ia === ib) {
      return;
    }
    const tmp = arr[ia];
    arr[ia] = arr[ib];
    arr[ib] = tmp;
    this.applyRows(arr);
  }

  // 落位：从 dragIndex 移到 dragTargetIndex，其余顺延。
  private commitDrag(): void {
    const from = this.dragIndex;
    const to = this.dragTargetIndex;
    const key = this.draggingKey;
    this.draggingKey = '';
    this.dragIndex = -1;
    this.dragTargetIndex = -1;
    this.dragDy = 0;
    this.lastDragEnd = Date.now();
    if (from < 0 || to < 0 || from === to || key.length === 0) {
      return;
    }
    const arr = this.rows.slice(0);
    const page = arr[from];
    if (page === undefined) {
      return;
    }
    arr.splice(from, 1);
    arr.splice(to, 0, page);
    this.selectedKey = '';
    this.applyRows(arr);
  }

  private cancelDrag(): void {
    this.draggingKey = '';
    this.dragIndex = -1;
    this.dragTargetIndex = -1;
    this.dragDy = 0;
    this.lastDragEnd = Date.now();
  }

  // 单点触摸驱动：不访问空触点数组，避免空指针闪退。
  private handleTouch(page: DockPageDef, index: number, event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      if (event.touches.length === 0) {
        return;
      }
      this.pressKey = page.key;
      this.pressWindowY = event.touches[0].windowY;
      this.pressLocalY = event.touches[0].y;
      this.snapTops = this.rowTops.slice(0);
      this.lastRowCenterY = 0;
      this.dragStarted = false;
      return;
    }
    if (this.pressKey !== page.key) {
      return;
    }
    if (event.type === TouchType.Move) {
      if (event.touches.length === 0) {
        return;
      }
      const dy = event.touches[0].windowY - this.pressWindowY;
      if (!this.dragStarted) {
        if (Math.abs(dy) < DRAG_START_VP) {
          return;
        }
        this.dragStarted = true;
        this.draggingKey = page.key;
        this.dragIndex = index;
        this.dragTargetIndex = index;
        this.selectedKey = '';
      }
      this.dragDy = dy;
      const rowCenterY = event.touches[0].windowY + (ROW_H / 2 - this.pressLocalY);
      this.lastRowCenterY = rowCenterY;
      // 目标位一次只挪一格：快速滑动时也让相邻行依次顶开，不会几行同时让位。
      const desired = this.nearestIndex(rowCenterY);
      if (desired > this.dragTargetIndex) {
        this.dragTargetIndex = this.dragTargetIndex + 1;
      } else if (desired < this.dragTargetIndex) {
        this.dragTargetIndex = this.dragTargetIndex - 1;
      }
      return;
    }
    if (event.type === TouchType.Up) {
      const wasDragging = this.dragStarted;
      this.dragStarted = false;
      this.pressKey = '';
      if (wasDragging) {
        // 松手按真实落点校正，避免快速滑动时目标位没追上手指。
        if (this.lastRowCenterY > 0) {
          this.dragTargetIndex = this.nearestIndex(this.lastRowCenterY);
        }
        this.commitDrag();
        return;
      }
      this.tapRow(page);
      return;
    }
    if (event.type === TouchType.Cancel) {
      this.dragStarted = false;
      this.pressKey = '';
      this.cancelDrag();
    }
  }

  private toast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: uiText(message) });
    } catch (error) {
    }
  }

  private isDragging(page: DockPageDef): boolean {
    return this.draggingKey === page.key;
  }

  private rowBorderWidth(page: DockPageDef): number {
    if (this.isDragging(page) || this.selectedKey === page.key) {
      return 2;
    }
    return 0;
  }

  @Builder
  private pageRow(page: DockPageDef, index: number) {
    Row({ space: 12 }) {
      Text('≡')
        .fontSize(16)
        .fontColor(this.selectedKey === page.key ? themePrimaryColor() : themeSecondaryText())
        .width(20)
        .textAlign(TextAlign.Center)
      SymbolGlyph(page.icon === 'home' ? $r('sys.symbol.house') :
        page.icon === 'favorites' ? $r('sys.symbol.heart') :
        page.icon === 'downloads' ? $r('sys.symbol.arrow_down_circle') :
        page.icon === 'settings' ? $r('sys.symbol.gearshape') :
        page.icon === 'subscription' ? $r('sys.symbol.book') :
        page.icon === 'whatshot' ? $r('sys.symbol.flame') :
        page.icon === 'toplist' ? $r('sys.symbol.list_number') : $r('sys.symbol.clock'))
        .fontSize(18)
        .fontColor([this.selectedKey === page.key ? themePrimaryColor() : themePrimaryText()])
      Text(uiText(page.label))
        .fontSize(15)
        .fontWeight(this.selectedKey === page.key ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.selectedKey === page.key ? themePrimaryColor() : themePrimaryText())
        .layoutWeight(1)
        .maxLines(1)
      Text(index < DOCK_SIZE ? uiText('On the dock') : uiText('In the more menu'))
        .fontSize(12)
        .fontColor(themeSecondaryText())
    }
    .width('100%')
    .height(ROW_H)
    .padding({ left: 14, right: 14 })
    .borderRadius(uiRadius(10))
    .backgroundColor(themeSurfaceVariant())
    .border({ width: this.rowBorderWidth(page), color: themePrimaryColor() })
    .shadow((this.isDragging(page) || this.selectedKey === page.key) ?
      { radius: 16, color: '#66000000', offsetX: 0, offsetY: 8 } :
      { radius: 0, color: '#00000000', offsetX: 0, offsetY: 0 })
    .scale({
      x: this.isDragging(page) ? 1.04 : 1,
      y: this.isDragging(page) ? 1.04 : 1
    })
    .translate({ y: this.isDragging(page) ? this.dragDy : this.rowOffset(index) })
    .zIndex(this.isDragging(page) ? 100 : (this.selectedKey === page.key ? 10 : 1))
    // 拖动行必须逐帧跟手（无动画），其他行让位用短动画，看起来是让开而不是跳。
    .animation({ duration: this.isDragging(page) ? 0 : 110, curve: Curve.EaseOut })
    .onTouch((event: TouchEvent) => {
      this.handleTouch(page, index, event);
    })
    .onAreaChange((oldArea: Area, newArea: Area) => {
      if (this.draggingKey.length > 0) {
        return;
      }
      const i = this.rows.indexOf(page);
      const gy: number = Number(newArea.globalPosition.y);
      if (i >= 0 && Number.isFinite(gy) && gy > 0) {
        this.rowTops[i] = gy;
      }
    })
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // 弹窗标准：PopupScrim 遮罩（点外部关闭）+ 材质模糊卡片。
      PopupScrim({ onDismiss: () => { this.onClose(); } })

      Column() {
        Row() {
          Text(uiText('Dock items'))
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor(themePrimaryText())
            .layoutWeight(1)
          Text(uiText('Reset to default'))
            .fontSize(13)
            .fontColor(themePrimaryColor())
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .borderRadius(uiRadius(14))
            .backgroundColor(themeSurfaceVariant())
            .opacity(this.resetPressed ? 0.45 : 1)
            .onTouch((event: TouchEvent) => {
              if (event.type === TouchType.Down) {
                this.resetPressed = true;
              } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
                this.resetPressed = false;
              }
            })
            .onClick(() => {
              resetDockItems();
              this.selectedKey = '';
              this.cancelDrag();
              this.reloadRows();
              this.toast('Dock layout reset to default');
            })
        }
        .width('100%')
        .padding({ bottom: 8 })

        // 8 行同属一个 Column：拖动行与目标行是同级节点，zIndex 才能压住箭头菜单的行。
        Column({ space: ROW_GAP }) {
          Text(uiText('On the dock'))
            .fontSize(13)
            .fontColor(themeSecondaryText())
            .width('100%')
            .height(LABEL_TOP_H)
          ForEach(this.dockRows(), (page: DockPageDef) => {
            this.pageRow(page, this.rows.indexOf(page))
          }, (page: DockPageDef) => page.key)

          Text(uiText('In the more menu'))
            .fontSize(13)
            .fontColor(themeSecondaryText())
            .width('100%')
            .height(LABEL_MID_H)
          ForEach(this.menuRows(), (page: DockPageDef) => {
            this.pageRow(page, this.rows.indexOf(page))
          }, (page: DockPageDef) => page.key)
        }
        .width('100%')
        .clip(false)

        Button(uiText('Close'))
          .height(34)
          .constraintSize({ minWidth: 132 })
          .padding({ left: 28, right: 28 })
          .fontSize(14)
          .fontColor(themePrimaryText())
          .backgroundColor(themeSurfaceVariant())
          .borderRadius(uiRadius(17))
          .margin({ top: 10 })
          .onClick(() => {
            this.onClose();
          })
      }
      .width('86%')
      .constraintSize({ maxWidth: 420, maxHeight: '82%' })
      .padding(18)
      .backgroundColor(uiDialogSurfaceBackground())
      .backgroundBlurStyle(uiDialogBlurStyle(), uiDialogBlurOptions())
      .borderRadius(uiDialogSurfaceRadius())
      .shadow(uiDialogSurfaceShadow())
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.Default)
  }
}
