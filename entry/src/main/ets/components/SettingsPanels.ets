import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { readerImageCache } from '../services/ReaderImageCache';
import { ehDownloadFileStore } from '../services/EhDownloadFileStore';
import { ehDownloadStore } from '../services/EhDownloadStore';
import {
  SettingEntry,
} from '../services/AppSettingsStore';
import {
  MAIN_CONTENT_WIDTH_VP_KEY,
} from '../services/WindowChromeController';
import {
  STATUS_BAR_HEIGHT_KEY,
  BOTTOM_AVOID_HEIGHT_KEY,
  LANGUAGE_REVISION_KEY,
} from '../shared/AppRuntime';
import { appDockBottomInset } from './FloatingDock';
import {
  themeDividerColor,
  themeFieldBackground,
  themeOnPrimaryText,
  themePageBackground,
  themeAccentTextColor,
  themePrimaryColor,
  themePrimaryText,
  themeSecondaryText,
  themeSelectedBackground,
  themeSurface,
  themeSurfaceVariant,
  themeTertiaryText,
} from '../shared/AppPalette';
import { PopupScrim } from './PopupScrim';
import {
  uiAdaptiveToolbarHeight,
  uiButtonMaterial,
  uiTransparentButtonBackgroundEffect,
  uiDialogBlurOptions,
  uiDialogBlurStyle,
  uiDialogSurfaceRadius,
  uiDialogSurfaceShadow,
  uiListItemBackground,
  uiListItemSelectedBackground,
  uiMaterialBackground,
  uiMaterialForegroundColor,
  uiButtonHighlightBorderColor,
  uiRadius,
  uiSearchFieldHeight,
  uiSelectDialogMaterial,
  uiSelectPopupBackground,
  uiSwitchHeight,
  uiSwitchWidth,
  uiPageHorizontalPadding,
} from '../shared/AppSurfaceStyle';
import { EhSwitch } from './EhSwitch';
import { SettingsHeaderItem, SettingsRowItem, SettingsPanel, SETTINGS_HEADERS, uiText, uiValue, settingsPanelTitle, settingsRowsForPanel, settingEntryValue, getAbilityContext, downloadSizeText } from '../shared/AppRuntime';
import { AppSubToolbar, AppToolbar } from './NavigationComponents';
import {
  EH_WEB_COMPATIBILITY_SCRIPTS,
  loadEhWebUrlWithAndroidCompatibility,
} from '../services/WebRuntimeSupport';
import {
  settingsRowActionText,
  isSecretSettingKey,
  isDirectTranslationApiKey,
  settingsSliderNumberValue,
  settingsSliderMin,
  settingsSliderMax,
  settingsSliderTextValue,
  settingsSliderDisplayText,
  settingsRowRenderKey,
} from './SettingsSupport';

@Component
export struct SettingsHomePanel {
  // 语言切换后需要整表重建：SETTINGS_HEADERS 的中文在 build 时才翻译。
  @StorageProp(LANGUAGE_REVISION_KEY) languageRevision: number = 0;
  onMenu: () => void = () => {};
  onOpen: (panel: SettingsPanel) => void = () => {};
  initialScrollOffset: number = 0;
  onScrollPositionChange: (offset: number) => void = (_offset: number) => {};
  @StorageProp(MAIN_CONTENT_WIDTH_VP_KEY) contentWidth: number = 360;
  @StorageProp(STATUS_BAR_HEIGHT_KEY) statusBarHeightPx: number = 0;
  @StorageProp(BOTTOM_AVOID_HEIGHT_KEY) bottomAvoidHeight: number = 0;
  private settingsScroller: Scroller = new Scroller();

  aboutToAppear(): void {
    const offset = Math.max(0, this.initialScrollOffset);
    if (offset > 0) {
      setTimeout(() => {
        this.settingsScroller.scrollTo({ xOffset: 0, yOffset: offset });
      }, 0);
    }
  }

  private totalBarHeight(): number {
    return this.getUIContext().px2vp(this.statusBarHeightPx) + uiAdaptiveToolbarHeight(this.contentWidth);
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      List({ space: 0, scroller: this.settingsScroller }) {
        ListItem() {
          Row()
            .height(this.totalBarHeight() + 12)
        }
        ForEach(SETTINGS_HEADERS, (item: SettingsHeaderItem, index: number) => {
          ListItem() {
            SettingsHeaderRow({
              item: item,
              firstInGroup: index === 0,
              lastInGroup: index === SETTINGS_HEADERS.length - 1,
              onTap: () => {
                this.onOpen(item.panel);
              }
            })
          }
        }, (item: SettingsHeaderItem) => item.panel)
        ListItem() {
          // 底部胶囊浮在内容上，末尾必须留出它的高度，否则最后一行被压住。
          Row()
            // 统一走 appDockBottomInset：安全间距里已经含手势条，再加一次 bottomAvoid 就是双份。
            .height(appDockBottomInset(this.bottomAvoidHeight))
        }
      }
      .width('100%')
      .height('100%')
      .cachedCount(3)
      .padding({ left: uiPageHorizontalPadding(this.contentWidth),
        right: uiPageHorizontalPadding(this.contentWidth) })
      .edgeEffect(EdgeEffect.None)
      .onDidScroll((_scrollOffset: number, _scrollState: ScrollState) => {
        this.onScrollPositionChange(Math.max(0, this.settingsScroller.currentOffset().yOffset));
      })
      .onScrollStop(() => {
        this.onScrollPositionChange(Math.max(0, this.settingsScroller.currentOffset().yOffset));
      })

      AppToolbar({
        title: 'Settings',
        subtitle: '',
        translateY: 0,
        onMenu: this.onMenu
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(themePageBackground())
  }
}

@Component
export struct SettingsAccountWebPanel {
  title: string = '';
  url: string = '';
  onBack: () => void = () => {};
  onPageEnd: (url: string) => void = (_url: string) => {};
  private webViewController: webview.WebviewController = new webview.WebviewController();

  build() {
    Column() {
      SettingsSubToolbar({
        title: uiText(this.title),
        onBack: this.onBack
      })
      Web({ src: '', controller: this.webViewController, incognitoMode: false })
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .javaScriptOnDocumentStart(EH_WEB_COMPATIBILITY_SCRIPTS)
        .backgroundColor(Color.Transparent)
        .onControllerAttached(() => {
          loadEhWebUrlWithAndroidCompatibility(this.webViewController, this.url);
        })
        .onPageEnd((event: OnPageEndEvent) => {
          this.onPageEnd(event.url);
        })
        .width('100%')
        .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(themePageBackground())
  }
}

@Component
export struct SettingsSubToolbar {
  title: string = '';
  showAction: boolean = false;
  actionIcon: Resource = $r('sys.symbol.share');
  onBack: () => void = () => {};
  onAction: () => void = () => {};

  build() {
    AppSubToolbar({
      title: this.title,
      showAction: this.showAction,
      actionIcon: this.actionIcon,
      translateY: 0,
      showBottomFade: false,
      onBack: this.onBack,
      onAction: this.onAction
    })
  }
}

@Component
export struct SettingsHeaderRow {
  item: SettingsHeaderItem = { panel: SettingsPanel.Eh, title: '', icon: '', summary: '' };
  firstInGroup: boolean = false;
  lastInGroup: boolean = false;
  onTap: () => void = () => {};

  build() {
    Column() {
      Row({ space: 12 }) {
        SettingsTextBlock({ title: uiText(this.item.title), summary: uiText(this.item.summary) })
          .layoutWeight(1)
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(16)
          .fontColor([themeTertiaryText()])
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding(14)
      .backgroundColor(Color.Transparent)
      .onClick(() => {
        this.onTap();
      })
      if (!this.lastInGroup) {
        Divider()
          .color(themeDividerColor())
          .strokeWidth(0.5)
          .margin({ left: 14, right: 14 })
      }
    }
    .width('100%')
    .backgroundColor(uiListItemBackground(themeSurface()))
    .borderRadius({
      topLeft: this.firstInGroup ? uiRadius(16) : 0,
      topRight: this.firstInGroup ? uiRadius(16) : 0,
      bottomLeft: this.lastInGroup ? uiRadius(16) : 0,
      bottomRight: this.lastInGroup ? uiRadius(16) : 0
    })
    .clip(true)
  }
}

@Component
export struct SettingsTextBlock {
  title: string = '';
  summary: string = '';
  isEnabled: boolean = true;

  build() {
    Column() {
      Text(this.title)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.isEnabled ? themePrimaryText() : themeTertiaryText())
      Text(this.summary)
        .fontSize(12)
        .fontColor(themeSecondaryText())
        .lineHeight(18)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 4 })
    }
    .alignItems(HorizontalAlign.Start)
  }
}

@Component
export struct SettingsDetailPanel {
  @StorageProp(LANGUAGE_REVISION_KEY) detailLanguageRevision: number = 0;
  @Prop @Watch('onPanelChanged') panel: SettingsPanel = SettingsPanel.Eh;
  @Prop signedIn: boolean = false;
  @Prop @Watch('rebuildSettingsRows') themeName: string = 'Light';
  @Prop @Watch('onRenderRevisionChanged') renderRevision: number = 0;
  @Prop @Watch('onSettingEntriesChanged') settingEntries: SettingEntry[] = [];
  @State rows: SettingsRowItem[] = [];
  // 子面板末尾同样要给底部胶囊留高度。原来只留 12，最后一行会压在胶囊下面点不到。
  @StorageProp(BOTTOM_AVOID_HEIGHT_KEY) bottomAvoidHeight: number = 0;
  private readerCacheSizeText: string = '...';
  private downloadRedundancyText: string = '...';
  private statisticsDownloadLocation: string = 'App files';
  private statisticsRequestId: number = 0;
  private statisticsTimer: number = -1;
  private mounted: boolean = false;
  onBack: () => void = () => {};
  onOpenSession: () => void = () => {};
  onSignOut: () => void = () => {};
  onCycleSetting: (row: SettingsRowItem) => void = () => {};
  onSetSetting: (key: string, value: string) => void = () => {};
  onTextDraftChange: (key: string, value: string) => void = () => {};
  initialScrollOffset: number = 0;
  onScrollPositionChange: (offset: number) => void = (_offset: number) => {};
  @StorageProp(MAIN_CONTENT_WIDTH_VP_KEY) contentWidth: number = 360;
  @StorageProp(STATUS_BAR_HEIGHT_KEY) statusBarHeightPx: number = 0;
  private settingsScroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.mounted = true;
    this.statisticsDownloadLocation = settingEntryValue(this.settingEntries, 'download_location', 'App files');
    this.rebuildSettingsRows();
    this.scheduleStorageStatistics();
    const offset = Math.max(0, this.initialScrollOffset);
    if (offset > 0) {
      setTimeout(() => {
        this.settingsScroller.scrollTo({ xOffset: 0, yOffset: offset });
      }, 0);
    }
  }

  aboutToDisappear(): void {
    this.mounted = false;
    this.cancelStorageStatistics();
  }

  private rebuildSettingsRows(): void {
    const startedAt = Date.now();
    this.rows = settingsRowsForPanel(this.panel, this.themeName, this.settingEntries,
      this.readerCacheSizeText, this.downloadRedundancyText);
    const cost = Date.now() - startedAt;
    if (cost > 30) {
      console.info('[SettingsPerf] rows panel=' + this.panel + ' rows=' + this.rows.length.toString() +
        ' cost=' + cost.toString() + 'ms');
    }
  }

  private onPanelChanged(): void {
    this.rebuildSettingsRows();
    this.scheduleStorageStatistics();
  }

  private onSettingEntriesChanged(): void {
    const location = settingEntryValue(this.settingEntries, 'download_location', 'App files');
    if (location !== this.statisticsDownloadLocation) {
      this.statisticsDownloadLocation = location;
      this.downloadRedundancyText = '...';
      if (this.needsStorageStatistics(this.panel)) {
        this.scheduleStorageStatistics();
      }
    }
    this.rebuildSettingsRows();
  }

  private onRenderRevisionChanged(): void {
    this.rebuildSettingsRows();
    this.scheduleStorageStatistics();
  }

  private cancelStorageStatistics(): void {
    this.statisticsRequestId++;
    if (this.statisticsTimer >= 0) {
      clearTimeout(this.statisticsTimer);
      this.statisticsTimer = -1;
    }
  }

  private needsStorageStatistics(panel: SettingsPanel): boolean {
    // 缓存大小与冗余目录大小现在同属「隐私与数据」面板，该面板要同时算这两个值。
    return panel === SettingsPanel.Advanced || panel === SettingsPanel.Download ||
      panel === SettingsPanel.Privacy;
  }

  private scheduleStorageStatistics(): void {
    this.cancelStorageStatistics();
    if (!this.mounted || !this.needsStorageStatistics(this.panel)) {
      return;
    }
    const requestId = this.statisticsRequestId;
    // Let the page transition finish; actual directory I/O is asynchronous, not deferred sync work.
    this.statisticsTimer = setTimeout(() => {
      this.statisticsTimer = -1;
      this.refreshStorageStatistics(requestId).catch(() => {});
    }, 320);
  }

  private async refreshStorageStatistics(requestId: number): Promise<void> {
    const context = getAbilityContext();
    if (context === undefined || !this.mounted || requestId !== this.statisticsRequestId) {
      return;
    }
    const panel = this.panel;
    if (panel === SettingsPanel.Advanced) {
      const bytes = (await readerImageCache.sizeAsync(context)).bytes;
      if (!this.mounted || requestId !== this.statisticsRequestId || panel !== this.panel) {
        return;
      }
      this.readerCacheSizeText = downloadSizeText(bytes);
      this.rebuildSettingsRows();
      return;
    }
    if (panel === SettingsPanel.Download) {
      const bytes = await this.redundantDirectoryBytes(context, requestId);
      if (bytes < 0) {
        return;
      }
      this.downloadRedundancyText = downloadSizeText(bytes);
      this.rebuildSettingsRows();
      return;
    }
    if (panel === SettingsPanel.Privacy) {
      const cacheBytes = (await readerImageCache.sizeAsync(context)).bytes;
      const redundantBytes = await this.redundantDirectoryBytes(context, requestId);
      if (!this.mounted || requestId !== this.statisticsRequestId || panel !== this.panel ||
        redundantBytes < 0) {
        return;
      }
      this.readerCacheSizeText = downloadSizeText(cacheBytes);
      this.downloadRedundancyText = downloadSizeText(redundantBytes);
      this.rebuildSettingsRows();
    }
  }

  // 返回 -1 表示本次统计已过期（面板切走或请求被取消），调用方直接放弃。
  private async redundantDirectoryBytes(context: common.UIAbilityContext, requestId: number): Promise<number> {
    await ehDownloadStore.ensureLoaded(context);
    if (!this.mounted || requestId !== this.statisticsRequestId || this.panel !== SettingsPanel.Download &&
      this.panel !== SettingsPanel.Privacy) {
      return -1;
    }
    const keepGids = ehDownloadStore.getGalleryIds();
    return (await ehDownloadFileStore.scanRedundantDirectoriesAsync(context, keepGids)).bytes;
  }

  private totalBarHeight(): number {
    return this.getUIContext().px2vp(this.statusBarHeightPx) + uiAdaptiveToolbarHeight(this.contentWidth);
  }

  private isFirstSettingsRow(index: number): boolean {
    const rows = this.rows;
    return index === 0 || rows[index - 1].type === 'section';
  }

  private isLastSettingsRow(index: number): boolean {
    const rows = this.rows;
    return index === rows.length - 1 || rows[index + 1].type === 'section';
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      List({ space: 0, scroller: this.settingsScroller }) {
        ListItem() {
          Row()
            .height(this.totalBarHeight() + 12)
        }
        if (this.panel === SettingsPanel.Eh) {
          ListItem() {
            SettingsActionRow({
              title: this.signedIn ? uiText('Account session') : uiText('Sign in'),
              summary: this.signedIn ? uiText('Cookie session is available. Open to replace or inspect cookies.') :
                uiText('Open password, WebView or Cookie sign-in and manage the current session.'),
              value: this.signedIn ? uiText('Signed in') : uiText('Tourist'),
              navigation: true,
              firstInGroup: true,
              lastInGroup: false,
              onTap: this.onOpenSession
            })
          }
          .reuseId('settings-session-action')
          ListItem() {
            SettingsActionRow({
              title: uiText('Sign out'),
              summary: uiText('Clear the persisted identity cookies'),
              value: this.signedIn ? uiText('Available') : uiText('No session'),
              isEnabled: this.signedIn,
              firstInGroup: false,
              lastInGroup: false,
              onTap: this.onSignOut
            })
          }
          .reuseId('settings-signout-action')
          ForEach(this.rows, (row: SettingsRowItem, index: number) => {
            ListItem() {
              SettingsStaticRow({
                row: row,
                switchValue: settingEntryValue(this.settingEntries, row.key ?? '', row.value),
                renderRevision: this.renderRevision,
                firstInGroup: false,
                lastInGroup: this.isLastSettingsRow(index),
                onTextChange: (key: string, value: string) => {
                  this.onSetSetting(key, value);
                },
                onTextDraftChange: this.onTextDraftChange,
                onSwitchChange: (key: string, isOn: boolean) => {
                  this.onSetSetting(key, isOn ? 'On' : 'Off');
                },
                onOptionSelect: (key: string, value: string) => {
                  this.onSetSetting(key, value);
                },
                onTap: () => {
                  this.onCycleSetting(row);
                }
              })
            }
            .reuseId('settings-static-row')
          }, (row: SettingsRowItem) => settingsRowRenderKey(row))
        } else {
          ForEach(this.rows, (row: SettingsRowItem, index: number) => {
            ListItem() {
              SettingsStaticRow({
                row: row,
                switchValue: settingEntryValue(this.settingEntries, row.key ?? '', row.value),
                renderRevision: this.renderRevision,
                firstInGroup: this.isFirstSettingsRow(index),
                lastInGroup: this.isLastSettingsRow(index),
                onTextChange: (key: string, value: string) => {
                  this.onSetSetting(key, value);
                },
                onTextDraftChange: this.onTextDraftChange,
                onSwitchChange: (key: string, isOn: boolean) => {
                  this.onSetSetting(key, isOn ? 'On' : 'Off');
                },
                onOptionSelect: (key: string, value: string) => {
                  this.onSetSetting(key, value);
                },
                onTap: () => {
                  this.onCycleSetting(row);
                }
              })
            }
            .reuseId('settings-static-row')
          }, (row: SettingsRowItem) => settingsRowRenderKey(row))
        }
        ListItem() {
          // 与设置主页一致：末尾留出底部胶囊的高度，否则最后一行被压住、点不到。
          Row()
            .height(appDockBottomInset(this.bottomAvoidHeight))
        }
      }
      .edgeEffect(EdgeEffect.None)
      .onDidScroll((_scrollOffset: number, _scrollState: ScrollState) => {
        this.onScrollPositionChange(Math.max(0, this.settingsScroller.currentOffset().yOffset));
      })
      .onScrollStop(() => {
        this.onScrollPositionChange(Math.max(0, this.settingsScroller.currentOffset().yOffset));
      })
      .width('100%')
      .height('100%')
      .cachedCount(4)
      .padding({ left: uiPageHorizontalPadding(this.contentWidth),
        right: uiPageHorizontalPadding(this.contentWidth) })

      AppSubToolbar({
        title: uiText(settingsPanelTitle(this.panel)),
        translateY: 0,
        onBack: this.onBack
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(themePageBackground())
  }
}

@Component
export struct SettingsOptionPanel {
  @Prop title: string = '';
  @Prop summary: string = '';
  @Prop value: string = '';
  @Prop options: string[] = [];
  @Prop optionDescriptions: string[] = [];
  @Prop allowCustomInput: boolean = false;
  // 可选的一行说明：例如模型列表没拉到、只省下当前值一条时，明确说出来，
  // 否则面板看起来就是"点一下就关"。
  @Prop notice: string = '';
  @State customValue: string = '';
  @State viewportHeight: number = 640;
  @State popupWidth: number = 0;
  @State popupHeight: number = 0;
  @StorageProp(STATUS_BAR_HEIGHT_KEY) statusBarHeightPx: number = 0;
  onBack: () => void = () => {};
  onSelect: (value: string) => void = () => {};

  private estimatedOptionRowHeight(index: number): number {
    if (index < this.optionDescriptions.length && this.optionDescriptions[index].length > 0) {
      return 64;
    }
    return 52;
  }

  private optionListContentHeight(): number {
    if (this.options.length === 0) {
      return 64;
    }
    let height = 0;
    for (let index = 0; index < this.options.length; index++) {
      height += this.estimatedOptionRowHeight(index);
    }
    return height;
  }

  private panelChromeHeight(): number {
    let height = 66;
    if (this.summary.length > 0) {
      height += this.summary.length > 40 ? 56 : 37;
    }
    if (this.notice.length > 0) {
      height += 40;
    }
    if (this.allowCustomInput) {
      height += 52;
    }
    return height;
  }

  private availablePanelHeight(): number {
    const statusBarHeight = this.getUIContext().px2vp(this.statusBarHeightPx);
    const verticalMargin = Math.max(16, statusBarHeight + 8);
    return Math.max(96, this.viewportHeight - verticalMargin * 2);
  }

  private panelHeight(): number {
    return Math.min(this.availablePanelHeight(), this.panelChromeHeight() + this.optionListContentHeight());
  }

  private optionListHeight(): number {
    return Math.max(64, this.panelHeight() - this.panelChromeHeight());
  }

  private optionListNeedsScroll(): boolean {
    return this.optionListContentHeight() > this.optionListHeight() + 0.5;
  }

  @Builder
  private optionRow(option: string, index: number) {
    Row() {
      Column() {
        Text(uiValue(option))
          .fontSize(15)
          .fontWeight(option === this.value ? FontWeight.Medium : FontWeight.Regular)
          .fontColor(option === this.value ? themeAccentTextColor() : themePrimaryText())
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (index < this.optionDescriptions.length && this.optionDescriptions[index].length > 0) {
          Text(uiText(this.optionDescriptions[index]))
            .fontSize(12)
            .fontColor(themeSecondaryText())
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 3 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (option === this.value) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(18)
          .fontColor([themeAccentTextColor()])
          .margin({ left: 12 })
      }
    }
    .width('100%')
    .height(this.estimatedOptionRowHeight(index))
    .padding({ left: 14, right: 14 })
    .backgroundColor(option === this.value ? uiListItemSelectedBackground(themeSelectedBackground()) :
      Color.Transparent)
    .border({ width: { bottom: index === this.options.length - 1 ? 0 : 0.5 },
      color: themeDividerColor() })
    .onClick(() => {
      this.onSelect(option);
    })
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      PopupScrim({
        showCutout: this.popupWidth > 0 && this.popupHeight > 0,
        cutoutWidth: this.popupWidth,
        cutoutHeight: this.popupHeight,
        cutoutRadius: uiDialogSurfaceRadius(),
        onDismiss: this.onBack
      })

      Column() {
        Row() {
          Text(uiText(this.title))
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor(themePrimaryText())
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(18)
              .fontColor([uiMaterialForegroundColor(themePrimaryText())])
          }
          .width(40)
          .height(40)
          .backgroundColor(uiMaterialBackground(themeSurfaceVariant()))
          .border({ width: 1, color: uiButtonHighlightBorderColor() })
          .backgroundEffect(uiTransparentButtonBackgroundEffect())
          .systemMaterial(uiButtonMaterial())
          .onClick(this.onBack)
        }
        .width('100%')

        if (this.summary.length > 0) {
          Text(uiText(this.summary))
            .fontSize(13)
            .fontColor(themeSecondaryText())
            .lineHeight(19)
            .width('100%')
            .margin({ top: 6, bottom: 12 })
        }

        if (this.notice.length > 0) {
          Text(uiText(this.notice))
            .fontSize(12)
            .fontColor(themeSecondaryText())
            .lineHeight(17)
            .width('100%')
            .margin({ bottom: 10 })
        }

        Column() {
          if (this.optionListNeedsScroll()) {
            List({ space: 0 }) {
              ForEach(this.options, (option: string, index: number) => {
                ListItem() {
                  this.optionRow(option, index)
                }
                .reuseId('settings-option-row')
              }, (option: string) => option)
            }
            .width('100%')
            .height('100%')
            .cachedCount(4)
            .scrollBar(BarState.Auto)
          } else {
            ForEach(this.options, (option: string, index: number) => {
              this.optionRow(option, index)
            }, (option: string) => option)
          }
        }
        .width('100%')
        .height(this.optionListHeight())
        .backgroundColor(Color.Transparent)
        .borderRadius(uiRadius(16))
        .clip(true)

        if (this.allowCustomInput) {
          Row({ space: 8 }) {
            TextInput({ text: this.customValue, placeholder: uiText('Enter a model name') })
              .height(uiSearchFieldHeight())
              .layoutWeight(1)
              .fontSize(14)
              .fontColor(themePrimaryText())
              .backgroundColor(themeFieldBackground())
              .borderRadius(uiRadius(uiSearchFieldHeight() / 2))
              .onChange((value: string) => {
                this.customValue = value;
              })
              .onSubmit(() => {
                const value = this.customValue.trim();
                if (value.length > 0) {
                  this.onSelect(value);
                }
              })
            Button(uiText('Use custom value'))
              .height(40)
              .fontSize(13)
              .fontColor(uiMaterialForegroundColor(themeOnPrimaryText()))
              .backgroundColor(uiMaterialBackground(themePrimaryColor()))
              .border({ width: 1, color: uiButtonHighlightBorderColor() })
              .backgroundEffect(uiTransparentButtonBackgroundEffect())
              .systemMaterial(uiButtonMaterial())
              .onClick(() => {
                const value = this.customValue.trim();
                if (value.length > 0) {
                  this.onSelect(value);
                }
              })
          }
          .width('100%')
          .margin({ top: 12 })
        }
      }
      .width('86%')
      .height(this.panelHeight())
      .constraintSize({ maxWidth: 420 })
      .padding({ left: 18, right: 18, top: 18, bottom: 8 })
      .backgroundColor(uiMaterialBackground(uiSelectPopupBackground(themeSurface())))
      .shadow(uiDialogSurfaceShadow())
      .clip(true)
      .borderRadius(uiDialogSurfaceRadius())
      .backgroundBlurStyle(uiDialogBlurStyle(), uiDialogBlurOptions())
      .systemMaterial(uiSelectDialogMaterial())
      // 面板主体必须显式抬层：不设 zIndex 时它会被同 Stack 的遮罩盖住，
      // 表现为「点了设置项，选项面板完全不出现」（无障碍树里有节点、opacity/visible 都正常）。
      // 取值必须低于设置页其他浮层：结果弹窗 26、二次确认 25，否则面板会盖住它们。
      .zIndex(20)
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        this.popupWidth = Number.parseFloat(newArea.width.toString());
        this.popupHeight = Number.parseFloat(newArea.height.toString());
      })
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.BLOCK_HIERARCHY)
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      const height = newArea.height as number;
      if (height > 0 && !Number.isNaN(height) && Math.abs(this.viewportHeight - height) >= 1) {
        this.viewportHeight = height;
      }
    })
  }
}

@Component
export struct SettingsActionRow {
  title: string = '';
  summary: string = '';
  value: string = '';
  isEnabled: boolean = true;
  navigation: boolean = false;
  firstInGroup: boolean = false;
  lastInGroup: boolean = false;
  onTap: () => void = () => {};

  build() {
    Row() {
      SettingsTextBlock({
        title: this.title,
        summary: this.summary,
        isEnabled: this.isEnabled
      })
      .layoutWeight(1)
      if (this.navigation) {
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(16)
          .fontColor([themeTertiaryText()])
          .margin({ left: 12 })
      } else {
        Text(this.value)
          .fontSize(13)
          .fontColor(this.isEnabled ? themeSecondaryText() : themeTertiaryText())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ left: 12 })
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor(uiListItemBackground(themeSurface()))
    .border({ width: { bottom: this.lastInGroup ? 0 : 0.5 }, color: themeDividerColor() })
    .borderRadius({
      topLeft: this.firstInGroup ? uiRadius(16) : 0,
      topRight: this.firstInGroup ? uiRadius(16) : 0,
      bottomLeft: this.lastInGroup ? uiRadius(16) : 0,
      bottomRight: this.lastInGroup ? uiRadius(16) : 0
    })
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
  }
}

@Component
export struct SettingsStaticRow {
  @Prop @Watch('onRowChanged') row: SettingsRowItem = { title: '', summary: '', value: '', type: '' };
  // ForEach can retain the old row object for a stable key. Observe the parent's entries directly.
  @Prop @Watch('onSwitchValueChanged') switchValue: string = 'Off';
  @Prop renderRevision: number = 0;
  @State inputValue: string = '';
  @State switchOn: boolean = false;
  firstInGroup: boolean = false;
  lastInGroup: boolean = false;
  onTap: () => void = () => {};
  onTextChange: (key: string, value: string) => void = () => {};
  onTextDraftChange: (key: string, value: string) => void = () => {};
  onSwitchChange: (key: string, isOn: boolean) => void = () => {};
  onOptionSelect: (key: string, value: string) => void = () => {};
  private committedInputValue: string = '';

  aboutToAppear(): void {
    this.onRowChanged();
    this.onSwitchValueChanged();
  }

  private onRowChanged(): void {
    if (this.row.value !== this.committedInputValue) {
      this.inputValue = this.row.value;
      this.committedInputValue = this.row.value;
    }
  }

  private onSwitchValueChanged(): void {
    this.switchOn = this.switchValue === 'On';
  }

  private changeSwitch(isOn: boolean): void {
    this.switchOn = isOn;
    if (this.row.key !== undefined && isOn !== (this.switchValue === 'On')) {
      this.onSwitchChange(this.row.key, isOn);
    }
  }

  private commitInputValue(): void {
    if (this.row.key === undefined) {
      return;
    }
    const value = isSecretSettingKey(this.row.key) ? this.inputValue : this.inputValue.trim();
    if (value === this.committedInputValue) {
      return;
    }
    this.committedInputValue = value;
    this.onTextChange(this.row.key, value);
  }

  build() {
    Column() {
      Row() {
        SettingsTextBlock({
          title: uiText(this.row.title),
          summary: uiText(this.row.summary)
        })
        .layoutWeight(1)
        if (this.row.type === 'input') {
          TextInput({ text: this.inputValue, placeholder: uiText(this.row.summary) })
            .width(150)
            .height(uiSearchFieldHeight())
            .type(isSecretSettingKey(this.row.key) ? InputType.Password : InputType.Normal)
            .fontSize(13)
            .fontColor(themePrimaryText())
            .placeholderColor(themeSecondaryText())
            .backgroundColor(themeFieldBackground())
            .margin({ left: 12 })
            .borderRadius(uiRadius(uiSearchFieldHeight() / 2))
            .onChange((value: string) => {
              this.inputValue = value;
              if (this.row.key !== undefined && isDirectTranslationApiKey(this.row.key)) {
                this.onTextDraftChange(this.row.key, value);
              }
            })
            .onSubmit(() => {
              this.commitInputValue();
            })
            .onBlur(() => {
              this.commitInputValue();
            })
        } else if (this.row.type === 'switch') {
          EhSwitch({
            isOn: this.switchOn,
            trackColor: themeAccentTextColor(),
            onToggle: (isOn: boolean) => {
              this.changeSwitch(isOn);
            }
          })
            .id('setting-switch-' + (this.row.key ?? this.row.title))
            .margin({ left: 12 })
        } else if (this.row.type === 'slider') {
          SettingsInlineSlider({
            row: this.row,
            onOptionSelect: this.onOptionSelect
          })
            .margin({ left: 12 })
        } else if ((this.row.type === 'list' && this.row.options !== undefined && this.row.options.length > 0) ||
          this.row.type === 'model' || this.row.type === 'dialog') {
          Row({ space: 6 }) {
            Text(uiValue(this.row.value))
              .fontSize(13)
              .fontColor(themeSecondaryText())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            SymbolGlyph($r('sys.symbol.chevron_right'))
              .fontSize(14)
              .fontColor([themeTertiaryText()])
          }
          .constraintSize({ maxWidth: 190 })
          .margin({ left: 12 })
          .hitTestBehavior(HitTestMode.None)
        } else if (this.row.type === 'navigation') {
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(16)
            .fontColor([themeTertiaryText()])
            .margin({ left: 12 })
        } else if (this.row.type === 'section') {
          Row()
            .width(0)
        } else if (this.row.type === 'info') {
          Text(uiValue(this.row.value))
            .fontSize(12)
            .fontColor(uiMaterialForegroundColor(themeSecondaryText()))
            .maxLines(2)
            .textAlign(TextAlign.End)
            .margin({ left: 12 })
        } else {
          Row({ space: 6 }) {
            Text(settingsRowActionText(this.row))
              .fontSize(13)
              .fontColor(themeAccentTextColor())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            SymbolGlyph($r('sys.symbol.chevron_right'))
              .fontSize(14)
              .fontColor([themeTertiaryText()])
          }
            .margin({ left: 12 })
            .hitTestBehavior(HitTestMode.None)
        }
      }
      .width('100%')
    }
    .width('100%')
    .padding(this.row.type === 'section' ? { left: 4, right: 4, top: 12, bottom: 2 } :
      { left: 14, right: 14, top: 14, bottom: 14 })
    .backgroundColor(this.row.type === 'section' ? themePageBackground() : uiListItemBackground(themeSurface()))
    .border({ width: { bottom: this.row.type === 'section' || this.lastInGroup ? 0 : 0.5 },
      color: themeDividerColor() })
    .borderRadius({
      topLeft: this.row.type !== 'section' && this.firstInGroup ? uiRadius(16) : 0,
      topRight: this.row.type !== 'section' && this.firstInGroup ? uiRadius(16) : 0,
      bottomLeft: this.row.type !== 'section' && this.lastInGroup ? uiRadius(16) : 0,
      bottomRight: this.row.type !== 'section' && this.lastInGroup ? uiRadius(16) : 0
    })
    .onClick(() => {
      if (this.row.type !== 'input' && this.row.type !== 'switch' && this.row.type !== 'info' &&
        this.row.type !== 'slider' && this.row.type !== 'section') {
        this.onTap();
      }
    })
  }
}

@Component
struct SettingsInlineSlider {
  row: SettingsRowItem = { title: '', summary: '', value: '', type: '' };
  onOptionSelect: (key: string, value: string) => void = () => {};
  @State liveValue: number = 0;

  aboutToAppear(): void {
    this.liveValue = settingsSliderNumberValue(this.row);
  }

  build() {
    Row() {
      Slider({
        value: this.liveValue,
        min: settingsSliderMin(this.row),
        max: settingsSliderMax(this.row),
        step: 1
      })
        .width(150)
        .onChange((value: number, _mode: SliderChangeMode) => {
          this.liveValue = Math.round(value);
          if (this.row.key !== undefined) {
            this.onOptionSelect(this.row.key, settingsSliderTextValue(this.row, this.liveValue));
          }
        })
      Text(settingsSliderDisplayText(this.row, this.liveValue))
        .fontSize(12)
        .fontColor(themeAccentTextColor())
        .width(42)
        .textAlign(TextAlign.End)
    }
    .alignItems(VerticalAlign.Center)
  }
}

