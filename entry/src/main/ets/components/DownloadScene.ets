import { common } from '@kit.AbilityKit';
import { normalizeSceneScrollOffset } from '../shared/ScrollUtils';
import { curves } from '@kit.ArkUI';
import { fileUri, picker } from '@kit.CoreFileKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import {
  GalleryCategory,
  GalleryDetail,
  GalleryInfo,
  GalleryRoute,
  GallerySite,
} from '../model/GalleryModels';
import {
  DOWNLOAD_LOCATION_APP_FILES,
  DOWNLOAD_LOCATION_DOWNLOADS,
  ehDownloadFileStore,
} from '../services/EhDownloadFileStore';
import { ehDownloadManager } from '../services/EhDownloadManager';
import { EhHttpClient } from '../services/EhHttpClient';
import { healMissingThumbnailUrls } from '../services/ThumbnailHealService';
import { healLocalDirectoryBindings, lastHealElapsedText } from '../services/LocalBindingHealService';
import { remoteStorageDownloadDeletionService } from '../services/RemoteStorageDownloadDeletionService';
import { REMOTE_STORAGE_PURPOSE_DOWNLOADS, remoteStorageProfileStore } from '../services/RemoteStorageProfiles';
import { FloatingActionSideController, storedFloatingActionSide } from '../services/FloatingActionSideSupport';
import { BrowsePosition, ehBrowsePositionStore } from '../services/EhBrowsePositionStore';
import { ehSearchHistoryStore } from '../services/EhSearchHistoryStore';
import { CLOUD_STATE_GONE, DownloadInfo, DownloadLabel, DownloadProgress, DownloadState, ehDownloadStore, normalizeGalleryIdentity, toHalfWidthAscii } from '../services/EhDownloadStore';
import { LocalImportProgress, LocalImportReport, ensureLocalThumbnail,
  galleryIdFromName, importLocalGalleryFolder, listImageNames, logScan, matchGalleryOnServer,
  reconcileDownloadRecords, writeGalleryMetaFile } from '../services/LocalFolderImportService';
import { DOWNLOAD_MATCH_PROGRESS_KEY, DOWNLOAD_MATCH_REPORT_KEY, DOWNLOAD_MATCH_STATE_KEY, DOWNLOAD_MATCH_ITEMS_KEY, MATCH_DIALOG_MINIMIZED_KEY, DownloadMatchProgress,
  DownloadMatchReport, MatchItemView, downloadMatchService } from '../services/DownloadMatchService';
import {
  FLOATING_ACTION_HOLDING_HAND_REVISION_KEY,
  FLOATING_ACTION_SIDE_REVISION_KEY,
  TRANSLATION_BUTTONS_VISIBLE_KEY,
  appSettingsStore,
} from '../services/AppSettingsStore';
import {
  TRANSLATION_ENABLED_KEY,
  TRANSLATION_LIST_TITLES_KEY,
  translationPriorityForIndex,
} from '../services/EhTranslationService';
import {
  DownloadZipImportResult
} from '../services/DownloadZipImportService';
import {
  confirmCellularNetworkWarningForSession,
  isNetworkOnline,
  shouldConfirmCellularNetworkOperation,
} from '../services/CellularNetworkGuard';
import { DEFAULT_ADVANCE_SEARCH, EhUrl, ListMode } from '../services/EhUrl';
import { galleryMatchesLocalSearch, LocalGallerySearchOptions } from '../services/LocalGallerySearch';
import { createGalleryDetailLinkFromUrl, DetailSearchRequest } from '../services/GalleryDetailSupport';
import { CoverSearchSource } from '../model/GalleryModels';
import {
  createEmptyGalleryDetailLink,
  createGalleryDetailLink,
  createGalleryDetailLinkFromGallery,
  GalleryDetailLink,
  initialDetailForLink,
  startDownloadReaderSession,
  startDownloadReaderSessionAt,
} from '../services/GalleryDetailSupport';
import {
  applyAppChromeImmersiveMode,
  isEmbeddedReaderActive,
  leaveEmbeddedReaderFullscreen,
  mainContentWidthFallbackVp,
  rememberMainContentWidthVp,
  setMainWindowKeepScreenOn,
} from '../services/WindowChromeController';
import {
  peekPendingContinuationSnapshot,
  takePendingContinuationSnapshot,
} from '../services/DistributedContinuationService';
import { readerSessionStore } from '../services/ReaderSessionStore';
import { DOWNLOAD_SORT_OPTIONS, DOWNLOAD_SORT_SETTING_KEY, normalizeDownloadSortMode } from '../services/DownloadSortSupport';
import { applyDownloadProgressUpdates, collectFailedDownloads, DownloadListProjection, hasAnyFailedDownload } from '../services/DownloadListProjection';
import { SettingsOptionPanel } from './SettingsPanels';
import { DEDUPE_GROUPS_GIDS_KEY, DEDUPE_PANEL_VISIBLE_KEY, isLocalDataAbsent,  PENDING_DETAIL_RESTORE_REVISION_KEY,
  PENDING_DETAIL_RESTORE_ROUTE_KEY,
  PENDING_DETAIL_RESTORE_SITE_KEY,
  PENDING_DETAIL_RESTORE_URL_KEY,
  REMEMBERED_DETAIL_ROUTE_KEY,
  REMEMBERED_DETAIL_SITE_KEY,
  REMEMBERED_DETAIL_URL_KEY,
 BOTTOM_AVOID_HEIGHT_KEY, LANGUAGE_REVISION_KEY, LOCAL_PRESENCE_REVISION_KEY, STATUS_BAR_HEIGHT_KEY, runDetailBackHandler, setActiveBackHandler,  showTranslationToggleFeedback,  showRaisedToast , presenceStatsText, resetPresenceStats, invalidateLocalPresence, invalidateAllLocalPresence } from '../shared/AppRuntime';
import { LIST_SCROLL_COMMAND_KEY, LIST_SCROLL_COMMAND_REVISION_KEY, pendingDebugAction, sortedStringKey, toggleStringValue } from '../shared/AppRuntime';
import { APP_DOCK_BAR_HEIGHT, APP_DOCK_FAB_RESERVE, appDockBottomInset } from './FloatingDock';
import { appLog } from '../services/AppLogService';
import { reportAppChromeHidden, resetAppChromeHidden } from '../services/AppChromeSignal';
import { GalleryCardScrollAnchor } from '../shared/GalleryCardScrollAnchor';
import {
  galleryListColumnCount,
  galleryListColumnsTemplate,
  galleryListHorizontalPadding,
  galleryListTopInset,
  galleryListViewportHeight,
} from '../shared/AdaptiveGalleryListLayout';
import {
  clearActiveBackHandler,
  cloneGalleryDetail,
  cloneGalleryInfo,
  createEmptyDetail,
  createEmptyDownloadInfo,
  currentGallerySite,
  defaultDownloadLabelChoice,
  DownloadDisplayState,
  downloadDisplayState,
  downloadProgressText,
  downloadSizeText,
  DOWNLOAD_STATUS_FILTER_OPTIONS,
  filterDownloadItems,
  galleryDetailCardPreferredWidth,
  galleryListMode,
  galleryThumbnailPreferredColumnWidth,
  getAbilityContext,
  readerLocalImageSource,
  saveDefaultDownloadLabelChoice,
  uiText,
  uiStatusText,
} from '../shared/AppRuntime';
import { yieldToUi } from './SettingsSupport';
import {
  themeAccentTextColor,
  themeDangerBackground,
  themeDangerText,
  themeDividerColor,
  themeFieldBackground,
  themeOnPrimaryText,
  themePageBackground,
  themePrimaryColor,
  themePrimaryText,
  themeSecondaryText,
  themeShadowColor,
  themeSurface,
  themeSurfaceVariant,
  themeTertiaryText,
} from '../shared/AppPalette';
import {
  uiAdaptiveToolbarHeight,
  uiButtonMaterial,
  uiTransparentButtonBackgroundEffect,
  uiListGap,
  uiMaterialBackground,
  uiMaterialForegroundColor,
  uiRadius,
  uiSearchFieldHeight,
  uiDialogSurfaceBackground,
  uiDialogBlurStyle,
  uiDialogBlurOptions,
  uiDialogMaterial,
  uiDialogSurfaceShadow,
  uiButtonHighlightBorderColor,
  uiPopupEffectBackground,
  uiGlassFloatingButtonEffect,
  uiDockHighlightBorder,
  uiSelectPopupBackground,
} from '../shared/AppSurfaceStyle';
import { GalleryHomeNavBarHost, GalleryToolbarOffset, GalleryToolbarOffsetBinding } from './GalleryNavHosts';
import { PopupScrim } from './PopupScrim';
import { GalleryListRow, GalleryThumbCard, markGalleryListScrolling } from './GalleryCards';
import { GalleryListScene } from './GalleryScenes';
import { GalleryDetailHostScene } from './GalleryDetailHostScene';
import { LocalGalleryDetailScene } from './LocalGalleryDetailScene';
import { ReaderSessionScene } from './ReaderHostScene';
import { BlockingBusyOverlay } from './BlockingBusyOverlay';
import {
  DOWNLOAD_LABEL_FILTER_ALL,
  DOWNLOAD_LABEL_OPTION_ASK,
  DownloadLabelDrawer,
  DownloadLabelEditDialog,
  DownloadLabelManagerScene,
  DownloadLabelSelectionDialog,
  DownloadDeleteConfirmDialog,
} from './DownloadLabelComponents';
import { ConfirmActionOverlay } from './ConfirmActionOverlay';
import {
  RightSidePanelLayer,
  SIDE_PANEL_WIDTH,
  sidePanelLeft,
  shouldOpenSidePanel,
} from './SidePanelComponents';
import {
  applyTagSuggestionToKeyword,
  buildSearchSuggestions,
  FloatingActionDock,
  normalizeSubmittedSearchKeyword,
  recordSearchHistory,
  SearchActionColumn,
  SearchAdvancedPanel,
  SearchSuggestionItem,
  SearchSuggestionList,
  SearchSummaryStrip,
} from './GallerySearchScenes';
import { floatingActionAvailableHeight } from './FloatingActionLayoutSupport';
import {
  areaDimensionToVp,
  markCurrentRouteRightPane,
  normalizeSplitPaneFocus,
  saveSplitPaneRatio,
  SPLIT_PANE_BREAKPOINT,
  SPLIT_PANE_FOCUS_LEFT,
  SPLIT_PANE_FOCUS_RIGHT,
  SPLIT_PANE_RATIO_REVISION_KEY,
  shouldFadeRestoredRightPane,
  splitPaneCurrentRatio,
  SplitPaneDivider,
  splitPaneListWidth,
  splitPaneModeEnabled,
  splitPaneRatioForWidth,
  splitPaneSideWidth,
  splitPaneWidthFromDrag,
  shouldUpdateSplitPaneFocus,
} from './SplitPaneSupport';

import {
  DownloadStatusFilterOverlay,
  DownloadToolColumn,
  DownloadCardStatus,
  DownloadCardState,
} from './DownloadComponents';
import { DOWNLOAD_PAGE_PROGRESS_SCALE } from '../shared/DownloadLimits';
import { probePageImageHosts } from '../services/NetworkProbeService';

async function pickDownloadDirectoryRoot(context: common.UIAbilityContext): Promise<string> {
  try {
    const saveOptions = new picker.DocumentSaveOptions();
    saveOptions.pickerMode = picker.DocumentPickerMode.DOWNLOAD;
    const documentPicker = new picker.DocumentViewPicker(context);
    const result = await documentPicker.save(saveOptions);
    if (result.length === 0 || result[0].length === 0) {
      return '';
    }
    return new fileUri.FileUri(result[0]).path;
  } catch (error) {
    return '';
  }
}

function normalizeDownloadSceneLocation(value: string): string {
  return value === DOWNLOAD_LOCATION_DOWNLOADS ? DOWNLOAD_LOCATION_DOWNLOADS : DOWNLOAD_LOCATION_APP_FILES;
}

const DOWNLOAD_JUMP_PAGE_SIZE: number = 25;
// dock 连点刷新合并窗，避免连点变成连发重新扫描。
const DOCK_RESELECT_GUARD_MS: number = 1500;
// 启动时补页数只在后台做一批，避免几百个本地目录一次性扫盘把首屏拖住。
// 本地元数据回填每批处理的目录数：全量跑，但分片让出主线程。
const LOCAL_META_BACKFILL_BATCH: number = 8;
// 回填只做一次：进下载页全量扫描 200 多个目录会让切页明显卡顿。
const LOCAL_BACKFILL_DONE_KEY: string = 'localGalleryBackfillDone';
const LOCAL_GALLERY_LOG_TAG: string = 'LocalGallery';

interface DownloadNavigationCache {
  activeSplitPane: string;
  showDetail: boolean;
  restoreDetailWithFade: boolean;
  detailLink: GalleryDetailLink;
  detail: GalleryDetail;
  detailRequestUrl: string;
  localDetailGid?: number;
  showTagSearch: boolean;
  tagSearchTitle: string;
  tagSearchKeyword: string;
  tagSearchMode: ListMode;
  tagSearchCategory?: number;
  tagSearchImagePath: string;
  tagSearchCoverSource?: CoverSearchSource;
  tagSearchImageUseSimilarity: boolean;
  tagSearchImageOnlyCovers: boolean;
  tagSearchImageShowExpunged: boolean;
}

let downloadNavigationCache: DownloadNavigationCache | null = null;

// 把下载失败的原始报错归类成用户能看懂的中文原因（返回翻译键）。
function downloadFailureReasonKey(message: string): string {
  const m = message.toLowerCase();
  if (m.indexOf('not found') >= 0 || m.indexOf('may have been removed') >= 0 || m.indexOf('404') >= 0) {
    return 'Server removed gallery';
  }
  if (m.indexOf('509') >= 0 || m.indexOf('image limit') >= 0 || m.indexOf('bandwidth') >= 0) {
    return 'Download quota reached';
  }
  if (m.indexOf('429') >= 0 || m.indexOf('too many requests') >= 0) {
    return 'Too many requests';
  }
  if (m.indexOf('403') >= 0 || m.indexOf('access denied') >= 0 || m.indexOf('captcha') >= 0 ||
    m.indexOf('cloudflare') >= 0 || m.indexOf('verification') >= 0) {
    return 'Access denied for download';
  }
  if (m.indexOf('network') >= 0 || m.indexOf('timeout') >= 0 || m.indexOf('timed out') >= 0 ||
    m.indexOf('connect') >= 0 || m.indexOf('offline') >= 0 || m.indexOf('socket') >= 0 ||
    m.indexOf('dns') >= 0 || m.indexOf('request failed') >= 0 || m.indexOf('http') >= 0) {
    return 'Network error for download';
  }
  return 'Download failed';
}

function cloneDownloadDetailLink(link: GalleryDetailLink): GalleryDetailLink {
  return {
    gid: link.gid,
    token: link.token,
    url: link.url,
    referer: link.referer,
    site: link.site,
    seed: cloneGalleryInfo(link.seed)
  };
}

// F-142：下载列表数据源——ForEach 是非虚拟化容器，432 张卡全量创建，
// 全选/取消全选重渲染所有行导致卡顿、滑动掉帧。LazyForEach 按需创建，
// 只渲染可视区 + cachedCount 窗口。数据整体替换时走 onDataReloaded。
// 只有「任务状态节点」才值得整表重算；每页的 "Downloaded x/y" 不进这里。
function isDownloadRowStateStatus(status: string): boolean {
  return status.indexOf('Downloading: ') === 0 || status.indexOf('Queued: ') === 0 ||
    status.indexOf('Resumed ') === 0 || status.indexOf('Download finished') === 0 ||
    status.indexOf('Download incomplete') === 0 || status.indexOf('Download stalled') === 0 ||
    status.indexOf('Download failed') === 0 || status.indexOf('Stopped: ') === 0;
}

// 行 key。除元数据外必须包含状态与缺页数：LazyForEach 在 key 不变时复用旧节点，
// 补下（finish → wait → downloading → finish）走完后行内容不更新，
// 实测只有重启应用才会刷新。状态/缺页数变化是低频事件，重建对应行代价可接受。
function downloadRowKey(item: DownloadInfo): string {
  return item.gid.toString() + ':' + item.time.toString() + ':' + item.label +
    '#' + (item.posted ?? '') + '#' + (item.simpleLanguage ?? '') + '#' + (item.rating ?? 0).toString() +
    '#' + item.state + '#' + (item.missingPages ?? 0).toString();
}

class DownloadListSource implements IDataSource {
  private listeners: DataChangeListener[] = [];
  private data: DownloadInfo[] = [];

  totalCount(): number {
    return this.data.length;
  }

  getData(index: number): DownloadInfo {
    return this.data[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    this.listeners.push(listener);
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index = this.listeners.indexOf(listener);
    if (index >= 0) {
      this.listeners.splice(index, 1);
    }
  }

  setData(next: DownloadInfo[]): void {
    // 指纹对齐 ForEach 时代的 keyGenerator：gid/time/label/posted/语言/评分
    // 任一变化都算行变化（详情回写后该行要重建，否则列表显示旧元数据）。
    // state / 缺页数必须计入：补下（finish → wait → downloading → finish）期间
    // 单纯靠进度通道刷新不了行内页数与「缺 N 页」提示，用户会看到补下前的旧状态。
    let changed = this.data.length !== next.length;
    if (!changed) {
      for (let i = 0; i < next.length; i++) {
        const a = this.data[i];
        const b = next[i];
        if (a.gid !== b.gid || a.time !== b.time || a.label !== b.label ||
          (a.posted ?? '') !== (b.posted ?? '') ||
          (a.simpleLanguage ?? '') !== (b.simpleLanguage ?? '') ||
          (a.rating ?? 0) !== (b.rating ?? 0) ||
          a.state !== b.state ||
          (a.missingPages ?? 0) !== (b.missingPages ?? 0) ||
          a.total !== b.total) {
          changed = true;
          break;
        }
      }
    }
    this.data = next;
    if (changed) {
      this.refreshAll();
    }
  }

  refreshAll(): void {
    for (let i = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataReloaded();
    }
  }
}


let cardRenderCount: number = 0;
let firstCardAppearAt: number = 0;
let pageMountAt: number = 0;

@Component
export struct DownloadScene {
  private unsubscribeStore: () => void = () => {};
  private unsubscribeDownloadManager: () => void = () => {};
  @Prop @Watch('onResetVersionChanged') resetVersion: number = 0;
  onMenu: () => void = () => {};

  @State items: DownloadInfo[] = [];
  @State labels: DownloadLabel[] = [];
  @State visibleItems: DownloadInfo[] = [];
  // F-142：LazyForEach 数据源（非虚拟化 ForEach 是全选卡顿/滑动掉帧的根因）。
  private downloadListSource: DownloadListSource = new DownloadListSource();
  @State selectedDownloadLabel: string = DOWNLOAD_LABEL_FILTER_ALL;
  @State downloadLabelDrawerVisible: boolean = false;
  @State downloadLabelDrawerOffsetX: number = SIDE_PANEL_WIDTH;
  @State downloadLabelDrawerOverlayOpacity: number = 0;
  @State downloadLabelManagerVisible: boolean = false;
  @State defaultDownloadLabelDialogVisible: boolean = false;
  @State moveDownloadLabelDialogVisible: boolean = false;
  @State downloadLabelEditDialogVisible: boolean = false;
  @State downloadLabelEditValue: string = '';
  @State query: string = '';
  @State searchMode: ListMode = ListMode.Normal;
  @State searchCategory: number = GalleryCategory.None;
  @State advancedSearchEnabled: boolean = false;
  @State advanceSearch: number = DEFAULT_ADVANCE_SEARCH;
  @State minRating: number = -1;
  @State searchSubmitted: boolean = true;
  @State searchBarVisible: boolean = false;
  @State advancedPanelVisible: boolean = false;
  @State advancedPopupHeight: number = 0;
  @State searchSuggestionItems: SearchSuggestionItem[] = [];
  @State searchSuggestionRevision: number = 0;
  @State selectedTagNamespaces: string[] = [];
  @State statusFilters: string[] = DOWNLOAD_STATUS_FILTER_OPTIONS.slice();
  @State statusFilterDraft: string[] = DOWNLOAD_STATUS_FILTER_OPTIONS.slice();
  @State statusFilterPanelVisible: boolean = false;
  @State sortMode: string = 'Default';
  @State sortPanelVisible: boolean = false;
  @State categoryFilter: string = 'All';
  @State statusText: string = 'Downloads: idle';
  @State showDetail: boolean = false;
  // 稳定的返回处理器闭包：所有注册点共用同一引用，卸载时才能做守卫式清槽。
  private boundSystemBack: () => boolean = () => this.handleSystemBack();
  @State detailLink: GalleryDetailLink = createEmptyGalleryDetailLink();
  @State detail: GalleryDetail = createEmptyDetail();
  @State detailRequestUrl: string = '';
  // 纯本地图册没有服务器详情可拉，右栏改挂本地详情面板，用 gid 定位（合成号段）。
  @State localDetailGid: number = -1;
  @State showReader: boolean = false;
  private readerClosing: boolean = false;
  @State restoreDetailWithFade: boolean = false;
  @State showTagSearch: boolean = false;
  @State tagSearchTitle: string = 'Search';
  @State tagSearchKeyword: string = '';
  @State tagSearchMode: ListMode = ListMode.Tag;
  @State tagSearchCategory: number = GalleryCategory.None;
  @State tagSearchImagePath: string = '';
  @State tagSearchCoverSource: CoverSearchSource | undefined = undefined;
  @State tagSearchImageUseSimilarity: boolean = false;
  @State tagSearchImageOnlyCovers: boolean = false;
  @State tagSearchImageShowExpunged: boolean = false;
  @State downloadContentWidth: number = 0;
  @State sceneContentWidth: number = 0;
  @State splitListRatio: number = splitPaneCurrentRatio();
  @State splitDragging: boolean = false;
  @State activeSplitPane: string = SPLIT_PANE_FOCUS_LEFT;
  @State selectedDownloadGids: string = '';
  // F-139：选中集合的 O(1) 缓存，selectedDownloadGids 每次赋值后同步重建。
  private selectedGidSet: Set<number> = new Set<number>();
  private toolbarOffsetY: number = 0;
  @State private toolbarOffsetBinding: GalleryToolbarOffsetBinding = new GalleryToolbarOffsetBinding();

  private toolbarState(): GalleryToolbarOffset {
    return this.toolbarOffsetBinding.state();
  }

  private syncToolbarOffsetState(): void {
    this.toolbarOffsetBinding.set(this.toolbarOffsetY);
  }

  // 底栏常驻，FAB 始终抬到胶囊之上。
  private dockFabReserve(): number {
    return APP_DOCK_FAB_RESERVE;
  }
  @State downloadActionsExpanded: boolean = false;
  @State floatingActionSide: string = storedFloatingActionSide();
  @State statusHintText: string = '';
  @State statusHintVisible: boolean = false;
  // 一轮下载的汇总：队列从「有活动」回到「空闲」时只弹一次结果，而不是每失败一个弹一次。
  private runStartFailed: number = 0;
  private runStartFinished: number = 0;
  private lastQueueActive: boolean = false;
  private suppressSettleReport: boolean = false;
  private runFailureReasons: Map<string, number> = new Map();
  @State settleSummaryVisible: boolean = false;
  @State settleSummaryTitle: string = '';
  @State settleSummaryLines: string[] = [];
  @State blockingBusyVisible: boolean = false;
  @State blockingBusyMessage: string = 'Loading...';
  // 完成态（F-134）：同一弹窗把进度内容刷新成结果，点「知道了」关闭。
  @State blockingBusyIsDone: boolean = false;
  // 进度数字独立一行：拼进 message 会把弹窗首行塞爆，出现截断（F-113）。
  @State blockingBusyProgressText: string = '';
  // 后台云端匹配（F-115）：弹窗是全局服务的观察者，匹配中/完成态都不可 Back 取消。
  @StorageProp(DOWNLOAD_MATCH_PROGRESS_KEY) @Watch('onDownloadMatchProgress') downloadMatchProgress: DownloadMatchProgress = {
    state: '', current: 0, total: 0, round: 0, phase: ''
  };
  @StorageProp(DOWNLOAD_MATCH_REPORT_KEY) downloadMatchReport: DownloadMatchReport = {
    total: 0, matched: 0, cloudGone: 0, cloudOk: 0,
    unchanged: 0, pendingNetwork: 0, rounds: 0
  };
  // F-151：逐条清单（服务端发布快照），供匹配弹窗实时渲染。
  @StorageProp(DOWNLOAD_MATCH_ITEMS_KEY) downloadMatchItems: MatchItemView[] = [];
  @State matchDialogVisible: boolean = false;
  @State matchDialogDone: boolean = false;
  // 本轮手动「重新匹配」的对账摘要（F-134）：并入匹配完成弹窗的结果行，dismiss 后清空。
  @State reconcileSummaryText: string = '';

  onDownloadMatchProgress(): void {
    this.syncMatchDialogFromService();
    // 匹配期间强制亮屏：进度跑几分钟到十几分钟，息屏会中断观察（F-115）。
    setMainWindowKeepScreenOn(this.downloadMatchProgress.state === 'matching').catch(() => {});
  }

  // 按全局服务当前进度同步弹窗：切界面回来组件重挂载时立刻恢复，不等下一次广播。
  private syncMatchDialogFromService(): void {
    const revision = AppStorage.get<number>(DOWNLOAD_MATCH_STATE_KEY) ?? 0;
    // F-150h：确认状态持久化恢复——设置页与下载页条件渲染互斥，切页面组件
    // 卸载重挂后内存确认字段会重置为 -1，必须以落盘的 dismissed 标志为准，
    // 否则「知道了」之后切回来会重复弹报告（用户实测复现）。
    if (this.matchDoneConfirmedRevision === -1) {
      const savedConfirmed = appSettingsStore.getValue('match_report_last', '');
      if (savedConfirmed.length > 0) {
        try {
          const obj = JSON.parse(savedConfirmed) as MatchReportPersist;
          if (obj.dismissed) {
            this.matchDoneConfirmedRevision = obj.revision;
          }
        } catch (_confirmError) {
        }
      }
    }
    if (this.downloadMatchProgress.state === 'done' && this.matchDoneConfirmedRevision === revision) {
      // 已点过「知道了」：弹窗与圆点全部收起，该轮彻底结束。
      this.matchDialogVisible = false;
      this.matchDialogDone = false;
      AppStorage.setOrCreate<boolean>(MATCH_DIALOG_MINIMIZED_KEY, false);
      return;
    }
    // F-150g：应用被杀重开后的恢复入口——内存无任务状态时读落盘报告。
    if (this.downloadMatchProgress.state === '') {
      this.restoreMatchReportIfNeeded();
    }
    // F-137（用户定稿方案）：匹配进行中与完成态都**不再自动弹全屏弹窗**，
    // 一律走右上角悬浮圆点——进行中 spinner+百分比，完成态对勾常驻；
    // 用户点圆点才展开报告，点「知道了」后圆点消失。
    if (this.downloadMatchProgress.state === 'matching') {
      // F-150：新匹配会话开始时重置最小化标记——上一场会话的最小化不追溯到新会话。
      if (this.lastMatchSessionState !== 'matching') {
        AppStorage.setOrCreate<boolean>(MATCH_DIALOG_MINIMIZED_KEY, false);
      }
      this.lastMatchSessionState = 'matching';
      // F-150：用户最小化后进度更新不再弹回——只刷新右上角圆点与进度文本，
      // 点圆点（restoreMatchDialog）才重新展开。
      if (!this.matchDialogMinimized) {
        this.matchDialogVisible = true;
      }
      this.matchDialogDone = false;
      // 对账阶段弹窗（F-134）交棒给匹配弹窗，避免两个弹窗叠着。
      if (this.blockingBusyVisible) {
        this.hideBlockingBusy();
      }
      this.blockingBusyMessage = this.downloadMatchProgress.phase === 'cloud' ?
        '正在核对云端身份...' : '正在匹配本地图册...';
      // 进度行直接用中文拼（BlockingBusyOverlay 的 progressText 不走 uiStatusText）。
      this.blockingBusyProgressText = this.downloadMatchProgress.current.toString() + ' / ' +
        this.downloadMatchProgress.total.toString() + ' · 第 ' +
        this.downloadMatchProgress.round.toString() + ' 轮';
    } else if (this.downloadMatchProgress.state === 'done') {
      this.lastMatchSessionState = 'done';
      this.matchDialogDone = true;
      // F-137：结果直接中文拼——旧英文串靠 uiStatusText 前缀映射翻译，前面拼上
      // 中文对账摘要后映射失配，报告就漏英文（用户实测）。
      const stoppedSuffix = downloadMatchService.wasStopped() ? '（已手动停止）' : '';
      // F-172：报告按勾的类型分项计数（云端确认/绑定变更/云端已删/无结果/网络失败），
      // 用户拿弹窗里的勾就能逐类对上数字——「勾了一堆报告全 0」的信任问题根源是
      // 云端确认被混进「无变化」里不计。
      this.blockingBusyMessage = '匹配完成' + stoppedSuffix + ' · 对象 ' +
        this.downloadMatchReport.total.toString() +
        ' · 绑定变更 ' + this.downloadMatchReport.matched.toString() +
        ' · 云端确认 ' + this.downloadMatchReport.cloudOk.toString() +
        ' · 云端已删 ' + this.downloadMatchReport.cloudGone.toString() +
        ' · 无结果 ' + this.downloadMatchReport.unchanged.toString() +
        ' · 网络失败 ' + this.downloadMatchReport.pendingNetwork.toString() +
        ' · 轮次 ' + this.downloadMatchReport.rounds.toString();
      this.blockingBusyProgressText = '';
      // F-150g：完成时刻按用户最后状态分流——
      // 后台（已最小化）出结果：只亮 √，不弹前窗；点 √ 展开报告（按钮=知道了）。
      // 前台出结果：直接弹报告（按钮=知道了）。没点「知道了」前：
      // 不自己缩后台、切页面回来弹窗保持。报告落盘，应用被杀重开可恢复。
      if (this.matchDialogMinimized) {
        AppStorage.setOrCreate<boolean>(MATCH_DIALOG_MINIMIZED_KEY, true);
        this.matchDialogVisible = false;
      } else {
        AppStorage.setOrCreate<boolean>(MATCH_DIALOG_MINIMIZED_KEY, false);
        this.matchDialogVisible = true;
      }
      this.persistMatchReportState(false);
    } else {
      this.lastMatchSessionState = '';
      this.matchDialogVisible = false;
      this.matchDialogDone = false;
    }
  }

  // F-150g：完成报告落盘——dismissed 时标记，重开不再弹。
  private persistMatchReportState(dismissed: boolean): void {
    const report = AppStorage.get<DownloadMatchReport>(DOWNLOAD_MATCH_REPORT_KEY);
    if (report === undefined || report === null) {
      return;
    }
    const revision = AppStorage.get<number>(DOWNLOAD_MATCH_STATE_KEY) ?? 0;
    const payload: MatchReportPersist = {
      report: report,
      revision: revision,
      dismissed: dismissed,
      minimizedAtDone: AppStorage.get<boolean>(MATCH_DIALOG_MINIMIZED_KEY) ?? false,
      time: new Date().toISOString()
    };
    appSettingsStore.setValue('match_report_last', JSON.stringify(payload));
    // F-150g 修复：setValue 只写内存，必须显式 save 才落 preferences——
    // 否则应用被杀重开后报告丢失（实测装包重启后报告未恢复）。
    const sctx = getAbilityContext();
    if (sctx !== undefined) {
      appSettingsStore.save(sctx).catch(() => {
      });
    }
  }

  // F-150g：应用被杀重开后的恢复——内存无任务状态时读落盘的上一份报告，
  // 未 dismissed 且未确认过则恢复 done 态（sync 按 minimized 分流展示）。
  private restoreMatchReportIfNeeded(): void {
    const saved = appSettingsStore.getValue('match_report_last', '');
    if (saved.length === 0) {
      return;
    }
    try {
      const obj = JSON.parse(saved) as MatchReportPersist;
      if (obj.dismissed || obj.report === undefined || obj.report === null) {
        return;
      }
      if (obj.revision <= this.matchDoneConfirmedRevision) {
        return;
      }
      // F-172：旧版本持久化的报告没有 cloudOk 字段——不兜底的话
      // report.cloudOk.toString() 直接 TypeError 崩掉设置页。
      obj.report.cloudOk = obj.report.cloudOk ?? 0;
      obj.report.matched = obj.report.matched ?? 0;
      obj.report.cloudGone = obj.report.cloudGone ?? 0;
      obj.report.unchanged = obj.report.unchanged ?? 0;
      obj.report.pendingNetwork = obj.report.pendingNetwork ?? 0;
      obj.report.rounds = obj.report.rounds ?? 0;
      AppStorage.setOrCreate<DownloadMatchReport>(DOWNLOAD_MATCH_REPORT_KEY, obj.report);
      const progress: DownloadMatchProgress = { state: 'done', current: 0, total: 0, round: 1, phase: '' };
      AppStorage.setOrCreate<DownloadMatchProgress>(DOWNLOAD_MATCH_PROGRESS_KEY, progress);
      AppStorage.setOrCreate<number>(DOWNLOAD_MATCH_STATE_KEY, obj.revision);
      AppStorage.setOrCreate<boolean>(MATCH_DIALOG_MINIMIZED_KEY, obj.minimizedAtDone);
    } catch (_parseError) {
    }
  }

  // 弹窗最小化（F-118）：AppStorage 持久化——组件重挂载（切界面回来）时
  // 状态不丢，后台锁定不被「回下载页自动弹窗」破坏（F-124 用户反馈）。
  @StorageProp(MATCH_DIALOG_MINIMIZED_KEY) matchDialogMinimized: boolean = false;
  // 已确认的完成报告 revision：dismissed 后重进页面不再重复弹同一份报告。
  private matchDoneConfirmedRevision: number = -1;
  // F-150：上一条进度状态——用于识别「新匹配会话开始」以重置最小化标记。
  private lastMatchSessionState: string = '';
  // F-150e：完成报告已自动弹出的 revision——同一次完成只自动弹一次，
  // 切页面回来不重复弹（圆点对勾保留，点开可再看）。
  private doneReportShownRevision: number = -1;

  minimizeMatchDialog(): void {
    this.matchDialogVisible = false;
    AppStorage.setOrCreate<boolean>(MATCH_DIALOG_MINIMIZED_KEY, true);
  }

  restoreMatchDialog(): void {
    AppStorage.setOrCreate<boolean>(MATCH_DIALOG_MINIMIZED_KEY, false);
    this.syncMatchDialogFromService();
    this.matchDialogVisible = true;
  }

  dismissMatchDialog(): void {
    this.matchDialogVisible = false;
    this.matchDialogDone = false;
    this.reconcileSummaryText = '';
    AppStorage.setOrCreate<boolean>(MATCH_DIALOG_MINIMIZED_KEY, false);
    // 记录已确认的报告版本：重进下载页不再重复弹同一份完成报告。
    this.matchDoneConfirmedRevision = AppStorage.get<number>(DOWNLOAD_MATCH_STATE_KEY) ?? 0;
    this.doneReportShownRevision = -1;
    this.persistMatchReportState(true);
    setMainWindowKeepScreenOn(false).catch(() => {});
  }

  // ---- 手动查重（F-116）：按规范化标题分组，重复组由用户勾选处理 ----
  // F-175：查重面板可见性持久化——从查重点条目进详情、侧滑返回（不走
  // DownloadScene.closeDetail，恢复逻辑失效）时面板不再丢，StorageLink 双向同步。
  @StorageLink(DEDUPE_PANEL_VISIBLE_KEY) dedupePanelVisible: boolean = false;
  @State dedupeGroups: DownloadInfo[][] = [];
  // 待删除的 gid（默认组内除第一条外全部标记，用户可点行切换）
  @State dedupeMarked: string[] = [];
  // F-162：归一化标题「疑似重复」组（剥语言标记/部数后缀后同名）+ 忽略清单（持久化）。
  @State dedupeSuspectGroups: DownloadInfo[][] = [];
  dedupeSuspectIgnored: Set<string> = new Set<string>();
  // F-139：指纹异步计算中（面板先开、显示进度，完成后填充分组）。
  @State dedupeComputing: boolean = false;
  // gid → 已有分组 key 映射：同 gid 多条记录直接归并同组（多维判定第一维度）。
  private gidToDedupeKey: Map<number, string> = new Map<number, string>();

  // 查重条目缩略图源：本地沙箱路径转 fileUri（直接 Image(沙箱路径) 不渲染，
  // 面板缩略图空白就是它），云端 URL 原样交给组件缓存加载。
  private dedupeThumbSource(member: DownloadInfo): string {
    const thumb = member.thumb ?? '';
    if (thumb.startsWith('/') || thumb.startsWith('file://')) {
      return readerLocalImageSource(thumb);
    }
    return thumb;
  }
  // F-139：首图指纹进程级缓存（目录 → 指纹），重复打开查重面板不重算。
  private dedupeFingerprintCache: Map<string, string> = new Map<string, string>();
  // 从查重点条目进详情后，关闭详情时自动恢复查重弹窗。
  @State dedupeRestoreOnDetailClose: boolean = false;
  // 查重删除是不可逆的本机文件删除：先确认，日志记 choices；
  // 「以后不再提示」落 appSettingsStore（dedupe_delete_ask=Off）。
  @State dedupeDeleteConfirmVisible: boolean = false;
  @State dedupeDeleteDontAsk: boolean = false;

  private openDedupePanel(): void {
    this.loadDedupeIgnoredKeys();
    this.downloadActionsExpanded = false;
    this.dedupeRestoreOnDetailClose = false;
    this.dedupePanelVisible = true;
    // F-139：四层判定里的图片指纹需要对几百个目录做 IO——同步算会把 UI
    // 线程卡住几十秒（真机实测面板 30 秒不弹）。改为面板先开、异步分批
    // 计算（每批让出 UI 线程），完成后填充分组。
    this.dedupeComputing = true;
    this.dedupeGroups = [];
    this.dedupeMarked = [];
    this.computeDedupeGroupsAsync();
    AppStorage.setOrCreate<boolean>(DEDUPE_PANEL_VISIBLE_KEY, true);
  }

  // F-175：查重面板持久化——把分组结果按 gid 写入 AppStorage。侧滑返回
  // （不走 DownloadScene.closeDetail）后组件重建时从这里恢复，弹窗和列表都在。
  private persistDedupeGroups(): void {
    const gidGroups: number[][] = [];
    for (let g = 0; g < this.dedupeGroups.length; g++) {
      const gids: number[] = [];
      for (let m = 0; m < this.dedupeGroups[g].length; m++) {
        gids.push(this.dedupeGroups[g][m].gid);
      }
      gidGroups.push(gids);
    }
    const suspectGidGroups: number[][] = [];
    for (let g = 0; g < this.dedupeSuspectGroups.length; g++) {
      const gids: number[] = [];
      for (let m = 0; m < this.dedupeSuspectGroups[g].length; m++) {
        gids.push(this.dedupeSuspectGroups[g][m].gid);
      }
      suspectGidGroups.push(gids);
    }
    AppStorage.setOrCreate<string>(DEDUPE_GROUPS_GIDS_KEY, JSON.stringify({
      groups: gidGroups,
      suspect: suspectGidGroups,
      ignored: Array.from(this.dedupeSuspectIgnored)
    }));
  }

  // F-175：组件重建（侧滑返回/重进下载页）时恢复查重面板——可见性+分组数据。
  private restoreDedupePanelIfAny(): void {
    if (!(AppStorage.get<boolean>(DEDUPE_PANEL_VISIBLE_KEY) ?? false)) {
      return;
    }
    const saved = AppStorage.get<string>(DEDUPE_GROUPS_GIDS_KEY) ?? '';
    if (saved.length === 0) {
      return;
    }
    try {
      const parsed = JSON.parse(saved) as DedupePanelPersist;
      const rebuild = (gids: number[][]): DownloadInfo[][] => {
        const out: DownloadInfo[][] = [];
        for (let g = 0; g < gids.length; g++) {
          const members: DownloadInfo[] = [];
          for (let m = 0; m < gids[g].length; m++) {
            const item = ehDownloadStore.getItemByGid(gids[g][m]);
            if (item !== undefined) {
              members.push(item);
            }
          }
          if (members.length >= 2) {
            out.push(members);
          }
        }
        return out;
      };
      this.dedupeGroups = rebuild(parsed.groups);
      this.dedupeSuspectGroups = rebuild(parsed.suspect);
      this.dedupeSuspectIgnored = new Set<string>(parsed.ignored ?? []);
      this.dedupePanelVisible = this.dedupeGroups.length > 0 || this.dedupeSuspectGroups.length > 0;
      if (!this.dedupePanelVisible) {
        AppStorage.setOrCreate<boolean>(DEDUPE_PANEL_VISIBLE_KEY, false);
        AppStorage.setOrCreate<string>(DEDUPE_GROUPS_GIDS_KEY, '');
      }
      console.info('[Dedupe] panel restored groups=' + this.dedupeGroups.length.toString() +
        ' suspect=' + this.dedupeSuspectGroups.length.toString());
    } catch (_error) {
      AppStorage.setOrCreate<boolean>(DEDUPE_PANEL_VISIBLE_KEY, false);
    }
  }

  private async computeDedupeGroupsAsync(): Promise<void> {
    const groups: DownloadInfo[][] = [];
    const byGid = new Map<number, DownloadInfo[]>();
    const byDirectory = new Map<string, DownloadInfo[]>();
    const bySignature = new Map<string, DownloadInfo[]>();
    const handled: Set<number> = new Set<number>();
    let processed = 0;
    for (let i = 0; i < this.items.length; i++) {
      const item = this.items[i];
      if (item.token.length > 0 && item.gid > 0) {
        if (!byGid.has(item.gid)) {
          byGid.set(item.gid, []);
        }
        byGid.get(item.gid)!.push(item);
      }
      // 每 40 条让出一次 UI 线程，避免指纹 IO 卡住面板动画。
      processed++;
      if (processed % 40 === 0) {
        await yieldToUi();
      }
    }
    byGid.forEach((members: DownloadInfo[]) => {
      if (members.length > 1) {
        for (let m = 0; m < members.length; m++) {
          handled.add(members[m].gid);
        }
        groups.push(members);
      }
    });
    processed = 0;
    for (let i = 0; i < this.items.length; i++) {
      const item = this.items[i];
      if (item.archiveUri.length === 0 || handled.has(item.gid)) {
        continue;
      }
      if (!byDirectory.has(item.archiveUri)) {
        byDirectory.set(item.archiveUri, []);
      }
      byDirectory.get(item.archiveUri)!.push(item);
      if (item.fileSize > 0) {
        const pages = item.total > 0 ? item.total : item.pages;
        const signature = item.fileSize.toString(16) + '#' +
          (pages > 0 ? pages.toString() : '?');
        if (!bySignature.has(signature)) {
          bySignature.set(signature, []);
        }
        bySignature.get(signature)!.push(item);
      }
      processed++;
      if (processed % 40 === 0) {
        await yieldToUi();
      }
    }
    byDirectory.forEach((members: DownloadInfo[]) => {
      if (members.length > 1) {
        for (let m = 0; m < members.length; m++) {
          handled.add(members[m].gid);
        }
        groups.push(members);
      }
    });
    processed = 0;
    const signatureGroups: DownloadInfo[][] = [];
    bySignature.forEach((members: DownloadInfo[]) => {
      if (members.length >= 2) {
        signatureGroups.push(members);
      }
    });
    for (let g = 0; g < signatureGroups.length; g++) {
      const members = signatureGroups[g];
      const pending: DownloadInfo[] = [];
      for (let m = 0; m < members.length; m++) {
        if (!handled.has(members[m].gid)) {
          pending.push(members[m]);
        }
      }
      if (pending.length < 2) {
        continue;
      }
      const byFp = new Map<string, DownloadInfo[]>();
      for (let m = 0; m < pending.length; m++) {
        const fp = this.firstImageFingerprint(pending[m].archiveUri);
        if (fp.length === 0) {
          continue;
        }
        if (!byFp.has(fp)) {
          byFp.set(fp, []);
        }
        byFp.get(fp)!.push(pending[m]);
      }
      byFp.forEach((sub: DownloadInfo[]) => {
        if (sub.length > 1) {
          for (let m = 0; m < sub.length; m++) {
            handled.add(sub[m].gid);
          }
          groups.push(sub);
        }
      });
      await yieldToUi();
    }
    this.dedupeGroups = groups;
    // F-162：归一化标题「疑似重复」组——archiveUri 空的记录也参与（旧逻辑直接跳过
    // 导致文件缺失的重复图册查不出来）；确认组已处理的 gid 不重复展示；
    // 默认不选中、不进 marked，用户逐组手动勾选；忽略组持久化。
    const byNormTitle: Map<string, DownloadInfo[]> = new Map<string, DownloadInfo[]>();
    for (let i = 0; i < this.items.length; i++) {
      const item = this.items[i];
      if (handled.has(item.gid) || item.gid <= 0) {
        continue;
      }
      const normKey = this.normalizedDedupeTitle(item.title);
      if (normKey.length < 8) {
        continue;
      }
      if (!byNormTitle.has(normKey)) {
        byNormTitle.set(normKey, []);
      }
      byNormTitle.get(normKey)!.push(item);
    }
    const suspect: DownloadInfo[][] = [];
    byNormTitle.forEach((members: DownloadInfo[]) => {
      if (members.length < 2) {
        return;
      }
      const groupKey = this.normalizedDedupeTitle(members[0].title);
      if (this.dedupeSuspectIgnored.has(groupKey)) {
        return;
      }
      suspect.push(members);
    });
    this.dedupeSuspectGroups = suspect;
    const marked: string[] = [];
    for (let i = 0; i < groups.length; i++) {
      for (let j = 1; j < groups[i].length; j++) {
        marked.push(groups[i][j].gid.toString() + ':' + groups[i][j].archiveUri);
      }
    }
    this.dedupeMarked = marked;
    this.dedupeComputing = false;
    this.persistDedupeGroups();
  }

  private closeDedupePanel(): void {
    this.dedupePanelVisible = false;
    this.dedupeRestoreOnDetailClose = false;
    this.dedupeGroups = [];
    this.dedupeSuspectGroups = [];
    this.dedupeMarked = [];
  }

  // 点条目看详情：只隐藏弹窗（保留分组与勾选），详情关闭后自动恢复（F-123
  // 用户要求：能对比图册）。数据不清，回来继续处理。
  private hideDedupeForDetail(): void {
    this.dedupePanelVisible = false;
    this.dedupeRestoreOnDetailClose = true;
  }

  // F-191：查重列表高度自适应——条目少时只占 2 行，多时最多 6 行，
  // 再按可用高度（扣掉底部坞与弹窗标题/按钮）封顶，避免压到 dock。
  private dedupeGroupMemberCount(): number {
    let total: number = 0;
    for (let g = 0; g < this.dedupeGroups.length; g++) {
      total += this.dedupeGroups[g].length;
    }
    for (let x = 0; x < this.dedupeSuspectGroups.length; x++) {
      total += this.dedupeSuspectGroups[x].length;
    }
    return total;
  }

  private dedupeListHeight(): number {
    const members = this.dedupeGroupMemberCount();
    if (members <= 0) {
      return 0;
    }
    const rowHeight = 82;
    const groupCount = this.dedupeGroups.length + this.dedupeSuspectGroups.length;
    const gaps = Math.max(0, groupCount - 1) * 12;
    const rows = Math.min(6, Math.max(2, members));
    const desired = rows * rowHeight + gaps;
    const chrome = 150;
    const dock = appDockBottomInset(this.bottomAvoidHeight, 0);
    const viewport = this.viewportHeight > 0 ? this.viewportHeight : 800;
    const available = Math.max(180, viewport - dock - chrome);
    return Math.min(desired, available);
  }

  // 头部统计行：确认组 / 疑似组 / 标记数，让用户不看列表也知道进度。
  private dedupeHeaderSummary(): string {
    const groups = this.dedupeGroups.length.toString();
    const suspect = this.dedupeSuspectGroups.length.toString();
    const marked = this.dedupeMarked.length.toString();
    return 'Duplicate groups ' + groups + ' · suspected ' + suspect + ' · marked ' + marked;
  }

  // 目录首图指纹（F-139）：文件大小 + 头/中/尾各 64KB 的 FNV-1a 双盐。
  // 采样而非全文件读取——400+ 目录全量读会卡死 UI。进程级缓存：
  // 同目录双记录只算一次，重复打开查重面板不重算。
  private firstImageFingerprint(directory: string): string {
    try {
      const images = listImageNames(directory);
      if (images.length <= 0) {
        return '';
      }
      const path = directory.endsWith('/') ? directory + images[0] : directory + '/' + images[0];
      const cached = this.dedupeFingerprintCache.get(path);
      if (cached !== undefined) {
        return cached;
      }
      const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
      let h1 = 0x811c9dc5;
      let h2 = 0x27d4eb2f;
      try {
        const stat = fs.statSync(file.fd);
        const total = stat.size;
        const chunk = new ArrayBuffer(65536);
        const view = new Uint8Array(chunk);
        const sampleAt = [0, Math.floor(total / 2), Math.max(0, total - 65536)];
        for (let s = 0; s < sampleAt.length; s++) {
          const offset = sampleAt[s];
          if (offset >= total) {
            continue;
          }
          const want = Math.min(65536, total - offset);
          const got = fs.readSync(file.fd, chunk, { offset: offset, length: want });
          for (let i = 0; i < got; i++) {
            h1 = Math.imul(h1 ^ view[i], 0x01000193);
            h2 = Math.imul(h2 ^ view[i], 0x85ebca6b);
          }
        }
        const fp = total.toString(16) + '-' + (h1 >>> 0).toString(16) + '-' + (h2 >>> 0).toString(16);
        this.dedupeFingerprintCache.set(path, fp);
        return fp;
      } finally {
        fs.closeSync(file.fd);
      }
    } catch (_error) {
      return '';
    }
  }
  private buildDedupeGroups(): void {
    // F-139 查重四层判定（用户定稿）：
    // ① 数据层：云端 gid 相同（真 gid，同一本在服务器的身份）直接成组；
    // ② 目录层：archiveUri 相同（同一目录的两条记录）成组；
    // ③ 特征层：文件夹大小（fileSize）相同且图片数量（total/pages）相同 → 候选组；
    // ④ 图片层：候选组内目录首图采样指纹一致（同一文件 → 相似度 100%）才确认。
    // 判不出（元数据缺失/首图读不出）的记录不进组——宁漏勿误。
    const groups: DownloadInfo[][] = [];
    const byGid = new Map<number, DownloadInfo[]>();
    const byDirectory = new Map<string, DownloadInfo[]>();
    const bySignature = new Map<string, DownloadInfo[]>();
    const handled: Set<number> = new Set<number>();

    // ① 数据层：真云端 gid 相同
    for (let i = 0; i < this.items.length; i++) {
      const item = this.items[i];
      if (item.token.length > 0 && item.gid > 0) {
        if (!byGid.has(item.gid)) {
          byGid.set(item.gid, []);
        }
        byGid.get(item.gid)!.push(item);
      }
    }
    byGid.forEach((members: DownloadInfo[]) => {
      if (members.length > 1) {
        for (let m = 0; m < members.length; m++) {
          handled.add(members[m].gid);
        }
        groups.push(members);
      }
    });

    // ② 目录层 + ③ 特征层 + ④ 图片层（未在 ① 中处理的记录）
    for (let i = 0; i < this.items.length; i++) {
      const item = this.items[i];
      if (item.archiveUri.length === 0 || handled.has(item.gid)) {
        continue;
      }
      if (!byDirectory.has(item.archiveUri)) {
        byDirectory.set(item.archiveUri, []);
      }
      byDirectory.get(item.archiveUri)!.push(item);
      if (item.fileSize > 0) {
        const pages = item.total > 0 ? item.total : item.pages;
        const signature = item.fileSize.toString(16) + '#' +
          (pages > 0 ? pages.toString() : '?');
        if (!bySignature.has(signature)) {
          bySignature.set(signature, []);
        }
        bySignature.get(signature)!.push(item);
      }
    }
    // 目录层：同目录成组（先于图片层，不重复判）
    byDirectory.forEach((members: DownloadInfo[]) => {
      if (members.length > 1) {
        for (let m = 0; m < members.length; m++) {
          handled.add(members[m].gid);
        }
        groups.push(members);
      }
    });
    // ③ 特征层候选 → ④ 图片层确认
    bySignature.forEach((members: DownloadInfo[]) => {
      if (members.length < 2) {
        return;
      }
      const pending: DownloadInfo[] = [];
      for (let m = 0; m < members.length; m++) {
        if (!handled.has(members[m].gid)) {
          pending.push(members[m]);
        }
      }
      if (pending.length < 2) {
        return;
      }
      const byFp = new Map<string, DownloadInfo[]>();
      for (let m = 0; m < pending.length; m++) {
        const fp = this.firstImageFingerprint(pending[m].archiveUri);
        if (fp.length === 0) {
          continue;
        }
        if (!byFp.has(fp)) {
          byFp.set(fp, []);
        }
        byFp.get(fp)!.push(pending[m]);
      }
      byFp.forEach((sub: DownloadInfo[]) => {
        if (sub.length > 1) {
          for (let m = 0; m < sub.length; m++) {
            handled.add(sub[m].gid);
          }
          groups.push(sub);
        }
      });
    });

    this.dedupeGroups = groups;
    // 默认标记：每组除第一条（保留）外的其余全部选中
    const marked: string[] = [];
    for (let i = 0; i < groups.length; i++) {
      for (let j = 1; j < groups[i].length; j++) {
        marked.push(groups[i][j].gid.toString() + ':' + groups[i][j].archiveUri);
      }
    }
    this.dedupeMarked = marked;
  }
  private dedupeKeyOf(item: DownloadInfo): string {
    return item.gid.toString() + ':' + item.archiveUri;
  }

  // F-162：归一化标题——剥语种/汉化/格式标记，供疑似重复分组。
  private normalizedDedupeTitle(title: string): string {
    // F-177：先全角转半角，否则全角「２」会被后面的方括号/空白清理吃掉，
    // 「服が消える２」与「服が消える」被判成同一本。
    let lower = toHalfWidthAscii(title).toLowerCase();
    const marks: string[] = ['[chinese]', '(chinese)', '[english]', '(english)', '[japanese]',
      '(japanese)', '[korean]', '(korean)', '[translated]', '(translated)', '[rewrite]',
      '[digital]', '(digital)', '汉化', '漢化', '中文', '無修正', '无修正', 'uncensored',
      'decensored', '中国翻訳', '中国翻译', '[dl)'];
    for (let i = 0; i < marks.length; i++) {
      lower = lower.split(marks[i]).join(' ');
    }
    // 不含数字的短括号注记（[汉化组]、（中国翻訳）、[Digital]）视为同书异版标记；
    // 含数字的一律保留——[Part 1]、(cap. 2)、(C94)、Vol.3 是书的身份，剥了会把续集撞成一本。
    lower = lower.replace(/[\[\(（【][^\]\)）】0-9]{0,24}[\]\)）】]/g, ' ');
    // 标点、引号、省略号不影响书名身份：「…」与「...」、「"」与空串是同一本。
    // 只留字母/数字/假名/汉字，避免因排版差异漏检。
    lower = lower.replace(/[^0-9a-z\u3040-\u30ff\u4e00-\u9fff]+/g, ' ');
    lower = lower.replace(/\s+/g, ' ').trim();
    return lower;
  }

  private dedupeSuspectKey(members: DownloadInfo[]): string {
    return members.length > 0 ? this.normalizedDedupeTitle(members[0].title) : '';
  }

  private async ignoreSuspectGroup(members: DownloadInfo[]): Promise<void> {
    const key = this.dedupeSuspectKey(members);
    if (key.length === 0) {
      return;
    }
    this.dedupeSuspectIgnored.add(key);
    const list: string[] = Array.from(this.dedupeSuspectIgnored);
    appSettingsStore.setValue('dedupe_ignored_keys', JSON.stringify(list));
    const context = getAbilityContext();
    if (context !== undefined) {
      await appSettingsStore.save(context);
    }
    this.dedupeSuspectGroups = this.dedupeSuspectGroups.filter((group: DownloadInfo[]) =>
      this.dedupeSuspectKey(group) !== key);
  }

  private loadDedupeIgnoredKeys(): void {
    const raw = appSettingsStore.getValue('dedupe_ignored_keys', '[]');
    try {
      const list = JSON.parse(raw) as string[];
      for (let i = 0; i < list.length; i++) {
        this.dedupeSuspectIgnored.add(list[i]);
      }
    } catch (_error) {
    }
  }

  private toggleDedupeMark(item: DownloadInfo): void {
    const key = this.dedupeKeyOf(item);
    const index = this.dedupeMarked.indexOf(key);
    if (index >= 0) {
      const next = this.dedupeMarked.slice();
      next.splice(index, 1);
      this.dedupeMarked = next;
    } else {
      this.dedupeMarked = this.dedupeMarked.concat([key]);
    }
  }

  private isDedupeMarked(item: DownloadInfo): boolean {
    return this.dedupeMarked.indexOf(this.dedupeKeyOf(item)) >= 0;
  }

  private requestDedupeDelete(): void {
    if (this.dedupeMarked.length === 0) {
      return;
    }
    const askEveryTime = appSettingsStore.getValue('dedupe_delete_ask', 'On') !== 'Off';
    if (!askEveryTime) {
      this.applyDedupeDelete();
      return;
    }
    this.dedupeDeleteDontAsk = false;
    this.dedupeDeleteConfirmVisible = true;
  }

  private confirmDedupeDelete(): void {
    const context = getAbilityContext();
    this.dedupeDeleteConfirmVisible = false;
    if (this.dedupeDeleteDontAsk) {
      appSettingsStore.setValue('dedupe_delete_ask', 'Off');
      if (context !== undefined) {
        appSettingsStore.save(context).catch(() => {});
      }
    }
    this.applyDedupeDelete();
  }

  private applyDedupeDelete(): void {
    // 先记住当前视口位置：删完要留在原地，用户不用再往下拉一遍。
    let savedOffset = 0;
    try {
      savedOffset = this.dedupeScroller.currentOffset().yOffset;
    } catch (_error) {
      savedOffset = 0;
    }
    const marked = this.dedupeMarked.slice();
    const markedKeys: Set<string> = new Set<string>();
    for (let m = 0; m < marked.length; m++) {
      markedKeys.add(marked[m]);
    }
    let removed = 0;
    for (let i = 0; i < this.items.length; i++) {
      const item = this.items[i];
      if (markedKeys.has(this.dedupeKeyOf(item))) {
        // 查重副本没有保留价值：记录与重复文件一起清掉（removeItem 会删目录并落盘）。
        this.removeItem(item);
        removed++;
      }
    }
    // 就地摘除，不整表清空。旧流程先 `groups = []` 再重算：Scroll 内容高度瞬间归零，
    // 滚动位置被夹回顶部，用户删一组就得重新拉到刚才的位置（用户反馈）。
    // 现在只把被删成员从组里摘掉，后面的行自然上移一位，视口保持不动。
    this.dedupeMarked = [];
    this.dedupeGroups = this.pruneDedupeGroups(this.dedupeGroups, markedKeys);
    this.dedupeSuspectGroups = this.pruneDedupeGroups(this.dedupeSuspectGroups, markedKeys);
    this.refreshDownloadRows();
    this.restoreDedupeScrollOffset(savedOffset);
    // 后台复核：数据落地后再替换一次（同样不清空），并再次把视口钉回原位。
    setTimeout(() => {
      if (this.dedupePanelVisible) {
        this.computeDedupeGroupsAsync().then(() => {
          this.restoreDedupeScrollOffset(savedOffset);
        }).catch(() => {
        });
      }
    }, 360);
    this.showFloatingStatus('Deduped: removed ' + removed.toString() + ' duplicate items', 6000);
  }

  // 删除后把查重列表钉回原来的滚动位置。分组重排会让内容高度变化，
  // 不钉住的话视口会顺着内容漂走（用户反馈「删完位置就变了」）。
  private restoreDedupeScrollOffset(offset: number): void {
    if (offset <= 0) {
      return;
    }
    setTimeout(() => {
      try {
        this.dedupeScroller.scrollTo({ xOffset: 0, yOffset: offset });
      } catch (_error) {
      }
    }, 40);
  }

  // 删除后按「摘除」而不是「重建」更新分组：保持组顺序与组内顺序，只去掉被删成员；
  // 组内不足两条即整组失效（没有重复关系了），后面的组上移一位。
  private pruneDedupeGroups(groups: DownloadInfo[][], removedKeys: Set<string>): DownloadInfo[][] {
    const next: DownloadInfo[][] = [];
    for (let g = 0; g < groups.length; g++) {
      const members = groups[g];
      const kept: DownloadInfo[] = [];
      for (let m = 0; m < members.length; m++) {
        if (!removedKeys.has(this.dedupeKeyOf(members[m]))) {
          kept.push(members[m]);
        }
      }
      if (kept.length >= 2) {
        next.push(kept);
      }
    }
    return next;
  }
  @State downloadJumpPanelVisible: boolean = false;
  @State downloadJumpPopupHeight: number = 0;
  @State downloadJumpDraft: string = '1';
  @State downloadJumpPageIndex: number = 0;
  @State viewportHeight: number = 0;
  @State translationVisibleStart: number = -1;
  @State translationVisibleEnd: number = -1;
  @StorageProp(LANGUAGE_REVISION_KEY) languageRevision: number = 0;
  // F-264：presence 缓存由异步复核更新，更新后通知列表重算状态。
  @StorageProp(LOCAL_PRESENCE_REVISION_KEY) @Watch('onLocalPresenceRevisionChange')
  localPresenceRevision: number = 0;
  @StorageProp(STATUS_BAR_HEIGHT_KEY) statusBarHeightPx: number = 0;
  @StorageProp(BOTTOM_AVOID_HEIGHT_KEY) bottomAvoidHeight: number = 0;
  @StorageProp(SPLIT_PANE_RATIO_REVISION_KEY) @Watch('onSplitPaneRatioRevisionChange') splitPaneRatioRevision: number = 0;
  @StorageLink(TRANSLATION_ENABLED_KEY) translationEnabled: boolean = false;
  @StorageLink(TRANSLATION_LIST_TITLES_KEY) listTitlesEnabled: boolean = true;
  @StorageProp(TRANSLATION_BUTTONS_VISIBLE_KEY) translationButtonsVisible: boolean = true;
  @StorageProp(FLOATING_ACTION_HOLDING_HAND_REVISION_KEY) @Watch('onHoldingHandSettingChanged')
  holdingHandSettingRevision: number = 0;
  @StorageProp(FLOATING_ACTION_SIDE_REVISION_KEY) @Watch('onFloatingActionSideSettingChanged')
  floatingActionSideRevision: number = 0;
  private downloadScroller: Scroller = new Scroller();
  // 查重面板列表的滚动器：删除后要留在原位置，不能因为分组重排把视口带走。
  private dedupeScroller: Scroller = new Scroller();
  private cardScrollAnchor: GalleryCardScrollAnchor = new GalleryCardScrollAnchor();
  private cardAreaByKey: Map<string, number> = new Map<string, number>();
  private splitDragStartWidth: number = 0;
  private downloadScrollOffset: number = 0;
  // F-161：搜索/排序/切标签的列表重建抑制窗（毫秒时间戳），窗口内滚动回调不写持久位置。
  private positionWriteGuardUntil: number = 0;
  // 切排序后等投影落地再归顶（数据换完之前 scrollTo 会被旧偏移顶回来）。
  private pendingSortScrollToTop: boolean = false;
  // dock 连点刷新的合并窗（毫秒时间戳）。
  private dockRefreshGuardUntil: number = 0;
  // dock 重复点击当前 tab 的信号（reselect）：停在子层退回列表，根部刷新并回顶。
  @StorageProp(LIST_SCROLL_COMMAND_REVISION_KEY) @Watch('onListScrollCommand') listScrollCommandRevision: number = 0;

  private onListScrollCommand(): void {
    const command = AppStorage.get<string>(LIST_SCROLL_COMMAND_KEY) ?? '';
    if (command !== 'reselect') {
      return;
    }
    // 第一下：停在详情/弹层时退回列表，列表原位置不动。
    if (this.hasDownloadSubLevelOpen()) {
      this.resetToTopLevel();
      return;
    }
    // 第二下：列表根部再点才刷新并回顶，1.5 秒内合并。
    const now = Date.now();
    if (now < this.dockRefreshGuardUntil) {
      return;
    }
    this.dockRefreshGuardUntil = now + DOCK_RESELECT_GUARD_MS;
    this.guardPositionWrites();
    try {
      this.downloadScroller.scrollTo({ xOffset: 0, yOffset: 0 });
    } catch (_error) {
    }
    this.downloadScrollOffset = 0;
    this.downloadFirstVisibleIndex = 0;
    ehBrowsePositionStore.updateDownloadPosition('', 0, 0);
    this.refreshDownloadRows();
  }

  private hasDownloadSubLevelOpen(): boolean {
    return this.showDetail || this.showReader || this.showTagSearch || this.searchBarVisible ||
      this.advancedPanelVisible || this.downloadActionsExpanded || this.statusFilterPanelVisible ||
      this.sortPanelVisible || this.downloadLabelDrawerVisible || this.downloadLabelManagerVisible ||
      this.downloadJumpPanelVisible || this.dedupePanelVisible || this.deleteConfirmVisible ||
      this.askVisible;
  }

  private guardPositionWrites(): void {
    this.positionWriteGuardUntil = Date.now() + 900;
  }
  private lastChromeScrollOffset: number = 0;
  private chromeRestoreUntil: number = 0;
  private downloadFirstVisibleIndex: number = 0;
  private downloadBrowsePositionLoaded: boolean = false;
  private downloadBrowsePositionRestored: boolean = false;
  private restoringDownloadBrowsePosition: boolean = false;
  private floatingActionSideController: FloatingActionSideController = new FloatingActionSideController(
    (side: string): void => {
      this.animateFloatingActionSide(side);
    });
  private cellularWarningDialogOpen: boolean = false;
  private deleteConfirmationDialogOpen: boolean = false;
  // 删除确认改用自绘浮层：系统 showDialog 不跟应用主题，观感不沉浸。
  @State deleteConfirmVisible: boolean = false;
  // 通用确认层：替代系统 showDialog（系统弹窗不跟主题、无法 customStyle）。
  @State askVisible: boolean = false;
  @State askTitle: string = '';
  @State askMessage: string = '';
  @State askPrimaryLabel: string = '';
  @State askSecondaryLabel: string = '';
  @State askDanger: boolean = true;
  @State askWithCancel: boolean = true;
  private askKind: string = '';
  private askTextPayload: string = '';
  private askPaths: string[] = [];
  private askContinue: (() => void) | null = null;
  @State deleteConfirmCount: number = 0;
  @State deleteConfirmCloudAvailable: boolean = false;
  private downloadCardStates: Map<number, DownloadCardState> = new Map<number, DownloadCardState>();
  private downloadItemsByGid: Map<number, DownloadInfo> = new Map();
  private downloadProjection: DownloadListProjection = new DownloadListProjection();
  private downloadSceneActive: boolean = false;
  private statusRefreshTimer: number = -1;
  private thumbnailHealTimer: number = -1;
  private translationVisibleItems: number[] = [];

  aboutToAppear(): void {
    const mountStartedAt = Date.now();
    resetPresenceStats();
    cardRenderCount = 0;
    firstCardAppearAt = 0;
    pageMountAt = mountStartedAt;
    setTimeout(() => {
      console.info('[DownloadPerf] sinceMount=' + (Date.now() - mountStartedAt).toString() +
        'ms cards=' + cardRenderCount.toString() + ' firstCardAppear=' +
        ((firstCardAppearAt - pageMountAt).toString() + 'ms') + ' ' + presenceStatsText() +
        ' heal=' + lastHealElapsedText());
    }, 3000);
    this.restoreDedupePanelIfAny();
    // F-144：启动参数直达扫描/重新匹配（换机验证）。
    if (pendingDebugAction.value === 'scan_local' || pendingDebugAction.value === 'rematch_local' ||
      pendingDebugAction.value === 'retry_failed' || pendingDebugAction.value === 'retry_missing' ||
      pendingDebugAction.value === 'stop_all' || pendingDebugAction.value === 'dump_pages' ||
      pendingDebugAction.value === 'probe_url') {
      const action = pendingDebugAction.value;
      pendingDebugAction.value = '';
      setTimeout(() => {
        if (action === 'retry_failed') {
          // F-202：补下载——把缺页（Failed）的记录重新入队，不动其他状态。
          const failed: DownloadInfo[] = collectFailedDownloads(this.items);
          for (let i = 0; i < failed.length; i++) {
            ehDownloadManager.resumeGallery(failed[i].gid);
          }
          console.info('[RetryFailed] queued=' + failed.length.toString());
          this.showFloatingStatus(uiStatusText('Retrying ' + failed.length.toString() +
            ' failed downloads'));
        } else if (action === 'scan_local') {
          this.restoreDownloadedItems();
        } else if (action === 'retry_missing') {
          // F-232：批量补下缺页的自动化入口（与 FAB「补下缺页」同一实现）。
          this.redownloadIncompleteDownloads();
        } else if (action === 'stop_all') {
          // F-237：验证用户停止后不被启动续传拉起（停止必须落盘）。
          ehDownloadManager.stopAll();
          console.info('[DownloadScene] debug stop_all');
        } else if (action === 'probe_url') {
          // 取证：取指定页的真实图片地址，再分别向 H@H 节点和主站域名请求，
          // 记录状态码与字节数，用来判断「绕过 H@H 直接找官网」是否可行。
          this.runImageHostProbe();
        } else if (action === 'dump_pages') {
          // 取证：导出当前本地图册目录的完整文件清单（名 + 字节数），
          // 用来核对「网格页码与文件页号是否一致」「同页是否存在双格式残留」。
          this.dumpLocalPageFiles();
        } else {
          const rctx = getAbilityContext();
          if (rctx !== undefined) {
            this.rematchLocalGalleriesInner(rctx);
          }
        }
      }, 3000);
    }
    this.downloadSceneActive = true;
    console.info('[DownloadPerf] aboutToAppear sync=' + (Date.now() - mountStartedAt).toString() + 'ms');
    // F-167：启动后台自愈缩略图断链（换机导入的记录 thumb 指向旧设备沙箱路径）。
    // 静默执行，限速 1.2s/批，不阻塞 UI；仅在有断链时才发请求。
    // F-205：句柄必须留住。之前直接 setTimeout 不存句柄，切走下载页后这轮核对
    // 仍会跑满 25 秒（16 批 gdata）并持有本组件。
    this.thumbnailHealTimer = setTimeout(() => {
      this.thumbnailHealTimer = -1;
      if (!this.downloadSceneActive) {
        return;
      }
      const healCtx = getAbilityContext();
      if (healCtx !== undefined) {
        healMissingThumbnailUrls(healCtx, currentGallerySite(), new EhHttpClient()).then((healed: number) => {
          console.info('[ThumbnailHeal] startup healed=' + healed.toString());
          if (healed > 0) {
            this.refreshDownloadRows();
          }
        }).catch((healError: Error) => {
          console.info('[ThumbnailHeal] startup failed: ' + healError.message);
        });
      }
    }, 6000);
    // 上次离开时若确认层还开着（切 tab、被系统回收），这里清掉，避免下次进来直接弹。
    this.deleteConfirmVisible = false;
    this.deleteConfirmationDialogOpen = false;
    applyAppChromeImmersiveMode();
    this.restoreEmbeddedContinuationIfPresent();
    this.floatingActionSideController.syncFromSettings();
    this.restoreNavigationCache();
    this.consumePendingDetailRestore();
    this.syncSceneContentWidthFromWindow();
    this.syncDownloadContentWidthFromWindow();
    markCurrentRouteRightPane(this.useSplitLayout());
    setActiveBackHandler(this.boundSystemBack);
    // F-134：进入下载页不再自动触发云端匹配（用户红线：匹配动作必须显式发起，
    // 扫描完不许自己开跑）。匹配唯一入口是 FAB「重新匹配」。
    // 切界面回来时组件重新挂载，@State 弹窗态是初始值：必须按服务当前状态
    // 立即恢复弹窗，否则弹窗消失约 1 秒后等下一次进度广播才重新出现。
    this.syncMatchDialogFromService();
    this.unsubscribeStore = ehDownloadStore.subscribe((items: DownloadInfo[], labels: DownloadLabel[]) => {
      this.items = items;
      this.labels = labels;
      this.downloadProjection.clearKeys();
      this.syncDownloadCardStates(items);
      if (this.selectedDownloadLabel !== DOWNLOAD_LABEL_FILTER_ALL && this.selectedDownloadLabel.length > 0 &&
        !ehDownloadStore.hasLabel(this.selectedDownloadLabel)) {
        this.selectedDownloadLabel = DOWNLOAD_LABEL_FILTER_ALL;
      }
      this.refreshDownloadRows();
      this.reportQueueSettledIfNeeded();
    }, (updates: DownloadProgress[]) => { this.updateDownloadProgress(updates); });
    this.unsubscribeDownloadManager = ehDownloadManager.subscribe((status: string) => {
      this.statusText = status;
      if (status.indexOf('limit') >= 0) {
        // 配额限流比较罕见且需要用户等待，单独弹一次即可；完成/失败交给队列汇总弹一次。
        this.showStatusHint(uiStatusText(status), 3000);
      } else if (status.indexOf('failed') >= 0 || status.indexOf('Failed') >= 0) {
        const key = downloadFailureReasonKey(status);
        this.runFailureReasons.set(key, (this.runFailureReasons.get(key) ?? 0) + 1);
      }
      // 补下/开始/结束这些状态节点必须重算列表行：实测补下期间列表停在
      //「已下载 131/139」，只有重启才更新，因为 store 的 emitChanged 没能
      // 把新 items 推进 LazyForEach 数据源。这里按状态节点兜一次底。
      if (isDownloadRowStateStatus(status)) {
        this.scheduleDownloadRowsRefresh();
      }
    });
    this.refreshSearchSuggestions();
    const context = getAbilityContext();
    if (context !== undefined) {
      appSettingsStore.ensureLoaded(context).then(() => {
        this.sortMode = normalizeDownloadSortMode(appSettingsStore.getValue(DOWNLOAD_SORT_SETTING_KEY, 'Default'));
        this.refreshDownloadRows();
      }).catch(() => {});
      ehSearchHistoryStore.load(context).then(() => {
        this.refreshSearchSuggestions();
      }).catch(() => {});
      // F-206：进下载页也补一次「记录 → 本地目录」绑定（60 秒节流）。
      // 之前只有侧栏抽屉挂载时才调，用户不打开侧栏就永远不跑。
      // F-264：延后到首帧渲染之后。393 条目录核对实测占 750~930ms，
      // 放在 aboutToAppear 里直接跑会把首卡从 110ms 顶到 900ms 以上。
      setTimeout(() => {
        healLocalDirectoryBindings(context).then(() => {
          this.refreshDownloadRows();
        }).catch(() => {});
      }, 1500);
    }
    // F-197：冷启动位置恢复。列表会先以「顶部」挂载，紧接着的滚动回调会把
    // 持久位置写成 0（用户实测：关掉 APP 再打开就回顶部）。进入场景即上锁，
    // 恢复成功或兜底超时后才允许写位置。
    this.restoringDownloadBrowsePosition = true;
    // 同时开写抑制窗：窗口内只更新内存、不落盘，避免把顶部 0 写死。
    this.positionWriteGuardUntil = Date.now() + 2400;
    this.prepareDownloadBrowsePosition();
    this.scheduleDownloadScrollRestore(8);
    setTimeout(() => {
      this.restoringDownloadBrowsePosition = false;
    }, 2200);
    this.loadDownloads();
    setTimeout(() => {
      this.syncSceneContentWidthFromWindow();
      this.syncDownloadContentWidthFromWindow();
    }, 0);
  }

  aboutToDisappear(): void {
    // 单槽守卫清空：否则残留闭包里 showDetail 冻结为 true，会吞掉全局返回点恢复
    // 之前的所有返回键（F-105 问题3 场景4 的根因）。
    clearActiveBackHandler(this.boundSystemBack);
    // dock 切走时正开着云端详情：记入全局返回点（F-105 问题3 简单全局版）。
    // 必须挂卸载钩子：Index 用 if/else 条件渲染场景，切走即卸载，@Prop/@StorageProp
    // 的变化回调和卸载竞态不可靠，aboutToDisappear 是唯一保证执行的时机。
    if (this.showDetail && this.detailLink.url.length > 0) {
      AppStorage.setOrCreate(REMEMBERED_DETAIL_URL_KEY, this.detailLink.url);
      AppStorage.setOrCreate(REMEMBERED_DETAIL_SITE_KEY, this.detailLink.site === GallerySite.Ex ? 1 : 0);
      AppStorage.setOrCreate(REMEMBERED_DETAIL_ROUTE_KEY, GalleryRoute.Downloads.toString());
    }
    if (this.thumbnailHealTimer !== -1) {
      clearTimeout(this.thumbnailHealTimer);
      this.thumbnailHealTimer = -1;
    }
    this.stopDownloadListWork();
    this.rememberDownloadScrollOffset();
    ehBrowsePositionStore.flush();
    this.cardScrollAnchor.clear();
    this.saveNavigationCache();
    this.unsubscribeStore();
    this.unsubscribeDownloadManager();
    this.floatingActionSideController.dispose();
  }

  onResetVersionChanged(): void {
    this.resetToTopLevel();
  }

  @StorageProp(PENDING_DETAIL_RESTORE_REVISION_KEY) @Watch('onPendingDetailRestoreChange') pendingDetailRestoreRevision: number = 0;

  onPendingDetailRestoreChange(): void {
    this.consumePendingDetailRestore();
  }

  // 全局返回点恢复：pending 目标是下载页才消费；本地面板（无云端链接）不在记忆范围。
  private consumePendingDetailRestore(): void {
    const pendingRoute = AppStorage.get<string>(PENDING_DETAIL_RESTORE_ROUTE_KEY) ?? '';
    if (pendingRoute !== GalleryRoute.Downloads.toString()) {
      return;
    }
    const pendingUrl = AppStorage.get<string>(PENDING_DETAIL_RESTORE_URL_KEY) ?? '';
    AppStorage.setOrCreate(PENDING_DETAIL_RESTORE_URL_KEY, '');
    AppStorage.setOrCreate(PENDING_DETAIL_RESTORE_ROUTE_KEY, '');
    if (pendingUrl.length === 0) {
      return;
    }
    const siteIndex = AppStorage.get<number>(PENDING_DETAIL_RESTORE_SITE_KEY) ?? 0;
    this.openDetailFromUrl(pendingUrl, siteIndex);
  }

  // 按 URL 重建云端详情层，状态设置与 openDetailNow 的云端分支一致。
  private openDetailFromUrl(url: string, siteIndex: number): void {
    const link = createGalleryDetailLinkFromUrl(url, siteIndex === 1 ? GallerySite.Ex : GallerySite.E);
    if (link === null) {
      return;
    }
    this.restoreDetailWithFade = false;
    this.activeSplitPane = SPLIT_PANE_FOCUS_RIGHT;
    this.localDetailGid = -1;
    this.showDetail = true;
    this.syncDownloadContentWidthForCurrentLayout();
    markCurrentRouteRightPane(this.useSplitLayout());
    this.detailLink = link;
    this.detail = initialDetailForLink(link);
    this.detailRequestUrl = link.url;
    this.saveNavigationCache();
  }

  private handleSystemBack(): boolean {
    // 云端匹配弹窗不允许取消：任务必须跑到收敛，Back 直接吞掉（F-115 用户要求）。
    if (this.matchDialogVisible) {
      return true;
    }
    // 详情从查重面板进入时，Back 先关详情回到查重面板（F-120 用户要求：
    // 点条目直达详情、侧滑返回回到查重），详情关闭后查重面板仍然在。
    if (this.showDetail) {
      if (runDetailBackHandler()) {
        return true;
      }
      this.closeDetail();
      return true;
    }
    // 查重面板开着时 Back 只关面板。
    if (this.dedupePanelVisible) {
      this.closeDedupePanel();
      return true;
    }
    // 自绘确认层要先吃掉返回，否则会直接退出页面、状态还留着。
    if (this.deleteConfirmVisible) {
      this.closeDeleteConfirm();
      return true;
    }
    if (this.sortPanelVisible) {
      this.sortPanelVisible = false;
      return true;
    }
    if (this.downloadLabelEditDialogVisible) {
      this.downloadLabelEditDialogVisible = false;
      return true;
    }
    if (this.defaultDownloadLabelDialogVisible) {
      this.defaultDownloadLabelDialogVisible = false;
      return true;
    }
    if (this.moveDownloadLabelDialogVisible) {
      this.moveDownloadLabelDialogVisible = false;
      return true;
    }
    if (this.downloadLabelManagerVisible) {
      this.closeDownloadLabelManager();
      return true;
    }
    if (this.downloadLabelDrawerVisible) {
      this.closeDownloadLabelDrawer();
      return true;
    }
    if (this.statusFilterPanelVisible) {
      this.closeDownloadStatusPanel();
      return true;
    }
    if (this.advancedPanelVisible) {
      this.closeAdvancedPanel();
      return true;
    }
    if (this.downloadJumpPanelVisible) {
      this.downloadJumpPanelVisible = false;
      return true;
    }
    if (this.showReader) {
      this.closeEmbeddedReader();
      return true;
    }
    if (this.useSplitLayout() && this.activeSplitPane === SPLIT_PANE_FOCUS_RIGHT && this.showDetail) {
      if (runDetailBackHandler()) {
        return true;
      }
      this.closeDetail();
      return true;
    }
    if (this.downloadSelectionCount() > 0) {
      this.clearDownloadSelection();
      return true;
    }
    if (this.searchBarVisible) {
      this.closeDownloadSearchBar();
      return true;
    }
    if (this.showTagSearch) {
      this.closeTagSearch();
      return true;
    }
    if (this.showDetail) {
      if (runDetailBackHandler()) {
        return true;
      }
      this.closeDetail();
      return true;
    }
    return false;
  }

  private resetToTopLevel(): void {
    if (this.showReader) {
      leaveEmbeddedReaderFullscreen();
    }
    this.clearDownloadSelection();
    this.searchBarVisible = false;
    this.advancedPanelVisible = false;
    this.downloadActionsExpanded = false;
    this.statusFilterPanelVisible = false;
    this.sortPanelVisible = false;
    this.downloadLabelDrawerVisible = false;
    this.downloadLabelDrawerOffsetX = SIDE_PANEL_WIDTH;
    this.downloadLabelDrawerOverlayOpacity = 0;
    this.downloadLabelManagerVisible = false;
    this.defaultDownloadLabelDialogVisible = false;
    this.moveDownloadLabelDialogVisible = false;
    this.downloadLabelEditDialogVisible = false;
    this.downloadJumpPanelVisible = false;
    this.showTagSearch = false;
    this.showReader = false;
    this.showDetail = false;
    this.activeSplitPane = SPLIT_PANE_FOCUS_LEFT;
    this.restoreDetailWithFade = false;
    this.syncDownloadContentWidthForCurrentLayout();
    this.detailLink = createEmptyGalleryDetailLink();
    this.detail = createEmptyDetail();
    this.detailRequestUrl = '';
    this.tagSearchTitle = 'Search';
    this.tagSearchKeyword = '';
    this.tagSearchMode = ListMode.Tag;
    this.tagSearchCategory = GalleryCategory.None;
    this.tagSearchImagePath = '';
    this.tagSearchCoverSource = undefined;
    this.tagSearchImageUseSimilarity = false;
    this.tagSearchImageOnlyCovers = false;
    this.tagSearchImageShowExpunged = false;
    this.restoreBackHandler();
    this.clearNavigationCache();
  }

  private toggleAdvancedPanel(): void {
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseInOut }, () => {
      this.advancedPanelVisible = !this.advancedPanelVisible;
    });
  }

  private closeAdvancedPanel(): void {
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseInOut }, () => {
      this.advancedPanelVisible = false;
    });
  }

  private restoreNavigationCache(): void {
    if (downloadNavigationCache === null) {
      return;
    }
    const cache = downloadNavigationCache;
    this.showDetail = cache.showDetail;
    this.activeSplitPane = normalizeSplitPaneFocus(cache.activeSplitPane, cache.showDetail);
    this.restoreDetailWithFade = cache.showDetail && shouldFadeRestoredRightPane();
    this.detailLink = cloneDownloadDetailLink(cache.detailLink);
    this.detail = cloneGalleryDetail(cache.detail);
    this.detailRequestUrl = cache.detailRequestUrl;
    this.localDetailGid = cache.localDetailGid === undefined ? -1 : cache.localDetailGid;
    this.showTagSearch = cache.showTagSearch;
    this.tagSearchTitle = cache.tagSearchTitle;
    this.tagSearchKeyword = cache.tagSearchKeyword;
    this.tagSearchMode = cache.tagSearchMode;
    this.tagSearchCategory = cache.tagSearchCategory === undefined ? GalleryCategory.None : cache.tagSearchCategory;
    this.tagSearchImagePath = cache.tagSearchImagePath;
    this.tagSearchCoverSource = cache.tagSearchCoverSource;
    this.tagSearchImageUseSimilarity = cache.tagSearchImageUseSimilarity;
    this.tagSearchImageOnlyCovers = cache.tagSearchImageOnlyCovers;
    this.tagSearchImageShowExpunged = cache.tagSearchImageShowExpunged;
  }

  private saveNavigationCache(): void {
    downloadNavigationCache = {
      activeSplitPane: this.activeSplitPane,
      showDetail: this.showDetail,
      restoreDetailWithFade: this.restoreDetailWithFade,
      detailLink: cloneDownloadDetailLink(this.detailLink),
      detail: cloneGalleryDetail(this.detail),
      detailRequestUrl: this.detailRequestUrl,
      localDetailGid: this.localDetailGid,
      showTagSearch: this.showTagSearch,
      tagSearchTitle: this.tagSearchTitle,
      tagSearchKeyword: this.tagSearchKeyword,
      tagSearchMode: this.tagSearchMode,
      tagSearchCategory: this.tagSearchCategory,
      tagSearchImagePath: this.tagSearchImagePath,
      tagSearchCoverSource: this.tagSearchCoverSource,
      tagSearchImageUseSimilarity: this.tagSearchImageUseSimilarity,
      tagSearchImageOnlyCovers: this.tagSearchImageOnlyCovers,
      tagSearchImageShowExpunged: this.tagSearchImageShowExpunged
    };
  }

  private clearNavigationCache(): void {
    downloadNavigationCache = null;
  }

  private clearDownloadSelection(): void {
    this.selectedDownloadGids = '';
    this.downloadActionsExpanded = false;
  }

  private statusBarVp(): number {
    return this.getUIContext().px2vp(this.statusBarHeightPx);
  }

  private floatingToolbarHeight(): number {
    return this.statusBarVp() + uiAdaptiveToolbarHeight(this.downloadContentWidth);
  }

  private downloadContentStartOffset(): number {
    return galleryListTopInset(this.floatingToolbarHeight());
  }

  private downloadQueueCounts(): number[] {
    let downloading = 0;
    let waiting = 0;
    let done = 0;
    let total = 0;
    let speed = 0;
    for (let i = 0; i < this.items.length; i++) {
      const item = this.items[i];
      const display = downloadDisplayState(item);
      if (display !== DownloadDisplayState.Active && display !== DownloadDisplayState.Queued) {
        continue;
      }
      if (display === DownloadDisplayState.Active) {
        downloading++;
        speed += Math.max(0, item.speed);
      } else {
        waiting++;
      }
      const itemTotal = item.total > 0 ? item.total : item.pages;
      done += Math.max(0, item.finished);
      total += Math.max(0, itemTotal);
    }
    return [downloading, waiting, done, total, speed];
  }

  // 队列从「有活动」回到「空闲」时，用这一轮的状态差值弹一次汇总，避免逐条失败刷屏。
  private reportQueueSettledIfNeeded(): void {
    const counts = this.downloadQueueCounts();
    const active = counts[0] + counts[1] > 0;
    let failed = 0;
    let finished = 0;
    for (let i = 0; i < this.items.length; i++) {
      const display = downloadDisplayState(this.items[i]);
      if (display === DownloadDisplayState.Failed) {
        failed++;
      } else if (display === DownloadDisplayState.Done) {
        finished++;
      }
    }
    if (active && !this.lastQueueActive) {
      this.runStartFailed = failed;
      this.runStartFinished = finished;
      this.runFailureReasons.clear();
      this.suppressSettleReport = false;
    } else if (!active && this.lastQueueActive) {
      const newFailed = failed - this.runStartFailed;
      const newFinished = finished - this.runStartFinished;
      if (!this.suppressSettleReport && (newFailed > 0 || newFinished > 0)) {
        // 末条失败的原因在其 setState 之后才 publish，稍等一拍再取，避免漏掉最后一条。
        setTimeout(() => {
          this.showSettleSummary(newFinished, newFailed);
        }, 80);
      }
    }
    this.lastQueueActive = active;
  }

  private showSettleSummary(finished: number, failed: number): void {
    const parts: string[] = [];
    if (finished > 0) {
      parts.push(uiText('Download completed') + ' ' + finished.toString());
    }
    if (failed > 0) {
      parts.push(uiText('Failed') + ' ' + failed.toString());
    }
    this.settleSummaryTitle = parts.join(' · ');
    const lines: string[] = [];
    this.runFailureReasons.forEach((count: number, key: string) => {
      lines.push(uiText(key) + ' ×' + count.toString());
    });
    this.settleSummaryLines = lines;
    this.settleSummaryVisible = true;
    setTimeout(() => {
      this.getUIContext().animateTo({ duration: 160, curve: Curve.EaseOut }, () => {
        this.settleSummaryVisible = false;
      });
    }, 4200);
  }

  private downloadQueueSummary(): string {
    const counts = this.downloadQueueCounts();
    const parts: string[] = [];
    if (counts[0] > 0) {
      parts.push(uiText('Downloading') + ' ' + counts[0].toString());
    }
    if (counts[1] > 0) {
      parts.push(uiText('Waiting') + ' ' + counts[1].toString());
    }
    return parts.join(' · ');
  }

  private downloadQueueProgress(): number {
    const counts = this.downloadQueueCounts();
    if (counts[3] <= 0) {
      return 0;
    }
    return Math.max(0, Math.min(100, Math.round(counts[2] * 100 / counts[3])));
  }

  private downloadQueueSpeedText(): string {
    const counts = this.downloadQueueCounts();
    return counts[4] > 0 ? downloadSizeText(counts[4]) + '/s' : '';
  }

  // 下载行上的进度文案：完成打勾，未完成显示「已下/总数」，其余仍显示阅读进度。
  private downloadRowProgressLabel(item: DownloadInfo): string {
    const display = downloadDisplayState(item);
    if (display === DownloadDisplayState.Missing) {
      return uiText('Files missing');
    }
    if (display === DownloadDisplayState.Done) {
      const pageTotal = item.total > 0 ? item.total : item.pages;
      // 已完成但页数不满时按真实值显示（129/139 P），不能报满页数。
      // F-262：finished 可能是历史虚标值，缺页数以 downloadMissingPages（含 missingPages 字段）为准。
      const missing = this.downloadMissingPages(item);
      if (pageTotal > 0 && missing > 0) {
        return Math.max(0, pageTotal - missing).toString() + '/' + pageTotal.toString() + ' P';
      }
      // F-137：完成态只报页数，完成勾由列表行的 downloadedBadge 统一负责——
      // 旧实现 label 自带 '✓' 与 badge 的勾叠成双勾（用户复现的「两个√」）。
      return pageTotal > 0 ? pageTotal.toString() + ' P' : '';
    }
    if (display === DownloadDisplayState.Queued || display === DownloadDisplayState.Active ||
      display === DownloadDisplayState.Failed) {
      const total = item.total > 0 ? item.total : item.pages;
      if (total <= 0) {
        return '';
      }
      // F-174：本地没有文件时（含跨机迁移残留的无效路径），finished 是别的
      // 机器的历史数据——显示 0/Y（本机未看过），数据不动。
      if (isLocalDataAbsent(item)) {
        return '0/' + total.toString();
      }
      return Math.max(0, item.finished).toString() + '/' + total.toString();
    }
    return '';
  }

  // 已完成的记录里还差多少页（0 表示完整）。旧记录没有 missingPages 字段，
  // 一律按 total - finished 计算，保证存量数据也能立刻显示真实缺页。
  private downloadMissingPages(item: DownloadInfo): number {
    if (item.state !== DownloadState.Finish) {
      return 0;
    }
    const total = item.total > 0 ? item.total : item.pages;
    if (total <= 0) {
      return 0;
    }
    // F-262：finished 可能被旧逻辑虚标成 total（目录张数覆盖过页数），只按 total-finished
    // 算会把缺页算成 0。取两者较大值：missingPages 是下载器如实记下的缺页数。
    return Math.max(Math.max(0, item.missingPages ?? 0), Math.max(0, total - item.finished));
  }

  private downloadListViewportHeight(): number {
    return galleryListViewportHeight(this.viewportHeight);
  }

  private advancedPanelMaxHeight(): number {
    if (this.viewportHeight <= 0) {
      return 520;
    }
    return Math.max(360, this.viewportHeight - this.floatingToolbarHeight() - 28);
  }

  private downloadToolActionsMaxHeight(): number {
    const reservedTop = this.statusBarVp() + uiAdaptiveToolbarHeight(this.downloadContentWidth) + 8;
    const reservedBottom = APP_DOCK_FAB_RESERVE + this.bottomAvoidHeight;
    return floatingActionAvailableHeight(this.viewportHeight, reservedTop, reservedBottom);
  }

  onHoldingHandSettingChanged(): void {
    this.floatingActionSideController.syncFromSettings();
  }

  // F-264：presence 异步复核改动了判定结果，让可见行按新状态重算。
  onLocalPresenceRevisionChange(): void {
    this.scheduleDownloadRowsRefresh();
  }

  private restoreEmbeddedContinuationIfPresent(): void {
    const pending = peekPendingContinuationSnapshot();
    if (pending === null || pending.kind !== 'embedded_reader' ||
      pending.route !== GalleryRoute.Downloads.toString() || pending.readerSession === undefined) {
      return;
    }
    const session = pending.readerSession;
    if (session.detail.gid <= 0 || session.detail.token.length === 0) {
      return;
    }
    readerSessionStore.setSession(session);
    this.detail = cloneGalleryDetail(session.detail);
    this.detailLink = createGalleryDetailLink(session.detail.gid, session.detail.token,
      session.detail.title, session.site, session.detailRequestUrl);
    this.detailRequestUrl = session.detailRequestUrl;
    this.statusText = session.statusText;
    this.showDetail = true;
    this.showReader = true;
    takePendingContinuationSnapshot();
  }

  onFloatingActionSideSettingChanged(): void {
    this.floatingActionSideController.handleManualSettingChanged();
  }

  private animateFloatingActionSide(side: string): void {
    if (side === this.floatingActionSide) {
      return;
    }
    // 与画廊工具栏使用同一停靠动效，连续换手时继承当前动画速度。
    this.getUIContext().animateTo({ curve: curves.springMotion(0.35, 1) }, () => {
      this.floatingActionSide = side;
    });
  }

  private updateToolbarForScrollFrame(scrollOffset: number): number {
    // 顶栏常驻，不再跟随滚动位移。
    return scrollOffset;
  }

  private loadDownloads(): void {
    const context = getAbilityContext();
    if (context === undefined) {
      this.items = ehDownloadStore.getItems();
      this.downloadProjection.clearKeys();
      this.syncDownloadCardStates();
      this.refreshDownloadRows();
      return;
    }

    ehDownloadStore.ensureLoaded(context).then(() => {
      this.refreshDownloadRows();
      this.statusText = this.items.length.toString() + ' download items';
      this.backfillLocalGalleryPages(context);
      if (ehDownloadManager.hasWaitingDownloads()) {
        this.startGlobalDownloadQueue();
      }
    }).catch((error: Error) => {
      this.statusText = 'Download load failed: ' + error.message;
      this.items = ehDownloadStore.getItems();
      this.downloadProjection.clearKeys();
      this.syncDownloadCardStates();
      this.refreshDownloadRows();
    });
  }

  private persistDownloads(): void {
    const context = getAbilityContext();
    if (context === undefined) {
      return;
    }
    ehDownloadStore.save(context).catch((error: Error) => {
      this.statusText = 'Download save failed: ' + error.message;
    });
  }

  private showFloatingStatus(message: string, durationMs: number = 2200): void {
    this.statusText = message;
    showRaisedToast(this.getUIContext(), uiStatusText(message), durationMs);
  }

  private prepareDownloadBrowsePosition(): void {
    const context = getAbilityContext();
    if (context === undefined) {
      return;
    }
    ehBrowsePositionStore.ensureLoaded(context).then(() => {
      const position = ehBrowsePositionStore.getDownloadPosition();
      this.downloadScrollOffset = position.offset;
      this.downloadFirstVisibleIndex = position.anchorIndex;
      this.downloadBrowsePositionLoaded = true;
      this.restoreDownloadScrollOffset();
    }).catch(() => {});
  }

  private openDownloadLabelDrawer(): void {
    if (this.downloadLabelDrawerVisible) {
      return;
    }
    this.downloadActionsExpanded = false;
    this.downloadLabelDrawerVisible = true;
    this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseOut }, () => {
      this.downloadLabelDrawerOffsetX = 0;
      this.downloadLabelDrawerOverlayOpacity = 0.45;
    });
  }

  private closeDownloadLabelDrawer(): void {
    if (!this.downloadLabelDrawerVisible) {
      return;
    }
    this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseIn }, () => {
      this.downloadLabelDrawerOffsetX = SIDE_PANEL_WIDTH;
      this.downloadLabelDrawerOverlayOpacity = 0;
    });
    setTimeout(() => {
      if (this.downloadLabelDrawerOffsetX > SIDE_PANEL_WIDTH - 40) {
        this.downloadLabelDrawerVisible = false;
      }
    }, 220);
  }

  private downloadLabelDrawerLeft(): number {
    return sidePanelLeft(this.downloadListOverlayWidth(), this.windowContentWidthVp());
  }

  private downloadListOverlayWidth(): number {
    return this.useSplitLayout() ? this.splitListPaneWidth() : this.availableSceneWidth();
  }

  private downloadSideOverlayWidth(): number {
    return this.useSplitLayout() ? this.splitSidePaneWidth() : this.availableSceneWidth();
  }

  private downloadSideOverlayLeft(): number {
    return this.useSplitLayout() ? this.splitListPaneWidth() + 1 : 0;
  }

  private handleOpenDownloadLabelDrawerPan(event: GestureEvent | undefined): void {
    if (this.downloadLabelDrawerVisible || this.showReader || this.showTagSearch) {
      return;
    }
    if (shouldOpenSidePanel(event)) {
      this.openDownloadLabelDrawer();
    }
  }

  private selectDownloadLabel(label: string): void {
    this.selectedDownloadLabel = label;
    this.downloadJumpPageIndex = 0;
    this.downloadScrollOffset = 0;
    this.guardPositionWrites();
    this.refreshDownloadRows();
    this.closeDownloadLabelDrawer();
  }

  private openDefaultDownloadLabelDialog(): void {
    this.closeDownloadLabelDrawer();
    this.defaultDownloadLabelDialogVisible = true;
  }

  private selectDefaultDownloadLabel(label: string): void {
    saveDefaultDownloadLabelChoice(label === DOWNLOAD_LABEL_OPTION_ASK ? DOWNLOAD_LABEL_OPTION_ASK : label);
    this.defaultDownloadLabelDialogVisible = false;
    this.showFloatingStatus('Default download label updated');
  }

  private openDownloadLabelManager(): void {
    this.closeDownloadLabelDrawer();
    this.downloadLabelManagerVisible = true;
    this.activeSplitPane = SPLIT_PANE_FOCUS_RIGHT;
    this.syncDownloadContentWidthForCurrentLayout();
  }

  private closeDownloadLabelManager(): void {
    this.downloadLabelManagerVisible = false;
    this.activeSplitPane = this.showDetail ? SPLIT_PANE_FOCUS_RIGHT : SPLIT_PANE_FOCUS_LEFT;
    this.syncDownloadContentWidthForCurrentLayout();
  }

  private openAddDownloadLabel(): void {
    this.downloadLabelEditValue = '';
    this.downloadLabelEditDialogVisible = true;
  }

  private renameDownloadLabel(label: string, rawValue: string): void {
    const value = rawValue.trim();
    if (value.length === 0) {
      this.showFloatingStatus('Label name cannot be empty');
      return;
    }
    if (value === label) {
      return;
    }
    const selectedWasEditing = this.selectedDownloadLabel === label;
    const defaultWasEditing = defaultDownloadLabelChoice() === label;
    if (!ehDownloadStore.renameLabel(label, value)) {
      this.showFloatingStatus('Download label already exists');
      return;
    }
    if (selectedWasEditing) {
      this.selectedDownloadLabel = value;
    }
    if (defaultWasEditing) {
      saveDefaultDownloadLabelChoice(value);
    }
    this.persistDownloads();
  }

  private confirmDownloadLabelEdit(): void {
    const value = this.downloadLabelEditValue.trim();
    if (value.length === 0) {
      this.showFloatingStatus('Label name cannot be empty');
      return;
    }
    if (!ehDownloadStore.addLabel(value)) {
      this.showFloatingStatus('Download label already exists');
      return;
    }
    this.downloadLabelEditDialogVisible = false;
    this.persistDownloads();
  }

  private moveDownloadLabel(from: number, to: number): void {
    if (ehDownloadStore.moveLabel(from, to)) {
      this.persistDownloads();
    }
  }

  // ---- 自绘确认层 ----
  private askConfirm(kind: string, title: string, message: string, primary: string,
    secondary: string, danger: boolean, withCancel: boolean): void {
    this.askKind = kind;
    this.askTitle = title;
    this.askMessage = message;
    this.askPrimaryLabel = primary;
    this.askSecondaryLabel = secondary;
    this.askDanger = danger;
    this.askWithCancel = withCancel;
    this.askVisible = true;
  }

  private dismissAsk(): void {
    const kind = this.askKind;
    this.askVisible = false;
    this.askKind = '';
    this.askTextPayload = '';
    this.askPaths = [];
    this.askContinue = null;
    if (kind === 'removeLocalGallery') {
      this.deleteConfirmationDialogOpen = false;
    }
    if (kind === 'mobileData') {
      this.cellularWarningDialogOpen = false;
    }
  }

  private runAskPrimary(): void {
    const kind = this.askKind;
    const text = this.askTextPayload;
    const paths = this.askPaths;
    const cont = this.askContinue;
    this.dismissAsk();
    if (kind === 'deleteLabel') {
      this.applyDeleteDownloadLabel(text);
    } else if (kind === 'mobileData') {
      confirmCellularNetworkWarningForSession();
      if (cont !== null) {
        cont();
      }
    } else if (kind === 'clearFailed') {
      this.applyClearFailedDownloads();
    } else if (kind === 'removeLocalGallery') {
      this.applyRemoveLocalGalleryByGid(text);
    } else if (kind === 'zipDelete') {
      const removed = ehDownloadFileStore.removeFiles(paths);
      this.showFloatingStatus('Deleted processed ZIP archives: ' + removed.toString());
    }
  }

  private runAskSecondary(): void {
    const kind = this.askKind;
    const text = this.askTextPayload;
    this.dismissAsk();
    if (kind === 'mobileData') {
      this.statusText = 'Download waits for Wi-Fi or confirmation';
    } else if (kind === 'removeLocalGallery') {
      // 只删列表记录，本地文件保留（用户可重新扫描登记回来）。
      const gid = Number.parseInt(text);
      if (!Number.isNaN(gid)) {
        ehDownloadStore.removeGallery(gid);
        invalidateLocalPresence(gid);
        this.persistDownloads();
        this.closeDetail();
        this.showFloatingStatus('Removed 1 record (files kept)');
      }
    }
  }

  private runAskCancel(): void {
    const kind = this.askKind;
    this.dismissAsk();
    if (kind === 'mobileData') {
      this.statusText = 'Download waits for Wi-Fi or confirmation';
    }
  }

  private applyDeleteDownloadLabel(label: string): void {
    const wasDefault = defaultDownloadLabelChoice() === label;
    ehDownloadStore.removeLabel(label);
    if (this.selectedDownloadLabel === label) {
      this.selectedDownloadLabel = DOWNLOAD_LABEL_FILTER_ALL;
    }
    if (wasDefault) {
      saveDefaultDownloadLabelChoice(DOWNLOAD_LABEL_OPTION_ASK);
    }
    this.persistDownloads();
  }

  private applyClearFailedDownloads(): void {
    const failed = collectFailedDownloads(this.items);
    for (let i = 0; i < failed.length; i++) {
      this.removeItem(failed[i]);
    }
    this.clearDownloadSelection();
    this.showFloatingStatus('Cleared ' + failed.length.toString() + ' failed downloads');
  }

  private applyRemoveLocalGalleryByGid(gidText: string): void {
    const gid = Number.parseInt(gidText);
    let target: DownloadInfo | null = null;
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].gid === gid) {
        target = this.items[i];
        break;
      }
    }
    this.closeDetail();
    if (target !== null) {
      this.removeItem(target);
      this.showFloatingStatus('Removed 1 local gallery');
    }
  }

  private confirmDeleteDownloadLabel(label: string): void {
    const count = ehDownloadStore.labelItemCount(label);
    this.askTextPayload = label;
    this.askConfirm('deleteLabel', uiText('Delete label'),
      uiText('Downloads in this label will be moved to Default') + ' (' + count.toString() + ')',
      uiText('Delete'), '', true, true);
  }

  private openMoveSelectedDownloadLabel(): void {
    this.downloadActionsExpanded = false;
    this.moveDownloadLabelDialogVisible = true;
  }

  private moveSelectedDownloadsToLabel(label: string): void {
    const selected = this.selectedDownloadItems();
    const gids: number[] = [];
    for (let i = 0; i < selected.length; i++) {
      gids.push(selected[i].gid);
    }
    const changed = ehDownloadStore.setLabels(gids, label);
    this.moveDownloadLabelDialogVisible = false;
    this.clearDownloadSelection();
    this.persistDownloads();
    this.showFloatingStatus('Moved downloads to label: ' + changed.toString());
  }

  private showBlockingBusy(message: string): void {
    this.blockingBusyMessage = message;
    this.blockingBusyProgressText = '';
    this.blockingBusyIsDone = false;
    this.blockingBusyVisible = true;
  }

  // 扫描/对账完成：不关弹窗，进度内容原地刷新为结果（F-134 弹窗标准）。
  private showBlockingDone(message: string): void {
    this.blockingBusyMessage = message;
    this.blockingBusyProgressText = '';
    this.blockingBusyIsDone = true;
    this.blockingBusyVisible = true;
  }

  private hideBlockingBusy(): void {
    this.blockingBusyVisible = false;
    this.blockingBusyMessage = 'Loading...';
    this.blockingBusyProgressText = '';
    this.blockingBusyIsDone = false;
  }

  // 弹窗出现后先让首帧上屏再开重活（F-134）：否则扫描/对账一进来就同步 IO，
  // 圆圈动画停在第一帧，用户看到的是「卡了一会才动」。
  private async yieldUiBeforeWork(): Promise<void> {
    await new Promise<void>((resolve: () => void) => {
      setTimeout(resolve, 80);
    });
  }

  private computeVisibleDownloadItems(revision: number): Promise<DownloadInfo[] | undefined> {
    const statusFilters = this.statusFilters.slice();
    const label = this.selectedDownloadLabel;
    const category = this.categoryFilter;
    const mode = this.sortMode;
    const options = this.downloadSearchOptions();
    const query = this.query;
    return this.downloadProjection.project(this.items, mode, revision, (chunk: DownloadInfo[]): DownloadInfo[] => {
      const candidates = filterDownloadItems(chunk, '', statusFilters, label, mode,
        category, false);
      return candidates.filter((item: DownloadInfo): boolean => galleryMatchesLocalSearch(item, query, options));
    });
  }

  private applyDownloadSort(value: string): void {
    this.sortMode = normalizeDownloadSortMode(value);
    this.sortPanelVisible = false;
    this.downloadJumpPageIndex = 0;
    this.downloadScrollOffset = 0;
    this.cardScrollAnchor.clear();
    this.downloadFirstVisibleIndex = 0;
    this.toolbarOffsetY = 0;
    // F-161：切排序后列表归顶，但持久位置不冲零（用户搜索/切详情返回要能恢复）。
    this.guardPositionWrites();
    // 关键：旧流程在数据还没换完时 scrollTo(0)，新数据一到 List 又把旧偏移带回来，
    // 结果是「换了排序却停在原偏移」；随后进详情返回再叠加一次旧偏移，跳到别的条目。
    // 改为等投影结果落地后再归顶，并把持久位置直接写成「第一条 + 0 偏移」。
    this.pendingSortScrollToTop = true;
    this.refreshDownloadRows(() => {
      this.finishSortScrollToTop();
    });
    appSettingsStore.setValue(DOWNLOAD_SORT_SETTING_KEY, this.sortMode);
    const context = getAbilityContext();
    if (context !== undefined) {
      appSettingsStore.save(context).catch(() => {});
    }
  }

  private finishSortScrollToTop(): void {
    if (!this.pendingSortScrollToTop) {
      return;
    }
    this.pendingSortScrollToTop = false;
    this.guardPositionWrites();
    this.downloadBrowsePositionRestored = true;
    this.restoringDownloadBrowsePosition = true;
    const firstGid = this.visibleItems.length > 0 ? this.visibleItems[0].gid.toString() : '';
    ehBrowsePositionStore.updateDownloadPosition(firstGid, 0, 0);
    ehBrowsePositionStore.flush();
    this.downloadScrollOffset = 0;
    this.downloadFirstVisibleIndex = 0;
    setTimeout(() => {
      try {
        this.downloadScroller.scrollTo({ xOffset: 0, yOffset: 0 });
      } catch (_error) {
      }
    }, 0);
    setTimeout(() => {
      this.restoringDownloadBrowsePosition = false;
    }, 500);
  }

  private downloadSearchOptions(): LocalGallerySearchOptions {
    return {
      mode: this.searchMode,
      category: this.searchCategory,
      advancedEnabled: this.advancedSearchEnabled,
      advancedPanelOpened: this.advancedPanelVisible || this.advancedSearchEnabled || this.searchCategory !== GalleryCategory.None ||
        this.minRating > 0,
      advanceSearch: this.advanceSearch,
      minRating: this.minRating
    };
  }

  private applyDownloadSearch(): void {
    this.query = normalizeSubmittedSearchKeyword(this.query);
    this.searchSubmitted = true;
    this.downloadJumpPageIndex = 0;
    this.downloadScrollOffset = 0;
    this.guardPositionWrites();
    // 下载页是本地过滤，没有网络请求可失败：把「过滤真的跑完且有命中」
    // 当作成功边界，避免把点错的空词写进历史。
    const submitted = this.query;
    this.refreshDownloadRows((items: DownloadInfo[]) => {
      if (submitted.length > 0 && items.length > 0) {
        recordSearchHistory(submitted);
      }
    });
  }

  private openDownloadSearchSuggestions(): void {
    this.searchSubmitted = false;
    this.downloadJumpPageIndex = 0;
    this.refreshSearchSuggestions();
  }

  private openDownloadSearchBar(): void {
    this.searchBarVisible = true;
    this.openDownloadSearchSuggestions();
  }

  private closeDownloadSearchBar(): void {
    this.searchBarVisible = false;
    this.searchSubmitted = true;
    this.advancedPanelVisible = false;
    this.clearDownloadSearchFilters();
    this.downloadJumpPageIndex = 0;
    this.refreshDownloadRows();
    // F-161 遗留：退出搜索后列表重建、滚动位置丢失——按持久 anchor 恢复
    // 到搜索前拉动位置（用户回顶部用状态栏/dock，退出搜索不抢）。
    this.downloadBrowsePositionRestored = false;
    // F-195：一次 150ms 的恢复经常赶在「列表数据/位置存储」就绪之前，恢复被跳过，
    // 结果回到顶部。改成最多重试 8 次（约 1.6 秒），成功即停。
    this.scheduleDownloadScrollRestore(8);
  }

  private showDownloadStatusHint(): void {
    this.showStatusHint(uiText('Current status filter') + ': ' + this.downloadStatusSummary(this.statusFilters), 1500);
  }

  private showStatusHint(message: string, durationMs: number = 1500): void {
    this.statusHintText = message;
    this.statusHintVisible = true;
    setTimeout(() => {
      this.getUIContext().animateTo({ duration: 160, curve: Curve.EaseOut }, () => {
        this.statusHintVisible = false;
      });
    }, durationMs);
  }

  private downloadStatusSummary(statuses: string[]): string {
    if (statuses.length === DOWNLOAD_STATUS_FILTER_OPTIONS.length) {
      return uiText('All');
    }
    if (statuses.length === 0) {
      return '—';
    }
    const labels: string[] = [];
    for (let i = 0; i < DOWNLOAD_STATUS_FILTER_OPTIONS.length; i++) {
      const status = DOWNLOAD_STATUS_FILTER_OPTIONS[i];
      if (statuses.indexOf(status) >= 0) {
        labels.push(uiText(status));
      }
    }
    return labels.join(', ');
  }

  private openDownloadStatusPanel(): void {
    this.downloadActionsExpanded = false;
    this.downloadJumpPanelVisible = false;
    this.statusFilterDraft = this.statusFilters.slice();
    this.statusFilterPanelVisible = true;
  }

  private closeDownloadStatusPanel(): void {
    this.statusFilterPanelVisible = false;
  }

  private applyDownloadStatusFilter(): void {
    this.statusFilters = this.statusFilterDraft.slice();
    this.statusFilterPanelVisible = false;
    this.downloadJumpPageIndex = 0;
    this.downloadScrollOffset = 0;
    this.refreshDownloadRows();
    this.showDownloadStatusHint();
  }

  private clearDownloadSearchFilters(): void {
    this.query = '';
    this.searchMode = ListMode.Normal;
    this.searchCategory = GalleryCategory.None;
    this.advancedSearchEnabled = false;
    this.advanceSearch = DEFAULT_ADVANCE_SEARCH;
    this.minRating = -1;
    this.selectedTagNamespaces = [];
    this.refreshSearchSuggestions([]);
  }

  private updateDownloadKeyword(value: string): void {
    this.query = value;
    this.searchSubmitted = false;
    this.downloadJumpPageIndex = 0;
    this.refreshSearchSuggestions();
    this.refreshDownloadRows();
  }

  private refreshSearchSuggestions(namespaces: string[] = this.selectedTagNamespaces): void {
    this.searchSuggestionItems = buildSearchSuggestions(this.query, 0, namespaces);
    this.searchSuggestionRevision++;
  }

  private selectedTagNamespaceKey(): string {
    return sortedStringKey(this.selectedTagNamespaces);
  }

  private toggleTagNamespace(namespace: string): void {
    const next = toggleStringValue(this.selectedTagNamespaces, namespace);
    this.selectedTagNamespaces = next;
    this.refreshSearchSuggestions(next);
  }

  private applySearchSuggestion(suggestion: SearchSuggestionItem): void {
    if (suggestion.kind === 'tag') {
      this.updateDownloadKeyword(applyTagSuggestionToKeyword(this.query, suggestion.query, suggestion.namespace));
      this.searchMode = ListMode.Tag;
      return;
    }
    this.updateDownloadKeyword(suggestion.query);
  }

  private downloadJumpTotalPages(): number {
    const count = this.visibleItems.length;
    return count <= 0 ? 0 : Math.ceil(count / DOWNLOAD_JUMP_PAGE_SIZE);
  }

  private syncDownloadJumpDraft(): void {
    const total = this.downloadJumpTotalPages();
    const safeIndex = total > 0 ? Math.max(0, Math.min(this.downloadJumpPageIndex, total - 1)) : 0;
    this.downloadJumpPageIndex = safeIndex;
    this.downloadJumpDraft = (safeIndex + 1).toString();
  }

  private openDownloadJumpPanel(): void {
    if (this.downloadJumpTotalPages() <= 1) {
      this.statusText = 'No other page to jump to';
      return;
    }
    this.downloadActionsExpanded = false;
    this.syncDownloadJumpDraft();
    this.downloadJumpPanelVisible = true;
  }

  private closeDownloadJumpPanel(): void {
    this.downloadJumpPanelVisible = false;
  }

  private submitDownloadJump(): void {
    const parsed = Number.parseInt(this.downloadJumpDraft);
    const total = this.downloadJumpTotalPages();
    if (Number.isNaN(parsed) || parsed <= 0 || total <= 0) {
      this.syncDownloadJumpDraft();
      return;
    }
    const targetPage = Math.max(1, Math.min(parsed, total));
    const targetItemIndex = (targetPage - 1) * DOWNLOAD_JUMP_PAGE_SIZE;
    const rowIndex = Math.floor(targetItemIndex / Math.max(1, this.downloadColumnCount()));
    this.downloadJumpPageIndex = targetPage - 1;
    this.downloadJumpDraft = targetPage.toString();
    this.downloadScrollOffset = 0;
    this.toolbarOffsetY = 0;
    this.syncToolbarOffsetState();
    try {
      this.downloadScroller.scrollToIndex(rowIndex + 1);
      this.statusText = 'Page ' + targetPage.toString() + '/' + total.toString();
    } catch (error) {
      this.statusText = 'Jump failed: ' + String(error);
    }
  }

  private selectedKey(gid: number): string {
    return '|' + gid.toString() + '|';
  }

  private downloadSelectionCount(): number {
    // F-139：正常路径读 Set 缓存 O(1)；Set 缺失（测试 mock）降级字符串计数。
    // 内联且不用泛型字面量——测试把这五个方法体当 JS eval 提取。
    if (this.selectedGidSet === undefined || this.selectedGidSet === null) {
      if (this.selectedDownloadGids.length === 0) {
        return 0;
      }
      let count = 0;
      const parts = this.selectedDownloadGids.split('|');
      for (let i = 0; i < parts.length; i++) {
        if (parts[i].length > 0) {
          count++;
        }
      }
      return count;
    }
    if (this.selectionSyncRaw !== this.selectedDownloadGids) {
      this.selectionSyncRaw = this.selectedDownloadGids;
      this.selectedGidSet.clear();
      if (this.selectedDownloadGids.length > 0) {
        const parts = this.selectedDownloadGids.split('|');
        for (let i = 0; i < parts.length; i++) {
          if (parts[i].length > 0) {
            const parsed = Number.parseInt(parts[i]);
            if (!Number.isNaN(parsed)) {
              this.selectedGidSet.add(parsed);
            }
          }
        }
      }
    }
    return this.selectedGidSet.size;
  }

  private isDownloadSelected(gid: number): boolean {
    if (this.selectedGidSet === undefined || this.selectedGidSet === null) {
      // mock 降级：字符串直接 indexOf。
      return this.selectedDownloadGids.indexOf(this.selectedKey(gid)) >= 0;
    }
    if (this.selectionSyncRaw !== this.selectedDownloadGids) {
      this.downloadSelectionCount();
    }
    return this.selectedGidSet.has(gid);
  }

  private selectionSyncRaw: string = '\u0000init';



  private toggleDownloadSelection(gid: number): void {
    const key = this.selectedKey(gid);
    const selected = this.selectedDownloadGids;
    const removing = selected.indexOf(key) >= 0;
    const next = removing ? selected.replace(key, '|') : selected + key;
    const hasSelection = /\d/.test(next);
    this.selectedDownloadGids = hasSelection ? next : '';
    if (!removing || !hasSelection) {
      this.downloadActionsExpanded = hasSelection;
    }
    if (hasSelection) {
      const count = this.downloadSelectionCount();
      this.showStatusHint(uiText('Selected') + ' ' + count.toString() + ' ' + uiText('items'), 1400);
    }
  }

  // 缩略图直达阅读器、标题进详情页；选中态优先切换勾选。
  // 本地文件已完整（state=Finish，或 finished>=total 但被配额保护误标成 failed/wait）才直接读，
  // 否则进详情页（还没下完，没有本地文件可读）。
  private handleDownloadCardTap(item: DownloadInfo, readDirectly: boolean): void {
    if (this.downloadSelectionCount() > 0) {
      this.toggleDownloadSelection(item.gid);
      return;
    }
    // 本地图册和云端保持同一套手势：点缩略图直接读，点标题才进详情。
    if (this.isLocalOnlyItem(item)) {
      const localComplete = downloadDisplayState(item) === DownloadDisplayState.Done;
      if (readDirectly && localComplete) {
        const site = currentGallerySite();
        startDownloadReaderSession(item, site, EhUrl.getReferer(site), () => {
          this.showReader = true;
        });
        return;
      }
      if (readDirectly && !localComplete) {
        this.showStatusHint(uiText('Files missing'), 1800);
      }
      if (!this.splitLayoutCapable()) {
        const localWindowY = this.cardAreaByKey.get(item.gid.toString());
        if (localWindowY !== undefined) {
          this.cardScrollAnchor.capture(item.gid.toString(), this.downloadColumnCount(), localWindowY);
        }
      }
      this.openDetail(item);
      return;
    }
    // 文件缺失的项进度还停在满格，必须排除掉，否则会去读一个空目录。
    const complete = downloadDisplayState(item) === DownloadDisplayState.Done;
    if (readDirectly && complete) {
      const site = currentGallerySite();
      startDownloadReaderSession(item, site, EhUrl.getReferer(site), () => {
        this.showReader = true;
      });
      return;
    }
    if (!this.splitLayoutCapable()) {
      const windowY = this.cardAreaByKey.get(item.gid.toString());
      if (windowY !== undefined) {
        this.cardScrollAnchor.capture(item.gid.toString(), this.downloadColumnCount(), windowY);
      }
    }
    this.openDetail(item);
  }

  private downloadCardWindowY(area: Area): number {
    const value = area.globalPosition.y;
    return value === undefined ? Number.NaN : Number.parseFloat(value.toString());
  }

  private observeDownloadCardAnchor(item: DownloadInfo, area: Area): void {
    if (this.splitLayoutCapable()) {
      return;
    }
    const key = item.gid.toString();
    this.cardAreaByKey.set(key, this.downloadCardWindowY(area));
    this.cardScrollAnchor.observe(key, this.downloadColumnCount(),
      this.downloadCardWindowY(area), (deltaY: number) => {
        this.downloadScroller.scrollBy(0, deltaY);
        setTimeout(() => {
          this.rememberDownloadScrollOffset();
        }, 0);
      });
  }

  private splitLayoutCapable(): boolean {
    return splitPaneModeEnabled() && this.availableSceneWidth() >= SPLIT_PANE_BREAKPOINT && !this.showTagSearch;
  }

  private selectedDownloadItems(): DownloadInfo[] {
    const selected: DownloadInfo[] = [];
    for (let i = 0; i < this.items.length; i++) {
      if (this.isDownloadSelected(this.items[i].gid)) {
        selected.push(this.items[i]);
      }
    }
    return selected;
  }

  private selectAllVisibleDownloads(): void {
    if (this.visibleItems.length === 0) {
      this.statusText = 'No downloads to select';
      return;
    }
    // 已全选时要能反选：原来只做全选，再点一次什么都不变，用户以为按钮坏了。
    let allSelected = true;
    for (let i = 0; i < this.visibleItems.length; i++) {
      if (!this.isDownloadSelected(this.visibleItems[i].gid)) {
        allSelected = false;
        break;
      }
    }
    if (allSelected) {
      this.selectedDownloadGids = '';
      this.downloadActionsExpanded = false;
      this.statusText = 'Selection cleared';
      this.showStatusHint(uiText('Selection cleared'), 1800);
      return;
    }
    let selected = '';
    for (let i = 0; i < this.visibleItems.length; i++) {
      selected += this.selectedKey(this.visibleItems[i].gid);
    }
    this.selectedDownloadGids = selected;
    this.downloadActionsExpanded = true;
    const message = uiText('Selected') + ' ' + this.visibleItems.length.toString() + ' ' + uiText('items');
    this.statusText = message;
    this.showStatusHint(message, 1800);
  }

  private downloadCardPreferredWidth(): number {
    if (galleryListMode() === 'Thumb') {
      return galleryThumbnailPreferredColumnWidth();
    }
    return galleryDetailCardPreferredWidth();
  }

  private downloadCardGap(): number {
    return uiListGap();
  }

  private downloadContentPadding(): number {
    return galleryListHorizontalPadding(this.downloadContentWidth);
  }

  private downloadColumnCount(): number {
    return this.downloadColumnCountForWidth(this.downloadContentWidth);
  }

  private downloadColumnCountForWidth(width: number): number {
    const availableWidth = Math.max(0, width - this.downloadContentPadding() * 2);
    if (availableWidth <= 0 || Number.isNaN(availableWidth)) {
      return 1;
    }
    const preferred = this.downloadCardPreferredWidth();
    const gap = this.downloadCardGap();
    return galleryListColumnCount(width, preferred, gap);
  }

  private downloadWaterFlowColumnsTemplate(): string {
    return galleryListColumnsTemplate(this.downloadColumnCount());
  }

  private updateDownloadContentWidth(width: number): void {
    const normalizedWidth = Math.floor(width);
    if (normalizedWidth <= 0 || Number.isNaN(normalizedWidth) ||
      Math.abs(this.downloadContentWidth - normalizedWidth) < 1) {
      return;
    }
    this.downloadContentWidth = normalizedWidth;
  }

  private syncDownloadContentWidthFromWindow(): void {
    if (this.useSplitLayout()) {
      this.syncDownloadContentWidthForCurrentLayout();
      return;
    }
    this.updateDownloadContentWidth(mainContentWidthFallbackVp((value: number) => this.getUIContext().px2vp(value)));
  }

  private syncDownloadContentWidthForCurrentLayout(): void {
    const width = this.useSplitLayout() ? this.splitListPaneWidth() : this.availableSceneWidth();
    if (width >= 240) {
      this.updateDownloadContentWidth(width);
    }
  }

  private updateDownloadContentWidthFromArea(width: number): void {
    const targetWidth = this.useSplitLayout() ? this.splitListPaneWidth() : this.availableSceneWidth();
    this.updateDownloadContentWidth(targetWidth >= 240 ? targetWidth : width);
  }

  private updateSceneContentWidth(width: number): void {
    const normalized = Math.floor(width);
    if (normalized <= 0 || Number.isNaN(normalized) || Math.abs(this.sceneContentWidth - normalized) < 1) {
      return;
    }
    this.sceneContentWidth = normalized;
    rememberMainContentWidthVp(normalized);
    this.syncDownloadContentWidthForCurrentLayout();
    markCurrentRouteRightPane(this.useSplitLayout());
  }

  onSplitPaneRatioRevisionChange(): void {
    if (!this.splitDragging) {
      this.splitListRatio = splitPaneCurrentRatio();
      this.syncDownloadContentWidthForCurrentLayout();
    }
  }

  private useSplitLayout(): boolean {
    return splitPaneModeEnabled() && this.availableSceneWidth() >= SPLIT_PANE_BREAKPOINT &&
      (this.showDetail || this.downloadLabelManagerVisible) && !this.showTagSearch;
  }

  private handleDownloadListDidScroll(): void {
    const yOffset = this.readDownloadScrollOffset();
    if (yOffset === undefined) {
      return;
    }
    markGalleryListScrolling();
    this.reportChromeForScroll(yOffset);
    this.rememberDownloadScrollOffset(yOffset);
  }

  // 底坞收起：向下滚隐藏，向上滚或回到顶部恢复；回滚后的惯性抖动不再把它带走。
  private reportChromeForScroll(yOffset: number): void {
    const delta = yOffset - this.lastChromeScrollOffset;
    this.lastChromeScrollOffset = yOffset;
    if (yOffset <= 4) {
      resetAppChromeHidden();
      return;
    }
    if (Math.abs(delta) > 240) {
      return;
    }
    if (delta < -1.5) {
      this.chromeRestoreUntil = Date.now() + 500;
      resetAppChromeHidden();
      return;
    }
    if (delta > 1.5 && Date.now() >= this.chromeRestoreUntil) {
      reportAppChromeHidden(true);
    }
  }

  private availableSceneWidth(): number {
    const windowWidth = this.windowContentWidthVp();
    if (this.sceneContentWidth > 0) {
      return this.sceneContentWidth;
    }
    return windowWidth;
  }

  private syncSceneContentWidthFromWindow(): void {
    const width = this.windowContentWidthVp();
    if (width >= 240) {
      this.updateSceneContentWidth(width);
    }
  }

  private windowContentWidthVp(): number {
    return mainContentWidthFallbackVp((value: number) => this.getUIContext().px2vp(value));
  }

  private splitListPaneWidth(): number {
    return splitPaneListWidth(this.availableSceneWidth(), this.splitListRatio);
  }

  private splitSidePaneWidth(): number {
    if (!this.useSplitLayout()) {
      return this.availableSceneWidth();
    }
    return splitPaneSideWidth(this.availableSceneWidth(), this.splitListPaneWidth());
  }

  private updateSplitPaneByOffset(offsetX: number): void {
    const sceneWidth = this.availableSceneWidth();
    const targetWidth = splitPaneWidthFromDrag(sceneWidth, this.splitDragStartWidth, offsetX);
    const nextSplitRatio = splitPaneRatioForWidth(sceneWidth, targetWidth);
    if (Math.abs(nextSplitRatio - this.splitListRatio) < 0.0005) {
      return;
    }
    this.splitListRatio = nextSplitRatio;
    this.syncDownloadContentWidthForCurrentLayout();
  }

  private finishSplitPaneDrag(): void {
    this.splitDragging = false;
    saveSplitPaneRatio(this.splitListRatio);
  }

  private refreshDownloadRows(onDone?: (items: DownloadInfo[]) => void): void {
    if (!this.downloadSceneActive) {
      return;
    }
    this.downloadProjection.cancelScheduledRefresh();
    const revision = this.downloadProjection.invalidate();
    this.computeVisibleDownloadItems(revision).then((items: DownloadInfo[] | undefined) => {
      if (items === undefined || !this.downloadSceneActive || !this.downloadProjection.isCurrent(revision)) {
        return;
      }
      this.visibleItems = items;
      this.downloadListSource.setData(items);
      if (onDone !== undefined) {
        onDone(items);
      }
      if (this.downloadBrowsePositionLoaded && !this.downloadBrowsePositionRestored) {
        setTimeout(() => { this.restoreDownloadScrollOffset(); }, 0);
      }
    }).catch(() => {});
  }

  private stopDownloadListWork(): void {
    this.downloadSceneActive = false;
    if (this.statusRefreshTimer >= 0) {
      clearTimeout(this.statusRefreshTimer);
      this.statusRefreshTimer = -1;
    }
    this.downloadProjection.dispose();
  }

  private scheduleDownloadRowsRefresh(): void {
    if (this.statusRefreshTimer >= 0) {
      return;
    }
    this.statusRefreshTimer = setTimeout(() => {
      this.statusRefreshTimer = -1;
      this.refreshDownloadRows();
    }, 400) as number;
  }

  private updateDownloadProgress(updates: DownloadProgress[]): void {
    const sizeChanged = applyDownloadProgressUpdates(updates, this.downloadItemsByGid,
      (item: DownloadInfo, changed: boolean) => {
        if (changed) {
          this.downloadProjection.dropKey(item.gid);
        }
        this.downloadCardStateFor(item.gid).update(item.state, downloadProgressText(item),
          this.downloadProgressValue(item), this.downloadSpeedLabel(item), downloadDisplayState(item));
      });
    if (sizeChanged && this.sortMode.startsWith('Size')) {
      this.downloadProjection.scheduleRefresh(() => { this.refreshDownloadRows(); });
    }
  }

  private updateVisibleTranslationItem(index: number, visible: boolean): void {
    const existing = this.translationVisibleItems.indexOf(index);
    if (visible && existing < 0) {
      this.translationVisibleItems.push(index);
    } else if (!visible && existing >= 0) {
      this.translationVisibleItems.splice(existing, 1);
    }
    if (this.translationVisibleItems.length === 0) {
      this.translationVisibleStart = -1;
      this.translationVisibleEnd = -1;
      return;
    }
    let start = this.translationVisibleItems[0];
    let end = start;
    for (let i = 1; i < this.translationVisibleItems.length; i++) {
      start = Math.min(start, this.translationVisibleItems[i]);
      end = Math.max(end, this.translationVisibleItems[i]);
    }
    this.translationVisibleStart = start;
    this.translationVisibleEnd = end;
    this.downloadFirstVisibleIndex = start;
  }

  private setVisibleTranslationRange(start: number, end: number): void {
    this.translationVisibleItems = [];
    this.translationVisibleStart = start;
    this.translationVisibleEnd = end;
    if (start >= 0) {
      this.downloadFirstVisibleIndex = start;
    }
  }

  private translationPriorityFor(index: number): number {
    if (!this.translationEnabled) {
      return 0;
    }
    if (this.translationVisibleStart < 0 || this.translationVisibleEnd < 0) {
      return index < Math.max(1, this.downloadColumnCount()) * 4 ? 2 : 1;
    }
    return translationPriorityForIndex(index, this.translationVisibleStart, this.translationVisibleEnd,
      this.downloadColumnCount());
  }

  private syncDownloadCardStates(items: DownloadInfo[] = this.items): void {
    const live: Map<number, DownloadCardState> = new Map<number, DownloadCardState>();
    this.downloadItemsByGid.clear();
    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      this.downloadItemsByGid.set(item.gid, item);
      let cardState = this.downloadCardStates.get(item.gid);
      if (cardState === undefined) {
        cardState = new DownloadCardState();
      }
      cardState.update(item.state, downloadProgressText(item), this.downloadProgressValue(item),
        this.downloadSpeedLabel(item), downloadDisplayState(item));
      live.set(item.gid, cardState);
    }
    this.downloadCardStates = live;
  }

  private downloadCardStateFor(gid: number): DownloadCardState {
    let cardState = this.downloadCardStates.get(gid);
    if (cardState === undefined) {
      cardState = new DownloadCardState();
      this.downloadCardStates.set(gid, cardState);
    }
    return cardState;
  }

  private downloadProgressValue(item: DownloadInfo): number {
    const total = item.total > 0 ? item.total : item.pages;
    if (total <= 0 || item.state === DownloadState.Missing) {
      return 0;
    }
    const units = this.downloadProgressUnits(item);
    return Math.max(0, Math.min(100, Math.round(units * 100 / Math.max(1, total * DOWNLOAD_PAGE_PROGRESS_SCALE))));
  }

  private downloadProgressUnits(item: DownloadInfo): number {
    return Math.max(0, item.finished) * DOWNLOAD_PAGE_PROGRESS_SCALE;
  }

  private downloadSpeedLabel(item: DownloadInfo): string {
    if (item.speed <= 0) {
      return '';
    }
    return downloadSizeText(item.speed) + '/s';
  }

  private startSelectedOrFiltered(): void {
    const selected = this.selectedDownloadItems();
    const targets = selected.length > 0 ? selected : this.visibleItems;
    if (targets.length === 0) {
      this.statusText = 'No filtered downloads';
      return;
    }
    const gids: number[] = [];
    let finished = 0;
    let queuedBefore = 0;
    for (let i = 0; i < targets.length; i++) {
      const state = targets[i].state;
      const targetTotal = targets[i].total > 0 ? targets[i].total : targets[i].pages;
      // 已完成但页数不满的（缺页）不能按「跳过已完成」处理，否则永远补不上，
      // 这里让它重新排队，走 resume 只下缺的那几页。
      const fullyDownloaded = state === DownloadState.Finish && (targetTotal <= 0 || targets[i].finished >= targetTotal);
      if (fullyDownloaded) {
        finished++;
      } else if (state === DownloadState.Wait || state === DownloadState.Downloading) {
        queuedBefore++;
      } else {
        gids.push(targets[i].gid);
      }
    }
    const queued = ehDownloadStore.startGalleries(gids);
    const parts: string[] = [];
    parts.push(queued > 0 ? uiText('Queued') + ' ' + queued.toString() : uiText('Nothing to download'));
    if (finished > 0) {
      parts.push(uiText('Skipped completed') + ' ' + finished.toString());
    }
    if (queuedBefore > 0) {
      parts.push(uiText('Already queued') + ' ' + queuedBefore.toString());
    }
    const message = parts.join(' · ');
    this.statusText = message;
    this.showStatusHint(message, 2800);
    if (selected.length > 0) {
      this.clearDownloadSelection();
    }
    this.persistDownloads();
    if (queued > 0) {
      this.startGlobalDownloadQueue();
    }
  }

  private stopSelectedOrFiltered(): void {
    const selected = this.selectedDownloadItems();
    const targets = selected.length > 0 ? selected : this.visibleItems;
    if (targets.length === 0) {
      this.statusText = 'No filtered downloads';
      return;
    }
    for (let i = 0; i < targets.length; i++) {
      ehDownloadManager.stopGallery(targets[i].gid);
    }
    // 用户主动停止：别再弹「失败 N」的队列结算汇总，只给停止提示。
    this.suppressSettleReport = true;
    const message = uiText('Stopped') + ' ' + targets.length.toString();
    this.statusText = message;
    this.showStatusHint(message, 2200);
    if (selected.length > 0) {
      this.clearDownloadSelection();
    }
    this.persistDownloads();
  }

  // FAB 扫描：等同设置里的「导入本地文件夹」，直接扫当前下载根。
  // 职责（彻底分工）：只做磁盘登记——新目录按 .ehviewer 元数据或纯本地登记进列表，
  // 已登记的只刷新判定。目录绑定修复与死壳清理归「重新匹配」的对账阶段；
  // 云端身份补齐归后台匹配任务（F-115 起扫描一律不联网）。
  private restoreDownloadedItems(): void {
    this.runScanFlow().catch((error: Error) => {
      this.showStatusHint('Scan failed: ' + error.message, 2600);
    });
  }

  // 扫描磁盘登记（可 await：顶栏一条龙恢复流程复用）。
  // 防重入（F-118）：扫描进行中再点 FAB「扫描」会并发双扫描——保活互踩 +
  // store 并发写，是「卡顿后闪退」的直接嫌疑。进行中一律忽略并提示。
  private scanningInFlight: boolean = false;

  private async runScanFlow(): Promise<void> {
    const context = getAbilityContext();
    if (context === undefined) {
      this.statusText = 'Scan needs app context';
      return;
    }
    if (this.scanningInFlight) {
      this.showFloatingStatus('Scan already running', 2600);
      return;
    }
    const root = ehDownloadFileStore.currentDownloadRoot(context);
    if (root.length === 0) {
      this.statusText = 'Download folder is not available';
      return;
    }
    this.scanningInFlight = true;
    this.showBlockingBusy('正在扫描本地图册...');
    try {
      // 弹窗先上屏再开重活，圆圈动画不能停在第一帧（F-134）。
      await this.yieldUiBeforeWork();
      const report = await importLocalGalleryFolder(context, root, currentGallerySite(),
        (progress: LocalImportProgress) => {
          this.blockingBusyMessage = '正在扫描本地图册...';
          this.blockingBusyProgressText = progress.current.toString() + ' / ' + progress.total.toString();
        });
      await ehDownloadStore.save(context);
      // 结果在同一弹窗刷新（F-134 弹窗标准）：不再走一闪而过的顶部提示。
      this.showBlockingDone('扫描完成 · 目录 ' + report.folders.toString() +
        ' · 新增 ' + report.added.toString() +
        ' · 云端匹配 ' + report.matched.toString() +
        ' · 合并 ' + report.merged.toString() +
        ' · 本地 ' + report.localOnly.toString() +
        ' · 已登记 ' + report.duplicated.toString() +
        ' · 空目录 ' + report.empty.toString() +
        (report.failed > 0 ? ' · 失败 ' + report.failed.toString() : ''));
    } catch (error) {
      this.showBlockingDone('扫描失败：' + ((error as Error).message));
      throw error as Error;
    } finally {
      this.scanningInFlight = false;
    }
  }

  // 顶栏循环箭头（F-115）：一条龙恢复——扫描磁盘登记 → 本地对账 → 云端匹配。
  // 记录被误清/换机空库时，点这一个按钮就能从磁盘完整重建。
  private async runFullRecoveryFlow(): Promise<void> {
    const context = getAbilityContext();
    if (context === undefined) {
      this.statusText = 'Recovery needs app context';
      return;
    }
    // 下载列表为空时先扫磁盘（有记录则跳过扫描，直接对账+匹配）。
    try {
      if (ehDownloadStore.getItems().length === 0) {
        await this.runScanFlow();
      }
      await this.rematchLocalGalleries();
    } catch (error) {
      // 扫描/对账失败已在弹窗里显示结果；这里兜住拒绝，避免未处理异常。
    }
  }

  // 「重新匹配」按钮（F-115）：阶段 1 本地对账（blocking 弹窗，快）；
  // 阶段 2 云端匹配交给全局服务（自动弹窗接管显示，切界面/切后台不中断）。
  private async rematchLocalGalleries(): Promise<void> {
    const context = getAbilityContext();
    if (context === undefined) {
      this.statusText = 'Rematch needs app context';
      return;
    }
    // 防重入（F-118 举一反三）：对账+匹配链路与扫描一样禁止并发触发。
    if (this.scanningInFlight || downloadMatchService.isRunning()) {
      this.showFloatingStatus('Scan already running', 2600);
      return;
    }
    this.scanningInFlight = true;
    try {
      await this.rematchLocalGalleriesInner(context);
    } finally {
      this.scanningInFlight = false;
    }
  }

  private async rematchLocalGalleriesInner(context: common.UIAbilityContext): Promise<void> {
    this.showBlockingBusy('正在对账本地图册...');
    try {
      // 弹窗先上屏再开重活（F-134：动画不能停在第一帧）。
      await this.yieldUiBeforeWork();
      const report = await reconcileDownloadRecords(context,
        (progress: LocalImportProgress) => {
          this.blockingBusyMessage = '正在对账本地图册...';
          this.blockingBusyProgressText = progress.current.toString() + ' / ' + progress.total.toString();
        });
      this.reconcileSummaryText = '对账 正常 ' + report.ok.toString() +
        ' · 修复 ' + report.fixed.toString() + ' · 清理 ' + report.removed.toString();
      // 对账结果不弹底部浮窗（F-134）：留在弹窗上，作为云端匹配阶段的起点文案。
      this.blockingBusyMessage = this.reconcileSummaryText + ' · 正在云端匹配...';
      this.blockingBusyProgressText = '';
    } catch (error) {
      this.showBlockingDone('对账失败：' + ((error as Error).message));
      return;
    }
    // 手动触发 = force 模式（F-129 起不再全量重探 ok/gone，只收未验证 +
    // 待重试的记录，避免每轮 16 分钟重复劳动）。匹配弹窗由全局服务接管。
    if (!downloadMatchService.isRunning()) {
      await downloadMatchService.startMatch(context, true);
    } else {
      this.hideBlockingBusy();
    }
  }

  private async ensurePublicDownloadAccess(context: common.UIAbilityContext): Promise<boolean> {
    if (ehDownloadFileStore.canUseLocation(context, DOWNLOAD_LOCATION_DOWNLOADS)) {
      return true;
    }
    const pickedRoot = await pickDownloadDirectoryRoot(context);
    if (pickedRoot.length > 0) {
      ehDownloadFileStore.rememberPublicDownloadRoot(pickedRoot);
      if (ehDownloadFileStore.canUseLocation(context, DOWNLOAD_LOCATION_DOWNLOADS)) {
        return true;
      }
    }
    return false;
  }

  private cycleItemState(item: DownloadInfo): void {
    if (item.state === DownloadState.Wait || item.state === DownloadState.Downloading) {
      this.stopItem(item);
      return;
    }
    this.startItem(item);
  }

  private toggleItemFromProgress(item: DownloadInfo): void {
    if (item.state === DownloadState.Finish) {
      return;
    }
    this.cycleItemState(item);
  }

  private findActiveItem(gid: number): DownloadInfo | undefined {
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].gid === gid) {
        return this.items[i];
      }
    }
    return undefined;
  }

  private startItem(item: DownloadInfo): void {
    ehDownloadManager.resumeGallery(item.gid);
    this.statusText = 'Queued: ' + item.title;
    // 点状态芯片（失败/已暂停那一条）是最看不出有没有生效的操作：不弹提示时，
    // 用户只能盯着一条不动的进度条猜。没网时直接把原因说出来，别让它安静地排着。
    this.showFloatingStatus(isNetworkOnline() ? this.statusText : 'Network unavailable, queued');
    this.persistDownloads();
    if (!ehDownloadManager.isQueueProcessing()) {
      this.startGlobalDownloadQueue();
    }
  }

  private stopItem(item: DownloadInfo): void {
    ehDownloadManager.stopGallery(item.gid);
    this.statusText = 'Stopped: ' + item.title;
    this.showFloatingStatus(this.statusText);
    this.persistDownloads();
  }

  private startGlobalDownloadQueue(): void {
    const context = getAbilityContext();
    if (context === undefined) {
      this.statusText = 'Download needs app context';
      return;
    }
    if (shouldConfirmCellularNetworkOperation()) {
      this.confirmMobileDataDownload(() => {
        ehDownloadManager.startQueue(context);
      });
      return;
    }
    ehDownloadManager.startQueue(context);
  }

  private confirmMobileDataDownload(onContinue: () => void): void {
    if (this.cellularWarningDialogOpen) {
      return;
    }
    this.cellularWarningDialogOpen = true;
    this.askContinue = onContinue;
    this.askConfirm('mobileData', uiText('Mobile data warning'),
      uiText('You are using mobile data. Continue downloading?'),
      uiText('Continue'), '', false, true);
  }

  private removeItem(item: DownloadInfo): void {
    const context = getAbilityContext();
    if (context !== undefined) {
      ehDownloadFileStore.removeGalleryDirectory(context, item);
      ehDownloadFileStore.removeLocalThumbnail(context, item);
    }
    ehDownloadStore.removeGallery(item.gid);
    // 原来只改了内存里的列表，没落盘：重启后会按磁盘上的旧数据恢复这条记录，
    // 而目录已经被删掉，于是列表里又冒出一条「本地文件缺失」。
    invalidateLocalPresence(item.gid);
    this.persistDownloads();
  }

  private hasFailedDownloads(): boolean {
    return hasAnyFailedDownload(this.items);
  }

  // 批量重试失败任务：失败项逐个走 resumeGallery（改回等待并踢队列），
  // 队列自身的防重入保证多次调用安全。
  // F-232：一条一条点「点此补下」不现实（实测部分设备缺页记录多达上百条）。
  // 这里批量收集「已完成但页数不满」与「失败」两类，统一重排队；只补缺的页，
  // startGallery 对 finish 未下满的记录会走续传而不是重下整本。
  private hasIncompleteDownloads(): boolean {
    for (let i = 0; i < this.items.length; i++) {
      const item = this.items[i];
      if (item.state === DownloadState.Failed) {
        return true;
      }
      const total = item.total > 0 ? item.total : item.pages;
      if (item.state === DownloadState.Finish && total > 0 && item.finished < total) {
        return true;
      }
      if (item.state === DownloadState.None && total > 0 && item.finished > 0 && item.finished < total) {
        return true;
      }
    }
    return false;
  }

  private redownloadIncompleteDownloads(): void {
    const gids: number[] = [];
    for (let i = 0; i < this.items.length; i++) {
      const item = this.items[i];
      const total = item.total > 0 ? item.total : item.pages;
      const incompleteFinish = item.state === DownloadState.Finish && total > 0 && item.finished < total;
      // 用户停止过的任务落成 None，但它同样缺页：不纳入的话「停止」之后就再也
      // 找不回这条，只能进详情页重下整本。
      const stoppedPartial = item.state === DownloadState.None && total > 0 && item.finished > 0 &&
        item.finished < total;
      if (incompleteFinish || stoppedPartial || item.state === DownloadState.Failed) {
        gids.push(item.gid);
      }
    }
    if (gids.length === 0) {
      this.showFloatingStatus('No missing pages to download');
      return;
    }
    this.downloadActionsExpanded = false;
    for (let i = 0; i < gids.length; i++) {
      ehDownloadManager.resumeGallery(gids[i]);
    }
    this.showFloatingStatus('Redownload queued: ' + gids.length.toString());
    appLog.info(getAbilityContext(), 'DownloadScene', 'redownload incomplete queued=' + gids.length.toString());
  }

  private retryFailedDownloads(): void {
    const failed: DownloadInfo[] = collectFailedDownloads(this.items);
    if (failed.length === 0) {
      this.showFloatingStatus('No failed downloads to retry');
      return;
    }
    this.closeDownloadStatusPanel();
    for (let i = 0; i < failed.length; i++) {
      ehDownloadManager.resumeGallery(failed[i].gid);
    }
    this.showFloatingStatus('Retrying ' + failed.length.toString() + ' failed downloads');
  }

  private clearFailedDownloads(): void {
    const failed: DownloadInfo[] = collectFailedDownloads(this.items);
    if (failed.length === 0) {
      this.showFloatingStatus('No failed downloads to clear');
      return;
    }
    this.closeDownloadStatusPanel();
    this.askConfirm('clearFailed', uiText('Clear failed downloads'),
      uiStatusText('Remove ' + failed.length.toString() +
        ' failed download items and their partial files?'),
      uiText('Clear'), '', true, true);
  }

  private deleteSelectedDownloads(): void {
    const selected = this.selectedDownloadItems();
    if (selected.length === 0) {
      this.statusText = 'Long press cards to select downloads';
      return;
    }
    if (this.deleteConfirmationDialogOpen) {
      return;
    }
    // 打开自绘确认层，动作在用户点选后执行；期间用标记挡住重复触发。
    this.deleteConfirmCloudAvailable =
      remoteStorageProfileStore.profileForPurpose(REMOTE_STORAGE_PURPOSE_DOWNLOADS) !== null;
    this.deleteConfirmCount = selected.length;
    this.deleteConfirmationDialogOpen = true;
    this.deleteConfirmVisible = true;
  }

  private closeDeleteConfirm(): void {
    this.deleteConfirmVisible = false;
    this.deleteConfirmationDialogOpen = false;
  }

  private deleteSelectedLocalOnly(selected: DownloadInfo[]): void {
    const context = getAbilityContext();
    if (context === undefined) {
      return;
    }
    for (let i = 0; i < selected.length; i++) {
      ehDownloadFileStore.removeGalleryDirectory(context, selected[i]);
    }
    this.clearDownloadSelection();
    this.statusText = 'Local copies removed; cloud copies are kept';
    this.persistDownloads();
  }

  private deleteSelectedFromCloud(selected: DownloadInfo[]): void {
    const context = getAbilityContext();
    const directories: string[] = [];
    if (context !== undefined) {
      for (let i = 0; i < selected.length; i++) {
        directories.push(remoteStorageDownloadDeletionService.localDirectoryName(context, selected[i].gid));
      }
    }
    for (let i = 0; i < selected.length; i++) {
      this.removeItem(selected[i]);
    }
    if (context !== undefined) {
      for (let i = 0; i < selected.length; i++) {
        remoteStorageDownloadDeletionService.recordCloudDeletion(context, selected[i].gid, directories[i]);
      }
      remoteStorageDownloadDeletionService.processPendingDeletions(context);
    }
    this.clearDownloadSelection();
    this.statusText = 'Deleted from all devices; cloud removal finishes when connected';
    this.persistDownloads();
  }

  // 只删记录，不动磁盘上的图册目录。
  private removeSelectedRecordsOnly(selected: DownloadInfo[]): void {
    for (let i = 0; i < selected.length; i++) {
      ehDownloadStore.removeGallery(selected[i].gid);
      invalidateLocalPresence(selected[i].gid);
    }
    this.clearDownloadSelection();
    this.statusText = 'Removed ' + selected.length.toString() + ' download records; local files kept';
    this.showStatusHint('Removed ' + selected.length.toString() + ' records; local files kept', 2200);
    this.persistDownloads();
  }

  private removeSelectedDownloads(selected: DownloadInfo[]): void {
    for (let i = 0; i < selected.length; i++) {
      this.removeItem(selected[i]);
    }
    this.clearDownloadSelection();
    this.statusText = 'Removed ' + selected.length.toString() + ' download items';
    this.persistDownloads();
  }

  private exportSelectedDownloadsZip(): void {
    const selected = this.selectedDownloadItems();
    if (selected.length === 0) {
      this.statusText = 'Long press cards to select downloads';
      return;
    }
    const context = getAbilityContext();
    if (context === undefined) {
      this.statusText = 'Export needs app context';
      return;
    }
    this.statusText = 'Exporting ' + selected.length.toString() + ' selected downloads...';
    this.ensurePublicDownloadAccess(context).then((ready: boolean) => {
      if (!ready) {
        throw new Error('Downloads access was not granted');
      }
      this.showBlockingBusy('Creating download archive...');
      return ehDownloadFileStore.exportGalleriesZip(context, selected);
    }).then((result) => {
      this.hideBlockingBusy();
      if (result === undefined) {
        return;
      }
      this.clearDownloadSelection();
      this.showFloatingStatus('Exported ' + result.folders.toString() + ' folders to ' + result.path + ' (' +
        downloadSizeText(result.bytes) + ')');
    }).catch((error: Error) => {
      this.hideBlockingBusy();
      this.showFloatingStatus('Export failed: ' + error.message);
    });
  }

  private openDetail(item: DownloadInfo): void {
    // 仅云端画廊不再整册恢复：详情直接打开，图片在阅读器里按页从云端拉取。
    this.openDetailNow(item);
  }

  private openDetailNow(rawItem: DownloadInfo): void {
    const item = this.healedDownloadItem(rawItem);
    // F-135：同 GalleryScenes——进详情先复位全局底坞隐藏信号，修「下滑列表
    // 后点进图册，底坞不再出现」。
    resetAppChromeHidden();
    this.restoreDetailWithFade = false;
    this.activeSplitPane = SPLIT_PANE_FOCUS_RIGHT;
    this.showDetail = true;
    this.syncDownloadContentWidthForCurrentLayout();
    markCurrentRouteRightPane(this.useSplitLayout());
    if (this.isLocalOnlyItem(item)) {
      // 本地记录没有 token，拼不出云端详情地址；清空云端详情状态，右栏交给本地面板。
      this.localDetailGid = item.gid;
      this.detailLink = createEmptyGalleryDetailLink();
      this.detail = createEmptyDetail();
      this.detailRequestUrl = '';
      this.saveNavigationCache();
      return;
    }
    this.localDetailGid = -1;
    const detailLink = createGalleryDetailLinkFromGallery(item, currentGallerySite(),
      EhUrl.getReferer(currentGallerySite()));
    this.detailLink = detailLink;
    this.detail = initialDetailForLink(detailLink);
    this.detailRequestUrl = detailLink.url;
    this.saveNavigationCache();
  }

  // 按 gid 取当前下载条目；取不到时退回渲染时传入的那条。
  private itemByGid(gid: number, fallback: DownloadInfo): DownloadInfo {
    const cached = this.downloadItemsByGid.get(gid);
    if (cached !== undefined) {
      return cached;
    }
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].gid === gid) {
        return this.items[i];
      }
    }
    return fallback;
  }

  private localDetailItem(): DownloadInfo {
    const cached = this.downloadItemsByGid.get(this.localDetailGid);
    if (cached !== undefined) {
      return cached;
    }
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].gid === this.localDetailGid) {
        return this.items[i];
      }
    }
    return createEmptyDownloadInfo();
  }

  // 状态可能是旧值（迁移/换根后目录其实还在）。打开前按真实目录自愈一次：
  // 目录能解析出来就把 state 刷成完成并更新路径，避免"文件明明在却报缺失"（R10 复发形态）。
  private healedDownloadItem(item: DownloadInfo): DownloadInfo {
    if (item.state !== DownloadState.Missing) {
      return item;
    }
    const context = getAbilityContext();
    if (context === undefined) {
      return item;
    }
    const directory = ehDownloadFileStore.resolveGalleryDirectory(context, item.gid, item.title, item.archiveUri);
    if (directory.length === 0) {
      return item;
    }
    ehDownloadStore.setState(item.gid, DownloadState.Finish);
    ehDownloadStore.setStorage(item.gid, directory, item.fileSize);
    this.persistDownloads();
    for (let i = 0; i < this.visibleItems.length; i++) {
      if (this.visibleItems[i].gid === item.gid) {
        return this.visibleItems[i];
      }
    }
    return item;
  }

  private runImageHostProbe(): void {
    const raw = pendingDebugAction.target;
    pendingDebugAction.target = '';
    const sep = raw.indexOf(':');
    const gid = Number.parseInt(sep >= 0 ? raw.substring(0, sep) : raw, 10);
    const pageIndex = sep >= 0 ? Number.parseInt(raw.substring(sep + 1), 10) : 0;
    if (!Number.isFinite(gid) || gid <= 0) {
      console.info('[ProbeHosts] bad target=' + raw);
      return;
    }
    let token = '';
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].gid === gid) {
        token = this.items[i].token;
        break;
      }
    }
    const index = Number.isFinite(pageIndex) && pageIndex >= 0 ? pageIndex : 0;
    probePageImageHosts(gid, token, index).then((lines: string[]) => {
      for (let i = 0; i < lines.length; i++) {
        console.info('[ProbeHosts] ' + lines[i]);
      }
    }, (error: Error) => {
      console.info('[ProbeHosts] failed: ' + error.message);
    });
  }

  private dumpTargetItem(): DownloadInfo {
    const target = pendingDebugAction.target;
    if (target.length > 0) {
      const gid = Number.parseInt(target, 10);
      for (let i = 0; i < this.items.length; i++) {
        if (this.items[i].gid === gid) {
          return this.items[i];
        }
      }
    }
    return this.localDetailItem();
  }

  private dumpLocalPageFiles(): void {
    const context = getAbilityContext();
    if (context === undefined) {
      return;
    }
    const lines: string[] = [];
    for (let i = 0; i < this.items.length; i++) {
      const item = this.items[i];
      const directory = ehDownloadFileStore.downloadedGalleryDirectory(context, item);
      if (directory.length === 0) {
        continue;
      }
      let images = 0;
      let first = 0;
      let last = 0;
      const numbers: number[] = [];
      try {
        const names: string[] = fs.listFileSync(directory);
        for (let j = 0; j < names.length; j++) {
          const name = names[j];
          const dot = name.lastIndexOf('.');
          const ext = dot >= 0 ? name.substring(dot + 1).toLowerCase() : '';
          const stem = dot >= 0 ? name.substring(0, dot) : name;
          // 扩展名必须和 EhDownloadFileStore.SUPPORTED_IMAGE_EXTENSIONS 一致（含 gif）。
          // 少写 gif 会把 PIXIV 这类含动图的图册误报成缺页（实测 2456125 误报缺 170）。
          if (ext !== 'jpg' && ext !== 'jpeg' && ext !== 'png' && ext !== 'webp' && ext !== 'gif') {
            continue;
          }
          if (!/^\d+$/.test(stem)) {
            continue;
          }
          const num = Number.parseInt(stem, 10);
          if (!Number.isFinite(num) || num <= 0) {
            continue;
          }
          images++;
          numbers.push(num);
        }
      } catch (error) {
        lines.push(item.gid.toString() + '\tERR\t' + String(error));
        continue;
      }
      if (numbers.length === 0) {
        continue;
      }
      numbers.sort((left: number, right: number) => left - right);
      first = numbers[0];
      last = numbers[numbers.length - 1];
      const missing: number[] = [];
      for (let n = first; n <= last; n++) {
        if (numbers.indexOf(n) < 0) {
          missing.push(n);
        }
      }
      const dup: number[] = [];
      for (let n = 1; n < numbers.length; n++) {
        if (numbers[n] === numbers[n - 1] && dup.indexOf(numbers[n]) < 0) {
          dup.push(numbers[n]);
        }
      }
      // 只报「有问题」的：张数对不上记录页数、或页号有洞/重复。
      const total = item.total > 0 ? item.total : item.pages;
      const suspicious = missing.length > 0 || dup.length > 0 || images !== total;
      if (!suspicious) {
        continue;
      }
      lines.push(item.gid.toString() + '\tstate=' + item.state.toString() + '\tdone=' + item.finished.toString() +
        '/' + total.toString() + '\timgs=' + images.toString() + '\trange=' + first.toString() + '-' +
        last.toString() + '\tmissing=[' + missing.join(',') + ']\tdup=[' + dup.join(',') + ']\t' +
        item.title.substring(0, 28) + this.alignCheckNote(directory, missing));
    }
    const out = context.filesDir + '/pages_dump.txt';
    const file = fs.openSync(out, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, 'scanned=' + this.items.length.toString() + '\n' + lines.join('\n'));
    } finally {
      fs.closeSync(file);
    }
    console.info('[DumpPages] suspicious=' + lines.length.toString() + ' out=' + out);
  }

  private fileNameOf(path: string): string {
    if (path.length === 0) {
      return '';
    }
    const slash = path.lastIndexOf('/');
    return slash >= 0 ? path.substring(slash + 1) : path;
  }

  // 对齐自检：取第一个缺页 p，对比「位置序第 p 张」与「按页号找到的第 p / p+1 张」。
  // 旧逻辑按位置取图，缺 p 后整体前移一格（pos[p] 实际是第 p+1 页）；
  // 新逻辑按文件名页号对齐，map[p] 为空、map[p+1] 才是第 p+1 页。
  private alignCheckNote(directory: string, missing: number[]): string {
    if (missing.length === 0) {
      return '\talign=n/a';
    }
    const probe = missing[0];
    const map: Map<number, string> = ehDownloadFileStore.buildPageImagePathMap(directory);
    const byPos: string[] = ehDownloadFileStore.listLocalPageImages(directory);
    const posName = probe - 1 < byPos.length ? this.fileNameOf(byPos[probe - 1]) : '-';
    const alignedName = map.has(probe) ? this.fileNameOf(map.get(probe) as string) : '-';
    const nextName = map.has(probe + 1) ? this.fileNameOf(map.get(probe + 1) as string) : '-';
    return '\tprobe=' + probe.toString() + '|pos' + probe.toString() + '=' + posName +
      '|map' + probe.toString() + '=' + alignedName + '|map' + (probe + 1).toString() + '=' + nextName;
  }

  private openLocalReader(rawItem: DownloadInfo, index: number): void {
    const item = this.healedDownloadItem(rawItem);
    if (item.gid <= 0 || item.state === DownloadState.Missing) {
      this.showStatusHint(uiText('Files missing'), 1800);
      return;
    }
    const site = currentGallerySite();
    startDownloadReaderSessionAt(item, site, EhUrl.getReferer(site), index, () => {
      this.showReader = true;
    });
  }

  private applyLocalMeta(item: DownloadInfo, pages: number, bytes: number): void {
    if (pages <= 0) {
      return;
    }
    const changed = ehDownloadStore.refreshLocalGalleryMeta(item.archiveUri, pages, bytes, '', item.gid);
    if (changed) {
      this.persistDownloads();
    }
  }

  private confirmRemoveLocalGallery(item: DownloadInfo): void {
    if (this.deleteConfirmationDialogOpen) {
      return;
    }
    this.deleteConfirmationDialogOpen = true;
    this.askTextPayload = item.gid.toString();
    // 与下载页删除弹窗同一套语义（F-114 追加）：主按钮删记录+文件，副按钮只删记录保留文件。
    this.askConfirm('removeLocalGallery', uiText('Remove'),
      uiText('Delete the list record only, or delete the local gallery with its files?'),
      uiText('Delete local gallery'), uiText('Remove record only'), true, true);
  }

  // 启动时按磁盘把本地图册的页数/体积/封面刷新一遍：老记录的 pages 是服务器页数，
  // 和磁盘实际张数经常差 1–2 张，列表显示 39 页、目录里其实有 40 张。
  // 这里全量对齐（不再限制前 40 条），分批跑，避免一次性 200 多个目录阻塞主线程。
  private backfillLocalGalleryPages(context: common.UIAbilityContext): void {
    if (AppStorage.get<boolean>(LOCAL_BACKFILL_DONE_KEY) === true) {
      return;
    }
    AppStorage.setOrCreate<boolean>(LOCAL_BACKFILL_DONE_KEY, true);
    const pending: DownloadInfo[] = [];
    for (let i = 0; i < this.items.length; i++) {
      const item = this.items[i];
      if (item.token.length > 0) {
        continue;
      }
      // 本地项即使已经标了 Missing 也要再试一次：目录可能只是被挪走又放回来。
      pending.push(item);
    }
    if (pending.length === 0) {
      return;
    }
    this.backfillLocalBatch(context, pending, 0);
  }

  private backfillLocalBatch(context: common.UIAbilityContext, pending: DownloadInfo[], start: number): void {
    const end = Math.min(pending.length, start + LOCAL_META_BACKFILL_BATCH);
    let changed = false;
    for (let i = start; i < end; i++) {
      const item = pending[i];
      const directory = ehDownloadFileStore.downloadedGalleryDirectory(context, item);
      const paths = ehDownloadFileStore.listLocalPageImages(directory);
      if (paths.length === 0) {
        // 目录真的找不到：把状态标成文件缺失，列表就不会继续显示 “✓ · 29 P” 骗人。
        // 同时留一条记录——只写一次，避免每次启动刷屏；没这行就只能靠重新拉设备文件排查。
        if (item.state !== DownloadState.Missing) {
          appLog.warn(context, LOCAL_GALLERY_LOG_TAG,
            'directory not resolved gid=' + item.gid.toString() +
              ' pages=' + item.pages.toString() +
              ' archive=' + item.archiveUri +
              ' title=' + item.title.substring(0, 60));
          ehDownloadStore.setState(item.gid, DownloadState.Missing);
          changed = true;
        }
        continue;
      }
      if (item.state === DownloadState.Missing) {
        // F-262：本地有文件不等于下完了。原实现只要目录里有一张图就无条件 Finish，
        // 缺页记录被洗成「完成」，列表照打勾。这里按真实页数归位，缺的页照实记。
        const expected = item.total > 0 ? item.total : item.pages;
        const missing = expected > 0 ? Math.max(0, expected - paths.length) : 0;
        ehDownloadStore.setState(item.gid, DownloadState.Finish);
        ehDownloadStore.setMissingPages(item.gid, missing);
        changed = true;
      } else {
        // F-262：已完成的记录同样要按目录张数对账。下载中途跳页、目录被清理过，
        // 库里 finished 还是旧值，列表就会一直报满页并打勾——用户看到的正是
        // 「明明没下载完却报下载成功」。每本只做一次 listFile，走已有目录扫描缓存。
        const expectedPages = item.total > 0 ? item.total : item.pages;
        if (expectedPages > 0) {
          const missingNow = Math.max(0, expectedPages - paths.length);
          if ((item.missingPages ?? 0) !== missingNow) {
            ehDownloadStore.setMissingPages(item.gid, missingNow);
            changed = true;
          }
        }
      }
      // 已有封面文件就不重新生成：ensureLocalThumbnail 内部要做两次 stat，
      // 200 多个目录每次都做会拖慢列表加载。
      const stagedThumb = item.thumb !== undefined ? item.thumb : '';
      const thumb = stagedThumb.length > 0 && ehDownloadFileStore.localThumbExists(stagedThumb) ?
        stagedThumb : ensureLocalThumbnail(context, directory, item.title);
      if (ehDownloadStore.refreshLocalGalleryMeta(item.archiveUri, paths.length,
        ehDownloadFileStore.directorySizeByPath(directory), thumb, item.gid)) {
        changed = true;
      }
    }
    if (changed) {
      this.refreshDownloadRows();
      this.persistDownloads();
    }
    if (end < pending.length) {
      setTimeout(() => {
        this.backfillLocalBatch(context, pending, end);
      }, 32);
    }
  }

  private openRandomDownload(): void {
    if (this.visibleItems.length === 0) {
      this.showFloatingStatus('Random needs a loaded gallery list');
      return;
    }
    const index = Math.floor(Math.random() * this.visibleItems.length);
    this.openDetail(this.visibleItems[index]);
  }

  private closeDetail(): void {
    this.restoreDetailWithFade = false;
    this.activeSplitPane = SPLIT_PANE_FOCUS_LEFT;
    this.showDetail = false;
    // F-161：详情返回后列表组件重建、滚动位置丢失——重置一次性恢复标志并
    // 重新按持久 anchor（用户点击那条）恢复。用户回顶部的主动手段只有
    // 状态栏/dock，侧滑返回不再抢占。
    this.downloadBrowsePositionRestored = false;
    setTimeout(() => {
      this.restoreDownloadScrollOffset();
    }, 150);
    // F-123：从查重点条目进详情，看完关详情自动回到查重弹窗（数据保留）。
    if (this.dedupeRestoreOnDetailClose &&
      (this.dedupeGroups.length > 0 || this.dedupeSuspectGroups.length > 0)) {
      this.dedupeRestoreOnDetailClose = false;
      this.dedupePanelVisible = true;
    }
    this.localDetailGid = -1;
    this.syncDownloadContentWidthForCurrentLayout();
    markCurrentRouteRightPane(false);
    this.detailLink = createEmptyGalleryDetailLink();
    this.detail = createEmptyDetail();
    this.detailRequestUrl = '';
    this.saveNavigationCache();
  }

  private closeTagSearch(): void {
    this.showTagSearch = false;
    this.tagSearchTitle = 'Search';
    this.tagSearchKeyword = '';
    this.tagSearchMode = ListMode.Tag;
    this.tagSearchCategory = GalleryCategory.None;
    this.tagSearchImagePath = '';
    this.tagSearchCoverSource = undefined;
    this.tagSearchImageUseSimilarity = false;
    this.tagSearchImageOnlyCovers = false;
    this.tagSearchImageShowExpunged = false;
    this.saveNavigationCache();
    setTimeout(() => {
      setActiveBackHandler(this.boundSystemBack);
    }, 0);
  }

  private openRemoteSearch(request: DetailSearchRequest): void {
    this.tagSearchTitle = request.title;
    this.tagSearchKeyword = request.keyword;
    this.tagSearchMode = request.mode;
    this.tagSearchCategory = request.category;
    this.tagSearchImagePath = request.imagePath;
    this.tagSearchCoverSource = request.coverSearchSource;
    this.tagSearchImageUseSimilarity = request.useSimilarityScan;
    this.tagSearchImageOnlyCovers = request.onlySearchCovers;
    this.tagSearchImageShowExpunged = request.showExpunged;
    this.showReader = false;
    this.showTagSearch = true;
    this.saveNavigationCache();
  }

  private closeEmbeddedReader(): void {
    if (this.readerClosing) {
      return;
    }
    this.readerClosing = true;
    this.restoreDetailWithFade = this.showDetail;
    if (!isEmbeddedReaderActive()) {
      this.showReader = false;
      this.restoreBackHandler();
      this.clearRestoreDetailFadeLater();
      this.readerClosing = false;
      return;
    }
    leaveEmbeddedReaderFullscreen().then(() => {
      this.showReader = false;
      this.restoreBackHandler();
      this.clearRestoreDetailFadeLater();
    }).finally(() => {
      this.readerClosing = false;
    });
  }

  private clearRestoreDetailFadeLater(): void {
    setTimeout(() => {
      if (!this.showReader) {
        this.restoreDetailWithFade = false;
      }
    }, 260);
  }

  private restoreBackHandler(): void {
    setTimeout(() => {
      setActiveBackHandler(this.boundSystemBack);
    }, 0);
  }

  @Builder
  private downloadSearchSuggestionPlaceholder() {
    Column({ space: 4 }) {
      SearchSummaryStrip({
        selectedTagNamespaces: this.selectedTagNamespaces,
        selectedTagNamespaceKey: this.selectedTagNamespaceKey(),
        revision: this.searchSuggestionRevision,
        onToggleTagNamespace: (namespace: string) => {
          this.toggleTagNamespace(namespace);
        }
      })
      if (this.searchSuggestionItems.length > 0) {
        SearchSuggestionList({
          suggestions: this.searchSuggestionItems,
          revision: this.searchSuggestionRevision,
          onSelect: (suggestion: SearchSuggestionItem) => {
            this.applySearchSuggestion(suggestion);
          }
        })
          .height(Math.max(240, this.downloadListViewportHeight() - 58))
      } else {
        Column({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.clock'))
            .fontSize(28)
            .fontColor([themeTertiaryText()])
          Text(uiText('Search history appears before typing; tag tips appear while typing'))
            .fontSize(12)
            .fontColor(themeTertiaryText())
        }
        .width('100%')
        .height(180)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor(themeSurface())
        .borderRadius(uiRadius(6))
      }
    }
    .width('100%')
    .padding({ left: 8, right: 8, top: 4 })
  }

  // 下载页角标口径（仅本页）：有云端身份 → 云朵（含下载中、已下载）；
  // 只有本地文件 → 手机；云端记录在但两边都缺 → 云朵+斜线（cloudGone）。
  // 不改动其它页面的角标（红线：角标语义只作用于下载界面）。
  private isCloudIdentityItem(item: DownloadInfo): boolean {
    if (item.token === undefined || item.token.length === 0) {
      return false;
    }
    return !this.isCloudGoneItem(item);
  }

  private isLocalOnlyItem(item: DownloadInfo): boolean {
    // 无档案本地图档：靠目录名扫描识别，db / 服务器均无记录（token 为空）。
    return item.token === undefined || item.token.length === 0;
  }

  // 有云端身份但本机没有文件：蓝云（云端仍在，可联网读）或红云（云端已删除）。
  private isCloudOnlyMissing(item: DownloadInfo): boolean {
    if (item.token === undefined || item.token.length === 0) {
      return false;
    }
    if (item.state !== DownloadState.Missing) {
      return false;
    }
    return item.cloudState !== CLOUD_STATE_GONE;
  }

  private isCloudGoneItem(item: DownloadInfo): boolean {
    if (item.token === undefined || item.token.length === 0) {
      return false;
    }
    return item.state === DownloadState.Missing && item.cloudState === CLOUD_STATE_GONE;
  }

  // F-184：有本地目录的图册，封面直接用沙箱内首图（local_thumbs 里已生成的那张），
  // 不再走云端 thumb URL——网络一抖卡片就永远转圈，用户必须先点进详情才会恢复。
  private localCoverCache: Map<number, string> = new Map<number, string>();
  private localCoverCacheAt: number = 0;

  private galleryWithLocalCover(item: DownloadInfo): DownloadInfo {
    const dir = item.archiveUri ?? '';
    if (dir.length === 0) {
      return item;
    }
    const now = Date.now();
    if (now - this.localCoverCacheAt > 10000) {
      this.localCoverCache.clear();
      this.localCoverCacheAt = now;
    }
    let cover = this.localCoverCache.get(item.gid);
    if (cover === undefined) {
      const result = ensureLocalThumbnail(getAbilityContext() as common.UIAbilityContext, dir, item.title);
      cover = result.length > 0 ? result : '';
      this.localCoverCache.set(item.gid, cover);
    }
    if (cover.length === 0) {
      return item;
    }
    const patched = ehDownloadStore.getItemByGid(item.gid);
    if (patched === undefined) {
      return item;
    }
    patched.thumb = cover;
    return patched;
  }

  @Builder
  private downloadCardContent(item: DownloadInfo, index: number) {
    Column() {
      if (galleryListMode() === 'Thumb') {
        // Long-press selection is injected per page; keep the reusable card contract as-is.
        // eslint-disable-next-line @performance/hp-arkui-no-func-as-arg-for-reusable-component
        GalleryThumbCard({
          gallery: this.galleryWithLocalCover(item),
          selected: this.isDownloadSelected(item.gid),
          translateTitle: this.translationEnabled && this.listTitlesEnabled,
          translationPriority: this.translationPriorityFor(index),
          localOnly: this.isLocalOnlyItem(item),
          cloudOnly: this.isCloudIdentityItem(item),
          cloudGone: this.isCloudGoneItem(item),
          onLongPress: (pressed: GalleryInfo) => {
            this.toggleDownloadSelection(pressed.gid);
          },
          // 卡片会被复用，闭包里的 item 可能是旧的；一律按回调给的 gid 重新取当前条目，
          // 否则删/改序后会「点第一条打开第三条」（货不对板）。
          onOpenReader: (pressed: GalleryInfo) => {
            this.handleDownloadCardTap(this.itemByGid(pressed.gid, item), true);
          },
          onOpenDetail: (pressed: GalleryInfo) => {
            this.handleDownloadCardTap(this.itemByGid(pressed.gid, item), false);
          }
        })
          .width('100%')
          .zIndex(2)
          .onAreaChange((_oldArea: Area, newArea: Area) => {
            this.observeDownloadCardAnchor(item, newArea);
          })
      } else {
        // eslint-disable-next-line @performance/hp-arkui-no-func-as-arg-for-reusable-component
        GalleryListRow({
          gallery: item,
          selected: this.isDownloadSelected(item.gid),
          translateTitle: this.translationEnabled && this.listTitlesEnabled,
          translationPriority: this.translationPriorityFor(index),
          localOnly: this.isLocalOnlyItem(item),
          cloudOnly: this.isCloudIdentityItem(item),
          cloudGone: this.isCloudGoneItem(item),
          progressLabel: this.downloadRowProgressLabel(item),
          onLongPress: (pressed: GalleryInfo) => {
            this.toggleDownloadSelection(pressed.gid);
          },
          // 卡片会被复用，闭包里的 item 可能是旧的；一律按回调给的 gid 重新取当前条目，
          // 否则删/改序后会「点第一条打开第三条」（货不对板）。
          onOpenReader: (pressed: GalleryInfo) => {
            this.handleDownloadCardTap(this.itemByGid(pressed.gid, item), true);
          },
          onOpenDetail: (pressed: GalleryInfo) => {
            this.handleDownloadCardTap(this.itemByGid(pressed.gid, item), false);
          }
        })
          .width('100%')
          .zIndex(2)
          .onAreaChange((_oldArea: Area, newArea: Area) => {
            this.observeDownloadCardAnchor(item, newArea);
          })
      }
      // F-139 修正：底部状态行只服务未完成态（下载中/等待/失败/缺失），
      // 完成态整行隐藏——完成标记由列表行「✓ Downloaded」承担，此前恒渲染
      // 导致每张卡片三处重复（行内勾 + ✓ Downloaded + 状态行「已下载」）。
      if (item.state !== DownloadState.Finish) {
        DownloadCardStatus({
          item: item,
          cardState: this.downloadCardStateFor(item.gid),
          onStatusTap: (downloadItem: DownloadInfo) => {
            const current = this.findActiveItem(downloadItem.gid);
            if (current !== undefined) {
              this.toggleItemFromProgress(current);
            }
          }
        })
          .margin({ top: 4 })
          .zIndex(1)
          .transition(TransitionEffect.asymmetric(
            TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.EaseOut }),
            TransitionEffect.move(TransitionEdge.TOP)
              .animation({ duration: 180, curve: Curve.EaseIn })))
      } else if (this.downloadMissingPages(item) > 0) {
        // 完成态但有缺页：以前整行隐藏，用户以为下全了。这里显式报缺并允许补下。
        this.downloadMissingHint(item)
      }
    }
    .width('100%')
    .animation({ duration: 220, curve: Curve.EaseOut })
    .onAppear(() => {
      cardRenderCount++;
      if (firstCardAppearAt === 0) {
        firstCardAppearAt = Date.now();
      }
    })
  }

  // 完成但有缺页时的提示条（点击续传，只补缺的页）。
  @Builder
  private downloadMissingHint(item: DownloadInfo) {
    Row() {
      Text(uiText('Pages missing') + ' ' + this.downloadMissingPages(item).toString() + '/' +
        (item.total > 0 ? item.total : item.pages).toString())
        .fontSize(11)
        .fontColor(themeDangerText())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text(uiText('Tap to re-download'))
        .fontSize(11)
        .fontColor(themeDangerText())
        .maxLines(1)
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 8, bottom: 8 })
    .backgroundColor(themeDangerBackground())
    .borderRadius(uiRadius(12))
    .margin({ top: 4 })
    .onClick(() => {
      this.startItem(item);
    })
  }

  @Builder
  private downloadListEdgeSpacer() {
    Row()
      .width('100%')
      .height(this.downloadCardGap() +
        appDockBottomInset(this.bottomAvoidHeight, 0))
      .backgroundColor(themePageBackground())
  }

  @Builder
  private downloadListTopPlaceholder() {
    Row()
      .width('100%')
      .height(this.downloadContentStartOffset())
  }

  // 列表末尾的占位必须是内容的一部分，滚动时才不会被胶囊"截断"。
  // 用 List 的 padding 会让这块区域永远进不去内容，看着就像底部被压住。
  @Builder
  private downloadListBottomSpacer() {
    Row()
      .width('100%')
      .height(this.downloadCardGap() +
        appDockBottomInset(this.bottomAvoidHeight, 0))
  }

  @Builder
  private downloadStandardList() {
    List({ space: 0, scroller: this.downloadScroller }) {
      ListItemGroup({ header: this.downloadListTopPlaceholder(), footer: this.downloadListBottomSpacer() }) {
        LazyForEach(this.downloadListSource, (item: DownloadInfo, index: number) => {
          ListItem() {
            this.downloadCardContent(item, index)
          }
          .margin({ bottom: this.downloadCardGap() })
          .reuseId('download-card-item')
          .onVisibleAreaChange([0.0, 0.01], (visible: boolean, _ratio: number) => {
            this.updateVisibleTranslationItem(index, visible);
          })
          .animation({ duration: 220, curve: Curve.EaseOut })
          .transition(TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.EaseInOut }))
        // key 必须唯一到「一条下载记录」。只用 gid 时，同画廊的多条记录 key 重复，
      // 删除一条后 ForEach 会复用错节点，表现为缩略图与实际图册不匹配。
}, (item: DownloadInfo) => downloadRowKey(item))
      }
    }
    .width('100%')
    .height('100%')
    .lanes(this.downloadColumnCount(), this.downloadCardGap())
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true, effectEdge: EffectEdge.START | EffectEdge.END })
    .cachedCount(10)
    .scrollBar(BarState.Auto)
    .padding({
      left: this.downloadContentPadding(),
      right: this.downloadContentPadding()
    })
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      this.updateDownloadContentWidthFromArea(newArea.width as number);
    })
    .onAppear(() => {
      this.restoreDownloadScrollOffset();
    })
    .onScrollFrameBegin((offset: number, _state: ScrollState) => {
      return { offsetRemain: this.updateToolbarForScrollFrame(offset) };
    })
    .onDidScroll((_scrollOffset: number, _scrollState: ScrollState) => {
      this.handleDownloadListDidScroll();
    })
    .onScrollStop(() => {
      this.rememberDownloadScrollOffset();
    })
  }

  @Builder
  private downloadThumbnailWaterFlow() {
    WaterFlow({
      footer: this.downloadListEdgeSpacer(),
      scroller: this.downloadScroller,
      layoutMode: WaterFlowLayoutMode.SLIDING_WINDOW
    }) {
      LazyForEach(this.downloadListSource, (item: DownloadInfo, index: number) => {
        FlowItem() {
          this.downloadCardContent(item, index)
        }
        .width('100%')
        .margin({ top: index < this.downloadColumnCount() ? this.downloadContentStartOffset() : 0 })
        .reuseId('download-thumb-flow-item')
        .onVisibleAreaChange([0.0, 0.01], (visible: boolean, _ratio: number) => {
          this.updateVisibleTranslationItem(index, visible);
        })
        .animation({ duration: 220, curve: Curve.EaseOut })
        .transition(TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.EaseInOut }))
      // key 必须唯一到「一条下载记录」。只用 gid 时，同画廊的多条记录 key 重复，
      // 删除一条后 ForEach 会复用错节点，表现为缩略图与实际图册不匹配。
}, (item: DownloadInfo) => downloadRowKey(item))
    }
    .columnsTemplate(this.downloadWaterFlowColumnsTemplate())
    .columnsGap(this.downloadCardGap())
    .rowsGap(this.downloadCardGap())
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true, effectEdge: EffectEdge.START | EffectEdge.END })
    .scrollBar(BarState.Auto)
    .width('100%')
    .height('100%')
    .cachedCount(10)
    .padding({
      left: this.downloadContentPadding(),
      right: this.downloadContentPadding()
    })
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      this.updateDownloadContentWidthFromArea(newArea.width as number);
    })
    .onAppear(() => {
      this.restoreDownloadScrollOffset();
    })
    .onScrollFrameBegin((offset: number, _state: ScrollState) => {
      return { offsetRemain: this.updateToolbarForScrollFrame(offset) };
    })
    .onDidScroll((_scrollOffset: number, _scrollState: ScrollState) => {
      this.handleDownloadListDidScroll();
    })
    .onScrollIndex((first: number, last: number) => {
      this.setVisibleTranslationRange(first, last);
    })
    .onScrollStop(() => {
      this.rememberDownloadScrollOffset();
    })
  }

  private scheduleDownloadScrollRestore(attempts: number): void {
    setTimeout(() => {
      if (this.downloadBrowsePositionRestored || attempts <= 0) {
        return;
      }
      this.restoreDownloadScrollOffset();
      if (!this.downloadBrowsePositionRestored) {
        this.scheduleDownloadScrollRestore(attempts - 1);
      }
    }, 200);
  }

  private restoreDownloadScrollOffset(): void {
    this.syncDownloadContentWidthFromWindow();
    if (!this.downloadBrowsePositionLoaded || this.downloadBrowsePositionRestored || this.visibleItems.length === 0) {
      return;
    }
    const position: BrowsePosition = ehBrowsePositionStore.getDownloadPosition();
    let targetIndex = -1;
    let anchorMatched = false;
    if (position.anchorId.length > 0) {
      for (let i = 0; i < this.visibleItems.length; i++) {
        if (this.visibleItems[i].gid.toString() === position.anchorId) {
          targetIndex = i;
          anchorMatched = true;
          break;
        }
      }
    }
    if (targetIndex < 0) {
      targetIndex = Math.min(position.anchorIndex, this.visibleItems.length - 1);
    }
    this.downloadFirstVisibleIndex = targetIndex;
    this.downloadBrowsePositionRestored = true;
    this.restoringDownloadBrowsePosition = true;
    // F-196：先按锚点定位，再按像素偏移校正。只靠 scrollToIndex 时，
    // 列表数据随后的一次通知会把位置顶回 0（实测「还是回到最顶部」）。
    // 但锚点命中时不能再叠加持久化的绝对偏移——那组像素是上一份排序的结果，
    // 换排序后（或列表内容更新后）叠加就会落到别的条目（用户反馈：返回后列表不是原来的内容）。
    const restoreOffset = anchorMatched ? 0 : position.offset;
    setTimeout(() => {
      if (targetIndex > 0) {
        const scrollIndex = galleryListMode() === 'Thumb' ? targetIndex :
          Math.floor(targetIndex / Math.max(1, this.downloadColumnCount())) + 1;
        try {
          this.downloadScroller.scrollToIndex(scrollIndex);
        } catch (_error) {
        }
      }
      // 260ms 后按像素偏移兜一次：行高/数据变化时 index 定位不准，像素最贴用户所见。
      setTimeout(() => {
        if (restoreOffset > 0) {
          try {
            this.downloadScroller.scrollTo({ xOffset: 0, yOffset: restoreOffset });
          } catch (_error) {
          }
        }
        setTimeout(() => {
          this.restoringDownloadBrowsePosition = false;
        }, 80);
      }, 260);
    }, 0);
  }

  private readDownloadScrollOffset(): number | undefined {
    try {
      // currentOffset() can return undefined after the List/WaterFlow is detached,
      // although its SDK return type omits it. Keep this path compatible with API 20.
      const offset: OffsetResult | undefined = this.downloadScroller.currentOffset();
      if (offset === undefined || offset === null || !Number.isFinite(offset.yOffset)) {
        return undefined;
      }
      return normalizeSceneScrollOffset(offset.yOffset);
    } catch (_error) {
      return undefined;
    }
  }

  private rememberDownloadScrollOffset(observedOffset?: number): void {
    if (this.restoringDownloadBrowsePosition) {
      return;
    }
    // F-161：搜索/排序/切标签会销毁重建列表，重建后 scroller 在顶部，
    // 紧跟的滚动回调会把持久位置冲成第一条——给一个写入抑制窗，
    // 窗口内照常更新内存变量但不写持久存储。
    if (Date.now() < this.positionWriteGuardUntil) {
      const offsetNow = observedOffset === undefined ? this.readDownloadScrollOffset() : observedOffset;
      if (offsetNow !== undefined) {
        this.downloadScrollOffset = offsetNow;
      }
      return;
    }
    if (this.visibleItems.length === 0) {
      // F-135：列表数据未就绪（启动/重挂载窗口期）不得清零——旧实现把已持久化
      // 的浏览位置冲成 0，用户重启后每次都回到顶部。
      this.downloadScrollOffset = 0;
      return;
    }
    const offset = observedOffset === undefined ? this.readDownloadScrollOffset() : observedOffset;
    if (offset === undefined) {
      // onDidScroll/onScrollStop already saved the last valid position. During
      // teardown leave that snapshot intact for aboutToDisappear() to flush.
      return;
    }
    this.downloadScrollOffset = offset;
    if (!this.downloadBrowsePositionLoaded) {
      return;
    }
    const index = Math.max(0, Math.min(this.downloadFirstVisibleIndex, this.visibleItems.length - 1));
    const anchorId = this.visibleItems.length > 0 ? this.visibleItems[index].gid.toString() : '';
    ehBrowsePositionStore.updateDownloadPosition(anchorId, index, this.downloadScrollOffset);
  }

  // The scene owns the full window width; only this pane participates in split resizing.
  @Builder
  private downloadListPane() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        if (!this.searchSubmitted) {
          List({ space: 0 }) {
            ListItem() {
              Row().width('100%').height(this.floatingToolbarHeight() + 8)
            }
            ListItem() {
              this.downloadSearchSuggestionPlaceholder()
            }
          }
          .width('100%')
          .height('100%')
          .padding({
            left: this.downloadContentPadding(),
            right: this.downloadContentPadding()
          })
        } else if (this.visibleItems.length === 0) {
          Column() {
            Text(uiText('Downloads'))
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor(themePrimaryText())
            Text(this.items.length === 0 ? uiText('Download items will be shown here') :
              uiText('No items match the current filter'))
              .fontSize(14)
              .fontColor(themeSecondaryText())
              .margin({ top: 10 })
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
        } else {
          if (galleryListMode() === 'Thumb') {
            this.downloadThumbnailWaterFlow()
          } else {
            this.downloadStandardList()
          }
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(themePageBackground())
      .animation({ duration: this.splitDragging ? 0 : 220, curve: Curve.EaseOut })
      .transition(TransitionEffect.asymmetric(
        TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.EaseOut }),
        TransitionEffect.OPACITY.animation({ duration: 1, delay: 300, curve: Curve.Linear })))
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        this.updateDownloadContentWidthFromArea(newArea.width as number);
        const height = newArea.height as number;
        if (height > 0 && !Number.isNaN(height)) {
          this.viewportHeight = height;
        }
      })

      GalleryHomeNavBarHost({
        toolbarState: this.toolbarState(),
        statusBarHeight: this.statusBarVp(),
        title: this.selectedDownloadLabel === DOWNLOAD_LABEL_FILTER_ALL ? 'Downloads' :
          (this.selectedDownloadLabel.length === 0 ? 'Default' : this.selectedDownloadLabel),
        keyword: this.query,
        filterActive: this.advancedPanelVisible || this.advancedSearchEnabled ||
          this.searchCategory !== GalleryCategory.None || this.minRating > 0,
        showSearchButton: !this.searchBarVisible,
        showFavoriteButton: !this.searchBarVisible,
        showCloudMatchButton: !this.searchBarVisible,
        showBackButton: this.searchBarVisible,
        searchMode: this.searchBarVisible,
        searchPlaceholder: 'Search downloads',
        searchShowsAdvancedButton: true,
        toolbarHeight: uiAdaptiveToolbarHeight(this.downloadContentWidth),
        onMenu: () => {
          if (this.searchBarVisible) {
            this.closeDownloadSearchBar();
          } else {
            this.onMenu();
          }
        },
        onBack: () => {
          this.closeDownloadSearchBar();
        },
        onKeywordChange: (value: string) => {
          this.updateDownloadKeyword(value);
        },
        onSearchFocus: () => {
          this.openDownloadSearchSuggestions();
        },
        onSearch: () => {
          if (this.searchBarVisible) {
            this.applyDownloadSearch();
          } else {
            this.openDownloadSearchBar();
          }
        },
        onAdvanced: () => {
          this.toggleAdvancedPanel();
        },
        onFavoriteButton: () => {
          this.openDownloadLabelDrawer();
        },
        onCloudMatch: () => {
          this.runFullRecoveryFlow();
        }
      })

      // 原来这里有一条悬浮在列表上方的「下载中 N · x%」概览条：
      // zIndex(3) 压在列表上，遮住最后一项；hitTestBehavior(None) 点不进任何地方；
      // 而下载页本身就是队列列表，每项都带自己的进度 —— 这条纯属重复且挡路，已移除。

      if (this.advancedPanelVisible) {
        PopupScrim({
          showCutout: this.downloadContentWidth > 20 && this.advancedPopupHeight > 0,
          positionedCutout: true,
          cutoutX: 10,
          cutoutY: this.statusBarVp() + uiAdaptiveToolbarHeight(this.downloadContentWidth) + 8,
          cutoutWidth: Math.max(0, this.downloadContentWidth - 20),
          cutoutHeight: this.advancedPopupHeight,
          cutoutRadius: uiRadius(8),
          onDismiss: () => {
            this.closeAdvancedPanel();
          }
        })
          .transition(TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.EaseInOut }))
          .zIndex(15)

        Stack({ alignContent: Alignment.Top }) {
          SearchAdvancedPanel({
            searchModeValue: this.searchMode,
            searchCategory: this.searchCategory,
            advancedSearchEnabled: this.advancedSearchEnabled,
            advanceSearch: this.advanceSearch,
            searchFilterEnabled: true,
            minRating: this.minRating,
            pageFrom: -1,
            pageTo: -1,
            panelMaxHeight: this.advancedPanelMaxHeight(),
            onSearchModeChange: (mode: ListMode) => {
              this.searchMode = mode;
              this.searchSubmitted = false;
              this.refreshDownloadRows();
            },
            onSearchCategoryChange: (category: number) => {
              this.searchCategory = category;
              this.searchSubmitted = false;
              this.refreshDownloadRows();
            },
            onAdvancedEnabledChange: (enabled: boolean) => {
              this.advancedSearchEnabled = enabled;
              this.searchSubmitted = false;
              this.refreshDownloadRows();
            },
            onAdvanceSearchChange: (flags: number) => {
              this.advanceSearch = flags;
              this.searchSubmitted = false;
              this.refreshDownloadRows();
            },
            onMinRatingChange: (rating: number) => {
              this.minRating = rating;
              this.searchSubmitted = false;
              this.refreshDownloadRows();
            },
            onClose: () => {
              this.closeAdvancedPanel();
            },
            onSearch: () => {
              this.closeAdvancedPanel();
              this.applyDownloadSearch();
            }
          })
            .constraintSize({ maxHeight: this.advancedPanelMaxHeight() })
            .onAreaChange((_oldArea: Area, newArea: Area) => {
              this.advancedPopupHeight = Number.parseFloat(newArea.height.toString());
            })
            .transition(TransitionEffect.move(TransitionEdge.TOP)
              .animation({ duration: 180, curve: Curve.EaseOut }))
        }
          .width('100%')
          .height('100%')
          .padding({
            top: this.statusBarVp() + uiAdaptiveToolbarHeight(this.downloadContentWidth) + 8,
            left: 10,
            right: 10
          })
          .hitTestBehavior(HitTestMode.Transparent)
          .zIndex(16)
      }

      FloatingActionDock({ side: this.floatingActionSide,
        extraBottomAvoid: this.dockFabReserve() }) {
        if (this.searchBarVisible && !this.searchSubmitted) {
          SearchActionColumn({
            side: this.floatingActionSide,
            onSearch: () => {
              this.applyDownloadSearch();
            },
            onSideChange: (side: string) => {
              this.floatingActionSideController.handleManualSide(side);
            }
          })
        } else {
          DownloadToolColumn({
            expanded: this.downloadActionsExpanded,
            hasSelection: this.downloadSelectionCount() > 0,
            selectionCount: this.downloadSelectionCount(),
            canOperate: this.downloadSelectionCount() > 0 || this.visibleItems.length > 0,
            canJump: this.downloadJumpTotalPages() > 1,
            canRandom: this.visibleItems.length > 0,
            canRetry: this.hasIncompleteDownloads(),
            maxExpandedHeight: this.downloadToolActionsMaxHeight(),
            // 顶栏已经有同一个「列表标题翻译」按钮，FAB 里再放一个就是重复入口，关掉。
            showTranslationButton: false,
            translationEnabled: this.translationEnabled && this.listTitlesEnabled,
            side: this.floatingActionSide,
            onToggle: () => {
              this.downloadActionsExpanded = !this.downloadActionsExpanded;
            },
            onStatus: () => {
              this.openDownloadStatusPanel();
            },
            onSort: () => {
              this.downloadActionsExpanded = false;
              this.sortPanelVisible = true;
            },
            onJump: () => {
              this.openDownloadJumpPanel();
            },
            onStart: () => {
              this.startSelectedOrFiltered();
            },
            onStop: () => {
              this.stopSelectedOrFiltered();
            },
            onRestore: () => {
              this.restoreDownloadedItems();
            },
            onRematch: () => {
              this.rematchLocalGalleries();
            },
            onDedupe: () => {
              this.openDedupePanel();
            },
            onRandom: () => {
              this.openRandomDownload();
            },
            onRetry: () => {
              this.redownloadIncompleteDownloads();
            },
            onTranslate: () => {
              // 与列表页同一套语义：只切「列表标题翻译」，关闭时不连坐总开关。
              const nextTranslation = !(this.translationEnabled && this.listTitlesEnabled);
              if (nextTranslation) {
                AppStorage.setOrCreate<boolean>(TRANSLATION_ENABLED_KEY, true);
                appSettingsStore.setValue('translation_enabled', 'On');
              }
              AppStorage.setOrCreate<boolean>(TRANSLATION_LIST_TITLES_KEY, nextTranslation);
              appSettingsStore.setValue('translation_list_titles_enabled', nextTranslation ? 'On' : 'Off');
              const toggleContext = getAbilityContext();
              if (toggleContext !== undefined) {
                appSettingsStore.save(toggleContext).catch(() => {
                });
              }
              showTranslationToggleFeedback(this.getUIContext(), nextTranslation, 'list');
            },
            onSelectAll: () => {
              this.selectAllVisibleDownloads();
            },
            onDelete: () => {
              this.deleteSelectedDownloads();
            },
            onExportZip: () => {
              this.exportSelectedDownloadsZip();
            },
            onLabel: () => {
              this.openMoveSelectedDownloadLabel();
            },
            onSideChange: (side: string) => {
              this.floatingActionSideController.handleManualSide(side);
            }
          })
        }
      }

      if (this.statusHintVisible) {
        Row() {
          Text(this.statusHintText)
            .fontSize(12)
            .fontColor(themePrimaryText())
            .textAlign(TextAlign.Center)
            .backgroundColor(themeSurface())
            .padding({ left: 14, right: 14, top: 7, bottom: 7 })
            .borderRadius(uiRadius(16))
            .shadow({ radius: 8, color: themeShadowColor(), offsetX: 0, offsetY: 2 })
            .maxLines(2)
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .position({
          x: 0,
          y: this.viewportHeight > 0 ? Math.max(140, this.viewportHeight * 0.46) : 420
        })
        .hitTestBehavior(HitTestMode.None)
        .transition(TransitionEffect.OPACITY
          .combine(TransitionEffect.translate({ y: 12 }))
          .animation({ duration: 140, curve: Curve.EaseOut }))
        .zIndex(18)
      }

      if (this.settleSummaryVisible) {
        Row() {
          Column({ space: 6 }) {
            Text(this.settleSummaryTitle)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(themePrimaryText())
              .maxLines(2)
            if (this.settleSummaryLines.length > 0) {
              Divider()
                .color(themeDividerColor())
                .margin({ top: 2, bottom: 2 })
              ForEach(this.settleSummaryLines, (line: string) => {
                Text('· ' + line)
                  .fontSize(12)
                  .fontColor(themeSecondaryText())
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }, (line: string) => line)
            }
          }
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 16, right: 16, top: 12, bottom: 12 })
          .backgroundColor(themeSurface())
          .border({ width: 1, color: themeDividerColor() })
          .borderRadius(uiRadius(12))
          .shadow({ radius: 10, color: themeShadowColor(), offsetX: 0, offsetY: 3 })
          .constraintSize({ minWidth: 200, maxWidth: 340 })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .position({
          x: 0,
          y: this.viewportHeight > 0 ? Math.max(120, this.viewportHeight * 0.38) : 380
        })
        .hitTestBehavior(HitTestMode.None)
        .transition(TransitionEffect.OPACITY
          .combine(TransitionEffect.translate({ y: 12 }))
          .animation({ duration: 140, curve: Curve.EaseOut }))
        .zIndex(19)
      }

      if (this.downloadJumpPanelVisible) {
        PopupScrim({
          showCutout: this.downloadJumpPopupHeight > 0,
          positionedCutout: true,
          cutoutX: this.downloadContentWidth > 0 ? Math.max(12, this.downloadContentWidth - 244) : 100,
          cutoutY: this.viewportHeight > 0 ? Math.max(96, this.viewportHeight - 210) : 360,
          cutoutWidth: 220,
          cutoutHeight: this.downloadJumpPopupHeight,
          cutoutRadius: uiRadius(8),
          onDismiss: () => {
            this.closeDownloadJumpPanel();
          }
        })
          .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseInOut }))
          .zIndex(20)

        Column({ space: 10 }) {
          Text(uiText('Jump'))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(themePrimaryText())
            .width('100%')
          Row({ space: 8 }) {
            TextInput({ text: this.downloadJumpDraft, placeholder: (this.downloadJumpPageIndex + 1).toString() })
              .height(uiSearchFieldHeight())
              .layoutWeight(1)
              .type(InputType.Number)
              .fontColor(themePrimaryText())
              .backgroundColor(themeFieldBackground())
              .padding({ left: 10, right: 10 })
              .borderRadius(uiRadius(uiSearchFieldHeight() / 2))
              .onChange((value: string) => {
                this.downloadJumpDraft = value;
              })
              .onSubmit(() => {
                this.submitDownloadJump();
                this.closeDownloadJumpPanel();
              })
            Text('/ ' + this.downloadJumpTotalPages().toString())
              .fontSize(13)
              .fontColor(themeSecondaryText())
          }

          Button(uiText('Jump'))
            .height(36)
            .width('100%')
            .fontSize(13)
            .fontColor(uiMaterialForegroundColor(themeOnPrimaryText()))
            .backgroundColor(uiMaterialBackground(themePrimaryColor()))
            .borderRadius(uiRadius(4))
            .backgroundEffect(uiTransparentButtonBackgroundEffect())
            .systemMaterial(uiButtonMaterial())
            .onClick(() => {
              this.submitDownloadJump();
              this.closeDownloadJumpPanel();
            })
        }
        .width(220)
        .padding(12)
        .backgroundColor(themeSurface())
        .borderRadius(uiRadius(8))
        .shadow({
          radius: 12,
          color: themeShadowColor(),
          offsetX: 0,
          offsetY: 4
        })
        .position({
          x: this.downloadContentWidth > 0 ? Math.max(12, this.downloadContentWidth - 244) : 100,
          y: this.viewportHeight > 0 ? Math.max(96, this.viewportHeight - 210) : 360
        })
        .onAreaChange((_oldArea: Area, newArea: Area) => {
          this.downloadJumpPopupHeight = Number.parseFloat(newArea.height.toString());
        })
        .zIndex(21)
      }

      if (this.statusFilterPanelVisible) {
        DownloadStatusFilterOverlay({
          selectedStatuses: $statusFilterDraft,
          onCancel: () => {
            this.closeDownloadStatusPanel();
          },
          onApply: () => {
            this.applyDownloadStatusFilter();
          }
        })
          .zIndex(24)
          .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseInOut }))
      }
      if (this.sortPanelVisible) {
        SettingsOptionPanel({
          title: 'Sort',
          summary: 'Author sorting uses artist tags; unknown authors are placed last.',
          value: this.sortMode,
          options: DOWNLOAD_SORT_OPTIONS,
          onBack: () => { this.sortPanelVisible = false; },
          onSelect: (value: string) => { this.applyDownloadSort(value); }
        })
          .zIndex(25)
      }
    }
    .id('download-list-pane')
    .width(this.useSplitLayout() ? this.splitListPaneWidth() : '100%')
    .height('100%')
    .backgroundColor(themePageBackground())
    .onTouch((event: TouchEvent) => {
      if (shouldUpdateSplitPaneFocus(event)) {
        this.activeSplitPane = SPLIT_PANE_FOCUS_LEFT;
      }
    })
    .gesture(
      PanGesture({ fingers: 1, direction: PanDirection.Left, distance: 28 })
        .onActionEnd((event: GestureEvent | undefined) => {
          this.handleOpenDownloadLabelDrawerPan(event);
        })
    )
    .animation({ duration: this.splitDragging ? 0 : 220, curve: Curve.EaseOut })
  }

  build() {
    if (this.showTagSearch) {
      GalleryListScene({
        sceneTitle: this.tagSearchTitle.length > 0 ? this.tagSearchTitle : 'Search',
        listMode: 'Search',
        sourceRoute: GalleryRoute.Home,
        initialKeyword: this.tagSearchKeyword,
        initialSearchMode: this.tagSearchMode,
        initialSearchCategory: this.tagSearchCategory,
        initialAdvancedSearchEnabled: false,
        initialAdvanceSearch: DEFAULT_ADVANCE_SEARCH,
        initialSearchSubmitted: true,
        initialImagePath: this.tagSearchImagePath,
        initialCoverSearchSource: this.tagSearchCoverSource,
        initialImageUseSimilarityScan: this.tagSearchImageUseSimilarity,
        initialImageOnlySearchCovers: this.tagSearchImageOnlyCovers,
        initialImageShowExpunged: this.tagSearchImageShowExpunged,
        isSearchResultScene: true,
        onBack: () => {
          this.closeTagSearch();
        }
      })
        .transition(this.restoreDetailWithFade ?
          TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseInOut }) :
          TransitionEffect.move(TransitionEdge.END).animation({ duration: 300, curve: Curve.EaseOut }))
    } else {
      Stack({ alignContent: Alignment.TopStart }) {
        this.downloadListPane()

        if (this.blockingBusyVisible) {
          BlockingBusyOverlay({ message: this.blockingBusyMessage,
            progressText: this.blockingBusyProgressText,
            isDone: this.blockingBusyIsDone,
            onDismiss: () => {
              this.hideBlockingBusy();
            },
            onScrimTap: () => {
              // F-120 红线：进行中点外部不动（防误触中断），完成态关闭。
              if (this.blockingBusyIsDone) {
                this.hideBlockingBusy();
              }
            }
          })
            .zIndex(40)
            .transition(TransitionEffect.OPACITY.animation({ duration: 140, curve: Curve.EaseOut }))
        }

        if (this.matchDialogVisible) {
          BlockingBusyOverlay({ message: this.blockingBusyMessage,
            progressText: this.blockingBusyProgressText,
            isDone: this.matchDialogDone,
            showStop: !this.matchDialogDone,
            showMinimize: !this.matchDialogDone,
            items: this.downloadMatchItems,
            runningIndex: this.downloadMatchProgress.state === 'matching' ?
              this.downloadMatchProgress.current - 1 : -1,
            onStop: () => {
              downloadMatchService.requestStop();
            },
            onMinimize: () => {
              this.minimizeMatchDialog();
            },
            onDismiss: () => {
              this.dismissMatchDialog();
            },
            onScrimTap: () => {
              // F-120 红线：点弹窗外部=进行中切后台，完成态关闭（不放右上 ×）。
              if (this.matchDialogDone) {
                this.dismissMatchDialog();
              } else {
                this.minimizeMatchDialog();
              }
            } })
            .zIndex(40)
            .transition(TransitionEffect.OPACITY.animation({ duration: 140, curve: Curve.EaseOut }))
        }

        // 最小化圆点（F-120 重设计）：与 FAB 动作按钮同一套玻璃材质（44vp 圆、
        // 1px 高光边、接触阴影），进行中 spinner+百分比，完成态主题色对勾。
        // F-130（用户反馈）：玻璃材质与 FAB 二级菜单完全融入，临时指示物必须显眼——
        // 改用主题主色实底 + 主色之上的反色内容（themeOnPrimaryText 随深浅色自动反色）。
        if (this.matchDialogMinimized) {
          Stack({ alignContent: Alignment.Center }) {
            if (!this.matchDialogDone) {
              LoadingProgress()
                .width(22)
                .height(22)
                .color(themeOnPrimaryText())
                .offset({ x: 0, y: -4 })
              Text(Math.round(this.downloadMatchProgress.current * 100 /
                Math.max(1, this.downloadMatchProgress.total)).toString() + '%')
                .fontSize(9)
                .fontWeight(FontWeight.Medium)
                .fontColor(themeOnPrimaryText())
                .width(44)
                .textAlign(TextAlign.Center)
                .position({ x: 0, y: 30 })
            } else {
              SymbolGlyph($r('sys.symbol.checkmark_circle'))
                .fontSize(26)
                .fontWeight(FontWeight.Bold)
                .fontColor([themeOnPrimaryText()])
            }
          }
          .width(44)
          .height(44)
          .backgroundColor(themePrimaryColor())
          .shadow({ radius: 10, color: themeShadowColor(), offsetX: 0, offsetY: 3 })
          // 圆形（F-124 用户反馈：漏圆角成方块）+ 位置避开顶部搜索栏，
          // 悬浮在列表区右上（覆盖列表内容可接受，不覆盖功能控件）。
          .borderRadius(uiRadius(22))
          .clip(true)
          .position({ x: this.downloadContentWidth > 0 ? this.downloadContentWidth - 56 : 1160,
            y: this.statusBarVp() + 130 })
          .zIndex(40)
          .onClick(() => {
            this.restoreMatchDialog();
          })
        }

        if (this.showReader) {
          ReaderSessionScene({
            restoreAppChromeOnExit: true,
            onBack: () => {
              this.closeEmbeddedReader();
            }
          })
            .width('100%')
            .height('100%')
            .zIndex(50)
            .transition(TransitionEffect.OPACITY.animation({ duration: 220, curve: Curve.EaseInOut }))
        }
      if (this.showDetail || this.downloadLabelManagerVisible) {
        SplitPaneDivider({
          x: this.useSplitLayout() ? this.splitListPaneWidth() : 0,
          dividerVisible: this.useSplitLayout(),
          dragging: this.splitDragging,
          fadeTransition: this.restoreDetailWithFade,
          onSplitDragStart: () => {
            this.splitDragging = true;
            this.splitDragStartWidth = this.splitListPaneWidth();
          },
          onSplitDragUpdate: (offsetX: number) => {
            this.updateSplitPaneByOffset(offsetX);
          },
          onSplitDragEnd: () => {
            this.finishSplitPaneDrag();
          }
        })

      }

        // F-123 非全屏卡片（用户要求）：普通用户直观的弹窗+列表+勾选。
        // 点弹窗外部关闭（红线）；点条目隐藏弹窗看图册，关详情自动恢复；
        // 底部按钮在卡片内，天然避开 dock 底栏。
        Stack({ alignContent: Alignment.Center }) {
          PopupScrim({
            onDismiss: () => {
              this.closeDedupePanel();
            }
          })

          Column({ space: 10 }) {
            Row({ space: 8 }) {
              Text(uiText('Duplicate check'))
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor(themePrimaryText())
              Blank()
              Text(uiStatusText(this.dedupeHeaderSummary()))
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(themePrimaryText())
            }
            .width('100%')

            if (this.dedupeComputing) {
              Row({ space: 10 }) {
                LoadingProgress()
                  .width(22)
                  .height(22)
                  .color(themePrimaryColor())
                Text(uiText('Comparing image fingerprints...'))
                  .fontSize(13)
                  .fontColor(themeSecondaryText())
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
              .padding({ top: 20, bottom: 20 })
            }
            if (!this.dedupeComputing && this.dedupeGroups.length === 0 &&
              this.dedupeSuspectGroups.length === 0) {
              Text(uiText('No duplicates found'))
                .fontSize(13)
                .fontColor(themeSecondaryText())
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding({ top: 16, bottom: 16 })
            }

            Scroll(this.dedupeScroller) {
              Column({ space: 12 }) {
                ForEach(this.dedupeGroups, (members: DownloadInfo[]) => {
                  Column({ space: 6 }) {
                    ForEach(members, (member: DownloadInfo, memberIndex: number) => {
                      Row({ space: 10 }) {
                        // 行首勾选框（F-123 用户要求）：勾=标记删除，直观。
                        Checkbox({ name: this.dedupeKeyOf(member) })
                          .select(this.isDedupeMarked(member))
                          .selectedColor(themeDangerText())
                          .width(22)
                          .height(22)
                          .onChange((checked: boolean) => {
                            if (checked !== this.isDedupeMarked(member)) {
                              this.toggleDedupeMark(member);
                            }
                          })
                        Image(this.dedupeThumbSource(member))
                          .width(46)
                          .height(60)
                          .objectFit(ImageFit.Cover)
                          .borderRadius(uiRadius(8))
                          .backgroundColor(themeSurfaceVariant())
                        Column({ space: 3 }) {
                          Text(member.title)
                            .fontSize(14)
                            .fontWeight(FontWeight.Medium)
                            .fontColor(themePrimaryText())
                            .maxLines(2)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                            .width('100%')
                          Text(uiText('Marked for delete') + ' · ' +
                            (member.total > 0 ? member.total : member.pages).toString() + 'P')
                            .fontSize(12)
                            .fontColor(this.isDedupeMarked(member) ?
                              themeDangerText() : themeSecondaryText())
                            .visibility(memberIndex === 0 ? Visibility.None : Visibility.Visible)
                        }
                        .layoutWeight(1)
                        .alignItems(HorizontalAlign.Start)
                        // 行尾「查看」：淡色胶囊，与 app 圆钮风格一致。
                        Text(uiText('View'))
                          .fontSize(13)
                          .fontWeight(FontWeight.Bold)
                          .fontColor(themePrimaryColor())
                          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                          .borderRadius(uiRadius(14))
                          .backgroundColor(themeSurfaceVariant())
                          .flexShrink(0)
                      }
                      .width('100%')
                      .padding(10)
                      .borderRadius(uiRadius(10))
                      // F-139 美化：未选中行不再整行大白框——透明底+底部分隔线
                      //（列表式轻排版），只有标记删除的行才整行红底高亮。
                      .backgroundColor(this.isDedupeMarked(member) ?
                        uiMaterialBackground(themeDangerBackground()) : Color.Transparent)
                      .border({ width: 1, color: this.isDedupeMarked(member) ?
                        themeDangerText() : Color.Transparent })
                      // 点条目主体 = 隐藏弹窗 → 打开图册详情（对比）→ 关详情自动恢复。
                      .onClick(() => {
                        this.hideDedupeForDetail();
                        this.openDetailNow(member);
                      })
                    }, (member: DownloadInfo) => this.dedupeKeyOf(member))
                  }
                  .width('100%')
                }, (members: DownloadInfo[]) => members[0].gid.toString())
                if (this.dedupeSuspectGroups.length > 0) {
                  // F-190：只留标题。用户明确要求：没有明确重复时直接给「疑似重复」，
                  // 不要再叠「没有发现重复」和「按标题归一化／默认不选中」这些解释。
                  Text(uiText('Suspected duplicate'))
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(themeSecondaryText())
                    .width('100%')
                    .padding({ top: 8, bottom: 2 })
                }
                ForEach(this.dedupeSuspectGroups, (members: DownloadInfo[]) => {
                  Column({ space: 6 }) {
                    ForEach(members, (member: DownloadInfo, memberIndex: number) => {
                      Row({ space: 10 }) {
                        // 疑似组默认不选中：勾选框初始为 false，用户手动勾选才标记删除。
                        Checkbox({ name: this.dedupeKeyOf(member) })
                          .select(this.isDedupeMarked(member))
                          .selectedColor(themeDangerText())
                          .width(22)
                          .height(22)
                          .onChange((checked: boolean) => {
                            if (checked !== this.isDedupeMarked(member)) {
                              this.toggleDedupeMark(member);
                            }
                          })
                        Image(this.dedupeThumbSource(member))
                          .width(46)
                          .height(60)
                          .objectFit(ImageFit.Cover)
                          .borderRadius(uiRadius(8))
                          .backgroundColor(themeSurfaceVariant())
                        Column({ space: 3 }) {
                          Text(member.title)
                            .fontSize(14)
                            .fontWeight(FontWeight.Medium)
                            .fontColor(themePrimaryText())
                            .maxLines(2)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                            .width('100%')
                          // F-162 用户要求：红字提示放相册名字下面，不占太多空间。
                          Text(uiText('Suspected duplicate') + ' · ' +
                            (member.total > 0 ? member.total : member.pages).toString() + 'P')
                            .fontSize(12)
                            .fontColor(themeDangerText())
                        }
                        .layoutWeight(1)
                        .alignItems(HorizontalAlign.Start)
                        if (memberIndex === 0) {
                          Text(uiText('Ignore'))
                            .fontSize(13)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(themeSecondaryText())
                            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                            .borderRadius(uiRadius(14))
                            .backgroundColor(themeSurfaceVariant())
                            .flexShrink(0)
                            .onClick(() => {
                              this.ignoreSuspectGroup(members);
                            })
                        }
                      }
                      .width('100%')
                      .padding(10)
                      .borderRadius(uiRadius(10))
                      .backgroundColor(Color.Transparent)
                      .border({ width: 1, color: this.isDedupeMarked(member) ?
                        themeDangerText() : Color.Transparent })
                      .onClick(() => {
                        this.hideDedupeForDetail();
                        this.openDetailNow(member);
                      })
                    }, (member: DownloadInfo) => this.dedupeKeyOf(member))
                  }
                  .width('100%')
                }, (members: DownloadInfo[]) => this.dedupeSuspectKey(members))
              }
              .width('100%')
            }
            .height(this.dedupeListHeight())
            .width('100%')
            .scrollBar(BarState.Off)

            Row({ space: 10 }) {
              Button(uiText('Delete marked'))
                .layoutWeight(1)
                .height(40)
                .fontSize(13)
                .fontColor(uiMaterialForegroundColor(themeDangerText()))
                .backgroundColor(uiMaterialBackground(themeDangerBackground()))
                .enabled(this.dedupeMarked.length > 0)
                .onClick(() => {
                  this.requestDedupeDelete();
                })
              Button(uiText('Close'))
                .layoutWeight(1)
                .height(40)
                .fontSize(13)
                .fontColor(themePrimaryText())
                .backgroundColor(themeSurfaceVariant())
                .onClick(() => {
                  this.closeDedupePanel();
                })
            }
            .width('100%')
          }
          .width('92%')
          .constraintSize({ maxWidth: 480, maxHeight: '78%' })
          .padding(16)
          // F-139（用户反馈）：底保持毛玻璃沉浸但提亮近白（对比度）、
          // 边框用鸿蒙玻璃的「上亮下暗」渐变白线描边。
          .backgroundColor(uiSelectPopupBackground(themeSurface()))
          .border(uiDockHighlightBorder())
          .shadow(uiDialogSurfaceShadow())
          .borderRadius(uiRadius(16))
          .backgroundBlurStyle(uiDialogBlurStyle(), uiDialogBlurOptions())
          .systemMaterial(uiDialogMaterial())
          .zIndex(1)
        }
        .width('100%')
        .height('100%')
        .zIndex(30)
        .transition(TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.EaseOut }))
          .visibility(this.dedupePanelVisible ? Visibility.Visible : Visibility.None)

      // 查重删除确认层：删除会连同本机文件一起清掉，必须先说清楚再执行。
      if (this.dedupeDeleteConfirmVisible) {
        Column() {
          Column({ space: 12 }) {
            Text(uiText('Delete marked items?'))
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(themePrimaryText())
              .width('100%')
            Text(uiText('This removes the gallery records and their local files. It cannot be undone.'))
              .fontSize(13)
              .fontColor(themeSecondaryText())
              .width('100%')
            Row({ space: 8 }) {
              Text(this.dedupeDeleteDontAsk ? '☑' : '☐')
                .fontSize(18)
                .fontColor(this.dedupeDeleteDontAsk ? themePrimaryColor() : themeSecondaryText())
              Text(uiText('Do not ask again'))
                .fontSize(13)
                .fontColor(themePrimaryText())
            }
            .width('100%')
            .onClick(() => {
              this.dedupeDeleteDontAsk = !this.dedupeDeleteDontAsk;
            })
            Row({ space: 10 }) {
              Button(uiText('Cancel'))
                .layoutWeight(1)
                .height(40)
                .fontSize(13)
                .fontColor(themePrimaryText())
                .backgroundColor(themeSurfaceVariant())
                .onClick(() => {
                  this.dedupeDeleteConfirmVisible = false;
                })
              Button(uiText('Delete'))
                .layoutWeight(1)
                .height(40)
                .fontSize(13)
                .fontColor(uiMaterialForegroundColor(themeDangerText()))
                .backgroundColor(uiMaterialBackground(themeDangerBackground()))
                .onClick(() => {
                  this.confirmDedupeDelete();
                })
            }
            .width('100%')
          }
          .width('86%')
          .constraintSize({ maxWidth: 420 })
          .padding(16)
          .backgroundColor(uiSelectPopupBackground(themeSurface()))
          .border(uiDockHighlightBorder())
          .shadow(uiDialogSurfaceShadow())
          .borderRadius(uiRadius(16))
          .backgroundBlurStyle(uiDialogBlurStyle(), uiDialogBlurOptions())
          .systemMaterial(uiDialogMaterial())
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#66000000')
        .zIndex(45)
        .onClick(() => {
          this.dedupeDeleteConfirmVisible = false;
        })
      }
      if (this.showDetail) {
        if (this.localDetailGid > 0) {
          LocalGalleryDetailScene({
            item: this.localDetailItem(),
            statusBarHeight: this.statusBarVp(),
            onBack: () => {
              this.closeDetail();
            },
            onRead: (index: number) => {
              this.openLocalReader(this.localDetailItem(), index);
            },
            onRemove: () => {
              this.confirmRemoveLocalGallery(this.localDetailItem());
            },
            onMetaRefreshed: (pages: number, bytes: number) => {
              this.applyLocalMeta(this.localDetailItem(), pages, bytes);
            }
          })
            // 详情面板按 gid 绑定身份：换一本图册必须重建组件，
            // 否则 @Prop 更新时机一慢，页面还停在上一本的预览与页数上（货不对板的另一半）。
            .id('local-detail-' + this.localDetailGid.toString())
            .width(this.useSplitLayout() ? this.splitSidePaneWidth() : '100%')
            .height('100%')
            .position({ x: this.useSplitLayout() ? this.splitListPaneWidth() + 1 : 0, y: 0 })
            .onTouch((event: TouchEvent) => {
              if (shouldUpdateSplitPaneFocus(event)) {
                this.activeSplitPane = SPLIT_PANE_FOCUS_RIGHT;
              }
            })
            .zIndex(5)
            .animation({ duration: this.splitDragging ? 0 : 220, curve: Curve.EaseOut })
            .transition(this.restoreDetailWithFade ?
              TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseInOut }) :
              TransitionEffect.move(TransitionEdge.END).animation({ duration: 300, curve: Curve.EaseOut }))
        } else {
          GalleryDetailHostScene({
            detailLink: this.detailLink,
            listRequestUrl: '',
            onBack: () => {
              this.closeDetail();
            },
            onShowEmbeddedReader: () => {
              this.showReader = true;
            },
            onOpenSearch: (request: DetailSearchRequest) => {
              this.openRemoteSearch(request);
            },
            onDetailLoaded: (detail: GalleryDetail) => {
              this.detail = detail;
              ehDownloadStore.updateGallery(detail);
              // F-138：云端确认 OK 的元数据固化进图册目录 meta 文件。
              const dlItem = ehDownloadStore.getItemByGid(detail.gid);
              if (dlItem !== undefined && dlItem.archiveUri.length > 0) {
                writeGalleryMetaFile(dlItem.archiveUri, dlItem);
              }
              this.persistDownloads();
            }
          })
            .width(this.useSplitLayout() ? this.splitSidePaneWidth() : '100%')
            .height('100%')
            .position({ x: this.useSplitLayout() ? this.splitListPaneWidth() + 1 : 0, y: 0 })
            .onTouch((event: TouchEvent) => {
              if (shouldUpdateSplitPaneFocus(event)) {
                this.activeSplitPane = SPLIT_PANE_FOCUS_RIGHT;
              }
            })
            .zIndex(5)
            .animation({ duration: this.splitDragging ? 0 : 220, curve: Curve.EaseOut })
            .transition(this.restoreDetailWithFade ?
              TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseInOut }) :
              TransitionEffect.move(TransitionEdge.END).animation({ duration: 300, curve: Curve.EaseOut }))
        }
      }

      if (this.downloadLabelManagerVisible) {
        DownloadLabelManagerScene({
          labels: this.labels,
          statusBarHeight: this.statusBarVp(),
          onBack: () => {
            this.closeDownloadLabelManager();
          },
          onAdd: () => {
            this.openAddDownloadLabel();
          },
          onRename: (label: string, value: string) => {
            this.renameDownloadLabel(label, value);
          },
          onDelete: (label: string) => {
            this.confirmDeleteDownloadLabel(label);
          },
          onMove: (from: number, to: number) => {
            this.moveDownloadLabel(from, to);
          }
        })
          .width(this.useSplitLayout() ? this.splitSidePaneWidth() : '100%')
          .height('100%')
          .position({ x: this.useSplitLayout() ? this.splitListPaneWidth() + 1 : 0, y: 0 })
          .onTouch((event: TouchEvent) => {
            if (shouldUpdateSplitPaneFocus(event)) {
              this.activeSplitPane = SPLIT_PANE_FOCUS_RIGHT;
            }
          })
          // F-120：从查重面板点条目进详情，详情层必须盖住查重面板(zIndex 30)。
          .zIndex(35)
          .animation({ duration: this.splitDragging ? 0 : 220, curve: Curve.EaseOut })
          .transition(TransitionEffect.asymmetric(
            TransitionEffect.move(TransitionEdge.END).animation({ duration: 260, curve: Curve.EaseOut }),
            TransitionEffect.move(TransitionEdge.END).animation({ duration: 220, curve: Curve.EaseIn })))
      }

      if (this.downloadLabelDrawerVisible) {
        RightSidePanelLayer({
          layerWidth: this.downloadListOverlayWidth(),
          drawerLeft: this.downloadLabelDrawerLeft(),
          drawerOffsetX: this.downloadLabelDrawerOffsetX,
          overlayOpacity: this.downloadLabelDrawerOverlayOpacity,
          layerZIndex: 30,
          onClose: () => {
            this.closeDownloadLabelDrawer();
          }
        }) {
          DownloadLabelDrawer({
            statusBarHeight: this.statusBarVp(),
            labels: this.labels,
            items: this.items,
            selectedLabel: this.selectedDownloadLabel,
            onSelect: (label: string) => {
              this.selectDownloadLabel(label);
            },
            onDefaultLabel: () => {
              this.openDefaultDownloadLabelDialog();
            },
            onSettings: () => {
              this.openDownloadLabelManager();
            }
          })
        }
      }

      if (this.defaultDownloadLabelDialogVisible) {
        DownloadLabelSelectionDialog({
          title: 'Default download label',
          labels: this.labels,
          selectedLabel: defaultDownloadLabelChoice() === DOWNLOAD_LABEL_OPTION_ASK ?
            DOWNLOAD_LABEL_OPTION_ASK : defaultDownloadLabelChoice(),
          includeAsk: true,
          panelMaxHeight: Math.max(320, this.viewportHeight - 24),
          onSelect: (label: string) => {
            this.selectDefaultDownloadLabel(label);
          },
          onClose: () => {
            this.defaultDownloadLabelDialogVisible = false;
          }
        })
          .width(this.downloadListOverlayWidth())
          .height('100%')
          .position({ x: 0, y: 0 })
          .zIndex(35)
      }

      if (this.moveDownloadLabelDialogVisible) {
        DownloadLabelSelectionDialog({
          title: 'Move to label',
          labels: this.labels,
          selectedLabel: '',
          includeAsk: false,
          showAddButton: true,
          panelMaxHeight: Math.max(320, this.viewportHeight - 24),
          onSelect: (label: string) => {
            this.moveSelectedDownloadsToLabel(label);
          },
          onAdd: () => {
            this.openAddDownloadLabel();
          },
          onClose: () => {
            this.moveDownloadLabelDialogVisible = false;
          }
        })
          .width(this.downloadListOverlayWidth())
          .height('100%')
          .position({ x: 0, y: 0 })
          .zIndex(35)
      }

      if (this.downloadLabelEditDialogVisible) {
        DownloadLabelEditDialog({
          title: 'New label',
          value: $downloadLabelEditValue,
          onConfirm: () => {
            this.confirmDownloadLabelEdit();
          },
          onClose: () => {
            this.downloadLabelEditDialogVisible = false;
          }
        })
          .width(this.moveDownloadLabelDialogVisible ?
            this.downloadListOverlayWidth() : this.downloadSideOverlayWidth())
          .height('100%')
          .position({
            x: this.moveDownloadLabelDialogVisible ? 0 : this.downloadSideOverlayLeft(),
            y: 0
          })
          .zIndex(36)
      }

      if (this.deleteConfirmVisible) {
        DownloadDeleteConfirmDialog({
          itemCount: this.deleteConfirmCount,
          cloudAvailable: this.deleteConfirmCloudAvailable,
          onRemoveRecords: () => {
            const selected = this.selectedDownloadItems();
            this.closeDeleteConfirm();
            this.removeSelectedRecordsOnly(selected);
          },
          onDeleteLocal: () => {
            const selected = this.selectedDownloadItems();
            this.closeDeleteConfirm();
            if (this.deleteConfirmCloudAvailable) {
              this.deleteSelectedLocalOnly(selected);
            } else {
              this.removeSelectedDownloads(selected);
            }
          },
          onDeleteCloud: () => {
            const selected = this.selectedDownloadItems();
            this.closeDeleteConfirm();
            this.deleteSelectedFromCloud(selected);
          },
          onClose: () => {
            this.closeDeleteConfirm();
          }
        })
          .width('100%')
          .height('100%')
          .position({ x: 0, y: 0 })
          .zIndex(70)
      }

      if (this.askVisible) {
        ConfirmActionOverlay({
          title: this.askTitle,
          message: this.askMessage,
          confirmLabel: this.askPrimaryLabel,
          altLabel: this.askSecondaryLabel,
          danger: this.askDanger,
          showCancel: this.askWithCancel,
          onCancel: () => {
            this.runAskCancel();
          },
          onConfirm: () => {
            this.runAskPrimary();
          },
          onAlt: () => {
            this.runAskSecondary();
          }
        })
          .width('100%')
          .height('100%')
          .position({ x: 0, y: 0 })
          .zIndex(72)
      }
      }
      .id('download-scene-root')
      .width('100%')
      .height('100%')
      .backgroundColor(themePageBackground())
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        this.updateSceneContentWidth(areaDimensionToVp(newArea.width, (value: number) => this.getUIContext().px2vp(value)));
      })
    }
  }

  private showDeleteProcessedZipDialog(result: DownloadZipImportResult): void {
    const message = uiStatusText('ZIP import summary: processed ' + result.processed.toString() + ', skipped ' +
      result.skipped.toString() + '. Delete processed archives?');
    this.askPaths = result.processedPaths;
    this.askConfirm('zipDelete', uiText('ZIP archives processed'), message,
      uiText('Delete'), uiText('Keep'), true, false);
  }
}

// F-150g：完成报告持久化结构——应用被杀重开后恢复匹配结果弹窗。
// F-175：查重面板持久化结构——侧滑返回后组件重建时恢复弹窗与分组。
interface DedupePanelPersist {
  groups: number[][];
  suspect: number[][];
  ignored: string[];
}

interface MatchReportPersist {
  report: DownloadMatchReport;
  revision: number;
  dismissed: boolean;
  minimizedAtDone: boolean;
  time: string;
}
