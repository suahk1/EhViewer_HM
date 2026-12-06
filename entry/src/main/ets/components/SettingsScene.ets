import { common } from '@kit.AbilityKit';
import { fileUri, picker } from '@kit.CoreFileKit';
import { promptAction } from '@kit.ArkUI';
import { healMissingThumbnailUrls } from '../services/ThumbnailHealService';
import { refreshEhHostIpsFromDoh, writeNetworkStateDump } from '../services/NetworkConfig';
import { healLocalDirectoryBindings } from '../services/LocalBindingHealService';
import { stageLocalGalleryDirectories, writeDirectoryIndex } from '../services/DirectoryExportService';
import { bumpDockRevision, dockMode } from '../services/DockLayoutStore';
import { importRawTreeArchives } from '../services/RawTreeImportService';
import { DockLayoutEditor } from './DockLayoutEditor';
import { writeDownloadAudit } from '../services/DownloadAuditService';
import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { http } from '@kit.NetworkKit';

import { GalleryInfo, GallerySite } from '../model/GalleryModels';
import { reportAppOverlayHidden } from '../services/AppChromeSignal';
import { ehBookmarkStore } from '../services/EhBookmarkStore';
import { BrowsePositionsBackupInfo, ehBrowsePositionStore } from '../services/EhBrowsePositionStore';
import { ehCookieStore } from '../services/EhCookieStore';
import {
  DOWNLOAD_LOCATION_APP_FILES,
  DOWNLOAD_LOCATION_DOWNLOADS,
  DownloadMigrationProgress,
  ehDownloadFileStore,
  invalidateDownloadRootIndex
} from '../services/EhDownloadFileStore';
import { DownloadInfo, DownloadLabel, DownloadState, ehDownloadStore } from '../services/EhDownloadStore';
import { probePageImageHosts } from '../services/NetworkProbeService';
import { verifyMissingCloudGalleries } from '../services/DownloadCloudStateService';
import { downloadMatchService } from '../services/DownloadMatchService';
import { ehDownloadManager } from '../services/EhDownloadManager';
import { RemoteStorageProfile, remoteStorageProfileStore } from '../services/RemoteStorageProfiles';
import { remoteStorageSyncService } from '../services/RemoteStorageSyncService';
import { syncTombstoneStore } from '../services/SyncTombstoneStore';

import { ehHistoryStore } from '../services/EhHistoryStore';
import { ehSearchHistoryStore } from '../services/EhSearchHistoryStore';
import { ehLocalFavoritesStore } from '../services/EhLocalFavoritesStore';
import {
  DownloadMetadataRestoreResult,
  rebuildImportedHistoryMetadata,
} from '../services/DownloadMetadataRestore';
import {
  DownloadZipImportResult,
  importZipArchivesFromFolder,
  lastZipImportShortage,
  lastZipImportUnsafe,
} from '../services/DownloadZipImportService';
import {
  importLocalGalleryFolder,
  LocalImportProgress,
  LocalImportReport,
} from '../services/LocalFolderImportService';
import {
  FLOATING_ACTION_HOLDING_HAND_REVISION_KEY,
  FLOATING_ACTION_HOLDING_HAND_SETTING_KEY,
  MULTI_DEVICE_CONTINUATION_SETTING_KEY,
  HISTORY_INFO_SIZE_KEY,
  appSettingsStore,
  historyInfoSizeLimitFromValue,
  normalizeHistoryInfoSizeOption,
  SettingImportResult,
  SettingEntry,
  defaultSettingEntries,
} from '../services/AppSettingsStore';
import {
  SavedTranslationApi,
  cloneSavedTranslationApis,
  createSavedTranslationApi,
  findSavedTranslationApi,
  parseCustomTranslationPromptProfiles,
  parseSavedTranslationApis,
  serializeSavedTranslationApis,
  TranslationPromptProfile,
  uniqueTranslationApiName,
} from '../services/TranslationSupport';
import {
  allReaderPresetProfiles,
  applyReaderPresetValues,
  findReaderPresetProfile,
  parseCustomReaderPresetProfiles,
  READER_CUSTOM_PRESETS_SETTING_KEY,
  ReaderPresetProfile,
} from '../services/ReaderPresetSupport';
import { EhHttpClient, NetworkDiagnosticResult } from '../services/EhHttpClient';
import {
  currentDnsOverHttpsStatusText,
  ensureEhHostRules,
  isEhDirectConnectionProbeEnabled,
  socks5ProxySupported,
  startEhDirectConnectionProbe,
  startEhFrontingBenchmark,
} from '../services/NetworkConfig';
import { EhUrl } from '../services/EhUrl';
import { saveUpdateHap, UpdateDownloadControl, UpdateSaveResult } from '../services/UpdateDownloader';
import { releaseUpdateChecker, ReleaseInfo, UpdateCheckResult } from '../services/ReleaseUpdateChecker';
import {
  ehTagTranslationStore,
  EhTagTranslationUpdatePhase,
  EhTagTranslationUpdateResult,
} from '../services/EhTagTranslationStore';
import {
  activeTranslationProvider,
  ehTranslationService,
} from '../services/EhTranslationService';
import {
  TRANSLATION_CONVERSATION_LOG_SETTING_KEY,
  translationConversationLog,
} from '../services/TranslationConversationLog';
import {
  READER_OCR_DEBUG_LOG_SETTING_KEY,
  readerOcrDebugLog,
} from '../services/ReaderOcrDebugLog';
import { galleryPageCache } from '../services/GalleryPageCache';
import { CacheClearResult, CachePruneResult, readerImageCache } from '../services/ReaderImageCache';
import { galleryThumbnailDecodeCache } from '../services/GalleryThumbnailDecodeCache';
import { FilterRule, FILTER_MODE_RATING, FILTER_MODE_TITLE, FILTER_RULE_REVISION_KEY, ehFilterStore } from '../services/EhFilterStore';
import { ehCommentBlacklistStore } from '../services/EhCommentBlacklistStore';
import {
  applyAppChromeImmersiveMode,
  applyAppColorMode,
  mainContentWidthFallbackVp,
  rememberMainContentWidthVp,
} from '../services/WindowChromeController';
import { applyWindowPrivacyMode } from '../services/WindowPrivacy';
import { appLog } from '../services/AppLogService';
import { applyMissionContinuationSetting } from '../services/DistributedContinuationService';
import { parseErrorBodyStore, ParseErrorBodyEntry } from '../services/ParseErrorBodyStore';
import {
  AndroidDataImportSummary,
  importAndroidDatabaseBackup,
  isAndroidDatabaseBackup,
  isAndroidDatabaseFile,
  importAndroidDatabaseBackupFromUri,
} from '../services/AndroidDataImporter';
import {
  APP_VERSION_CODE,
  APP_VERSION_NAME,
  appVersionName,
  appVersionCode,
  APP_AUTHOR_NAME,
  APP_AUTHOR_URL,
  EH_ISSUES_URL,
  EH_RELEASE_URL,
  EH_DONATE_URL,
  EH_REPOSITORY_CONFIGURED,
  EH_REPOSITORY_URL,
  TARGET_PLATFORM,
} from '../services/AppBuildInfo';
import {
  IDENTITY_AUTH_LOCKED_KEY,
  LANGUAGE_REVISION_KEY,
  notifyGalleryTitleChanged,
  notifyLanguageChanged,
  notifyThemeChanged,
  diagnosticTimestamp
, resetSettingsRowsCost, settingsRowsCostText, invalidateAllLocalPresence } from '../shared/AppRuntime';
import {
  currentThemeName,
  themePageBackground,
  themeAccentTextColor,
  themeSecondaryText,
} from '../shared/AppPalette';
import { DEBUG_SETTINGS_PANEL_KEY, pendingDebugAction, settingsPanelFromName, EhBackupBundle, SessionMode, SettingsRowItem, SettingsPanel, SETTINGS_HEADERS, uiText, uiStatusText, setActiveBackHandler, pushActiveBackHandler, runActiveBackHandler, padTwo, getAbilityContext, downloadSizeText, settingEntryValue, cloneStringOptions, isValidProxyHostText, isValidProxyPortText, normalizeProxyOption, formatNetworkDiagnostics, normalizeIdentityAuthenticationOption, normalizeReaderCacheSizeOption } from '../shared/AppRuntime';
import { FilterPanel } from './FilterPanel';
import { BlockingBusyOverlay } from './BlockingBusyOverlay';
import { ConfirmActionOverlay } from './ConfirmActionOverlay';
import { DonateOverlay } from './DonateOverlay';
import { ResultOverlay } from './ResultOverlay';
import { MyTagsPanel } from './MyTagsPanel';
import { ReaderPresetPanel } from './ReaderPresetPanel';
import {
  captureEhAccountWebCookies,
  clearWebSessionCookies,
  prepareEhAccountWebViewCookies,
  SessionScene,
} from './SessionScene';
import { UpdatePromptOverlay } from './UpdatePromptOverlay';
import { WifiMigrationPanel } from './WifiMigrationPanel';
import { RemoteStoragePanel } from './RemoteStoragePanel';
import { CommentBlacklistPanel } from './CommentBlacklistPanel';
import {
  areaDimensionToVp,
  markCurrentRouteRightPane,
  normalizeSplitPaneFocus,
  saveSplitPaneRatio,
  SPLIT_PANE_BREAKPOINT,
  SPLIT_PANE_FOCUS_LEFT,
  SPLIT_PANE_FOCUS_RIGHT,
  SPLIT_PANE_MODAL_Z_INDEX,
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
  DIAGNOSTIC_LOG_TAG,
  EH_LICENSE_URL,
  isDirectTranslationApiKey,
  cleanErrorMessage,
  isCustomTranslationApiField,
  isTranslationSettingKey,
  normalizeSettingsDownloadLocation,
  pickDownloadsOutputPath,
  writeTextFileChunked,
  isNetworkSettingKey,
  normalizeProxyExclusionListText,
  proxyDiagnosticText,
  settingDisplayValueForStatus,
  feedbackIssueUrl,
  errorText,
  yieldToUi,
} from './SettingsSupport';
import { appKeepAlive } from '../services/AppKeepAlive';
import {
  ProxySettingsOverlay,
  DownloadMigrationConfirmOverlay,
  TranslationPromptPanel,
} from './SettingsOverlays';
import {
  SettingsHomePanel,
  SettingsAccountWebPanel,
  SettingsSubToolbar,
  SettingsDetailPanel,
  SettingsOptionPanel,
} from './SettingsPanels';

const SYNC_SECTION_READER_PRESETS: string = 'readerPresets';
const SYNC_SECTION_TRANSLATION_PROMPTS: string = 'translationPrompts';

function cloneSettingsPanelStack(stack: SettingsPanel[]): SettingsPanel[] {
  const result: SettingsPanel[] = [];
  for (let i = 0; i < stack.length; i++) {
    result.push(stack[i]);
  }
  return result;
}

interface SettingsNavigationCache {
  activeSplitPane: string;
  panel: SettingsPanel;
  panelStack: SettingsPanel[];
  webViewUrl: string;
  webViewTitle: string;
  filterNewText: string;
  filterNewMode: number;
  sessionInitialMode: SessionMode;
  homeScrollOffset: number;
  detailScrollOffsets: Map<string, number>;
}

let settingsNavigationCache: SettingsNavigationCache | null = null;
let settingsHomeScrollOffset: number = 0;
const settingsDetailScrollOffsets: Map<string, number> = new Map<string, number>();


@Component
export struct SettingsScene {
  @State panel: SettingsPanel = SettingsPanel.Main;
  @State panelStack: SettingsPanel[] = [SettingsPanel.Main];
  @State signedIn: boolean = ehCookieStore.hasCookies();
  // 设置页里 70 多处操作结果只写这个字段，而它原来在界面上没有渲染位，
  // 用户点导出/导入/测试连接之后什么反馈都看不到。挂一个 Watch，统一转成 toast。
  @State @Watch('onStatusTextChanged') statusText: string = '';
  @State blockingBusyVisible: boolean = false;
  // 完成态（F-134）：同一弹窗把进度内容刷新成结果，点「知道了」关闭。
  @State blockingBusyIsDone: boolean = false;
  // ZIP 导入完成后待询问的「删除已解包原件」（结果弹窗关闭后再弹，不叠加）。
  private pendingZipDeleteResult: DownloadZipImportResult | null = null;
  // 长任务在跑标记：重复点击直接忽略，避免清理类操作被执行两次（R8）
  private runningAction: string = '';
  @State blockingBusyMessage: string = 'Loading...';
  @State blockingBusyProgressText: string = '';
  @State blockingBusyProgressCurrent: number = -1;
  @State blockingBusyProgressTotal: number = -1;
  @State themeName: string = 'Light';
  @State settingEntries: SettingEntry[] = defaultSettingEntries();
  @State optionPickerOpen: boolean = false;
  @State optionKey: string = '';
  @State optionTitle: string = '';
  @State optionSummary: string = '';
  @State optionValue: string = '';
  @State optionOptions: string[] = [];
  @State optionDescriptions: string[] = [];
  @State optionAllowCustomInput: boolean = false;
  @State optionNotice: string = '';
  @State proxySettingsOpen: boolean = false;
  @State downloadMigrationDialogOpen: boolean = false;
  @State downloadMigrationCurrent: string = DOWNLOAD_LOCATION_APP_FILES;
  @State downloadMigrationTarget: string = DOWNLOAD_LOCATION_APP_FILES;
  @State signOutConfirmationVisible: boolean = false;
  // 设置页的返回处理必须走「栈」而不是单槽：下载页/会话页也用 setActiveBackHandler 单槽注册，
  // 谁后注册谁生效，切 Tab 后设置页的返回就会被顶掉（表现为面板里按返回完全没反应）。
  private unregisterSettingsBack: () => void = () => {};
  @State clearLogConfirmationVisible: boolean = false;
  @State restoreConfirmationVisible: boolean = false;
  @State zipDeleteAskVisible: boolean = false;
  @State zipDeleteMessage: string = '';
  private zipDeletePaths: string[] = [];
  // 结果弹窗：功能跑完后必须让用户看清结果并点确认（点弹窗外也可关闭）。
  @State resultVisible: boolean = false;
  @State resultTitle: string = '';
  @State resultMessage: string = '';
  @State resultAltLabel: string = '';
  @State resultConfirmLabel: string = 'OK';
  private resultAltAction: () => void = () => {};
  private resultConfirmAction: () => void = () => {};
  @State webViewUrl: string = '';
  @State webViewTitle: string = '';
  @State filterRules: FilterRule[] = [];
  @State filterNewText: string = '';
  @State filterNewMode: number = FILTER_MODE_TITLE;
  @State settingsRenderRevision: number = 0;
  // F-198：Dock 自定义编辑器可见性。
  @State dockEditorVisible: boolean = false;
  @State sceneContentWidth: number = 0;
  @State splitListRatio: number = splitPaneCurrentRatio();
  @State splitDragging: boolean = false;
  @State activeSplitPane: string = SPLIT_PANE_FOCUS_LEFT;
  @State restorePanelWithFade: boolean = false;
  @State updateDialogVisible: boolean = false;
  private updateDownloadControl: UpdateDownloadControl | null = null;
  @State donateVisible: boolean = false;
  @State updateCurrentVersion: string = '';
  @State updateRelease: ReleaseInfo | null = null;
  @State sessionInitialMode: SessionMode = SessionMode.Password;
  @StorageProp(LANGUAGE_REVISION_KEY) languageRevision: number = 0;
  @StorageProp(SPLIT_PANE_RATIO_REVISION_KEY) @Watch('onSplitPaneRatioRevisionChange') splitPaneRatioRevision: number = 0;
  private client: EhHttpClient = new EhHttpClient();
  private splitDragStartWidth: number = 0;
  private modelPickerRequestVersion: number = 0;
  @Prop @Watch('onResetVersionChanged') resetVersion: number = 0;
  onMenu: () => void = () => {};
  onSignedIn: () => void = () => {};
  // F-150g：设置页触发下载页长任务（重新匹配）时切回下载场景。
  onNavigateToDownloads: () => void = () => {};

  // 自动化测试入口：EntryAbility 从 want.parameters.debug_panel 记下目标面板，
  // 这里在恢复缓存之后覆盖，保证 --ps debug_panel=read 能直接落到阅读面板。
  private applyDebugPanelRequest(): void {
    console.info('[ExtractDebug] applyDebugPanelRequest pending=' + pendingDebugAction.value);
    // F-144：debug_action 先于 debug_panel 早退检查——只带 action 参数也要能直达动作。
    if (pendingDebugAction.value.length > 0) {
      const action = pendingDebugAction.value;
      pendingDebugAction.value = '';
      setTimeout(() => {
        this.runSettingAction(action);
      }, 2500);
    }
    const requested = AppStorage.get<string>(DEBUG_SETTINGS_PANEL_KEY);
    if (requested === undefined || requested.length === 0) {
      return;
    }
    AppStorage.setOrCreate(DEBUG_SETTINGS_PANEL_KEY, '');
    const target = settingsPanelFromName(requested);
    if (target !== undefined) {
      this.panel = target;
      this.panelStack = [SettingsPanel.Main, target];
    }
  }

  aboutToAppear(): void {
    const mountStartedAt = Date.now();
    resetSettingsRowsCost();
    setTimeout(() => {
      console.info('[SettingsPerf] sinceMount=' + (Date.now() - mountStartedAt).toString() +
        'ms ' + settingsRowsCostText());
    }, 2500);
    applyAppChromeImmersiveMode();
    this.syncSceneContentWidthFromWindow();
    this.restoreNavigationCache();
    // 缓存里可能停在子面板，恢复后要按实际面板上报，否则底坞会压在子面板上。
    reportAppOverlayHidden(this.panel !== SettingsPanel.Main);
    markCurrentRouteRightPane(this.useSplitLayout());
    this.unregisterSettingsBack = pushActiveBackHandler(() => this.handleSystemBack());
    this.applyDebugPanelRequest();
    const context = getAbilityContext();
    if (context !== undefined) {
      ehCookieStore.ensureLoaded(context).then(() => {
        this.signedIn = ehCookieStore.hasCookies();
        this.statusText = this.signedIn ? 'Cookie session loaded' : 'Tourist mode';
      }).catch((error: Error) => {
        this.statusText = 'Cookie load failed: ' + errorText(error);
      });
      appSettingsStore.ensureLoaded(context).then(() => {
        this.settingEntries = appSettingsStore.getEntries();
        this.themeName = currentThemeName();
      }).catch((error: Error) => {
        this.statusText = 'Settings load failed: ' + errorText(error);
      });
      ehDownloadStore.ensureLoaded(context).then(() => {
        this.settingsRenderRevision++;
      }).catch(() => {
      });
    } else {
      this.signedIn = ehCookieStore.hasCookies();
      this.statusText = this.signedIn ? 'Cookie session loaded' : 'Tourist mode';
      this.settingEntries = appSettingsStore.getEntries();
      this.themeName = currentThemeName();
    }
  }

  private onStatusTextChanged(): void {
    const message = this.statusText;
    if (message.length === 0) {
      return;
    }
    // 这两个是进页面时的初始状态，不是操作结果，弹出来只会烦人。
    if (message === 'Cookie session loaded' || message === 'Tourist mode') {
      return;
    }
    // 只有「失败」与「动作结果」（导出/清空/复制/保存到）值得弹。
    // 开关和选项保存成功也会写 statusText，界面上开关本身已经翻了、勾已经打上了，
    // 再弹一条就是纯噪音 —— 用户明确反对过。
    const lower = message.toLowerCase();
    const isFailure = lower.indexOf('fail') >= 0 || lower.indexOf('error') >= 0 ||
      lower.indexOf('invalid') >= 0 || lower.indexOf('unavailable') >= 0 ||
      lower.indexOf('cannot') >= 0 || lower.indexOf('needs ') >= 0;
    const isAction = lower.indexOf('export') >= 0 || lower.indexOf('clear') >= 0 ||
      lower.indexOf('saved to') >= 0 || lower.indexOf('copied') >= 0;
    if (!isFailure && !isAction) {
      return;
    }
    this.showToast(message);
  }

  aboutToDisappear(): void {
    this.unregisterSettingsBack();
    this.unregisterSettingsBack = () => {};
    this.saveNavigationCache();
    // 离开设置页时浮层状态一并归还，避免底坞停在收起位。
    reportAppOverlayHidden(false);
  }

  onResetVersionChanged(): void {
    this.resetToTopLevel();
  }

  private handleSystemBack(): boolean {
    if (this.blockingBusyVisible) {
      return true;
    }
    // F-198 修正：底栏项目编辑器是弹窗，侧滑只关弹窗、不动底下面板。
    // 此前漏登记，侧滑直接 closePanel 退回一级界面而弹窗留在原地。
    if (this.dockEditorVisible) {
      this.dockEditorVisible = false;
      this.settingsRenderRevision++;
      return true;
    }
    if (this.donateVisible) {
      this.donateVisible = false;
      return true;
    }
    if (this.zipDeleteAskVisible) {
      this.zipDeleteAskVisible = false;
      return true;
    }
    // F-156：结果弹窗（导出/清历史/检查更新等一切 showResult）必须响应侧滑返回，
    // 与点弹窗外关闭同一语义（仅关闭，不执行确认动作）。此前漏在这里，
    // 导致这类弹窗侧滑关不掉、只能点弹窗外——阅读方向等弹窗正常是因为它们的
    // 状态都在下面的清单里。排查过全部 overlay：resultVisible 是唯一漏网项。
    if (this.resultVisible) {
      this.resultVisible = false;
      this.resultAltLabel = '';
      this.resultConfirmLabel = 'OK';
      this.resultAltAction = () => {};
      this.resultConfirmAction = () => {};
      return true;
    }
    if (this.signOutConfirmationVisible) {
      this.signOutConfirmationVisible = false;
      return true;
    }
    if (this.restoreConfirmationVisible) {
      this.restoreConfirmationVisible = false;
      return true;
    }
    if (this.clearLogConfirmationVisible) {
      this.clearLogConfirmationVisible = false;
      return true;
    }
    if (this.proxySettingsOpen) {
      this.closeProxySettings();
      return true;
    }
    if (this.optionPickerOpen) {
      this.closeOptionPicker();
      return true;
    }
    if (this.downloadMigrationDialogOpen) {
      this.closeDownloadMigrationDialog();
      return true;
    }
    if (this.updateDialogVisible) {
      this.updateDialogVisible = false;
      return true;
    }
    if (this.panel !== SettingsPanel.Main) {
      this.closePanel();
      return true;
    }
    return false;
  }

  private resetToTopLevel(): void {
    this.optionPickerOpen = false;
    this.proxySettingsOpen = false;
    this.downloadMigrationDialogOpen = false;
    this.signOutConfirmationVisible = false;
    this.updateDialogVisible = false;
    this.webViewUrl = '';
    this.webViewTitle = '';
    this.sessionInitialMode = SessionMode.Password;
    this.panel = SettingsPanel.Main;
    this.activeSplitPane = SPLIT_PANE_FOCUS_LEFT;
    this.panelStack = [SettingsPanel.Main];
    this.restorePanelWithFade = false;
    markCurrentRouteRightPane(false);
    this.restoreBackHandler();
    this.clearNavigationCache();
  }

  private openPanel(panel: SettingsPanel): void {
    this.restorePanelWithFade = false;
    // 子面板铺满整页，底坞继续浮在上面会压住内容，和列表滚动收起用同一个信号。
    reportAppOverlayHidden(panel !== SettingsPanel.Main);
    this.activeSplitPane = SPLIT_PANE_FOCUS_RIGHT;
    this.optionPickerOpen = false;
    this.proxySettingsOpen = false;
    if (this.panel === panel) {
      return;
    }
    const nextStack: SettingsPanel[] = [];
    for (let i = 0; i < this.panelStack.length; i++) {
      nextStack.push(this.panelStack[i]);
    }
    nextStack.push(panel);
    this.panelStack = nextStack;
    this.panel = panel;
    markCurrentRouteRightPane(this.useSplitLayout());
    this.saveNavigationCache();
    this.restoreBackHandler();
  }

  private openPrimaryPanel(panel: SettingsPanel): void {
    this.restorePanelWithFade = false;
    this.activeSplitPane = SPLIT_PANE_FOCUS_RIGHT;
    this.optionPickerOpen = false;
    this.proxySettingsOpen = false;
    if (splitPaneModeEnabled() && this.sceneContentWidth >= SPLIT_PANE_BREAKPOINT) {
      this.panelStack = [SettingsPanel.Main, panel];
      this.panel = panel;
      markCurrentRouteRightPane(this.useSplitLayout());
      this.saveNavigationCache();
      this.restoreBackHandler();
      return;
    }
    this.openPanel(panel);
  }

  private closePanel(): void {
    this.restorePanelWithFade = false;
    this.optionPickerOpen = false;
    if (this.panelStack.length <= 1) {
      this.panelStack = [SettingsPanel.Main];
      this.panel = SettingsPanel.Main;
      this.activeSplitPane = SPLIT_PANE_FOCUS_LEFT;
    } else {
      const nextStack: SettingsPanel[] = [];
      for (let i = 0; i < this.panelStack.length - 1; i++) {
        nextStack.push(this.panelStack[i]);
      }
      this.panelStack = nextStack.length > 0 ? nextStack : [SettingsPanel.Main];
      this.panel = this.panelStack[this.panelStack.length - 1];
    }
    this.signedIn = ehCookieStore.hasCookies();
    // 必须在 panel 改成目标值之后上报：用旧 panel 上报会让底坞一直保持收起。
    reportAppOverlayHidden(this.panel !== SettingsPanel.Main);
    markCurrentRouteRightPane(this.useSplitLayout());
    this.saveNavigationCache();
    this.restoreBackHandler();
  }

  private restoreNavigationCache(): void {
    if (settingsNavigationCache === null) {
      return;
    }
    this.panel = settingsNavigationCache.panel;
    this.activeSplitPane = normalizeSplitPaneFocus(settingsNavigationCache.activeSplitPane,
      settingsNavigationCache.panel !== SettingsPanel.Main);
    this.panelStack = cloneSettingsPanelStack(settingsNavigationCache.panelStack);
    this.webViewUrl = settingsNavigationCache.webViewUrl;
    this.webViewTitle = settingsNavigationCache.webViewTitle;
    this.filterNewText = settingsNavigationCache.filterNewText;
    this.filterNewMode = settingsNavigationCache.filterNewMode;
    this.sessionInitialMode = settingsNavigationCache.sessionInitialMode;
    settingsHomeScrollOffset = Math.max(0, settingsNavigationCache.homeScrollOffset);
    settingsDetailScrollOffsets.clear();
    settingsNavigationCache.detailScrollOffsets.forEach((offset: number, key: string) => {
      settingsDetailScrollOffsets.set(key, Math.max(0, offset));
    });
    this.restorePanelWithFade = this.settingsDetailLayerPanel() !== SettingsPanel.Main && shouldFadeRestoredRightPane();
  }

  private saveNavigationCache(): void {
    settingsNavigationCache = {
      activeSplitPane: this.activeSplitPane,
      panel: this.panel,
      panelStack: cloneSettingsPanelStack(this.panelStack),
      webViewUrl: this.webViewUrl,
      webViewTitle: this.webViewTitle,
      filterNewText: this.filterNewText,
      filterNewMode: this.filterNewMode,
      sessionInitialMode: this.sessionInitialMode,
      homeScrollOffset: settingsHomeScrollOffset,
      detailScrollOffsets: new Map<string, number>(settingsDetailScrollOffsets)
    };
  }

  private updateHomeScrollOffset(offset: number): void {
    settingsHomeScrollOffset = Math.max(0, offset);
    this.saveNavigationCache();
  }

  private updateDetailScrollOffset(panel: SettingsPanel, offset: number): void {
    settingsDetailScrollOffsets.set(panel, Math.max(0, offset));
    this.saveNavigationCache();
  }

  private clearNavigationCache(): void {
    settingsNavigationCache = null;
    settingsHomeScrollOffset = 0;
    settingsDetailScrollOffsets.clear();
  }

  private restoreBackHandler(): void {
    setTimeout(() => {
      this.unregisterSettingsBack();
      this.unregisterSettingsBack = pushActiveBackHandler(() => this.handleSystemBack());
    }, 0);
  }

  private settingsDetailLayerPanel(): SettingsPanel {
    for (let i = this.panelStack.length - 1; i >= 0; i--) {
      // Keep the ordinary settings list mounted while a deeper page covers it.
      for (let j = 0; j < SETTINGS_HEADERS.length; j++) {
        if (this.panelStack[i] === SETTINGS_HEADERS[j].panel) {
          return this.panelStack[i];
        }
      }
    }
    return SettingsPanel.Main;
  }

  private updateSceneContentWidth(width: number): void {
    const normalized = Math.floor(width);
    if (normalized <= 0 || Number.isNaN(normalized) || Math.abs(this.sceneContentWidth - normalized) < 1) {
      return;
    }
    this.sceneContentWidth = normalized;
    rememberMainContentWidthVp(normalized);
    markCurrentRouteRightPane(this.useSplitLayout());
  }

  private syncSceneContentWidthFromWindow(): void {
    const width = mainContentWidthFallbackVp((value: number) => this.getUIContext().px2vp(value));
    if (width >= 240) {
      this.updateSceneContentWidth(width);
    }
  }

  onSplitPaneRatioRevisionChange(): void {
    if (!this.splitDragging) {
      this.splitListRatio = splitPaneCurrentRatio();
    }
  }

  private useSplitLayout(): boolean {
    return splitPaneModeEnabled() && this.sceneContentWidth >= SPLIT_PANE_BREAKPOINT &&
      this.settingsDetailLayerPanel() !== SettingsPanel.Main;
  }

  private splitListPaneWidth(): number {
    return splitPaneListWidth(this.sceneContentWidth, this.splitListRatio);
  }

  private splitSidePaneWidth(): number {
    if (!this.useSplitLayout()) {
      return this.sceneContentWidth > 0 ? this.sceneContentWidth : 0;
    }
    return splitPaneSideWidth(this.sceneContentWidth, this.splitListPaneWidth());
  }

  private settingsLayerWidth(): number | string {
    return this.useSplitLayout() ? this.splitSidePaneWidth() : '100%';
  }

  private settingsLayerTranslateX(): number {
    return this.useSplitLayout() ? this.splitListPaneWidth() + 1 : 0;
  }

  private updateSplitPaneByOffset(offsetX: number): void {
    const targetWidth = splitPaneWidthFromDrag(this.sceneContentWidth, this.splitDragStartWidth, offsetX);
    const nextSplitRatio = splitPaneRatioForWidth(this.sceneContentWidth, targetWidth);
    if (Math.abs(nextSplitRatio - this.splitListRatio) < 0.0005) {
      return;
    }
    this.splitListRatio = nextSplitRatio;
  }

  private finishSplitPaneDrag(): void {
    this.splitDragging = false;
    saveSplitPaneRatio(this.splitListRatio);
  }

  private currentGallerySite(): GallerySite {
    return appSettingsStore.getValue('gallery_site', 'E-Hentai') === 'ExHentai' ? GallerySite.Ex : GallerySite.E;
  }

  private signOut(): void {
    this.signOutConfirmationVisible = false;
    clearWebSessionCookies(false);
    clearWebSessionCookies(true);
    const context = getAbilityContext();
    if (context === undefined) {
      ehCookieStore.clear();
      this.signedIn = false;
      this.statusText = 'Signed out in memory';
      return;
    }

    ehCookieStore.clearPersisted(context).then(() => {
      this.signedIn = false;
      this.statusText = 'Signed out';
    }).catch((error: Error) => {
      this.statusText = 'Sign out failed: ' + errorText(error);
    });
  }

  private saveSettingValue(key: string, value: string): void {
    if (key === 'hide_download_from_gallery') {
      this.commitSettingValue(key, value);
      if (value === 'On') {
        // 只说应用能保证的事：新下载的不进相册（热生效，标记文件立刻写好）。
        // 已在相册里的旧图册属于系统媒体索引，应用无权在不删文件的前提下移除，
        // 所以如实说明「不受影响」，不给用户去系统设置里找不存在入口的假指引。
        // 用 AlertDialog：autoCancel 支持点遮罩关闭，系统对话框本身响应侧滑返回。
        AlertDialog.show({
          title: uiText('Hide from gallery'),
          message: uiText('New downloads will not appear in the system album. ' +
            'Galleries already in the album are not affected.'),
          autoCancel: true,
          alignment: DialogAlignment.Center,
          confirm: {
            value: uiText('Got it'),
            fontColor: '#0A59F7',
            action: () => {
            }
          }
        });
      }
      return;
    }
    if (key === 'download_location') {
      if (value === 'Remote server') {
        this.commitSettingValue(key, value);
        return;
      }
      this.requestDownloadLocationChange(value);
      return;
    }
    this.commitSettingValue(key, value);
  }

  private updateSettingDraft(key: string, value: string): void {
    if (isDirectTranslationApiKey(key)) {
      appSettingsStore.setValue(key, value);
    }
  }

  private commitSettingValue(key: string, value: string): void {
    if (this.updateCustomTranslationApiField(key, value)) {
      return;
    }
    if (key === 'proxy_host' && !isValidProxyHostText(value)) {
      this.statusText = 'Invalid proxy host: ' + value;
      return;
    }
    if (key === 'proxy_port' && value.length > 0 && !isValidProxyPortText(value)) {
      this.statusText = 'Invalid proxy port: ' + value;
      return;
    }
    const normalizedValue = this.normalizedSettingValue(key, value);
    const previousValue = appSettingsStore.getValue(key, '');
    appSettingsStore.setValue(key, normalizedValue);
    if (key === MULTI_DEVICE_CONTINUATION_SETTING_KEY) {
      applyMissionContinuationSetting(getAbilityContext());
    }
    if (key === FLOATING_ACTION_HOLDING_HAND_SETTING_KEY && normalizedValue !== previousValue) {
      const revision = AppStorage.get<number>(FLOATING_ACTION_HOLDING_HAND_REVISION_KEY) ?? 0;
      AppStorage.setOrCreate<number>(FLOATING_ACTION_HOLDING_HAND_REVISION_KEY, revision + 1);
    }
    if (key === TRANSLATION_CONVERSATION_LOG_SETTING_KEY && normalizedValue !== 'On') {
      translationConversationLog.clear(getAbilityContext());
    }
    if (key === READER_OCR_DEBUG_LOG_SETTING_KEY && normalizedValue !== 'On') {
      readerOcrDebugLog.clear(getAbilityContext());
    }
    if (key === 'translation_ai_provider' && normalizedValue === 'Custom API') {
      this.ensureCustomTranslationApi();
    }
    if (key === 'translation_buttons_enabled' && normalizedValue !== 'On') {
      ehTranslationService.setEnabled(false);
    }
    if (key === 'translation_buttons_enabled' && normalizedValue === 'On' && previousValue !== 'On') {
      this.showToast('The translation toggle is in the lower-right toolbar');
    }
    if (isTranslationSettingKey(key)) {
      ehTranslationService.clearCache();
    }
    if (key === 'reading_direction' && normalizedValue === 'Top to bottom' &&
      appSettingsStore.getValue('adaptive_dual_page', 'Off') !== 'On') {
      appSettingsStore.setValue('screen_rotation', 'Default');
      appSettingsStore.setValue('page_scaling', 'Fixed scale');
    }
    if (key === 'dock_mode') {
      bumpDockRevision();
    }
    // F-264：换下载位置等于换了一套根目录，之前缓存的存在性结论全部作废。
    if (key === 'download_location' && normalizedValue !== previousValue) {
      invalidateAllLocalPresence();
      invalidateDownloadRootIndex();
    }
    this.settingEntries = appSettingsStore.getEntries();
    this.themeName = currentThemeName();
    if (key === this.optionKey) {
      this.optionValue = normalizedValue;
    }
    if (key === 'app_language' || key === 'show_tag_translations') {
      notifyLanguageChanged();
    }
    if (key === 'app_language') {
      // 设置树是常驻实例，语言只在重建时翻译；明确提示需要重启，避免半中半英。
      this.settingsRenderRevision++;
      this.showFloatingStatus(uiText('Restart the app to apply the new language'));
    }
    if (key === 'show_jpn_title') {
      notifyGalleryTitleChanged();
    }
    if (key === 'display_mode' || key === 'theme_color') {
      notifyThemeChanged();
      this.settingsRenderRevision++;
      applyAppChromeImmersiveMode();
      applyAppColorMode(getAbilityContext());
    }
    if (key === 'pattern_protection') {
      if (normalizedValue === 'Off') {
        AppStorage.setOrCreate<boolean>(IDENTITY_AUTH_LOCKED_KEY, false);
      }
      this.statusText = normalizedValue === 'Off'
        ? 'Identity authentication disabled'
        : 'Identity authentication mode: ' + normalizedValue;
    }
    if (key === 'enable_secure') {
      applyWindowPrivacyMode(value === 'On', (status: string) => {
        this.statusText = status;
      }, getAbilityContext());
    }
    if (isNetworkSettingKey(key)) {
      this.refreshNetworkRuntime();
    }
    const context = getAbilityContext();
    if (context === undefined) {
      if (key === HISTORY_INFO_SIZE_KEY) {
        ehHistoryStore.trim(historyInfoSizeLimitFromValue(normalizedValue));
      }
      const displayValue = settingDisplayValueForStatus(key, normalizedValue);
      this.statusText = isNetworkSettingKey(key) ? 'Saved network setting in memory: ' + key + ' = ' + displayValue +
        '. Refresh Homepage or run Network diagnostics.' : 'Saved in memory: ' + key + ' = ' + displayValue;
      return;
    }
    let cachePrune: Promise<CachePruneResult | null> = Promise.resolve(null);
    if (key === 'read_cache_size') {
      cachePrune = readerImageCache.pruneAsync(context);
      this.settingsRenderRevision++;
    }
    if (key === HISTORY_INFO_SIZE_KEY) {
      ehHistoryStore.ensureLoaded(context).then(() => {
        ehHistoryStore.trim(historyInfoSizeLimitFromValue(normalizedValue));
        ehHistoryStore.save(context).catch(() => {});
      }).catch(() => {});
    }
    appSettingsStore.save(context).then(() => cachePrune).then((pruned: CachePruneResult | null) => {
      const displayValue = settingDisplayValueForStatus(key, normalizedValue);
      this.statusText = isNetworkSettingKey(key) ? 'Saved network setting: ' + key + ' = ' + displayValue +
        '. Refresh Homepage or run Network diagnostics.' : 'Saved: ' + key + ' = ' + displayValue;
      if (key === 'display_mode' || key === 'theme_color') {
        this.statusText = 'Theme refreshed';
      }
      if (pruned !== null && key === 'read_cache_size') {
        this.settingsRenderRevision++;
        this.statusText = 'Cache limit saved: ' + normalizedValue + '. Cleared oldest cache: ' +
          downloadSizeText(pruned.bytes) + '.';
      }
    }).catch((error: Error) => {
      this.statusText = 'Save failed: ' + errorText(error);
    });
  }

  private normalizedSettingValue(key: string, value: string): string {
    const adaptiveDualPage = key === 'adaptive_dual_page' ? value === 'On' :
      settingEntryValue(this.settingEntries, 'adaptive_dual_page', 'Off') === 'On';
    if (adaptiveDualPage && key === 'screen_rotation' && value === 'Match image') {
      return 'Default';
    }
    if (adaptiveDualPage && key === 'reading_direction' && value === 'Top to bottom') {
      return 'Right to left';
    }
    if (adaptiveDualPage && key === 'page_scaling') {
      return 'Fit screen';
    }
    if (key === 'screen_rotation' &&
      settingEntryValue(this.settingEntries, 'reading_direction', 'Right to left') === 'Top to bottom' &&
      value === 'Match image') {
      return 'Default';
    }
    if (key === 'page_scaling' &&
      settingEntryValue(this.settingEntries, 'reading_direction', 'Right to left') === 'Top to bottom' &&
      (value === 'Fit height' || value === 'Fit screen')) {
      return 'Fixed scale';
    }
    if (key === 'pattern_protection') {
      return normalizeIdentityAuthenticationOption(value);
    }
    if (key === 'read_cache_size') {
      return normalizeReaderCacheSizeOption(value);
    }
    if (key === HISTORY_INFO_SIZE_KEY) {
      return normalizeHistoryInfoSizeOption(value);
    }
    if (key === 'detail_size') {
      if (value === 'Default') {
        return 'Medium';
      }
      if (value === 'Compact' || value === 'Medium' || value === 'Loose') {
        return value;
      }
      if (value === 'Large') {
        return 'Loose';
      }
      return 'Medium';
    }
    if (key === 'thumb_size') {
      if (value === 'Small' || value === 'Medium' || value === 'Large' || value === 'XLarge') {
        return value;
      }
      return 'Medium';
    }
    if (key === 'proxy') {
      return normalizeProxyOption(value);
    }
    if (key === 'proxy_host') {
      return value.trim();
    }
    if (key === 'proxy_port') {
      return value.trim();
    }
    if (key === 'proxy_exclusion_list') {
      return normalizeProxyExclusionListText(value);
    }
    return value;
  }

  private requestDownloadLocationChange(value: string): void {
    const target = normalizeSettingsDownloadLocation(value);
    const current = normalizeSettingsDownloadLocation(appSettingsStore.getValue('download_location', DOWNLOAD_LOCATION_APP_FILES));
    if (target === current) {
      this.commitSettingValue('download_location', target);
      return;
    }
    const context = getAbilityContext();
    if (context === undefined) {
      this.statusText = 'Download location needs app context';
      return;
    }
    this.statusText = target === DOWNLOAD_LOCATION_DOWNLOADS ? 'Preparing public Downloads access...' :
      'Preparing app internal storage...';
    this.prepareDownloadLocationTarget(context, target).then((ready: boolean) => {
      if (!ready) {
        return;
      }
      this.showDownloadLocationMigrationDialog(current, target);
    }).catch((error: Error) => {
      this.statusText = 'Download location change failed: ' + errorText(error);
    });
  }

  private async prepareDownloadLocationTarget(context: common.UIAbilityContext, target: string): Promise<boolean> {
    return this.ensureDownloadLocationAccess(context, target);
  }

  private async ensureDownloadLocationAccess(context: common.UIAbilityContext, location: string): Promise<boolean> {
    const normalized = normalizeSettingsDownloadLocation(location);
    if (normalized === DOWNLOAD_LOCATION_APP_FILES) {
      return true;
    }
    if (ehDownloadFileStore.canUseLocation(context, normalized)) {
      return true;
    }
    const pickedRoot = await this.pickDownloadDirectoryRoot(context);
    if (pickedRoot.length > 0) {
      ehDownloadFileStore.rememberPublicDownloadRoot(pickedRoot);
      if (ehDownloadFileStore.canUseLocation(context, normalized)) {
        return true;
      }
    }
    this.statusText = 'Downloads access was not granted';
    return false;
  }

  private async pickDownloadDirectoryRoot(context: common.UIAbilityContext): Promise<string> {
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

  private showDownloadLocationMigrationDialog(current: string, target: string): void {
    this.downloadMigrationCurrent = current;
    this.downloadMigrationTarget = target;
    this.downloadMigrationDialogOpen = true;
  }

  private closeDownloadMigrationDialog(): void {
    this.downloadMigrationDialogOpen = false;
  }

  private applyDownloadLocationChange(context: common.UIAbilityContext, current: string, target: string,
    migrate: boolean): void {
    this.applyDownloadLocationChangeAsync(context, current, target, migrate).catch((error: Error) => {
      this.hideBlockingBusy();
      this.statusText = 'Download migration failed: ' + errorText(error);
    });
  }

  private chooseDownloadLocationMigration(migrate: boolean): void {
    const context = getAbilityContext();
    if (context === undefined) {
      this.statusText = 'Download location needs app context';
      return;
    }
    this.applyDownloadLocationChange(context, this.downloadMigrationCurrent, this.downloadMigrationTarget, migrate);
  }

  private async applyDownloadLocationChangeAsync(context: common.UIAbilityContext, current: string, target: string,
    migrate: boolean): Promise<void> {
    this.closeDownloadMigrationDialog();
    this.showBlockingBusy(migrate ? 'Migrating downloaded files...' : 'Switching download location...');
    if (migrate) {
      try {
        if (!await this.ensureDownloadLocationAccess(context, current)) {
          this.hideBlockingBusy();
          return;
        }
        if (!await this.ensureDownloadLocationAccess(context, target)) {
          this.hideBlockingBusy();
          return;
        }
        const result = await ehDownloadFileStore.migrateDownloadLocation(context, current, target,
          (progress: DownloadMigrationProgress) => {
            this.updateDownloadMigrationProgress(progress);
          });
        this.hideBlockingBusy();
        this.showFloatingStatus(result.cleanupIncomplete
          ? 'Downloads copied; new location selected. Some old files remain and can be cleaned up manually.'
          : 'Migrated downloads: ' + result.files.toString() + ' files, ' + downloadSizeText(result.bytes) + '.');
      } catch (error) {
        this.hideBlockingBusy();
        this.showFloatingStatus('Download migration failed: ' + String(error));
        return;
      }
    } else {
      this.hideBlockingBusy();
      this.showFloatingStatus('Download location switched without migration');
    }
    this.commitSettingValue('download_location', target);
  }

  private cycleSetting(row: SettingsRowItem): void {
    if (row.key === undefined) {
      this.statusText = uiText(row.title) + uiText(' is not available');
      return;
    }
    // 诊断用：确认点击是否进到这里、动作有没有被消费、有没有可选项。
    // 排查「点了没反应」时先看 hilog 里有没有这行。
    const statusBefore = this.statusText;
    const actionHandled = this.runSettingAction(row.key);
    console.info('[SettingsTap] key=' + row.key + ' type=' + row.type +
      ' options=' + (row.options === undefined ? -1 : row.options.length) +
      ' action=' + actionHandled);
    if (actionHandled) {
      // 多数 action 只把结果写进 statusText，而这个字段在界面上没有渲染位置，
      // 表现为「点了没反应」。这里统一把新产生的状态提示出来。
      if (this.statusText !== statusBefore && this.statusText.length > 0) {
        this.showToast(this.statusText);
      }
      return;
    }
    if (row.type === 'model') {
      this.openTranslationModelPicker(row);
      return;
    }
    // 开关行没有 options，若先判 options 就会被“暂不可用”吃掉，永远切不动。
    if (row.type === 'switch') {
      this.saveSettingValue(row.key, row.value === 'On' ? 'Off' : 'On');
      return;
    }
    if (row.options === undefined || row.options.length === 0) {
      console.info('[SettingsTap] no options, showing status only: ' + row.key);
      this.statusText = uiText(row.title) + uiText(' is not available yet');
      this.showToast(this.statusText);
      return;
    }
    this.openOptionPicker(row);
  }

  private openOptionPicker(row: SettingsRowItem): void {
    console.info('[SettingsTap] openOptionPicker ' + (row.key ?? ''));
    if (row.key === undefined || row.options === undefined || row.options.length === 0) {
      this.statusText = uiText(row.title) + uiText(' is not available');
      return;
    }
    this.optionKey = row.key;
    this.optionTitle = row.title;
    this.optionSummary = row.summary;
    this.optionValue = row.value;
    this.optionOptions = cloneStringOptions(row.options);
    this.optionDescriptions = row.optionDescriptions === undefined ? [] : cloneStringOptions(row.optionDescriptions);
    this.optionAllowCustomInput = false;
    this.activeSplitPane = SPLIT_PANE_FOCUS_RIGHT;
    this.optionPickerOpen = true;
    this.statusText = '';
  }

  private openAccountWebPage(title: string, url: string): void {
    this.prepareAccountWebViewCookies(url);
    this.webViewUrl = url;
    this.webViewTitle = title;
    this.openPanel(SettingsPanel.WebView);
  }

  private prepareAccountWebViewCookies(url: string): void {
    prepareEhAccountWebViewCookies(url);
  }

  private captureAccountWebCookies(url: string): void {
    if (!captureEhAccountWebCookies(url)) {
      return;
    }

    this.signedIn = ehCookieStore.hasCookies();
    const context = getAbilityContext();
    if (context === undefined) {
      return;
    }
    ehCookieStore.save(context).catch(() => {
    });
  }

  private closeOptionPicker(): void {
    this.modelPickerRequestVersion++;
    this.optionPickerOpen = false;
    this.optionKey = '';
    this.optionTitle = '';
    this.optionSummary = '';
    this.optionValue = '';
    this.optionOptions = [];
    this.optionDescriptions = [];
    this.optionAllowCustomInput = false;
    this.optionNotice = '';
    this.restoreBackHandler();
  }

  private selectOptionValue(value: string): void {
    if (this.optionKey.length === 0) {
      this.statusText = 'No setting is selected';
      return;
    }
    if (this.optionKey === 'translation_custom_api_selected' && value === 'New...') {
      this.createAndSelectCustomTranslationApi();
    } else {
      this.saveSettingValue(this.optionKey, value);
    }
    this.closeOptionPicker();
  }

  private openTranslationModelPicker(row: SettingsRowItem): void {
    if (row.key === undefined) {
      return;
    }
    const provider = activeTranslationProvider();
    const requestVersion = ++this.modelPickerRequestVersion;
    this.optionKey = row.key;
    this.optionTitle = row.title;
    this.optionSummary = row.summary;
    this.optionValue = row.value;
    this.optionOptions = row.value.trim().length > 0 ? [row.value.trim()] : [];
    this.optionDescriptions = [];
    this.optionAllowCustomInput = true;
    // 拉不到模型列表时，面板里只剩"当前值"一条，看起来就像"下拉框点了就关"。
    // 明确写一行原因，别让用户以为是控件坏了。
    this.optionNotice = '';
    this.optionPickerOpen = true;
    this.activeSplitPane = SPLIT_PANE_FOCUS_RIGHT;
    this.showFloatingStatus('Loading available models...');
    ehTranslationService.fetchAvailableModels(provider).then((models: string[]) => {
      if (requestVersion !== this.modelPickerRequestVersion || !this.optionPickerOpen ||
        this.optionKey !== row.key) {
        return;
      }
      const options: string[] = [];
      if (row.value.trim().length > 0) {
        options.push(row.value.trim());
      }
      for (let i = 0; i < models.length; i++) {
        if (options.indexOf(models[i]) < 0) {
          options.push(models[i]);
        }
      }
      this.optionOptions = options;
      this.optionNotice = models.length > 0 ? '' : 'Model list unavailable, enter a model name below';
      this.showFloatingStatus(models.length > 0 ? 'Available models loaded: ' + models.length.toString() :
        'No available models were returned');
    }).catch((error: Error) => {
      if (requestVersion !== this.modelPickerRequestVersion || !this.optionPickerOpen ||
        this.optionKey !== row.key) {
        return;
      }
      this.optionNotice = 'Model list unavailable, enter a model name below';
      const message = cleanErrorMessage(error);
      if (message === 'Translation API key is missing' || message === 'No custom translation API is selected') {
        this.showFloatingStatus(message);
      } else {
        this.showFloatingStatus('Model list request failed: ' + message);
      }
    });
  }

  private customTranslationApis(): SavedTranslationApi[] {
    return parseSavedTranslationApis(appSettingsStore.getValue('translation_custom_apis', '[]'));
  }

  private ensureCustomTranslationApi(): void {
    const items = this.customTranslationApis();
    const selectedName = appSettingsStore.getValue('translation_custom_api_selected', '');
    const selected = findSavedTranslationApi(items, selectedName);
    if (selected !== null) {
      if (selectedName !== selected.name) {
        appSettingsStore.setValue('translation_custom_api_selected', selected.name);
      }
      return;
    }
    const created = createSavedTranslationApi(items);
    items.push(created);
    appSettingsStore.setValue('translation_custom_apis', serializeSavedTranslationApis(items));
    appSettingsStore.setValue('translation_custom_api_selected', created.name);
  }

  private createAndSelectCustomTranslationApi(): void {
    const items = this.customTranslationApis();
    const created = createSavedTranslationApi(items);
    items.push(created);
    appSettingsStore.setValue('translation_custom_apis', serializeSavedTranslationApis(items));
    appSettingsStore.setValue('translation_custom_api_selected', created.name);
    this.finishCustomTranslationApiSave('Created API: ' + created.name);
  }

  private updateCustomTranslationApiField(key: string, value: string): boolean {
    if (!isCustomTranslationApiField(key)) {
      return false;
    }
    const items = cloneSavedTranslationApis(this.customTranslationApis());
    const selectedName = appSettingsStore.getValue('translation_custom_api_selected', '');
    const selected = findSavedTranslationApi(items, selectedName);
    if (selected === null) {
      this.statusText = 'No custom translation API is selected';
      return true;
    }
    let nextSelectedName = selected.name;
    if (key === 'translation_custom_api_name') {
      nextSelectedName = uniqueTranslationApiName(items, value, selected.name);
      selected.name = nextSelectedName;
    } else if (key === 'translation_custom_api_base_url') {
      selected.baseUrl = value.trim();
    } else if (key === 'translation_custom_api_key') {
      selected.apiKey = value;
    } else if (key === 'translation_custom_api_model') {
      selected.model = value.trim();
    }
    appSettingsStore.setValue('translation_custom_apis', serializeSavedTranslationApis(items));
    appSettingsStore.setValue('translation_custom_api_selected', nextSelectedName);
    this.finishCustomTranslationApiSave('Custom API saved');
    return true;
  }

  private finishCustomTranslationApiSave(status: string): void {
    this.settingEntries = appSettingsStore.getEntries();
    ehTranslationService.clearCache();
    this.statusText = status;
    const context = getAbilityContext();
    if (context !== undefined) {
      appSettingsStore.save(context).catch((error: Error) => {
        this.statusText = 'Save failed: ' + errorText(error);
      });
    }
  }

  private runSettingAction(key: string): boolean {
    if (key === 'identity_cookie') {
      this.sessionInitialMode = SessionMode.Cookie;
      this.openPanel(SettingsPanel.Session);
      return true;
    }
    if (key === 'network_diagnostics') {
      this.runNetworkDiagnostics();
      return true;
    }
    if (key === 'retry_failed') {
      // F-202：补下载入口——先记住动作，再切到下载场景由它消费（弹窗在下载页展示）。
      pendingDebugAction.value = 'retry_failed';
      this.onNavigateToDownloads();
      return true;
    }
    if (key === 'retry_missing') {
      // F-232：批量补下缺页（自动化验证入口），与 FAB 同一实现。
      pendingDebugAction.value = 'retry_missing';
      this.onNavigateToDownloads();
      return true;
    }
    if (key === 'probe_url') {
      // 取证入口：把指定页的图片地址分别向 H@H 节点与主站域名请求一次。
      // 直接在设置页跑，不依赖下载页是否重建（切页时组件常驻，aboutToAppear 不会再触发）。
      const raw = pendingDebugAction.target;
      pendingDebugAction.target = '';
      const sep = raw.indexOf(':');
      const gid = Number.parseInt(sep >= 0 ? raw.substring(0, sep) : raw, 10);
      const pageIndex = sep >= 0 ? Number.parseInt(raw.substring(sep + 1), 10) : 0;
      let token = '';
      const probeItem = ehDownloadStore.getItemByGid(gid);
      if (probeItem !== undefined) {
        token = probeItem.token;
      }
      probePageImageHosts(gid, token, Number.isFinite(pageIndex) && pageIndex >= 0 ? pageIndex : 0)
        .then((lines: string[]) => {
          for (let i = 0; i < lines.length; i++) {
            console.info('[ProbeHosts] ' + lines[i]);
          }
        })
        .catch((probeError: Error) => {
          console.info('[ProbeHosts] failed: ' + probeError.message);
        });
      return true;
    }
    if (key === 'dump_pages') {
      // 取证入口：导出当前本地图册目录的完整文件清单（核对页码与文件是否错位）。
      pendingDebugAction.value = 'dump_pages';
      this.onNavigateToDownloads();
      return true;
    }
    if (key === 'stop_all') {
      // 自动化验证入口：验证「用户停止后重启不被自动拉起」（停止必须落盘）。
      pendingDebugAction.value = 'stop_all';
      this.onNavigateToDownloads();
      return true;
    }
    if (key === 'rematch_download') {
      // F-150g：设置页匹配入口——与 FAB「重新匹配」同一功能。挂 action 后
      // 切回下载场景（aboutToAppear 消费 action），进度/结果弹窗全程在下载页展示。
      pendingDebugAction.value = 'rematch_local';
      this.onNavigateToDownloads();
      return true;
    }
    if (key === 'proxy_settings') {
      this.openProxySettings();
      return true;
    }
    if (key === 'remote_storage') {
      this.openPanel(SettingsPanel.RemoteStorage);
      return true;
    }
    if (key === 'import_zip_archives') {
      this.importZipArchives();
      return true;
    }
    if (key === 'import_local_folder') {
      // F-151：与 FAB「扫描」同一功能同一行为——跳下载页直接扫当前下载根，
      // 不弹文件夹选择器（名字与行为都必须和 FAB 一致）。
      pendingDebugAction.value = 'scan_local';
      this.onNavigateToDownloads();
      return true;
    }
    if (key === 'clean_redundancy') {
      this.cleanDownloadRedundancy();
      return true;
    }
    if (key === 'download_all_pending') {
      // 一次性批下载入口：把所有「磁盘页数 < 总页数」且有云端身份的记录排进串行队列。
      const qctx = getAbilityContext();
      if (qctx !== undefined) {
        const pendingGids: number[] = [];
        const allItems = ehDownloadStore.getItems();
        for (let i = 0; i < allItems.length; i++) {
          const entry = allItems[i];
          if ((entry.token ?? '').length === 0) {
            continue;
          }
          const uri = entry.archiveUri ?? '';
          const have = uri.length > 0 ? ehDownloadFileStore.listPageImagesInDirectory(uri).length : 0;
          const totalPages = entry.total > 0 ? entry.total : entry.pages;
          if (totalPages > have) {
            pendingGids.push(entry.gid);
          }
        }
        const queuedCount = ehDownloadManager.startSerialResume(qctx, pendingGids);
        this.showToast('queued ' + queuedCount.toString());
        console.info('[BatchDownload] queued=' + queuedCount.toString());
      }
      return true;
    }
    if (key === 'route_cycle') {
      // 取证：模拟「已经在别的页面，再切回下载」，打印切换下发到渲染的耗时。
      const t0 = Date.now();
      this.onNavigateToDownloads();
      setTimeout(() => {
        console.info('[RoutePerf] toDownloads dispatch=' + (Date.now() - t0).toString() + 'ms');
      }, 50);
      return true;
    }
    if (key === 'open_downloads') {
      // 维护入口：直接切到下载页（不触发扫描/匹配），便于真机取证与卡顿复现。
      this.onNavigateToDownloads();
      return true;
    }
    if (key === 'dir_index') {
      // 取证：把本机下载根里每个目录的名字/图片数/字节数写成 JSON，供换机搬运用。
      const ictx = getAbilityContext();
      if (ictx !== undefined) {
        writeDirectoryIndex(ictx);
      }
      return true;
    }
    if (key === 'stage_local_dirs') {
      // 取证：把「本地图册（无 token）绑定的目录」复制到 files/export_stage，供 hdc 拉走。
      const sctx = getAbilityContext();
      if (sctx !== undefined) {
        stageLocalGalleryDirectories(sctx).then((n: number) => {
          console.info('[StageDirs] staged=' + n.toString());
        }).catch(() => {});
      }
      return true;
    }
    if (key === 'heal_now') {
      // 取证/维护：立刻跑一遍本地目录绑定自愈（不解绑不删文件，只修绑定与页数）。
      const hctx = getAbilityContext();
      if (hctx !== undefined) {
        healLocalDirectoryBindings(hctx).then((n: number) => {
          console.info('[HealNow] healed=' + n.toString());
        }).catch(() => {});
      }
      return true;
    }
    if (key === 'net_state_dump') {
      // 只读导出：DoH 动态 IP、系统解析对比、投毒判定。
      const dumpCtx = getAbilityContext();
      if (dumpCtx !== undefined) {
        refreshEhHostIpsFromDoh().then(() => {
          if (dumpCtx !== undefined) {
            writeNetworkStateDump(dumpCtx);
          }
        }).catch(() => {});
      }
      return true;
    }
    if (key === 'audit_downloads') {
      // 一次性审计入口：把下载列表连同磁盘事实导出成 JSON。
      const actx = getAbilityContext();
      if (actx !== undefined) {
        writeDownloadAudit(actx);
        this.showToast('audit written');
      }
      return true;
    }
    if (key === 'clear_download_path_cache') {
      this.refreshDownloadPathCache();
      return true;
    }
    if (key === 'clear_memory_cache') {
      this.clearMemoryCache();
      return true;
    }
    if (key === 'clear_app_log') {
      this.clearLogConfirmationVisible = true;
      return true;
    }
    if (key === 'background_keep_alive') {
      this.showBackgroundKeepAliveGuide();
      return true;
    }
    if (key === 'restore_default_settings') {
      // 沉浸式确认弹窗（F-118 用户标准）：确认/取消，恢复出厂属高危操作必须确认。
      this.restoreConfirmationVisible = true;
      return true;
    }    if (key === 'declaration') {
      this.openExternalUrl(EH_REPOSITORY_URL, 'repository');
      return true;
    }
    if (key === 'author') {
      this.openExternalUrl(APP_AUTHOR_URL, APP_AUTHOR_NAME);
      return true;
    }
    if (key === 'latest_release') {
      this.openExternalUrl(EH_RELEASE_URL, 'version');
      return true;
    }
    if (key === 'issue_help') {
      this.openExternalUrl(feedbackIssueUrl(), 'issue tracker');
      return true;
    }
    if (key === 'github_repo') {
      this.openExternalUrl(EH_REPOSITORY_URL, 'repository');
      return true;
    }
    if (key === 'license') {
      this.openExternalUrl(EH_LICENSE_URL, 'license');
      return true;
    }
    if (key === 'check_for_updates') {
      this.checkForUpdatesManually();
      return true;
    }
    if (key === 'update_tag_translation_database') {
      this.updateTagTranslationDatabase();
      return true;
    }
    if (key === 'translation_test') {
      this.testTranslationProvider();
      return true;
    }
    if (key === 'translation_ai_log_export') {
      this.exportTranslationRecords();
      return true;
    }
    if (key === 'reader_ocr_debug_export') {
      this.exportReaderOcrDebugRecords();
      return true;
    }
    if (key === 'translation_prompt_settings') {
      this.openPanel(SettingsPanel.TranslationPrompt);
      return true;
    }
    if (key === 'reader_presets') {
      this.openPanel(SettingsPanel.ReaderPresets);
      return true;
    }
    if (key === 'clear_search_history') {
      ehSearchHistoryStore.clearAll();
      this.showResult('Clear search history', uiText('Search history cleared'));
      return true;
    }
    if (key === 'donate') {
      // 赞赏码直接弹层展示，支持一键拉起微信扫一扫。
      this.donateVisible = true;
      return true;    }
    if (key === 'dump_logcat') {
      this.exportAppLog();
      return true;
    }
    if (key === 'u_config') {
      if (!this.signedIn) {
        // statusText 在设置页没有渲染位置，只写它等于什么都不发生。
        this.showToast('UConfig requires a signed-in session');
        return true;
      }
      const isEx = appSettingsStore.getValue('gallery_site', 'E-Hentai') === 'ExHentai';
      this.openAccountWebPage('UConfig', isEx ? 'https://exhentai.org/uconfig.php' : 'https://e-hentai.org/uconfig.php');
      return true;
    }
    if (key === 'dock_items') {
      this.dockEditorVisible = true;
      return true;
    }
    if (key === 'dock_items_hint') {
      this.showToast('Switch Dock layout to Custom first');
      return true;
    }
    if (key === 'my_tags') {
      if (!this.signedIn) {
        this.showToast('My Tags requires a signed-in session');
        return true;
      }
      this.openPanel(SettingsPanel.MyTags);
      return true;
    }
    if (key === 'filter') {
      const context = getAbilityContext();
      if (context !== undefined) {
        ehFilterStore.ensureLoaded(context).then(() => {
          this.filterRules = ehFilterStore.getRules();
          this.openPanel(SettingsPanel.Filter);
        }).catch((error: Error) => {
          this.filterRules = ehFilterStore.getRules();
          this.openPanel(SettingsPanel.Filter);
          this.statusText = 'Filter load warning: ' + errorText(error);
        });
      } else {
        this.filterRules = ehFilterStore.getRules();
        this.openPanel(SettingsPanel.Filter);
      }
      return true;
    }
    if (key === 'comment_blacklist') {
      const context = getAbilityContext();
      if (context === undefined) {
        this.openPanel(SettingsPanel.CommentBlacklist);
        return true;
      }
      ehCommentBlacklistStore.ensureLoaded(context).then(() => {
        this.openPanel(SettingsPanel.CommentBlacklist);
      }).catch((error: Error) => {
        this.openPanel(SettingsPanel.CommentBlacklist);
        this.statusText = 'Comment blacklist load warning: ' + errorText(error);
      });
      return true;
    }
    if (key === 'export_data') {
      this.exportData();
      return true;
    }
    if (key === 'import_data') {
      this.importData();
      return true;
    }
    // F-142 补全：内置 rawfile 备份自动化导入通道（F-151 清理时入口被删，这里接回）。
    // 用法：aa start --ps debug_action import_rawfile，读 HAP 内 rawfile/ehviewer_import.json。
    // 仅供换机验证测试机使用——该 HAP 内含真实备份数据，**严禁对外发布**（三层标准②检查项）。
    if (key === 'import_rawfile') {
      const rawContext = getAbilityContext();
      if (rawContext !== undefined) {
        this.runImportFromUri(rawContext, 'rawfile://ehviewer_import.json');
      }
      return true;
    }
    // 内置 rawfile ZIP 自动化导入：读 HAP 内 rawfile/ehviewer_import_*.zip 写入 cache，
    // 再走与 UI「导入 ZIP 包」完全相同的 importZipArchivesFromFolder 流程。
    // 测试机专用（HAP 内含测试数据，严禁外发）。
    // F-200：rawfile 目录树导入（换机补文件专用，只落地不注册）。
    if (key === 'import_rawtree') {
      const treeContext = getAbilityContext();
      if (treeContext !== undefined) {
        this.showFloatingStatus('正在导入目录树…');
        importRawTreeArchives(treeContext).then((result) => {
          this.showBlockingDone('目录树导入完成：目录 ' + result.directories.toString() +
            ' 个，文件 ' + result.files.toString() + ' 个，跳过已存在 ' +
            result.skippedDirectories.toString() + ' 个');
        }).catch((error: Error) => {
          this.showBlockingDone('目录树导入失败：' + errorText(error));
        });
      }
      return true;
    }
    if (key === 'import_rawzip') {
      const zipContext = getAbilityContext();
      if (zipContext !== undefined) {
        const zipNames: string[] = ['ehviewer_import_1.zip', 'ehviewer_import_2.zip'];
        const zipDir = zipContext.cacheDir + '/rawfile_zip_import';
        try {
          fs.mkdirSync(zipDir, true);
        } catch (_error) {
          // 目录已存在
        }
        const writeOne = (name: string): Promise<string> => new Promise<string>((resolve, reject) => {
          zipContext.resourceManager.getRawFileContent(name).then((raw: Uint8Array) => {
            try {
              // Uint8Array 底层 buffer 可能带 byteOffset，直接写 buffer 会产出损坏文件，
              // 必须按 byteOffset/byteLength 精确切片。
              const exact = raw.buffer.slice(raw.byteOffset, raw.byteOffset + raw.byteLength) as ArrayBuffer;
              const zipPath = zipDir + '/' + name;
              const file = fs.openSync(zipPath, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
              fs.writeSync(file.fd, exact);
              fs.closeSync(file.fd);
              console.info('[ZipImport] raw written=' + name + ' bytes=' + raw.byteLength.toString());
              resolve(zipPath);
            } catch (writeError) {
              reject(writeError as Error);
            }
          }).catch((readError: Error) => {
            reject(readError);
          });
        });
        Promise.all(zipNames.map((name: string) => writeOne(name))).then(() => {
          console.info('[ZipImport] all raw zips written, start folder import');
          this.runningAction = 'scan';
          this.showBlockingBusy('正在导入 ZIP 包...');
          this.yieldUiBeforeWork().then(() => {
            return importZipArchivesFromFolder(zipContext, this.currentGallerySite(), zipDir);
          }).then((result: DownloadZipImportResult) => {
            this.runningAction = '';
            const message = result.found > 0 ?
              ('导入完成 · 找到 ' + result.found.toString() + ' · 解包 ' + result.processed.toString() +
                ' · 跳过 ' + result.skipped.toString()) :
              '该文件夹里没有可识别的 ZIP 包';
            this.showBlockingDone(message);
          }).catch((importError: Error) => {
            this.runningAction = '';
            this.showBlockingDone('ZIP 导入失败：' + errorText(importError));
          });
        }).catch((writeError: Error) => {
          console.info('[ZipImport] raw write failed: ' + String(writeError));
          this.showFloatingStatus('rawfile ZIP 读取失败: ' + errorText(writeError));
        });
      }
      return true;
    }
    if (key === 'wifi_transfer') {
      this.openPanel(SettingsPanel.WifiTransfer);
      return true;
    }
    return false;
  }

  private testTranslationProvider(): void {
    this.statusText = uiText('Testing translation...');
    this.showFloatingStatus(uiText('Testing translation...'));
    ehTranslationService.clearCache();
    // 翻译服务不可达时 testTranslation 可能一直挂着，用户点「测试翻译」就像没反应；
    // 加总超时（比设置里的翻译超时略长），保证一定会出结果弹窗。
    // 兜底时长跟随用户的「翻译超时」设置，再加 5 秒余量：
    // 写死 20 秒会把用户调大超时后的正常慢翻译误判成失败。
    const configuredTimeout = Number.parseInt(appSettingsStore.getValue('translation_timeout', '15s'));
    const timeoutSeconds = Number.isNaN(configuredTimeout) ? 15 : Math.max(5, Math.min(60, configuredTimeout));
    const timeoutGuard = new Promise<string>((_resolve: (value: string) => void, reject: (error: Error) => void) => {
      setTimeout(() => {
        reject(new Error('timeout after ' + (timeoutSeconds + 5).toString() + 's'));
      }, (timeoutSeconds + 5) * 1000);
    });
    Promise.race([ehTranslationService.testTranslation('Hello, world.'), timeoutGuard]).then((translated: string) => {
      this.statusText = uiText('Translation test succeeded') + ': ' + translated;
      this.showResult('Test translation', this.statusText);
      this.showToast(this.statusText);
    }).catch((error: Error) => {
      this.statusText = uiText('Translation test failed') + ': ' + errorText(error);
      this.showResult('Test translation', this.statusText);
      this.showToast(this.statusText);
    });
  }

  private recordProfileTombstones(section: string, previousIds: string[], nextIds: string[]): void {
    const context = getAbilityContext();
    for (let i = 0; i < previousIds.length; i++) {
      if (nextIds.indexOf(previousIds[i]) < 0) {
        syncTombstoneStore.recordDeletion(context, section, previousIds[i]);
      }
    }
    for (let i = 0; i < nextIds.length; i++) {
      if (previousIds.indexOf(nextIds[i]) < 0) {
        syncTombstoneStore.recordClear(context, section, nextIds[i]);
      }
    }
  }

  private saveTranslationPrompt(selectedId: string, customProfiles: string, status: string): void {
    const previousPromptIds = parseCustomTranslationPromptProfiles(
      appSettingsStore.getValue('translation_prompt_custom_profiles', '[]'))
      .map((profile: TranslationPromptProfile): string => profile.id);
    const nextPromptIds = parseCustomTranslationPromptProfiles(customProfiles)
      .map((profile: TranslationPromptProfile): string => profile.id);
    this.recordProfileTombstones(SYNC_SECTION_TRANSLATION_PROMPTS, previousPromptIds, nextPromptIds);
    appSettingsStore.setValue('translation_prompt_selected', selectedId);
    appSettingsStore.setValue('translation_prompt_custom_profiles', customProfiles);
    this.settingEntries = appSettingsStore.getEntries();
    ehTranslationService.clearCache();
    this.showFloatingStatus(status);
    const context = getAbilityContext();
    if (context !== undefined) {
      appSettingsStore.save(context).catch((error: Error) => {
        this.showFloatingStatus('Save failed: ' + errorText(error));
      });
    }
  }

  private saveReaderPresets(customProfiles: string, status: string): void {
    const previousPresetIds = parseCustomReaderPresetProfiles(
      appSettingsStore.getValue(READER_CUSTOM_PRESETS_SETTING_KEY, '[]'))
      .map((profile: ReaderPresetProfile): string => profile.id);
    const nextPresetIds = parseCustomReaderPresetProfiles(customProfiles)
      .map((profile: ReaderPresetProfile): string => profile.id);
    this.recordProfileTombstones(SYNC_SECTION_READER_PRESETS, previousPresetIds, nextPresetIds);
    appSettingsStore.setValue(READER_CUSTOM_PRESETS_SETTING_KEY, customProfiles);
    this.settingEntries = appSettingsStore.getEntries();
    this.showFloatingStatus(status);
    const context = getAbilityContext();
    if (context !== undefined) {
      appSettingsStore.save(context).catch((error: Error) => {
        this.showFloatingStatus('Save failed: ' + errorText(error));
      });
    }
  }

  private applyReaderPreset(profileId: string): void {
    const customProfiles = appSettingsStore.getValue(READER_CUSTOM_PRESETS_SETTING_KEY, '[]');
    const profile = findReaderPresetProfile(allReaderPresetProfiles(customProfiles), profileId);
    if (profile === null) {
      return;
    }
    applyReaderPresetValues(profile.values);
    this.settingEntries = appSettingsStore.getEntries();
    this.settingsRenderRevision++;
    this.showFloatingStatus('Reading preset applied');
    const context = getAbilityContext();
    if (context !== undefined) {
      appSettingsStore.save(context).catch((error: Error) => {
        this.showFloatingStatus('Save failed: ' + errorText(error));
      });
    }
  }

  private openExternalUrl(url: string, label: string): void {
    const context = getAbilityContext();
    if (context === undefined) {
      this.statusText = 'Open link failed: Ability context is not ready';
      return;
    }
    context.startAbility({
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.browsable'],
      uri: url,
      parameters: {
        'ohos.ability.params.showDefaultPicker': true
      }
    }).then(() => {
      this.statusText = 'Opening browser: ' + label;
    }).catch((error: Error) => {
      this.statusText = 'Open link failed: ' + errorText(error);
    });
  }

  private exportData(): void {
    const context = getAbilityContext();
    if (context === undefined) {
      this.showFloatingStatus('Export needs an ability context');
      return;
    }
    this.showFloatingStatus('Preparing export...');
    const now = new Date();
    const stamp = now.getFullYear().toString() +
      padTwo(now.getMonth() + 1) + padTwo(now.getDate()) + '_' +
      padTwo(now.getHours()) + padTwo(now.getMinutes()) + padTwo(now.getSeconds());
    const fileName = 'ehviewer_backup_' + stamp + '.json';

    Promise.all([
      ehCookieStore.ensureLoaded(context),
      appSettingsStore.ensureLoaded(context),
      ehHistoryStore.ensureLoaded(context),
      ehSearchHistoryStore.load(context),
      ehDownloadStore.load(context),
      ehFilterStore.ensureLoaded(context),
      ehLocalFavoritesStore.ensureLoaded(context),
      ehBookmarkStore.ensureLoaded(context),
      ehCommentBlacklistStore.ensureLoaded(context),
      ehBrowsePositionStore.ensureLoaded(context),
      remoteStorageProfileStore.ensureLoaded(context)
    ]).then(() => {
      const bundle: EhBackupBundle = {
        version: 2,
        exportedAt: now.toISOString(),
        // 凭据剥离：cookies 与远程存储密码都不进备份文件。备份文件会被用户
        // 放到网盘/电脑等任意位置，cookies 一旦泄露等于账号直接被盗；
        // 恢复备份后需要重新登录 E 站并重输远程存储密码（行为变化已告知用户）。
        cookies: '',
        settings: appSettingsStore.getTransferEntries(),
        history: ehHistoryStore.getItems(),
        readingProgress: ehHistoryStore.getReadingProgressBackupItems(),
        searchHistory: ehSearchHistoryStore.getKeywords(),
        browsePositions: ehBrowsePositionStore.getBackupInfo(),
        downloadItems: exportableDownloadItems(),
        downloadLabels: ehDownloadStore.getLabels(),
        filterRules: ehFilterStore.getRules(),
        localFavorites: ehLocalFavoritesStore.getBackupItems(),
        bookmarks: ehBookmarkStore.getBackupItems(),
        commentBlacklist: ehCommentBlacklistStore.getBackupItems(),
        remoteStorage: remoteStorageProfileStore.getProfiles().map((p: RemoteStorageProfile): RemoteStorageProfile => {
          const sanitized: RemoteStorageProfile = {
            id: p.id,
            name: p.name,
            kind: p.kind,
            url: p.url,
            port: p.port,
            username: p.username,
            password: '',
            basePath: p.basePath,
            useForBackup: p.useForBackup,
            useForSync: p.useForSync,
            useForDownloads: p.useForDownloads,
            ignoreCertificate: p.ignoreCertificate,
            updatedAt: p.updatedAt
          };
          return sanitized;
        })
      };
      const json = JSON.stringify(bundle, null, 2);

      const saveOptions = new picker.DocumentSaveOptions();
      saveOptions.newFileNames = [fileName];
      const documentPicker = new picker.DocumentViewPicker(context);
      documentPicker.save(saveOptions).then((uris: string[]) => {
        if (uris.length === 0) {
          this.showFloatingStatus('Export cancelled');
          return;
        }
        const uri = uris[0];
        try {
          const file = fs.openSync(uri, fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
          fs.writeSync(file.fd, json);
          fs.closeSync(file.fd);
          // F-141：同时在应用沙箱留一份副本（公共目录 hdc 拉不到，沙箱可以），
          // 供电脑侧自动化验证直接取用。
          try {
            const mirror = fs.openSync(context.filesDir + '/ehviewer_backup_latest.json',
              fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
            fs.writeSync(mirror.fd, json);
            fs.closeSync(mirror.fd);
          } catch (_mirrorError) {
          }
          this.showResult('Export data', uiText('Export saved') + '\n' + uri + '\n' +
            uiText('Backup note: login session and remote storage password are not included; sign in and re-enter the password after restore'));
        } catch (error) {
          this.showResult('Export data', uiText('Export write failed') + ': ' + String(error));
        }
      }).catch((error: Error) => {
        this.showFloatingStatus('Export picker failed: ' + errorText(error));
      });
    }).catch((error: Error) => {
      this.showFloatingStatus('Export load failed: ' + errorText(error));
    });
  }

  private checkForUpdatesManually(): void {
    if (this.runningAction.length > 0) {
      return;
    }
    this.runningAction = 'update';
    // 仓库地址还是占位值时，别去打 GitHub（必然 404），直接说明更新源未配置。
    if (!EH_REPOSITORY_CONFIGURED) {
      const pending = uiText('Update source is not configured yet');
      this.statusText = pending;
      this.showResult('Check for updates', pending);
      return;
    }
    this.statusText = uiText('Checking for updates...');
    this.showFloatingStatus(uiText('Checking for updates...'));
    releaseUpdateChecker.checkLatestRelease().then((result: UpdateCheckResult) => {
      if (result.hasUpdate && result.latest !== null) {
        this.updateCurrentVersion = result.current.versionName;
        this.updateRelease = result.latest;
        this.updateDialogVisible = true;
        this.statusText = uiText('New version found') + ': ' + result.latest.tagName;
      } else {
        this.statusText = result.message;
        this.runningAction = '';
        this.showResult('Check for updates', result.message);
      }
    }).catch((error: Error) => {
      this.statusText = 'Check for updates failed: ' + errorText(error);
      this.runningAction = '';
      this.showResult('Check for updates', this.statusText);
    });
  }

  // 下载安装包到本地，不尝试安装：系统没有 hap 安装器，安装交给 HDC 或调试助手。
  private async saveUpdatePackage(): Promise<void> {
    const release = this.updateRelease;
    if (release === null || release.hapDownloadUrl.length === 0) {
      this.statusText = uiText('Update download link is unavailable');
      return;
    }
    this.blockingBusyVisible = true;
    this.blockingBusyMessage = uiText('Downloading package');
    this.blockingBusyProgressText = '';
    this.blockingBusyProgressCurrent = 0;
    this.blockingBusyProgressTotal = 0;
    this.updateDownloadControl = { cancelled: false };
    const control = this.updateDownloadControl;
    const result: UpdateSaveResult = await saveUpdateHap(release.hapDownloadUrl,
      (received: number, total: number) => {
        this.blockingBusyProgressCurrent = received;
        this.blockingBusyProgressTotal = total;
        this.blockingBusyProgressText = downloadSizeText(received) +
          (total > 0 ? ' / ' + downloadSizeText(total) : '');
      }, control);
    this.blockingBusyVisible = false;
    this.updateDownloadControl = null;
    if (!result.ok) {
      this.statusText = result.message;
      if (result.message !== 'Download cancelled') {
        this.showResult('Check for updates', uiText('Update download failed') + '\n' + result.message);
      } else {
        this.showResult('Check for updates', uiText('Download cancelled'));
      }
      return;
    }
    // 下载完成必须弹正式结果框：原来只写一行顶部状态字，
    // 用户拿不到「文件在哪、下一步怎么装」的信息，看着像下载完就断了。
    this.statusText = uiText('Package saved') + ': ' + result.path;
    this.showResult('Update downloaded', uiText('Package saved to') + '\n' + result.path + '\n\n' +
      uiText('Install steps guidance'));
  }

  private exportAppLog(): void {
    const context = getAbilityContext();
    if (context === undefined) {
      this.showFloatingStatus('Export log needs an ability context');
      return;
    }
    const now = new Date();
    const stamp = now.getFullYear().toString() +
      padTwo(now.getMonth() + 1) + padTwo(now.getDate()) + '_' +
      padTwo(now.getHours()) + padTwo(now.getMinutes()) + padTwo(now.getSeconds());
    const fileName = 'ehviewer_log_' + stamp + '.txt';
    // createAppLogExport 会读日志目录，权限或文件异常时直接抛；原来没兜底，
    // 用户点「导出日志」后既无弹窗也无提示，看着像按钮坏了。
    let content = '';
    try {
      content = this.createAppLogExport(context);
    } catch (error) {
      const reason = errorText(error);
      this.statusText = 'Log export failed: ' + reason;
      this.showResult('Export log', uiText('Log export failed') + '\n' + reason);
      return;
    }
    if (content.trim().length === 0) {
      this.showResult('Export log', uiText('No saved log yet'));
      return;
    }
    this.writeTextToDownloads(context, fileName, content).then((path: string) => {
      this.statusText = 'Log exported: ' + path;
      this.showResult('Export log', uiText('Log exported') + '\n' + path);
    }).catch((error: Error) => {
      this.statusText = 'Log export failed: ' + errorText(error);
      this.showResult('Export log', this.statusText);
      appLog.error(context, DIAGNOSTIC_LOG_TAG, 'Log export failed: ' + errorText(error));
    });
  }

  private async writeTextToDownloads(context: common.UIAbilityContext, fileName: string, content: string): Promise<string> {
    const path = await pickDownloadsOutputPath(context, fileName);
    if (path.length === 0) {
      throw new Error('Export cancelled');
    }
    await writeTextFileChunked(path, content);
    return path;
  }

  private showFloatingStatus(message: string): void {
    this.statusText = message;
    this.showToast(message);
  }

  // 统一的结果弹窗：居中毛玻璃卡片，必须点确定（或点弹窗外）才关。
  // 带 altLabel 时多一个次要动作，例如「补下载缺失」。
  private showResult(title: string, message: string, altLabel: string = '',
    altAction?: () => void, confirmLabel: string = 'OK'): void {
    this.resultTitle = uiText(title);
    this.resultMessage = uiStatusText(message);
    this.resultAltLabel = altLabel;
    this.resultAltAction = altAction === undefined ? () => {} : altAction;
    this.resultConfirmLabel = confirmLabel;
    this.resultConfirmAction = () => {};
    this.resultVisible = true;
  }

  // F-136 只读复核：已识别为本地的记录全部按标题在云端搜索一遍，
  // 不修改任何记录，弹窗给正确率，明细落盘（hdc 可拉取作为报告证据）。
  private verifyLocalTitles(): void {
    const context = getAbilityContext();
    if (context === undefined) {
      this.showFloatingStatus('Verify needs an ability context');
      return;
    }
    if (this.runningAction.length > 0) {
      return;
    }
    this.runningAction = 'verify';
    this.showBlockingBusy('正在逐条复核本地图册...');
    this.yieldUiBeforeWork().then(() => {
      return downloadMatchService.verifyLocalTitles(context,
        (current: number, total: number, name: string) => {
          this.blockingBusyMessage = '正在逐条复核本地图册...';
          this.blockingBusyProgressText = current.toString() + ' / ' + total.toString();
          this.blockingBusyProgressCurrent = current;
          this.blockingBusyProgressTotal = total;
        });
    }).then((report: string) => {
      this.runningAction = '';
      // 汇总取报告尾部两行（汇总 + 正确率），完整明细已在文件里。
      const lines = report.split('\n').filter((line: string) => line.length > 0);
      const summary = lines.slice(-2).join('\n');
      this.showBlockingDone(summary + '\n\n明细已保存，可通过导出日志获取');
    }).catch((error: Error) => {
      this.runningAction = '';
      this.showBlockingDone('复核失败：' + errorText(error));
    });
  }

  // F-141：把下载根下全部图册目录复制到应用沙箱暂存区（files/export_staging/），
  // 供电脑侧 hdc 拉取验证。公共下载区 shell/hdc 直读无权限，只有应用进程能读。
  // 分批 + 让出 UI 线程；完成后结果弹窗给目录与文件计数。
  // F-144：tar 恢复（换机方案 2 的文件搬运件）——MTP 只拷单个 tar（47k 小文件逐个
  // 拷会拖几小时），应用对自己的下载根目录有全权，手写 POSIX/USTAR/GNU tar 解析
  // 就地解包。支持 typeflag：0/\0/7 文件、5 目录、L GNU 长名、x/g PAX 头跳过。
  // F-144：从电脑 HTTP 直拉 tar（WiFi 内网，比 MTP 快且全自动），完成后链式解包。
  private fetchGalleryTar(context: common.UIAbilityContext): void {
    if (this.runningAction.length > 0) {
      return;
    }
    const root = appSettingsStore.getValue('download_public_root_path', '');
    if (root.length === 0) {
      this.showFloatingStatus('未配置下载目录');
      return;
    }
    const tarPath = root + '/gallery_export.tar';
    this.runningAction = 'fetch_tar';
    this.showBlockingBusy('正在从电脑拉取图册包...');
    this.yieldUiBeforeWork().then(async () => {
      await appKeepAlive.acquire(context);
      const out = fs.openSync(tarPath, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      let received = 0;
      const httpRequest = http.createHttp();
      await new Promise<void>((resolve, reject) => {
        httpRequest.on('dataReceive', (data: ArrayBuffer) => {
          fs.writeSync(out.fd, data, { length: data.byteLength });
          received += data.byteLength;
          this.blockingBusyProgressText = (received / 1048576).toFixed(0) + ' MB';
        });
        httpRequest.on('dataEnd', () => { resolve(); });
        httpRequest.requestInStream('http://127.0.0.1:8019/gallery_export.tar',
          { method: http.RequestMethod.GET, expectDataType: http.HttpDataType.ARRAY_BUFFER }).catch(
          (error: Error) => { reject(error); });
      });
      fs.closeSync(out.fd);
      await appKeepAlive.release();
      this.runningAction = '';
      this.showBlockingDone('拉取完成 ' + (received / 1048576).toFixed(0) + ' MB');
      this.extractGalleryTar(context);
    }).catch((error: Error) => {
      this.runningAction = '';
      appKeepAlive.release();
      this.showBlockingDone('拉取失败：' + errorText(error));
    });
  }

  // 顺序消费 n 字节（tar 块 padding/跳过段）——顺序读模式下指针必须与 offset 同步推进。
  private discardTarBytes(file: fs.File, total: number): void {
    const skip = new ArrayBuffer(262144);
    let remaining = total;
    while (remaining > 0) {
      const toRead = Math.min(262144, remaining);
      fs.readSync(file.fd, skip, { length: toRead });
      remaining -= toRead;
    }
  }

  // F-145：仅导出各图册目录里的元数据文件（.ehviewer/.ehviewer.json/gallery.meta.json）。
  // 图片已在换机时全量拷过，这里只补云端身份所需的小文件，产出的包只有几 MB。
  private exportMetadataOnly(context: common.UIAbilityContext): void {
    if (this.runningAction.length > 0) {
      return;
    }
    const staging = context.filesDir + '/meta_export';
    try {
      fs.rmdirSync(staging);
    } catch (_error) {
    }
    try {
      fs.mkdirSync(staging, true);
    } catch (_error) {
      this.showFloatingStatus('无法创建导出暂存目录');
      return;
    }
    this.runningAction = 'export_meta';
    this.showBlockingBusy('正在导出元数据...');
    this.yieldUiBeforeWork().then(async () => {
      await appKeepAlive.acquire(context);
      const items = ehDownloadStore.getItems();
      let dirCount = 0;
      let fileCount = 0;
      for (let i = 0; i < items.length; i++) {
        const uri = items[i].archiveUri || '';
        if (uri.length === 0) { continue; }
        let names: string[] = [];
        try {
          names = fs.listFileSync(uri).filter((name: string) => {
            const lowered = name.toLowerCase();
            return lowered === '.ehviewer' || lowered === '.ehviewer.json' || lowered === 'gallery.meta.json';
          });
        } catch (_listError) {
          continue;
        }
        if (names.length === 0) { continue; }
        const base = uri.substring(uri.lastIndexOf('/') + 1);
        const targetDir = staging + '/' + base;
        try {
          fs.mkdirSync(targetDir, true);
        } catch (_mkdirError) {
          continue;
        }
        dirCount++;
        for (let n = 0; n < names.length; n++) {
          try {
            fs.copyFileSync(uri + '/' + names[n], targetDir + '/' + names[n]);
            fileCount++;
          } catch (_copyError) {
          }
        }
        if (dirCount % 20 === 0) {
          this.blockingBusyProgressText = dirCount.toString() + ' 目录 · ' + fileCount.toString() + ' 文件';
          await yieldToUi();
        }
      }
      await appKeepAlive.release();
      this.runningAction = '';
      appLog.info(context, 'MetaExport', 'done dirs=' + dirCount.toString() + ' files=' + fileCount.toString() + ' staging=' + staging);
      this.showBlockingDone('元数据导出完成\n目录 ' + dirCount.toString() + ' · 文件 ' + fileCount.toString() + '\n' + staging);
    }).catch((error: Error) => {
      this.runningAction = '';
      appKeepAlive.release();
      this.showBlockingDone('元数据导出失败：' + errorText(error));
    });
  }

  // F-145 收尾：把内置 rawfile 里的元数据包（外部导出的 .ehviewer 等）合并进
  // 内部 downloads 各目录，3.2MB 全内存解析，无需文件句柄。
  // F-146：死绑定修复——对账的标题匹配对不上命名漂移的目录（下划线/空格变体），
  // 这里按 gid 前缀直接找磁盘目录重绑，一击必中。
  // F-147：内容级重复审计——同 gid 多目录不再按名字判重，逐目录比对图片数、
  // 总字节、逐文件大小序列。签名一致才算真重复，不同就是不同内容，全部保留。
  // F-147b：把内容审计判定为「签名一致」的组里多出来的拷贝，原样复制到沙箱
  // dup_export，供电脑侧人工判断。内容不同的组一个不动。
  private exportDupCopies(context: common.UIAbilityContext): void {
    const root = appSettingsStore.getValue('download_public_root_path', '');
    if (root.length === 0) {
      this.showFloatingStatus('未配置公共下载目录');
      return;
    }
    const staging = context.filesDir + '/dup_export';
    try {
      fs.rmdirSync(staging);
    } catch (_error) {
    }
    try {
      fs.mkdirSync(staging, true);
    } catch (_error) {
      this.showFloatingStatus('无法创建暂存目录');
      return;
    }
    this.runningAction = 'export_dup';
    this.showBlockingBusy('正在复制重复拷贝...');
    this.yieldUiBeforeWork().then(async () => {
      await appKeepAlive.acquire(context);
      const dirs: string[] = fs.listFileSync(root);
      const groups = new Map<number, string[]>();
      for (let i = 0; i < dirs.length; i++) {
        const m = dirs[i].match(/^(\d+)-/);
        if (m === null) { continue; }
        const g = parseInt(m[1]);
        if (!groups.has(g)) { groups.set(g, []); }
        groups.get(g)!.push(dirs[i]);
      }
      let outDirs = 0;
      let outFiles = 0;
      let outBytes = 0;
      let skippedDiff = 0;
      for (const g of groups.keys()) {
        const group = groups.get(g)!;
        if (group.length < 2) { continue; }
        const sigs: string[] = [];
        const fileLists: string[][] = [];
        for (let i = 0; i < group.length; i++) {
          const full = root + '/' + group[i];
          let files: string[] = [];
          try {
            // 与内容审计同口径：只比图片内容，元数据文件差异不影响判定。
            files = fs.listFileSync(full).filter((name: string) => {
              const lowered = name.toLowerCase();
              return lowered.endsWith('.jpg') || lowered.endsWith('.jpeg') ||
                lowered.endsWith('.png') || lowered.endsWith('.webp') || lowered.endsWith('.gif');
            }).sort();
          } catch (_listError) {
          }
          const sizes: string[] = [];
          let total = 0;
          for (let n = 0; n < files.length; n++) {
            try {
              const st = fs.statSync(full + '/' + files[n]);
              sizes.push(st.size.toString());
              total += st.size;
            } catch (_statError) {
              sizes.push('X');
            }
          }
          fileLists.push(files);
          sigs.push(files.length.toString() + '|' + total.toString() + '|' + sizes.join(','));
        }
        let allSame = true;
        for (let i = 1; i < sigs.length; i++) {
          if (sigs[i] !== sigs[0]) { allSame = false; break; }
        }
        if (!allSame) { skippedDiff++; continue; }
        for (let i = 1; i < group.length; i++) {
          const src = root + '/' + group[i];
          const targetDir = staging + '/' + group[i];
          try {
            fs.mkdirSync(targetDir, true);
          } catch (_mkdirError) {
            continue;
          }
          outDirs++;
          const files = fileLists[i];
          for (let n = 0; n < files.length; n++) {
            try {
              fs.copyFileSync(src + '/' + files[n], targetDir + '/' + files[n]);
              outFiles++;
              outBytes += fs.statSync(targetDir + '/' + files[n]).size;
            } catch (_copyError) {
            }
            if (outFiles % 500 === 0) {
              this.blockingBusyProgressText = outDirs.toString() + ' 目录 · ' + outFiles.toString() + ' 文件';
              await yieldToUi();
            }
          }
        }
      }
      await appKeepAlive.release();
      this.runningAction = '';
      appLog.info(context, 'DupExport', 'done dirs=' + outDirs.toString() + ' files=' + outFiles.toString() + ' bytes=' + outBytes.toString() + ' skippedDiffGroups=' + skippedDiff.toString());
      this.showBlockingDone('重复拷贝导出完成\n目录 ' + outDirs.toString() + ' · 文件 ' + outFiles.toString() + ' · ' + (outBytes / 1048576).toFixed(0) + ' MB');
    }).catch((error: Error) => {
      this.runningAction = '';
      appKeepAlive.release();
      this.showBlockingDone('导出失败：' + errorText(error));
    });
  }

  private auditDupContent(context: common.UIAbilityContext): void {
    const root = appSettingsStore.getValue('download_public_root_path', '');
    if (root.length === 0) {
      this.showFloatingStatus('未配置公共下载目录');
      return;
    }
    try {
      const dirs: string[] = fs.listFileSync(root);
      const groups = new Map<number, string[]>();
      for (let i = 0; i < dirs.length; i++) {
        const m = dirs[i].match(/^(\d+)-/);
        if (m === null) { continue; }
        const g = parseInt(m[1]);
        if (!groups.has(g)) { groups.set(g, []); }
        groups.get(g)!.push(dirs[i]);
      }
      let auditedGroups = 0;
      let identicalGroups = 0;
      let contentDiffGroups = 0;
      for (const g of groups.keys()) {
        const group = groups.get(g)!;
        if (group.length < 2) { continue; }
        auditedGroups++;
        const sigs: string[] = [];
        for (let i = 0; i < group.length; i++) {
          const full = root + '/' + group[i];
          let files: string[] = [];
          let total = 0;
          try {
            files = fs.listFileSync(full).filter((name: string) => {
              const lowered = name.toLowerCase();
              return lowered.endsWith('.jpg') || lowered.endsWith('.jpeg') ||
                lowered.endsWith('.png') || lowered.endsWith('.webp') || lowered.endsWith('.gif');
            }).sort();
          } catch (_listError) {
          }
          const sizes: string[] = [];
          for (let n = 0; n < files.length; n++) {
            try {
              const st = fs.statSync(full + '/' + files[n]);
              total += st.size;
              sizes.push(st.size.toString());
            } catch (_statError) {
              sizes.push('X');
            }
          }
          sigs.push(files.length.toString() + '|' + total.toString() + '|' + sizes.join(','));
        }
        let allSame = true;
        for (let i = 1; i < sigs.length; i++) {
          if (sigs[i] !== sigs[0]) { allSame = false; break; }
        }
        if (allSame) { identicalGroups++; } else { contentDiffGroups++; }
        const parts: string[] = [];
        for (let i = 0; i < group.length; i++) {
          parts.push('[' + sigs[i].split('|')[0] + '页/' + sigs[i].split('|')[1] + 'B ' + group[i].substring(0, 40) + ']');
        }
        appLog.info(context, 'DupAudit', 'gid=' + g.toString() + ' verdict=' + (allSame ? 'IDENTICAL' : 'DIFFERENT') + ' ' + parts.join(' '));
      }
      appLog.info(context, 'DupAudit', 'summary groups=' + auditedGroups.toString() + ' identical=' + identicalGroups.toString() + ' contentDiff=' + contentDiffGroups.toString());
      this.showResultDialog('内容审计完成', '重复组 ' + auditedGroups.toString() + ' · 内容一致 ' + identicalGroups.toString() + ' · 内容不同 ' + contentDiffGroups.toString(), [uiText('OK')], (_i: number) => {});
    } catch (auditError) {
      this.showFloatingStatus('审计失败: ' + errorText(auditError));
    }
  }

  // F-148：按确认清单删除重复拷贝——只删 rawfile 清单里精确匹配的目录名，
  // 已在用户确认（dup_review 51 份）后执行。
  private deleteDupList(context: common.UIAbilityContext): void {
    const root = appSettingsStore.getValue('download_public_root_path', '');
    if (root.length === 0) {
      this.showFloatingStatus('未配置公共下载目录');
      return;
    }
    this.runningAction = 'delete_dup';
    this.showBlockingBusy('正在删除确认过的重复拷贝...');
    this.yieldUiBeforeWork().then(async () => {
      const rawBuf = await context.resourceManager.getRawFileContent('delete_list.txt');
      const raw = new Uint8Array(rawBuf);
      const decoder = util.TextDecoder.create('utf-8');
      const text = decoder.decodeToString(raw);
      const names = text.split('\n').map((line: string) => line.replace(/\r$/, '')).filter((line: string) => line.trim().length > 0);
      const publicRoot = appSettingsStore.getValue('download_public_root_path', '');
      const internalRoot = context.filesDir + '/downloads';
      let deleted = 0;
      let failed = 0;
      const removeTree = (full: string): boolean => {
        try {
          fs.rmdirSync(full);
          return true;
        } catch (_rmError) {
          try {
            fs.unlinkSync(full);
            return true;
          } catch (_unlinkError) {
            try {
              const inner: string[] = fs.listFileSync(full);
              for (let n = 0; n < inner.length; n++) {
                try {
                  fs.unlinkSync(full + '/' + inner[n]);
                } catch (_innerError) {
                }
              }
              fs.rmdirSync(full);
              return true;
            } catch (_finalError) {
              return false;
            }
          }
        }
      };
      const countImages = (full: string): number => {
        try {
          return fs.listFileSync(full).filter((name: string) => {
            const lowered = name.toLowerCase();
            return lowered.endsWith('.jpg') || lowered.endsWith('.jpeg') ||
              lowered.endsWith('.png') || lowered.endsWith('.webp') || lowered.endsWith('.gif');
          }).length;
        } catch (_listError) {
          return -1;
        }
      };
      for (let i = 0; i < names.length; i++) {
        const line = names[i].trim();
        if (line.startsWith('SERIES:I:')) {
          // 同系列组：内部下载区里含关键字的目录，保留图片数最多的一份，其余删除。
          const keyword = line.substring('SERIES:I:'.length);
          let members: string[] = [];
          try {
            members = fs.listFileSync(internalRoot).filter((name: string) => name.indexOf(keyword) >= 0);
          } catch (_memberError) {
          }
          if (members.length <= 1) {
            appLog.info(context, 'DeleteDup', 'series ' + keyword + ' members=' + members.length.toString() + ' nothing to do');
            continue;
          }
          let keepIdx = 0;
          let keepCount = -1;
          for (let k = 0; k < members.length; k++) {
            const c = countImages(internalRoot + '/' + members[k]);
            appLog.info(context, 'DeleteDup', 'series ' + keyword + ' candidate files=' + c.toString() + ' ' + members[k].substring(0, 55));
            if (c > keepCount) { keepCount = c; keepIdx = k; }
          }
          for (let k = 0; k < members.length; k++) {
            if (k === keepIdx) { continue; }
            if (removeTree(internalRoot + '/' + members[k])) {
              deleted++;
              appLog.info(context, 'DeleteDup', 'series deleted ' + members[k].substring(0, 55));
            } else {
              failed++;
            }
          }
          continue;
        }
        const isPublic = line.startsWith('P:');
        const name = isPublic ? line.substring(2) : (line.startsWith('I:') ? line.substring(2) : line);
        const base = isPublic ? publicRoot : internalRoot;
        if (base.length === 0 || name.length === 0) { continue; }
        if (removeTree(base + '/' + name)) {
          deleted++;
          appLog.info(context, 'DeleteDup', 'deleted ' + (isPublic ? 'P' : 'I') + ':' + name.substring(0, 55));
        } else {
          failed++;
          appLog.error(context, 'DeleteDup', 'fail ' + (isPublic ? 'P' : 'I') + ':' + name.substring(0, 55));
        }
        if ((i + 1) % 10 === 0) {
          this.blockingBusyProgressText = (i + 1).toString() + ' / ' + names.length.toString();
          await yieldToUi();
        }
      }
      let remaining = -1;
      try {
        remaining = fs.listFileSync(internalRoot).length;
      } catch (_countError) {
      }
      await appKeepAlive.release();
      this.runningAction = '';
      appLog.info(context, 'DeleteDup', 'done list=' + names.length.toString() + ' deleted=' + deleted.toString() + ' failed=' + failed.toString() + ' remaining=' + remaining.toString());
      this.showBlockingDone('删除完成\n清单 ' + names.length.toString() + ' · 删除 ' + deleted.toString() + ' · 失败 ' + failed.toString() + '\n目录剩余 ' + remaining.toString());
    }).catch((error: Error) => {
      this.runningAction = '';
      appKeepAlive.release();
      this.showBlockingDone('删除失败：' + errorText(error));
    });
  }

  private rebindByGid(context: common.UIAbilityContext): void {
    const root = appSettingsStore.getValue('download_public_root_path', '');
    if (root.length === 0) {
      this.showFloatingStatus('未配置公共下载目录');
      return;
    }
    let diskNames: string[] = [];
    try {
      diskNames = fs.listFileSync(root);
    } catch (listError) {
      this.showFloatingStatus('枚举失败: ' + errorText(listError));
      return;
    }
    let rebound = 0;
    let stillDead = 0;
    const items = ehDownloadStore.getItems();
    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      const uri = item.archiveUri || '';
      if (uri.length === 0) { continue; }
      let alive = false;
      try {
        fs.statSync(uri);
        alive = true;
      } catch (_statError) {
        alive = false;
      }
      if (alive) { continue; }
      // 死绑定：在磁盘根找 gid 前缀目录
      const gidPrefix = item.gid.toString() + '-';
      let found = '';
      for (let n = 0; n < diskNames.length; n++) {
        if (diskNames[n].startsWith(gidPrefix)) { found = diskNames[n]; break; }
      }
      if (found.length === 0) {
        stillDead++;
        appLog.warn(context, 'RebindDebug', 'no dir for gid=' + item.gid.toString());
        continue;
      }
      const target = root + '/' + found;
      const size = ehDownloadFileStore.directorySizeByPath(target);
      ehDownloadStore.setStorage(item.gid, target, size);
      rebound++;
      appLog.info(context, 'RebindDebug', 'rebound gid=' + item.gid.toString() + ' -> ' + found.substring(0, 60));
    }
    ehDownloadStore.save(context).catch(() => {});
    appLog.info(context, 'RebindDebug', 'done rebound=' + rebound.toString() + ' stillDead=' + stillDead.toString());
    this.showResultDialog('重绑完成', '重绑 ' + rebound.toString() + ' · 仍死 ' + stillDead.toString(), [uiText('OK')], (_i: number) => {});
  }

  private mergeMetaTar(context: common.UIAbilityContext): void {
    if (this.runningAction.length > 0) {
      return;
    }
    const root = context.filesDir + '/downloads';
    this.runningAction = 'merge_meta';
    this.showBlockingBusy('正在合并元数据...');
    this.yieldUiBeforeWork().then(async () => {
      const rawBuf = await context.resourceManager.getRawFileContent('eh_meta.tar');
      const raw = new Uint8Array(rawBuf);
      const decoder = util.TextDecoder.create('utf-8');
      let pos = 0;
      let merged = 0;
      let missed = 0;
      let pendingLongName = '';
      while (pos + 512 <= raw.length) {
        let nonzero = false;
        for (let i = pos; i < pos + 512; i++) {
          if (raw[i] !== 0) { nonzero = true; break; }
        }
        if (!nonzero) { break; }
        let name = decoder.decodeToString(raw.subarray(pos, pos + 100)).replace(/\0/g, '');
        const sizeStr = decoder.decodeToString(raw.subarray(pos + 124, pos + 136)).replace(/[\0 ]/g, '');
        const size = parseInt(sizeStr, 8) || 0;
        const typeflag = String.fromCharCode(raw[pos + 156] || 0x30);
        const prefix = decoder.decodeToString(raw.subarray(pos + 345, pos + 500)).replace(/\0/g, '');
        if (prefix.length > 0 && typeflag !== 'L' && typeflag !== 'x' && typeflag !== 'g') {
          name = prefix + '/' + name;
        }
        pos += 512;
        const dataBlocks = Math.ceil(size / 512) * 512;
        if (typeflag === 'L') {
          pendingLongName = decoder.decodeToString(raw.subarray(pos, pos + size)).replace(/\0/g, '');
          pos += dataBlocks;
          continue;
        }
        if (typeflag === 'x' || typeflag === 'g') {
          pos += dataBlocks;
          continue;
        }
        if (pendingLongName.length > 0) {
          name = pendingLongName;
          pendingLongName = '';
        }
        name = name.replace(/^\.\//, '');
        if (name.length === 0) {
          pos += dataBlocks;
          continue;
        }
        const target = root + '/' + name;
        if (typeflag === '5' || name.endsWith('/')) {
          try {
            fs.mkdirSync(target, true);
          } catch (_mkError) {
          }
        } else {
          try {
            fs.mkdirSync(target.substring(0, target.lastIndexOf('/')), true);
          } catch (_pmkError) {
          }
          try {
            const out = fs.openSync(target, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
            // subarray 共享底层缓冲，copyWithin 出独立段再交给 fileIo。
            const seg = raw.slice(pos, pos + size);
            fs.writeSync(out.fd, seg.buffer as ArrayBuffer, { length: size });
            fs.closeSync(out.fd);
            merged++;
          } catch (writeError) {
            missed++;
            if (missed <= 5) {
              appLog.error(context, 'MergeDebug', 'write fail: ' + errorText(writeError) + ' target=' + target.substring(0, 80));
            }
          }
        }
        pos += dataBlocks;
      }
      this.runningAction = '';
      appLog.info(context, 'MergeDebug', 'done merged=' + merged.toString() + ' missed=' + missed.toString());
      this.showBlockingDone('元数据合并完成\n写入 ' + merged.toString() + ' · 失败 ' + missed.toString());
    }).catch((error: Error) => {
      this.runningAction = '';
      this.showBlockingDone('合并失败：' + errorText(error));
    });
  }

  private extractGalleryTar(context: common.UIAbilityContext): void {
    if (this.runningAction.length > 0) {
      return;
    }
    // F-144 实证：写公共区（FUSE）触发内存压力，应用 45 秒内被 LMK 杀两次。
    // 改解包进应用内部 downloads（无 FUSE），download_location 同步切 App files，
    // 扫描/下载/导出全链走内部存储。tar 仍在公共区（MTP 拷入），从那边读。
    appSettingsStore.setValue('save_crash_log', 'On');
    appSettingsStore.setValue('download_location', DOWNLOAD_LOCATION_APP_FILES);
    // F-144：立即落盘——应用中途被杀时内存值会丢，扫描端依赖这个值选根。
    appSettingsStore.save(context).catch(() => {});
    const root = context.filesDir + '/downloads';
    console.info('[ExtractDebug] internal root=' + root);
    const tarPath = appSettingsStore.getValue('download_public_root_path', '') + '/gallery_export.tar';
    let tarSize = 0;
    try {
      tarSize = fs.statSync(tarPath).size;
    } catch (_error) {
      console.error('[ExtractDebug] tar not found: ' + tarPath);
      this.showFloatingStatus('未找到 ' + tarPath);
      return;
    }
    if (tarSize < 1024) {
      this.showFloatingStatus('tar 文件异常（' + tarSize.toString() + ' 字节）');
      return;
    }
    console.info('[ExtractDebug] tar size=' + tarSize.toString() + ' start extract');
    this.runningAction = 'extract_tar';
    this.showBlockingBusy('正在解包图册...');
    this.yieldUiBeforeWork().then(async () => {
      await appKeepAlive.acquire(context);
      const file = fs.openSync(tarPath, fs.OpenMode.READ_ONLY);
      const decoder = util.TextDecoder.create('utf-8');
      const header = new ArrayBuffer(512);
      const headerU8 = new Uint8Array(header);
      const chunk = new ArrayBuffer(262144);
      let offset = 0;
      let dirCount = 0;
      let fileCount = 0;
      let pendingLongName = '';
      let zeroBlocks = 0;
      let mkFailures = 0;
      let copyFailures = 0;
      while (offset + 512 <= tarSize) {
        // F-144 实证：offset 选项超 2^31 会触发 native 崩溃（14.6GB tar 必炸），
        // 改纯顺序读——tar 是顺序格式，指针自然推进。
        fs.readSync(file.fd, header, { length: 512 });
        let nonzero = false;
        for (let i = 0; i < 512; i++) {
          if (headerU8[i] !== 0) { nonzero = true; break; }
        }
        if (!nonzero) {
          zeroBlocks++;
          offset += 512;
          if (zeroBlocks >= 2) { break; }
          continue;
        }
        zeroBlocks = 0;
        let name = decoder.decodeToString(headerU8.subarray(0, 100)).replace(/\0/g, '');
        const sizeStr = decoder.decodeToString(headerU8.subarray(124, 136)).replace(/[\0 ]/g, '');
        const size = parseInt(sizeStr, 8) || 0;
        const typeflag = String.fromCharCode(headerU8[156] || 0x30);
        const prefix = decoder.decodeToString(headerU8.subarray(345, 500)).replace(/\0/g, '');
        if (prefix.length > 0 && typeflag !== 'L' && typeflag !== 'x' && typeflag !== 'g') {
          name = prefix + '/' + name;
        }
        offset += 512;
        const dataBlocks = Math.ceil(size / 512) * 512;
        if (typeflag === 'L') {
          const nameBuf = new ArrayBuffer(size);
          fs.readSync(file.fd, nameBuf, { length: size });
          pendingLongName = decoder.decodeToString(new Uint8Array(nameBuf)).replace(/\0/g, '');
          this.discardTarBytes(file, dataBlocks - size);
          offset += dataBlocks;
          continue;
        }
        if (typeflag === 'x' || typeflag === 'g') {
          this.discardTarBytes(file, dataBlocks);
          offset += dataBlocks;
          continue;
        }
        if (pendingLongName.length > 0) {
          name = pendingLongName;
          pendingLongName = '';
        }
        name = name.replace(/^\.\//, '');
        if (name.length === 0) {
          offset += dataBlocks;
          continue;
        }
        const target = root + '/' + name;
        if (typeflag === '5' || name.endsWith('/')) {
          this.discardTarBytes(file, dataBlocks);
          try {
            fs.mkdirSync(target, true);
            dirCount++;
          } catch (mkError) {
            if (mkFailures < 5) {
              appLog.error(context, 'ExtractDebug', 'mkdir fail: ' + errorText(mkError) + ' target=' + target.substring(0, 80));
            }
            mkFailures++;
          }
        } else {
          try {
            const out = fs.openSync(target, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
            let remaining = size;
            while (remaining > 0) {
              const toRead = Math.min(262144, remaining);
              fs.readSync(file.fd, chunk, { length: toRead });
              fs.writeSync(out.fd, chunk, { length: toRead });
              remaining -= toRead;
            }
            fs.closeSync(out.fd);
            fileCount++;
            this.discardTarBytes(file, dataBlocks - size);
          } catch (copyError) {
            if (copyFailures < 5) {
              appLog.error(context, 'ExtractDebug', 'file fail: ' + errorText(copyError) + ' target=' + target.substring(0, 80));
            }
            copyFailures++;
          }
        }
        offset += dataBlocks;
        // F-144 实证：2000 项一让出会触发 appfreeze 看门狗（重跑时覆写 I/O 变慢，
        // 主线程 6 秒无响应即被系统杀）。改成每 50 项让出一次并喂看门狗。
        if ((dirCount + fileCount) % 1000 === 0) {
          appLog.info(context, 'ExtractDebug', 'progress dirs=' + dirCount.toString() + ' files=' + fileCount.toString());
        }
        if (fileCount > 0 && fileCount % 5000 === 0) {
          // F-144：大量建文件会把内核页缓存/dentry 撑爆引发 LMK，
          // 每 5000 个文件暂停一拍让内核回写。
          await yieldToUi();
          await new Promise<void>((resolve: (value: void | PromiseLike<void>) => void) => {
            setTimeout(() => { resolve(); }, 300);
          });
        }
        if ((dirCount + fileCount) % 50 === 0) {
          this.blockingBusyProgressText = dirCount.toString() + ' 目录 · ' + fileCount.toString() + ' 文件';
          await yieldToUi();
        }
      }
      fs.closeSync(file.fd);
      await appKeepAlive.release();
      this.runningAction = '';
      console.info('[ExtractDebug] done dirs=' + dirCount.toString() + ' files=' + fileCount.toString());
      appLog.info(context, 'ExtractDebug', 'done dirs=' + dirCount.toString() + ' files=' + fileCount.toString());
      this.showBlockingDone('解包完成\n目录 ' + dirCount.toString() + ' · 文件 ' + fileCount.toString() + '\n可删除 ' + tarPath);
    }).catch((error: Error) => {
      console.error('[ExtractDebug] failed: ' + errorText(error));
      this.runningAction = '';
      appKeepAlive.release();
      this.showBlockingDone('解包失败：' + errorText(error));
    });
  }

  private exportGalleryFiles(): void {
    const context = getAbilityContext();
    if (context === undefined) {
      this.showFloatingStatus('Export needs an ability context');
      return;
    }
    if (this.runningAction.length > 0) {
      return;
    }
    this.runningAction = 'export_gallery';
    this.showBlockingBusy('正在导出图册文件...');
    this.yieldUiBeforeWork().then(async () => {
      // F-141：长耗时动作挂长时任务——上一轮没挂被系统杀（113 目录处中断）。
      await appKeepAlive.acquire(context);
      await ehDownloadStore.load(context);
      const staging = context.filesDir + '/export_staging';
      // 断点续拷：staging 已存在（上轮残留）不报错，已完成目录跳过。
      try {
        fs.mkdirSync(staging, true);
      } catch (_existsError) {
      }
      // F-142：以磁盘为准全量导出——用户实扫 459 目录 vs 记录 432，历史对账
      // 删掉的死壳记录对应的目录不能漏。根目录从记录 archiveUri 推导。
      const items = ehDownloadStore.getItems();
      const roots = new Set<string>();
      const recordDirs = new Set<string>();
      for (let i = 0; i < items.length; i++) {
        const uri = items[i].archiveUri;
        if (uri.length === 0) {
          continue;
        }
        recordDirs.add(uri);
        const cut = uri.lastIndexOf('/');
        if (cut > 0) {
          roots.add(uri.substring(0, cut));
        }
      }
      const allDirs: string[] = [];
      recordDirs.forEach((dir: string) => allDirs.push(dir));
      roots.forEach((root: string) => {
        let entries: string[] = [];
        try {
          entries = fs.listFileSync(root);
        } catch (_error) {
          return;
        }
        for (let i = 0; i < entries.length; i++) {
          const full = root.endsWith('/') ? root + entries[i] : root + '/' + entries[i];
          if (!recordDirs.has(full)) {
            allDirs.push(full);
          }
        }
      });
      let dirCount = 0;
      let fileCount = 0;
      for (let i = 0; i < allDirs.length; i++) {
        const sourceDir = allDirs[i];
        let names: string[] = [];
        try {
          names = fs.listFileSync(sourceDir).filter((name: string) => {
            const lowered = name.toLowerCase();
            // F-145：元数据文件必须随包导出，否则迁移后云端身份全丢（gid/token 只在
            // .ehviewer 里，扫描端没有它只能按标题登记纯本地记录）。
            return lowered.endsWith('.jpg') || lowered.endsWith('.jpeg') ||
              lowered.endsWith('.png') || lowered.endsWith('.webp') || lowered.endsWith('.gif') ||
              lowered === '.ehviewer' || lowered === '.ehviewer.json' || lowered === 'gallery.meta.json';
          }).sort();
        } catch (_error) {
          continue;
        }
        if (names.length === 0) {
          continue;
        }
        const targetDir = staging + '/' + (sourceDir.split('/').pop() ?? 'dir' + i.toString());
        let existing: string[] = [];
        try {
          existing = fs.listFileSync(targetDir);
        } catch (_error) {
        }
        if (existing.length >= names.length) {
          // 已拷过的目录：跳过（断点续拷）。
          dirCount++;
          fileCount += existing.length;
          continue;
        }
        try {
          fs.mkdirSync(targetDir, true);
        } catch (_error) {
          continue;
        }
        dirCount++;
        for (let n = 0; n < names.length; n++) {
          try {
            fs.copyFileSync(sourceDir + '/' + names[n], targetDir + '/' + names[n]);
            fileCount++;
          } catch (_copyError) {
          }
        }
        if (dirCount % 10 === 0) {
          this.blockingBusyProgressText = dirCount.toString() + ' 目录 · ' +
            fileCount.toString() + ' 文件';
          await yieldToUi();
        }
      }
      await appKeepAlive.release();
      this.runningAction = '';
      this.showBlockingDone('导出完成\n目录 ' + dirCount.toString() + ' · 文件 ' + fileCount.toString() +
        '\n暂存于应用 files/export_staging/');
    }).catch((error: Error) => {
      this.runningAction = '';
      appKeepAlive.release();
      this.showBlockingDone('导出失败：' + errorText(error));
    });
  }

  // 后台保活指引（F-135）：系统对无任务的挂后台进程按省电策略冻结/杀，
  private showBackgroundKeepAliveGuide(): void {
    const message = '系统在应用切到后台且没有正在进行的任务（下载/匹配）时，会按省电策略在几分钟后冻结或结束进程——这是平台机制，应用没有接口可以绕开。缓解办法：\n\n' +
      '1. 系统设置 → 应用 → EhViewer → 电池 → 改为「不受限制」；部分机型在「启动管理」里改为手动管理并允许后台活动。\n' +
      '2. 离开前把下载/匹配任务跑起来：任务进行期间应用持有系统长时任务，不会被回收。\n' +
      '3. 即使进程被结束，重新打开后会恢复浏览位置和界面现场，不会回到初始状态。';
    this.showResult('Background keep-alive', uiStatusText(message));
  }

  private showBlockingBusy(message: string): void {
    this.blockingBusyMessage = message;
    this.blockingBusyProgressText = '';
    this.blockingBusyProgressCurrent = -1;
    this.blockingBusyProgressTotal = -1;
    this.blockingBusyIsDone = false;
    this.blockingBusyVisible = true;
  }

  // 扫描/导入完成：不关弹窗，进度内容原地刷新为结果（F-134 弹窗标准）。
  private showBlockingDone(message: string): void {
    this.blockingBusyMessage = message;
    this.blockingBusyProgressText = '';
    this.blockingBusyProgressCurrent = -1;
    this.blockingBusyProgressTotal = -1;
    this.blockingBusyIsDone = true;
    this.blockingBusyVisible = true;
  }

  private hideBlockingBusy(): void {
    this.blockingBusyVisible = false;
    this.blockingBusyMessage = 'Loading...';
    this.blockingBusyProgressText = '';
    this.blockingBusyProgressCurrent = -1;
    this.blockingBusyProgressTotal = -1;
    this.blockingBusyIsDone = false;
  }

  // 结果弹窗关闭（F-134）：隐藏后若有待询问的 ZIP 删除，接着弹删除确认。
  private dismissBlockingDone(): void {
    this.hideBlockingBusy();
    const pending = this.pendingZipDeleteResult;
    this.pendingZipDeleteResult = null;
    if (pending !== null) {
      this.showDeleteProcessedZipDialog(pending);
    }
  }

  // 弹窗出现后先让首帧上屏再开重活（F-134）：圆圈动画不能停在第一帧。
  private async yieldUiBeforeWork(): Promise<void> {
    await new Promise<void>((resolve: () => void) => {
      setTimeout(resolve, 80);
    });
  }

  private updateDownloadMigrationProgress(progress: DownloadMigrationProgress): void {
    if (progress.phase === 'scanning') {
      this.blockingBusyMessage = 'Scanning downloaded files...';
      this.blockingBusyProgressText = '';
      this.blockingBusyProgressCurrent = -1;
      this.blockingBusyProgressTotal = -1;
      return;
    }
    const countText = progress.files.toString() + ' / ' + progress.totalFiles.toString();
    const sizeText = downloadSizeText(progress.bytes) + ' / ' + downloadSizeText(progress.totalBytes);
    this.blockingBusyProgressText = countText + ' · ' + sizeText;
    if (progress.phase === 'cleaning') {
      this.blockingBusyMessage = 'Cleaning migrated source files...';
      this.blockingBusyProgressCurrent = progress.totalBytes > 0 ? progress.totalBytes : progress.totalFiles;
      this.blockingBusyProgressTotal = progress.totalBytes > 0 ? progress.totalBytes : progress.totalFiles;
      return;
    }
    this.blockingBusyMessage = 'Migrating downloaded files...';
    this.blockingBusyProgressCurrent = progress.totalBytes > 0 ? progress.bytes : progress.files;
    this.blockingBusyProgressTotal = progress.totalBytes > 0 ? progress.totalBytes : progress.totalFiles;
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: uiStatusText(message) });
    } catch (error) {
    }
  }

  private performRestoreDefaults(): void {
    this.restoreConfirmationVisible = false;
    const context = getAbilityContext();
    if (context === undefined) {
      this.statusText = 'Restore defaults needs an ability context';
      return;
    }
    appSettingsStore.resetToDefaults(context).then(() => {
      this.settingEntries = appSettingsStore.getEntries();
      this.settingsRenderRevision++;
      this.showResult('Restore default settings', 'All options restored to factory defaults');
    }).catch((error: Error) => {
      this.statusText = 'Restore defaults failed: ' + errorText(error);
      this.showResult('Restore default settings', this.statusText);
    });
  }

  private clearAppLog(): void {
    // 清日志不可撤销，先问一句。
    this.clearLogConfirmationVisible = false;
    const context = getAbilityContext();
    if (context === undefined) {
      this.statusText = 'Clear log needs an ability context';
      return;
    }
    appLog.clear(context);
    parseErrorBodyStore.clear(context);
    this.statusText = 'Saved log cleared';
    this.showResult('Clear saved log', uiText('Saved log cleared'));
  }

  private importData(sandboxPath: string = ''): void {
    const context = getAbilityContext();
    if (context === undefined) {
      this.showFloatingStatus('Import needs an ability context');
      return;
    }
    // F-142：自动化验证通道——沙箱镜像直接导入，跳过文件选择器。
    if (sandboxPath.length > 0) {
      this.runImportFromUri(context, sandboxPath);
      return;
    }
    this.showFloatingStatus('Select backup file to import...');

    const selectOptions = new picker.DocumentSelectOptions();
    const documentPicker = new picker.DocumentViewPicker(context);
    documentPicker.select(selectOptions).then((uris: string[]) => {
      if (uris.length === 0) {
        this.showFloatingStatus('Import cancelled');
        return;
      }
      this.runImportFromUri(context, uris[0]);
    }).catch((error: Error) => {
      this.showFloatingStatus('Import picker failed: ' + errorText(error));
    });
  }

  // 导入执行体（F-142 从 importData 抽出，选择器与沙箱镜像两条路共用）。
  private runImportFromUri(context: common.UIAbilityContext, uri: string): void {
    console.info('[ImportDebug] runImportFromUri uri=' + uri);
    try {
        // F-143：内置 rawfile 备份（换机验证）——HAP 自带，环境不可达文件系统的兜底。
        if (uri.indexOf('rawfile://') === 0) {
          const name = uri.substring('rawfile://'.length);
          context.resourceManager.getRawFileContent(name).then((raw: Uint8Array) => {
            console.info('[ImportDebug] rawfile read ' + raw.length.toString() + ' bytes');
            const decoder = util.TextDecoder.create('utf-8');
            const json = decoder.decodeToString(raw);
            const bundle = JSON.parse(json) as EhBackupBundle;
            console.info('[ImportDebug] bundle v=' + bundle.version + ' items=' + (bundle.downloadItems ? bundle.downloadItems.length : -1));
            if (typeof bundle.version !== 'number') {
              this.showFloatingStatus('Import failed: not a valid EhViewer backup file');
              return;
            }
            this.applyImportBundle(context, bundle);
          }).catch((error: Error) => {
            console.error('[ImportDebug] rawfile failed: ' + errorText(error));
            this.showFloatingStatus('内置备份导入失败: ' + errorText(error));
          });
          return;
        }
        // 只读文件头判断类型：安卓备份可能有上百 MB，整读会 OOM。
        if (isAndroidDatabaseFile(uri)) {
          // 安卓备份只有记录没有图片：直接导完，列表里会是一堆「仅云端」。
          // 先讲清楚，并引导用户接着导入本地图册目录，否则等于把图片重新下一遍。
          this.showResultDialog('Android backup detected',
            uiText('This file only carries records, not images. Import the gallery folders from the old phone afterwards, otherwise every entry has to be downloaded again.'),
            [uiText('Cancel'), uiText('Continue import')],
            (choice: number) => {
              if (choice !== 1) {
                return;
              }
              this.runAndroidDatabaseImportFromUri(context, uri);
            });
          return;
        }
        const file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
        const stat = fs.statSync(file.fd);
        const buf = new ArrayBuffer(stat.size);
        fs.readSync(file.fd, buf);
        fs.closeSync(file.fd);
        const bytes = new Uint8Array(buf);
        const decoder = util.TextDecoder.create('utf-8');
        const json = decoder.decodeToString(bytes);
        const bundle = JSON.parse(json) as EhBackupBundle;

        if (typeof bundle.version !== 'number') {
          this.showFloatingStatus('Import failed: not a valid EhViewer backup file');
          return;
        }

        this.applyImportBundle(context, bundle);
      } catch (error) {
        // 选到非备份文件时 JSON.parse 会抛错，走不到 bundle.version 校验分支。
        // 这里不能把解析器原文（如 SyntaxError: ParseLiteralNull Fail）直接抛给用户。
        const raw = String(error);
        const looksLikeParseError = raw.indexOf('SyntaxError') >= 0 || raw.indexOf('Parse') >= 0;
        this.showFloatingStatus(looksLikeParseError ?
          'Import failed: not a valid EhViewer backup file' : 'Import failed: ' + raw);
      }
  }

  // F-143：bundle 应用段（文件/沙箱/rawfile 三路共用）。
  private applyImportBundle(context: common.UIAbilityContext, bundle: EhBackupBundle): void {
    try {
        const saves: Promise<void>[] = [];

        if (typeof bundle.cookies === 'string') {
          const importedCookies = bundle.cookies;
          saves.push(ehCookieStore.ensureLoaded(context).then(() => {
            ehCookieStore.setTransferCookieHeader(importedCookies);
            this.signedIn = ehCookieStore.hasCookies();
            return ehCookieStore.save(context);
          }));
        }

        if (Array.isArray(bundle.settings)) {
          const settingResult: SettingImportResult = appSettingsStore.importEntries(bundle.settings);
          saves.push(appSettingsStore.save(context));
          this.settingEntries = appSettingsStore.getEntries();
          this.themeName = currentThemeName();
          if (settingResult.languageChanged) {
            notifyLanguageChanged();
          }
          if (settingResult.themeChanged) {
            notifyThemeChanged();
            applyAppChromeImmersiveMode();
          }
          if (settingResult.titleChanged) {
            notifyGalleryTitleChanged();
          }
          saves.push(readerImageCache.pruneAsync(context).then(() => {}));
          this.settingsRenderRevision++;
        }

        let importedHistory: GalleryInfo[] = [];
        let importedHistoryLimit = historyInfoSizeLimitFromValue(appSettingsStore.getValue(HISTORY_INFO_SIZE_KEY, '100'));
        if (Array.isArray(bundle.history)) {
          for (let i = 0; i < bundle.history.length; i++) {
            const imported = bundle.history[i] as GalleryInfo;
            if (typeof imported.gid === 'number' && imported.gid > 0 && typeof imported.token === 'string' &&
              imported.token.length > 0) {
              importedHistory.push(imported);
            }
          }
        }
        const importedReadingProgress = Array.isArray(bundle.readingProgress) ? bundle.readingProgress : [];

        let downloadsChanged = false;
        // 导入前下载列表是否为空：为空说明是换机首装，导入后可以直接开始串行补下载。
        const downloadsEmptyBefore = ehDownloadStore.getItems().length === 0;
        let importedDownloadsAdded = 0;
        let importedDownloadsMerged = 0;
        let importedDownloadsSkipped = 0;
        if (Array.isArray(bundle.downloadLabels)) {
          for (let i = 0; i < bundle.downloadLabels.length; i++) {
            const lbl = bundle.downloadLabels[i] as DownloadLabel;
            if (typeof lbl.label === 'string') {
              ehDownloadStore.addLabel(lbl.label);
              downloadsChanged = true;
            }
          }
        }

        if (Array.isArray(bundle.downloadItems)) {
          // F-155：必须倒序遍历。mergeImportedItem 对新增记录用 unshift（插头部），
          // 正序遍历会把整批新记录的顺序反转——同添加时间的记录段在 Default
          // （添加时间降序）排序下就会颠倒，迁移后用户看到「顺序和原机反了」。
          // 倒序遍历 + unshift = 最终数组顺序与备份一致，实现无缝迁移。
          for (let i = bundle.downloadItems.length - 1; i >= 0; i--) {
            const dl = bundle.downloadItems[i] as DownloadInfo;
            if (typeof dl.gid === 'number' && dl.gid > 0 && typeof dl.token === 'string') {
              // 迁移专用：旧设备的 archiveUri 一律作废，按 gid/标题在本机重新绑定目录；
              // 本地图档（token 为空）也会照常带过来，不再被丢掉。
              const outcome = ehDownloadStore.importBackupItem(dl);
              if (outcome === 'added') {
                importedDownloadsAdded++;
              } else if (outcome === 'merged') {
                importedDownloadsMerged++;
              } else {
                importedDownloadsSkipped++;
              }
              downloadsChanged = true;
            }
          }
        }
        console.info('[ImportDebug] downloads changed=' + downloadsChanged.toString() + ' added=' + importedDownloadsAdded.toString() + ' merged=' + importedDownloadsMerged.toString() + ' skipped=' + importedDownloadsSkipped.toString());
        if (downloadsChanged) {
          saves.push(ehDownloadStore.save(context));
          this.showFloatingStatus(uiText('Downloads') + ': +' + importedDownloadsAdded.toString() +
            ' · ' + uiText('merged') + ' ' + importedDownloadsMerged.toString() +
            ' · ' + uiText('skipped') + ' ' + importedDownloadsSkipped.toString());
        }

        if (importedHistory.length > 0 || importedReadingProgress.length > 0) {
          saves.push(ehHistoryStore.ensureLoaded(context).then(async () => {
            ehHistoryStore.importHistoryBackupItems(importedHistory, importedHistoryLimit);
            ehHistoryStore.importReadingProgressBackupItems(importedReadingProgress);
            if (importedHistory.length === 0) {
              await ehHistoryStore.save(context);
              return;
            }
            this.showBlockingBusy('Rebuilding imported history metadata...');
            const result: DownloadMetadataRestoreResult = await rebuildImportedHistoryMetadata(context,
              importedHistory, this.currentGallerySite());
            this.hideBlockingBusy();
            if (result.rebuilt > 0 || result.fetched > 0) {
              this.showFloatingStatus('Imported history metadata rebuilt: ' + result.rebuilt.toString() +
                ', fetched ' + result.fetched.toString());
            }
          }).catch((error: Error) => {
            this.hideBlockingBusy();
            throw error;
          }));
        }

        if (Array.isArray(bundle.filterRules)) {
          for (let i = 0; i < bundle.filterRules.length; i++) {
            const r = bundle.filterRules[i] as FilterRule;
            if (typeof r.text === 'string' && typeof r.mode === 'number') {
              ehFilterStore.addRule(r.mode, r.text, typeof r.enabled === 'boolean' ? r.enabled : true);
            }
          }
          saves.push(ehFilterStore.save(context));
          this.filterRules = ehFilterStore.getRules();
        }

        if (Array.isArray(bundle.localFavorites)) {
          const localFavorites = bundle.localFavorites;
          saves.push(ehLocalFavoritesStore.ensureLoaded(context).then(() => {
            ehLocalFavoritesStore.importBackupItems(localFavorites);
            return ehLocalFavoritesStore.save(context);
          }));
        }

        if (Array.isArray(bundle.bookmarks)) {
          const bookmarks = bundle.bookmarks;
          saves.push(ehBookmarkStore.ensureLoaded(context).then(() => {
            ehBookmarkStore.importBackupItems(bookmarks);
            return ehBookmarkStore.save(context);
          }));
        }

        if (Array.isArray(bundle.searchHistory)) {
          const searchHistory = bundle.searchHistory;
          saves.push(ehSearchHistoryStore.load(context).then(() => {
            ehSearchHistoryStore.importKeywords(searchHistory);
            return ehSearchHistoryStore.save(context);
          }));
        }

        if (bundle.browsePositions !== undefined && bundle.browsePositions !== null &&
          typeof bundle.browsePositions === 'object') {
          const browsePositions = bundle.browsePositions as BrowsePositionsBackupInfo;
          saves.push(ehBrowsePositionStore.ensureLoaded(context).then(() => {
            ehBrowsePositionStore.importBackupInfo(browsePositions);
            return ehBrowsePositionStore.save(context);
          }));
        }

        if (Array.isArray(bundle.commentBlacklist)) {
          const commentBlacklist = bundle.commentBlacklist;
          saves.push(ehCommentBlacklistStore.ensureLoaded(context).then(() => {
            ehCommentBlacklistStore.importBackupItems(commentBlacklist);
            return ehCommentBlacklistStore.save(context);
          }));
        }

        if (Array.isArray(bundle.remoteStorage)) {
          const remoteProfiles = bundle.remoteStorage;
          saves.push(remoteStorageProfileStore.ensureLoaded(context).then(async () => {
            for (let i = 0; i < remoteProfiles.length; i++) {
              await remoteStorageProfileStore.upsert(context, remoteProfiles[i] as RemoteStorageProfile);
            }
          }));
        }

        Promise.all(saves).then(() => {
          remoteStorageSyncService.refreshConfiguration();
          // F-167：导入完成后台自愈缩略图——备份里的 thumb 是旧设备沙箱路径，
          // 新设备断链全黑。按 gid+token 走 ehapi 批量换云端 URL（限速 1.2s/批）。
          // F-205：导入后必须重核页数（备份里的 total 可能被旧 bug 改小），force 绕过会话内一次性限制。
          healMissingThumbnailUrls(context, this.currentGallerySite(), this.client, true).then((healed: number) => {
            console.info('[ThumbnailHeal] healed=' + healed.toString());
          }).catch((_error: Error) => {
          });
          const missing = this.missingDownloadGids().length;
          const lines: string[] = [];
          lines.push(uiText('Downloads') + ': +' + importedDownloadsAdded.toString() +
            ' / ' + uiText('merged') + ' ' + importedDownloadsMerged.toString() +
            ' / ' + uiText('skipped') + ' ' + importedDownloadsSkipped.toString());
          if (importedHistory.length > 0) {
            lines.push(uiText('History') + ' ' + importedHistory.length.toString());
          }
          if (missing > 0) {
            lines.push(uiText('Missing files') + ' ' + missing.toString());
          }
          const message = lines.join('\n');
          const actions: string[] = missing > 0 ?
            [uiText('OK'), uiText('Download missing')] : [uiText('OK')];
          this.showResultDialog('Import finished', message, actions, (index: number) => {
            if (index === 1) {
              this.startSerialResumeIfNeeded(missing);
            }
          });
          // 换机首装（导入前列表是空的）：不用等用户点，直接排队串行补下载，
          // 一条下完再下一条，不会瞬间吃掉配额。
          if (downloadsEmptyBefore && missing > 0) {
            this.startSerialResumeIfNeeded(missing);
          }
        }).catch((error: Error) => {
          this.showResultDialog('Import failed', 'Save failed: ' + errorText(error), [uiText('OK')], (_i: number) => {
          });
        });

    } catch (error) {
      console.error('[ImportDebug] apply failed: ' + errorText(error));
      this.showFloatingStatus('Import apply failed: ' + errorText(error));
    }
  }

  // ZIP 导入（F-134）：不做任何默认目录扫描，点进去直接弹系统文件夹选择器；
  // 进度与结果都在同一个 BlockingBusyOverlay 弹窗里（进度内容刷新成结果）。
  private importZipArchives(): void {
    const context = getAbilityContext();
    if (context === undefined) {
      this.showFloatingStatus('ZIP import needs an ability context');
      return;
    }
    if (this.runningAction.length > 0) {
      return;
    }
    const options = new picker.DocumentSelectOptions();
    options.selectMode = picker.DocumentSelectMode.FOLDER;
    const documentPicker = new picker.DocumentViewPicker(context);
    documentPicker.select(options).then((uris: string[]) => {
      if (uris.length === 0) {
        return;
      }
      let folderPath = '';
      try {
        folderPath = new fileUri.FileUri(uris[0]).path;
      } catch (error) {
        folderPath = uris[0];
      }
      this.runningAction = 'scan';
      this.showBlockingBusy('正在导入 ZIP 包...');
      this.yieldUiBeforeWork().then(() => {
        return importZipArchivesFromFolder(context, this.currentGallerySite(), folderPath);
      }).then((result: DownloadZipImportResult) => {
        this.runningAction = '';
        if (result.found === 0 && lastZipImportUnsafe()) {
          this.showBlockingDone('压缩包内含有指向目录之外的路径，已拒绝解压以保护本机文件');
          return;
        }
        const shortage = lastZipImportShortage();
        if (result.found === 0 && shortage > 0) {
          const shortageGiB = (shortage / (1024 * 1024 * 1024)).toFixed(2);
          this.showBlockingDone('剩余空间不足：解压这个包还需要约 ' + shortageGiB +
            ' GiB，请先清理存储后重试');
          return;
        }
        const message = result.found > 0 ?
          ('导入完成 · 找到 ' + result.found.toString() + ' · 解包 ' + result.processed.toString() +
            ' · 跳过 ' + result.skipped.toString()) :
          '该文件夹里没有可识别的 ZIP 包';
        // 处理过的包：结果弹窗点「知道了」后再问是否删原件，不叠加弹窗。
        this.pendingZipDeleteResult = result.processed > 0 ? result : null;
        this.showBlockingDone(message);
      }).catch((error: Error) => {
        this.runningAction = '';
        this.showBlockingDone('ZIP 导入失败：' + errorText(error));
      });
    }).catch((error: Error) => {
      this.showFloatingStatus('Folder picker failed: ' + errorText(error));
    });
  }

  private importLocalGalleryFolder(): void {
    const context = getAbilityContext();
    if (context === undefined) {
      this.showFloatingStatus('Import needs an ability context');
      return;
    }
    if (this.runningAction.length > 0) {
      return;
    }
    const options = new picker.DocumentSelectOptions();
    options.selectMode = picker.DocumentSelectMode.FOLDER;
    const documentPicker = new picker.DocumentViewPicker(context);
    documentPicker.select(options).then((uris: string[]) => {
      if (uris.length === 0) {
        return;
      }
      let folderPath = '';
      try {
        folderPath = new fileUri.FileUri(uris[0]).path;
      } catch (error) {
        folderPath = uris[0];
      }
      this.runningAction = 'scan';
      this.showBlockingBusy('正在扫描本地图册...');
      this.yieldUiBeforeWork().then(() => {
        return importLocalGalleryFolder(context, folderPath, this.currentGallerySite(),
          (progress: LocalImportProgress) => {
            this.blockingBusyMessage = '正在扫描本地图册...';
            this.blockingBusyProgressText = progress.current.toString() + ' / ' + progress.total.toString();
            this.blockingBusyProgressCurrent = progress.current;
            this.blockingBusyProgressTotal = progress.total;
          });
      }).then((report: LocalImportReport) => {
        this.runningAction = '';
        this.showBlockingDone('扫描完成 · 目录 ' + report.folders.toString() +
          ' · 新增 ' + report.added.toString() +
          ' · 云端匹配 ' + report.matched.toString() +
          ' · 合并 ' + report.merged.toString() +
          ' · 本地 ' + report.localOnly.toString() +
          ' · 已登记 ' + report.duplicated.toString() +
          ' · 空目录 ' + report.empty.toString() +
          (report.failed > 0 ? ' · 失败 ' + report.failed.toString() : ''));
      }).catch((error: Error) => {
        this.runningAction = '';
        this.showBlockingDone('本地图册导入失败：' + errorText(error));
      });
    }).catch((error: Error) => {
      this.showFloatingStatus('Folder picker failed: ' + errorText(error));
    });
  }

  // 安卓 DB 导入主体：导完弹模态结果（新增/跳过/合并 + 缺失条数），可一键串行补下载。
  private runAndroidDatabaseImport(context: common.UIAbilityContext, bytes: Uint8Array): void {
    this.runAndroidImportTask(importAndroidDatabaseBackup(context, bytes));
  }

  // 走路径导入：按块拷贝，不再把整个 DB 读进内存。
  private runAndroidDatabaseImportFromUri(context: common.UIAbilityContext, uri: string): void {
    this.runAndroidImportTask(importAndroidDatabaseBackupFromUri(context, uri));
  }

  private runAndroidImportTask(task: Promise<AndroidDataImportSummary>): void {
    this.showBlockingBusy('Importing Android data...');
    task.then((summary: AndroidDataImportSummary) => {
      this.hideBlockingBusy();
      this.filterRules = ehFilterStore.getRules();
      const parts: string[] = [];
      let historyLine = uiText('History') + ' ' + summary.history.toString() + '（' +
        uiText('skipped') + ' ' + summary.historySkipped.toString();
      if (summary.historyInvalid > 0) {
        historyLine += ' · ' + uiText('no identity') + ' ' + summary.historyInvalid.toString();
      }
      historyLine += '）';
      parts.push(historyLine);
      parts.push(uiText('Downloads') + ' +' + summary.downloads.toString() + ' / ' + uiText('merged') + ' ' +
        summary.downloadsMerged.toString() + ' / ' + uiText('skipped') + ' ' +
        summary.downloadsSkipped.toString());
      if (summary.downloadsLocal > 0 || summary.downloadsLocalSkipped > 0) {
        parts.push(uiText('Local') + ' +' + summary.downloadsLocal.toString() + ' / ' +
          uiText('skipped') + ' ' + summary.downloadsLocalSkipped.toString());
      }
      parts.push(uiText('Local favorites') + ' ' + summary.localFavorites.toString());
      parts.push(uiText('Labels') + ' ' + summary.labels.toString());
      parts.push(uiText('Filters') + ' ' + summary.filters.toString());
      parts.push(uiText('Bookmarks') + ' ' + summary.bookmarks.toString());
      parts.push(uiText('Comment blacklist') + ' ' + summary.blacklist.toString());
      const missing = this.missingDownloadGids().length;
      if (missing > 0) {
        parts.push(uiText('Missing files') + ' ' + missing.toString());
      }
      const message = parts.join('\n');
      const actions: string[] = missing > 0 ?
        [uiText('OK'), uiText('Download missing')] : [uiText('OK')];
      this.showResultDialog('Android data imported', message, actions, (index: number) => {
        if (index === 1) {
          this.startSerialResumeIfNeeded(missing);
        }
      });
    }).catch((error: Error) => {
      this.hideBlockingBusy();
      this.showResultDialog('Import failed', 'Android data: ' + errorText(error), [uiText('OK')], (_i: number) => {
      });
    });
  }

  // 居中模态结果框：必须点按钮才消失，可带最多两个动作（导入后补下载那种）。
  // 以前的浮动提示 1 秒就没了、也没有数量，导入结果根本看不清。
  private showResultDialog(title: string, message: string, actions: string[],
    onAction: (index: number) => void): void {
    if (actions.length <= 1) {
      this.showResult(title, message);
      onAction(0);
      return;
    }
    // 两个动作：第一个作为次要键（取消/稍后），最后一个作为主键（继续/补下载）。
    // 主键文案必须跟着最后一个动作走：以前写死 'OK'，结果两个按钮都显示「确定」。
    const primaryLabel = actions.length > 0 ? actions[actions.length - 1] : 'OK';
    this.showResult(title, message, actions[0], () => {
      onAction(0);
    }, primaryLabel);
    this.resultConfirmAction = () => {
      onAction(actions.length - 1);
    };
  }

  // 导入后「本机没有文件」的记录：有云端身份的才值得补下载。
  private missingDownloadGids(): number[] {
    const gids: number[] = [];
    const items = ehDownloadStore.getItems();
    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      if (item.token.length > 0 && item.state === DownloadState.Missing) {
        gids.push(item.gid);
      }
    }
    return gids;
  }

  // 补下载：串行排队，一条下完再下一条，避免一次吃掉配额。
  private startSerialResumeIfNeeded(missing: number): void {
    if (missing <= 0) {
      return;
    }
    const context = getAbilityContext();
    if (context === undefined) {
      return;
    }
    const queued = ehDownloadManager.startSerialResume(context, this.missingDownloadGids());
    this.showFloatingStatus(uiText('Queued') + ' ' + queued.toString() + ' ' + uiText('for download'));
  }

  private exportTranslationRecords(): void {
    const context = getAbilityContext();
    if (context === undefined) {
      this.showFloatingStatus('AI translation record export needs an ability context');
      return;
    }
    const content = translationConversationLog.read(context);
    if (content.trim().length === 0) {
      this.showResult('Export AI conversation records', uiText('No AI translation records yet'));
      return;
    }
    const fileName = 'ehviewer_translation_' + diagnosticTimestamp(new Date()) + '.txt';
    this.writeTextToDownloads(context, fileName, content).then((path: string) => {
      this.statusText = uiText('AI translation records exported') + ': ' + path;
      this.showResult('Export AI conversation records', this.statusText);
    }).catch((error: Error) => {
      this.showResult('Export AI conversation records',
        uiText('AI translation record export failed') + ': ' + errorText(error));
    });
  }

  private exportReaderOcrDebugRecords(): void {
    const context = getAbilityContext();
    if (context === undefined) {
      this.showFloatingStatus('Comic OCR debug export needs an ability context');
      return;
    }
    const content = readerOcrDebugLog.read(context);
    if (content.trim().length === 0) {
      // 空数据也要留一个能看见的结果，toast 一闪而过等于没提示。
      this.showResult('Export comic OCR debug data', uiText('No comic OCR debug records yet'));
      return;
    }
    const fileName = 'ehviewer_reader_ocr_debug_' + diagnosticTimestamp(new Date()) + '.txt';
    this.writeTextToDownloads(context, fileName, content).then((path: string) => {
      this.statusText = uiText('Comic OCR debug data exported') + ': ' + path;
      // 写文件要几百毫秒到几秒，只弹 toast 的话用户早就以为点了没反应。
      this.showResult('Export comic OCR debug data', this.statusText);
    }).catch((error: Error) => {
      this.showResult('Export comic OCR debug data',
        uiText('Comic OCR debug export failed') + ': ' + errorText(error));
    });
  }

  private updateTagTranslationDatabase(): void {
    const context = getAbilityContext();
    if (context === undefined) {
      this.showFloatingStatus('Tag translation database update needs an ability context');
      return;
    }
    this.showBlockingBusy('Checking tag translation database...');
    ehTagTranslationStore.update(context, (phase: EhTagTranslationUpdatePhase) => {
      this.blockingBusyMessage = phase === 'downloading' ? 'Downloading tag translation database...' :
        'Checking tag translation database...';
    }).then((result: EhTagTranslationUpdateResult) => {
      this.hideBlockingBusy();
      if (result.updated) {
        notifyLanguageChanged();
        this.settingsRenderRevision++;
        this.showResult('Update tag translation database',
          uiText('Tag translation database updated') + ': ' + result.count.toString() + ' tags');
      } else {
        this.showResult('Update tag translation database', uiText('Tag translation database is up to date'));
      }
    }).catch((error: Error) => {
      this.hideBlockingBusy();
      this.showResult('Update tag translation database', 'Failed: ' + errorText(error));
    });
  }

  private openProxySettings(): void {
    this.optionPickerOpen = false;
    this.proxySettingsOpen = true;
    this.activeSplitPane = SPLIT_PANE_FOCUS_RIGHT;
    this.statusText = '';
  }

  private closeProxySettings(): void {
    this.proxySettingsOpen = false;
    this.restoreBackHandler();
  }

  private saveProxySettings(type: string, host: string, port: string, username: string, password: string,
    exclusions: string, socksDns: string): void {
    const normalizedType = normalizeProxyOption(type);
    if (normalizedType === 'SOCKS' && !socks5ProxySupported()) {
      this.showFloatingStatus('SOCKS5 requires HarmonyOS API 26 or later');
      return;
    }
    const normalizedHost = host.trim();
    const normalizedPort = port.trim();
    if (normalizedType === 'HTTP' || normalizedType === 'SOCKS') {
      if (normalizedHost.length === 0 || !isValidProxyHostText(normalizedHost)) {
        this.showFloatingStatus(normalizedHost.length === 0 ? 'Proxy host is required' :
          'Invalid proxy host: ' + normalizedHost);
        return;
      }
      if (!isValidProxyPortText(normalizedPort)) {
        this.showFloatingStatus('Proxy port is invalid');
        return;
      }
    }
    appSettingsStore.setValue('proxy', normalizedType);
    appSettingsStore.setValue('proxy_host', normalizedHost);
    appSettingsStore.setValue('proxy_port', normalizedPort);
    appSettingsStore.setValue('proxy_username', username.trim());
    appSettingsStore.setValue('proxy_password', password);
    appSettingsStore.setValue('proxy_exclusion_list', normalizeProxyExclusionListText(exclusions));
    appSettingsStore.setValue('proxy_socks_dns', socksDns === 'System' ? 'System' : 'Proxy');
    this.settingEntries = appSettingsStore.getEntries();
    this.settingsRenderRevision++;
    this.closeProxySettings();
    this.refreshNetworkRuntime();
    const context = getAbilityContext();
    if (context !== undefined) {
      appSettingsStore.save(context).catch((error: Error) => {
        this.showFloatingStatus('Save failed: ' + errorText(error));
      });
    }
    this.showFloatingStatus('Proxy settings saved');
  }

  private showDeleteProcessedZipDialog(result: DownloadZipImportResult): void {
    const message = uiStatusText('ZIP import summary: processed ' + result.processed.toString() + ', skipped ' +
      result.skipped.toString() + '. Delete processed archives?');
    this.zipDeletePaths = result.processedPaths;
    this.zipDeleteMessage = message;
    this.zipDeleteAskVisible = true;
  }

  private createAppLogExport(context: common.UIAbilityContext): string {
    const logDump = appLog.read(context);
    const parseBodies = parseErrorBodyStore.list(context);
    if (logDump.trim().length === 0 && parseBodies.length === 0) {
      return '';
    }
    const lines: string[] = [];
    lines.push('EhViewer OHOS Diagnostic Log');
    lines.push('ExportedAt: ' + new Date().toISOString());
    lines.push('Version: ' + appVersionName() + ' (' + appVersionCode().toString() + ')');
    lines.push('Target: ' + TARGET_PLATFORM);
    lines.push('SaveCrashLog: ' + appSettingsStore.getValue('save_crash_log', 'Off'));
    lines.push('SaveParseErrorBody: ' + appSettingsStore.getValue('save_parse_error_body', 'Off'));
    lines.push('');
    lines.push('[App Log]');
    lines.push(logDump.trim().length > 0 ? logDump : '(empty)');
    lines.push('');
    lines.push('[Parse Error Bodies]');
    if (parseBodies.length === 0) {
      lines.push('(none)');
    } else {
      for (let i = 0; i < parseBodies.length; i++) {
        const entry: ParseErrorBodyEntry = parseBodies[i];
        lines.push((i + 1).toString() + '. ' + entry.name);
        lines.push('   Path: ' + entry.path);
        lines.push('   Size: ' + downloadSizeText(entry.size));
        lines.push('   Modified: ' + new Date(entry.modifiedTime).toISOString());
      }
    }
    return lines.join('\n');
  }

  // 校验「只有云端记录、本机没有文件」的图册在服务器上还在不在：还在标蓝云，已删标红云。
  private verifyCloudStates(): void {
    const context = getAbilityContext();
    if (context === undefined) {
      this.showFloatingStatus('Verify cloud records needs an ability context');
      return;
    }
    ehDownloadStore.load(context).then(async () => {
      this.showBlockingBusy('Verifying cloud records...');
      try {
        const result = await verifyMissingCloudGalleries(this.currentGallerySite(),
          (checked: number, total: number) => {
            this.blockingBusyMessage = 'Verifying cloud records...';
            this.blockingBusyProgressText = checked.toString() + ' / ' + total.toString();
            this.blockingBusyProgressCurrent = checked;
            this.blockingBusyProgressTotal = total;
          });
        await ehDownloadStore.save(context);
        this.hideBlockingBusy();
        this.settingsRenderRevision++;
        if (result.checked === 0) {
          this.showResult('Verify cloud records', uiText('No cloud-only records to verify'));
          return;
        }
        this.showResult('Verify cloud records', uiText('Cloud verified') + ': ' +
          uiText('online') + ' ' + result.online.toString() + ' · ' +
          uiText('removed') + ' ' + result.gone.toString() + ' · ' +
          uiText('skipped') + ' ' + result.skipped.toString());
      } catch (error) {
        this.hideBlockingBusy();
        this.showResult('Verify cloud records', 'Failed: ' + errorText(error));
      }
    }).catch((error: Error) => {
      this.showResult('Verify cloud records', 'Failed: ' + errorText(error));
    });
  }

  private cleanDownloadRedundancy(): void {
    if (this.runningAction.length > 0) {
      return;
    }
    this.runningAction = 'clean';
    const context = getAbilityContext();
    if (context === undefined) {
      this.showFloatingStatus('Clean redundancy needs an ability context');
      return;
    }
    // 先出"清理中"，再干活：查重与孤儿目录清理是同步树遍历，
    // 不给即时反馈用户会以为没点到而反复点（B-02）。
    this.showBlockingBusy('Cleaning redundant files...');
    ehDownloadStore.load(context).then(async () => {
      // 1) 记录级查重：同一图册（同 gid 或同标题）只留一条，云端身份与本地目录合并。
      const mergedRecords = ehDownloadStore.dedupeRecords();
      if (mergedRecords > 0) {
        await ehDownloadStore.save(context);
      }
      // 2) 目录级查重：同一图册的多份目录（"gid-标题" 与 "标题"）合并成一份。
      const mergedDirs = ehDownloadFileStore.mergeDuplicateDirectories(context);
      // 3) 孤儿目录：既没有记录、也没有 gid 归属的目录。
      const items = ehDownloadStore.getItems();
      const keepGids: number[] = [];
      const keepNames: string[] = [];
      for (let i = 0; i < items.length; i++) {
        keepGids.push(items[i].gid);
        const name = basenameOf(items[i].archiveUri);
        if (name.length > 0) {
          keepNames.push(name);
        }
      }
      // F-170：先过期冷冻区真删（7 天前移入的），再扫描孤儿——孤儿不直接删，
      // 移入 .trash 冷冻区保留 7 天，后悔来得及；每个目录都有日志。
      const purged = ehDownloadFileStore.purgeExpiredTrash(context);
      const orphanScan = ehDownloadFileStore.moveRedundantDirectoriesToTrash(context, keepGids, keepNames);
      const directories = mergedDirs.directories + orphanScan.directories;
      const files = mergedDirs.files + orphanScan.files;
      const bytes = mergedDirs.bytes + orphanScan.bytes;
      this.settingsRenderRevision++;
      this.hideBlockingBusy();
      this.runningAction = '';
      if (mergedRecords <= 0 && directories <= 0 && files <= 0 && purged <= 0) {
        this.showResult('Clean redundancy', uiText('No redundant downloaded galleries'));
        return;
      }
      const lines: string[] = [];
      if (mergedRecords > 0) {
        lines.push(uiText('merged') + ' ' + mergedRecords.toString());
      }
      if (directories > 0) {
        lines.push(directories.toString() + ' ' + uiText('duplicate folders') + ' (' +
          files.toString() + ' ' + uiText('files') + ' · ' + downloadSizeText(bytes) + ')');
        lines.push(uiText('Moved to trash, kept 7 days'));
      }
      if (purged > 0) {
        lines.push(uiText('Purged expired trash') + ' ' + purged.toString());
      }
      this.showResult('Clean redundancy', lines.join(' · '));
    }).catch((error: Error) => {
      this.hideBlockingBusy();
      this.runningAction = '';
      this.showResult('Clean redundancy', 'Failed: ' + errorText(error));
    });
  }

  private refreshDownloadPathCache(): void {
    if (this.runningAction.length > 0) {
      return;
    }
    this.runningAction = 'pathcache';
    const context = getAbilityContext();
    if (context === undefined) {
      this.statusText = 'Download path cache needs an ability context';
      return;
    }
    this.showBlockingBusy('Clearing download path cache...');
    ehDownloadStore.load(context).then(() => {
      const items = ehDownloadStore.getItems();
      let updated = 0;
      let totalBytes = 0;
      for (let i = 0; i < items.length; i++) {
        const size = ehDownloadFileStore.directorySize(context, items[i]);
        if (size > 0) {
          ehDownloadStore.setStorage(items[i].gid, ehDownloadFileStore.galleryDirectory(context, items[i]), size);
          totalBytes += size;
          updated++;
        }
      }
      return ehDownloadStore.save(context).then(() => {
        this.statusText = 'Download path cache cleared: ' + updated.toString() + ' items, ' +
          downloadSizeText(totalBytes);
        this.hideBlockingBusy();
        this.runningAction = '';
        this.showResult('Clear download path cache', this.statusText);
      });
    }).catch((error: Error) => {
      this.statusText = 'Clear download path cache failed: ' + errorText(error);
      this.hideBlockingBusy();
      this.runningAction = '';
      this.showResult('Clear download path cache', this.statusText);
    });
  }

  private clearMemoryCache(): void {
    galleryThumbnailDecodeCache.clear();
    const pageCount = galleryPageCache.clear();
    const context = getAbilityContext();
    if (context === undefined) {
      this.statusText = 'Cleared page cache: ' + pageCount.toString() + ' entries.';
      return;
    }
    readerImageCache.clearAsync(context).then((imageResult: CacheClearResult) => {
      this.settingsRenderRevision++;
      this.statusText = 'Cleared cache: ' + pageCount.toString() + ' pages, ' +
        imageResult.files.toString() + ' images, ' + downloadSizeText(imageResult.bytes) + '.';
      this.showResult('Clear cache', this.statusText);
    }).catch((error: Error) => {
      this.statusText = 'Clear cache failed: ' + errorText(error);
      this.showResult('Clear cache', this.statusText);
    });
  }

  private runNetworkDiagnostics(): void {
    this.showFloatingStatus('Running network diagnostics...');
    const context = getAbilityContext();
    this.refreshNetworkRuntime();
    this.client.runNetworkDiagnostics().then((results: NetworkDiagnosticResult[]) => {
      const summary = formatNetworkDiagnostics(results);
      this.statusText = summary;
      if (context === undefined) {
        this.showResult('Network diagnostics', summary);
        return;
      }
      const content = this.createNetworkDiagnosticLog(results, summary);
      const fileName = 'ehviewer_network_' + diagnosticTimestamp(new Date()) + '.txt';
      this.writeTextToDownloads(context, fileName, content).then((path: string) => {
        this.statusText = 'Network diagnostics exported: ' + path;
        // 完整路径在弹窗里会被折成三行，只显示文件名，完整路径由状态栏提示。
        this.showResult('Network diagnostics', summary + '\n\n' + uiText('Log saved to') + ' ' + fileName);
      }).catch((error: Error) => {
        this.statusText = 'Network diagnostics export failed: ' + errorText(error);
        this.showResult('Network diagnostics', summary + '\n' + this.statusText);
        appLog.error(context, DIAGNOSTIC_LOG_TAG, 'Network diagnostics export failed: ' + errorText(error));
      });
    }).catch((error: Error) => {
      this.showResult('Network diagnostics', uiText('Network diagnostics failed') + ': ' + errorText(error));
      if (context !== undefined) {
        appLog.error(context, DIAGNOSTIC_LOG_TAG, 'Network diagnostics failed: ' + errorText(error));
      }
    });
  }

  private createNetworkDiagnosticLog(results: NetworkDiagnosticResult[], summary: string): string {
    const lines: string[] = [];
    lines.push('EhViewer OHOS Network Diagnostics');
    lines.push('Time: ' + new Date().toISOString());
    lines.push('Version: ' + appVersionName() + ' (' + appVersionCode().toString() + ')');
    lines.push('Target: ' + TARGET_PLATFORM);
    lines.push('Gallery site: ' + appSettingsStore.getValue('gallery_site', 'E-Hentai'));
    lines.push('Proxy: ' + proxyDiagnosticText());
    lines.push('Built-in hosts: ' + appSettingsStore.getValue('built_in_hosts', 'Off'));
    lines.push('Built EX hosts: ' + appSettingsStore.getValue('built_ex_hosts', 'Off'));
    lines.push('Domain fronting: ' + appSettingsStore.getValue('domain_fronting', 'Off'));
    lines.push('DNS over HTTPS: ' + currentDnsOverHttpsStatusText());
    lines.push('Direct connection check: ' + appSettingsStore.getValue('auto_direct_connection', 'Off'));
    lines.push('');
    lines.push(summary);
    lines.push('');
    for (let i = 0; i < results.length; i++) {
      const item = results[i];
      lines.push(item.label + ':');
      lines.push('  URL: ' + item.url);
      lines.push('  OK: ' + (item.ok ? 'true' : 'false'));
      lines.push('  Status: ' + (item.statusCode > 0 ? item.statusCode.toString() : 'ERR'));
      lines.push('  Elapsed: ' + item.elapsedMs.toString() + 'ms');
      lines.push('  Message: ' + item.message);
    }
    return lines.join('\n') + '\n';
  }

  private refreshNetworkRuntime(): void {
    const context = getAbilityContext();
    if (!isEhDirectConnectionProbeEnabled()) {
      ensureEhHostRules().then(() => {
        startEhFrontingBenchmark(context);
      }).catch(() => {});
      return;
    }
    startEhDirectConnectionProbe(context).then((directAvailable: boolean) => {
      if (!directAvailable) {
        this.showFloatingStatus('Direct connection unavailable, domain fronting enabled');
        startEhFrontingBenchmark(context);
        return;
      }
      this.showFloatingStatus('Direct connection available, domain fronting disabled');
    }).catch(() => {
      this.showFloatingStatus('Direct connection unavailable, domain fronting enabled');
      startEhFrontingBenchmark(context);
    });
  }

  private addFilterRule(mode: number, draftText: string): boolean {
    const text = draftText.trim();
    if (text.length === 0) {
      this.statusText = 'Enter a filter text first';
      this.showToast(this.statusText);
      return false;
    }
    const added = ehFilterStore.addRule(mode, text);
    if (!added) {
      this.statusText = 'Rule already exists: ' + text;
      this.showToast(this.statusText);
      return false;
    }
    this.filterRules = ehFilterStore.getRules();
    this.filterNewText = '';
    this.filterNewMode = mode;
    this.statusText = 'Filter rule added: ' + text;
    this.showToast(this.statusText);
    this.saveFilterRules();
    return true;
  }

  private removeFilterRule(id: number): void {
    ehFilterStore.removeRule(id);
    this.filterRules = ehFilterStore.getRules();
    this.statusText = 'Filter rule removed';
    this.showToast(this.statusText);
    this.saveFilterRules();
  }

  private toggleFilterRule(id: number): void {
    ehFilterStore.toggleRule(id);
    this.filterRules = ehFilterStore.getRules();
    this.saveFilterRules();
  }

  private setRatingFilterRule(level: number): void {
    const rules = ehFilterStore.getRules();
    for (let i = 0; i < rules.length; i++) {
      if (rules[i].mode === FILTER_MODE_RATING) {
        ehFilterStore.removeRule(rules[i].id);
      }
    }
    if (level > 1) {
      ehFilterStore.addRule(FILTER_MODE_RATING, level.toString());
      this.statusText = 'Filter rule added: ' + level.toString();
    } else {
      this.statusText = 'Filter rule removed';
    }
    this.filterRules = ehFilterStore.getRules();
    this.showToast(this.statusText);
    this.saveFilterRules();
  }

  private saveFilterRules(): void {
    const revision = AppStorage.get<number>(FILTER_RULE_REVISION_KEY) ?? 0;
    AppStorage.setOrCreate<number>(FILTER_RULE_REVISION_KEY, revision + 1);
    const context = getAbilityContext();
    if (context !== undefined) {
      ehFilterStore.save(context).catch((error: Error) => {
        this.statusText = 'Filter save failed: ' + errorText(error);
      });
    }
  }


  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // Main panel always rendered at the bottom so sub-panels can slide over it
      // and returning to Main requires no enter animation — it's already there.
      SettingsHomePanel({
        onMenu: this.onMenu,
        initialScrollOffset: settingsHomeScrollOffset,
        onScrollPositionChange: (offset: number) => {
          this.updateHomeScrollOffset(offset);
        },
        onOpen: (panel: SettingsPanel) => {
          this.openPrimaryPanel(panel);
        }
      })
        .width(this.useSplitLayout() ? this.splitListPaneWidth() : '100%')
        .height('100%')
        .onTouch((event: TouchEvent) => {
          if (shouldUpdateSplitPaneFocus(event)) {
            this.activeSplitPane = SPLIT_PANE_FOCUS_LEFT;
          }
        })
        .animation({ duration: this.splitDragging ? 0 : 220, curve: Curve.EaseOut })

      if (this.settingsDetailLayerPanel() !== SettingsPanel.Main) {
        SplitPaneDivider({
          x: this.useSplitLayout() ? this.splitListPaneWidth() : 0,
          dividerVisible: this.useSplitLayout(),
          dragging: this.splitDragging,
          fadeTransition: this.restorePanelWithFade,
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

      // Ordinary settings panels stay underneath deeper panels. This keeps EH/Advanced
      // visually fixed while account session, web config, filters, or migration slide over it.
      if (this.settingsDetailLayerPanel() !== SettingsPanel.Main) {
        SettingsDetailPanel({
          panel: this.settingsDetailLayerPanel(),
          signedIn: this.signedIn,
          themeName: this.themeName,
          renderRevision: this.settingsRenderRevision,
          settingEntries: this.settingEntries,
          initialScrollOffset: settingsDetailScrollOffsets.get(this.settingsDetailLayerPanel()) ?? 0,
          onScrollPositionChange: (offset: number) => {
            this.updateDetailScrollOffset(this.settingsDetailLayerPanel(), offset);
          },
          onBack: () => {
            this.closePanel();
          },
          onOpenSession: () => {
            this.sessionInitialMode = SessionMode.Password;
            this.openPanel(SettingsPanel.Session);
          },
          onSignOut: () => {
            this.signOutConfirmationVisible = true;
          },
          onCycleSetting: (row: SettingsRowItem) => {
            this.cycleSetting(row);
          },
          onSetSetting: (key: string, value: string) => {
            this.saveSettingValue(key, value);
          },
          onTextDraftChange: (key: string, value: string) => {
            this.updateSettingDraft(key, value);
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
          .transition(this.restorePanelWithFade ?
            TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseInOut }) :
            TransitionEffect.asymmetric(
              TransitionEffect.move(TransitionEdge.END).animation({ duration: 300, curve: Curve.EaseOut }),
              TransitionEffect.move(TransitionEdge.END).animation({ duration: 240, curve: Curve.EaseIn })))
      }

      // Deeper panels slide over the ordinary settings panel instead of replacing it.
      if (this.panel === SettingsPanel.CommentBlacklist) {
        CommentBlacklistPanel({
          onBack: () => {
            this.closePanel();
          }
        })
          .width(this.settingsLayerWidth())
          .height('100%')
          .position({ x: this.settingsLayerTranslateX(), y: 0 })
          .onTouch((event: TouchEvent) => {
            if (shouldUpdateSplitPaneFocus(event)) {
              this.activeSplitPane = SPLIT_PANE_FOCUS_RIGHT;
            }
          })
          .zIndex(10)
          .animation({ duration: this.splitDragging ? 0 : 220, curve: Curve.EaseOut })
          .transition(TransitionEffect.move(TransitionEdge.END)
            .animation({ duration: 300, curve: Curve.EaseOut }))
      } else if (this.panel === SettingsPanel.Filter) {
        FilterPanel({
          rules: this.filterRules,
          newText: this.filterNewText,
          newMode: this.filterNewMode,
          onBack: () => {
            this.closePanel();
          },
          onNewModeChange: (mode: number) => {
            this.filterNewMode = mode;
          },
          onAddText: (mode: number, text: string): boolean => {
            return this.addFilterRule(mode, text);
          },
          onRatingSelect: (level: number) => {
            this.setRatingFilterRule(level);
          },
          onRemove: (id: number) => {
            this.removeFilterRule(id);
          },
          onToggle: (id: number) => {
            this.toggleFilterRule(id);
          }
        })
          .width(this.settingsLayerWidth())
          .height('100%')
          .position({ x: this.settingsLayerTranslateX(), y: 0 })
          .onTouch((event: TouchEvent) => {
            if (shouldUpdateSplitPaneFocus(event)) {
              this.activeSplitPane = SPLIT_PANE_FOCUS_RIGHT;
            }
          })
          .zIndex(10)
          .animation({ duration: this.splitDragging ? 0 : 220, curve: Curve.EaseOut })
          .transition(TransitionEffect.move(TransitionEdge.END)
            .animation({ duration: 300, curve: Curve.EaseOut }))
      } else if (this.panel === SettingsPanel.WifiTransfer) {
        WifiMigrationPanel({
          onBack: () => {
            this.closePanel();
          }
        })
          .width(this.settingsLayerWidth())
          .height('100%')
          .position({ x: this.settingsLayerTranslateX(), y: 0 })
          .onTouch((event: TouchEvent) => {
            if (shouldUpdateSplitPaneFocus(event)) {
              this.activeSplitPane = SPLIT_PANE_FOCUS_RIGHT;
            }
          })
          .zIndex(10)
          .animation({ duration: this.splitDragging ? 0 : 220, curve: Curve.EaseOut })
          .transition(TransitionEffect.move(TransitionEdge.END)
            .animation({ duration: 300, curve: Curve.EaseOut }))
      } else if (this.panel === SettingsPanel.RemoteStorage) {
        RemoteStoragePanel({
          onBack: () => {
            this.closePanel();
          }
        })
          .width(this.settingsLayerWidth())
          .height('100%')
          .position({ x: this.settingsLayerTranslateX(), y: 0 })
          .onTouch((event: TouchEvent) => {
            if (shouldUpdateSplitPaneFocus(event)) {
              this.activeSplitPane = SPLIT_PANE_FOCUS_RIGHT;
            }
          })
          .zIndex(10)
          .animation({ duration: this.splitDragging ? 0 : 220, curve: Curve.EaseOut })
          .transition(TransitionEffect.move(TransitionEdge.END)
            .animation({ duration: 300, curve: Curve.EaseOut }))
      } else if (this.panel === SettingsPanel.WebView) {
        SettingsAccountWebPanel({
          title: this.webViewTitle,
          url: this.webViewUrl,
          onBack: () => {
            this.closePanel();
          },
          onPageEnd: (url: string) => {
            this.captureAccountWebCookies(url);
          }
        })
          .width(this.settingsLayerWidth())
          .height('100%')
          .position({ x: this.settingsLayerTranslateX(), y: 0 })
          .onTouch((event: TouchEvent) => {
            if (shouldUpdateSplitPaneFocus(event)) {
              this.activeSplitPane = SPLIT_PANE_FOCUS_RIGHT;
            }
          })
          .zIndex(10)
          .animation({ duration: this.splitDragging ? 0 : 220, curve: Curve.EaseOut })
          .transition(TransitionEffect.move(TransitionEdge.END)
            .animation({ duration: 300, curve: Curve.EaseOut }))
      } else if (this.panel === SettingsPanel.MyTags) {
        Column() {
          SettingsSubToolbar({
            title: uiText('My Tags'),
            showAction: true,
            actionIcon: $r('sys.symbol.share'),
            onBack: () => {
              this.closePanel();
            },
            onAction: () => {
              const site = this.currentGallerySite();
              this.openAccountWebPage('My Tags', EhUrl.getHost(site) + 'mytags');
            }
          })
          MyTagsPanel({ site: this.currentGallerySite() })
            .layoutWeight(1)
        }
        .width('100%')
        .height('100%')
        .backgroundColor(themePageBackground())
        .width(this.settingsLayerWidth())
        .position({ x: this.settingsLayerTranslateX(), y: 0 })
        .onTouch((event: TouchEvent) => {
          if (shouldUpdateSplitPaneFocus(event)) {
            this.activeSplitPane = SPLIT_PANE_FOCUS_RIGHT;
          }
        })
        .zIndex(10)
        .animation({ duration: this.splitDragging ? 0 : 220, curve: Curve.EaseOut })
        .transition(TransitionEffect.move(TransitionEdge.END)
          .animation({ duration: 300, curve: Curve.EaseOut }))
      } else if (this.panel === SettingsPanel.TranslationPrompt) {
        TranslationPromptPanel({
          selectedId: settingEntryValue(this.settingEntries, 'translation_prompt_selected', 'preset_faithful'),
          customProfiles: settingEntryValue(this.settingEntries, 'translation_prompt_custom_profiles', '[]'),
          onBack: () => {
            this.closePanel();
          },
          onSave: (selectedId: string, customProfiles: string, status: string) => {
            this.saveTranslationPrompt(selectedId, customProfiles, status);
          }
        })
          .width(this.settingsLayerWidth())
          .height('100%')
          .position({ x: this.settingsLayerTranslateX(), y: 0 })
          .onTouch((event: TouchEvent) => {
            if (shouldUpdateSplitPaneFocus(event)) {
              this.activeSplitPane = SPLIT_PANE_FOCUS_RIGHT;
            }
          })
          .zIndex(10)
          .animation({ duration: this.splitDragging ? 0 : 220, curve: Curve.EaseOut })
          .transition(TransitionEffect.move(TransitionEdge.END)
            .animation({ duration: 300, curve: Curve.EaseOut }))
      } else if (this.panel === SettingsPanel.ReaderPresets) {
        ReaderPresetPanel({
          customProfiles: settingEntryValue(this.settingEntries, READER_CUSTOM_PRESETS_SETTING_KEY, '[]'),
          onBack: () => {
            this.closePanel();
          },
          onApply: (profileId: string) => {
            this.applyReaderPreset(profileId);
          },
          onSave: (customProfiles: string, status: string) => {
            this.saveReaderPresets(customProfiles, status);
          }
        })
          .width(this.settingsLayerWidth())
          .height('100%')
          .position({ x: this.settingsLayerTranslateX(), y: 0 })
          .onTouch((event: TouchEvent) => {
            if (shouldUpdateSplitPaneFocus(event)) {
              this.activeSplitPane = SPLIT_PANE_FOCUS_RIGHT;
            }
          })
          .zIndex(10)
          .animation({ duration: this.splitDragging ? 0 : 220, curve: Curve.EaseOut })
          .transition(TransitionEffect.move(TransitionEdge.END)
            .animation({ duration: 300, curve: Curve.EaseOut }))
      } else if (this.panel === SettingsPanel.Session) {
        SessionScene({
          initialMode: this.sessionInitialMode,
          onBack: () => {
            this.closePanel();
          },
          onSignedIn: () => {
            this.signedIn = ehCookieStore.hasCookies();
            this.statusText = this.signedIn ? 'Signed in' : 'Guest mode';
            this.closePanel();
            this.onSignedIn();
          }
        })
        .width(this.settingsLayerWidth())
        .height('100%')
        .position({ x: this.settingsLayerTranslateX(), y: 0 })
        .onTouch((event: TouchEvent) => {
          if (shouldUpdateSplitPaneFocus(event)) {
            this.activeSplitPane = SPLIT_PANE_FOCUS_RIGHT;
          }
        })
        .zIndex(10)
        .animation({ duration: this.splitDragging ? 0 : 220, curve: Curve.EaseOut })
        .transition(TransitionEffect.move(TransitionEdge.END)
          .animation({ duration: 300, curve: Curve.EaseOut }))
      }

      // Option picker floats on top of everything.
      if (this.proxySettingsOpen) {
        ProxySettingsOverlay({
          initialType: normalizeProxyOption(appSettingsStore.getValue('proxy', 'System')),
          initialHost: appSettingsStore.getValue('proxy_host', ''),
          initialPort: appSettingsStore.getValue('proxy_port', ''),
          initialUsername: appSettingsStore.getValue('proxy_username', ''),
          initialPassword: appSettingsStore.getValue('proxy_password', ''),
          initialExclusions: appSettingsStore.getValue('proxy_exclusion_list', ''),
          initialSocksDns: appSettingsStore.getValue('proxy_socks_dns', 'Proxy'),
          socksSupported: socks5ProxySupported(),
          onCancel: () => {
            this.closeProxySettings();
          },
          onSave: (type: string, host: string, port: string, username: string, password: string,
            exclusions: string, socksDns: string) => {
            this.saveProxySettings(type, host, port, username, password, exclusions, socksDns);
          }
        })
          .width(this.settingsLayerWidth())
          .height('100%')
          .position({ x: this.settingsLayerTranslateX(), y: 0 })
          .zIndex(26)
          .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseInOut }))
      }

      if (this.optionPickerOpen) {
        SettingsOptionPanel({
          title: this.optionTitle,
          summary: this.optionSummary,
          value: this.optionValue,
          options: this.optionOptions,
          optionDescriptions: this.optionDescriptions,
          allowCustomInput: this.optionAllowCustomInput,
          notice: this.optionNotice,
          onBack: () => {
            this.closeOptionPicker();
          },
          onSelect: (value: string) => {
            this.selectOptionValue(value);
          }
        })
          .width(this.settingsLayerWidth())
          .height('100%')
          .position({ x: this.settingsLayerTranslateX(), y: 0 })
          .zIndex(25)
          .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseInOut }))
      }

      if (this.downloadMigrationDialogOpen) {
        DownloadMigrationConfirmOverlay({
          current: this.downloadMigrationCurrent,
          target: this.downloadMigrationTarget,
          onCancel: () => {
            this.closeDownloadMigrationDialog();
            this.statusText = 'Download location change cancelled';
          },
          onSwitchOnly: () => {
            this.chooseDownloadLocationMigration(false);
          },
          onMigrate: () => {
            this.chooseDownloadLocationMigration(true);
          }
        })
          .zIndex(SPLIT_PANE_MODAL_Z_INDEX)
          .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseOut }))
      }

      if (this.donateVisible) {
        DonateOverlay({
          onClose: () => {
            this.donateVisible = false;
          }
        })
          .width(this.settingsLayerWidth())
          .height('100%')
          .position({ x: this.settingsLayerTranslateX(), y: 0 })
          .zIndex(30)
      }

      if (this.resultVisible) {
        ResultOverlay({
          title: this.resultTitle,
          message: this.resultMessage,
          confirmLabel: this.resultConfirmLabel,
          altLabel: this.resultAltLabel,
          onConfirm: () => {
            const action = this.resultConfirmAction;
            this.resultVisible = false;
            this.resultAltLabel = '';
            this.resultConfirmLabel = 'OK';
            this.resultAltAction = () => {};
            this.resultConfirmAction = () => {};
            action();
          },
          onAlt: () => {
            const action = this.resultAltAction;
            this.resultVisible = false;
            this.resultAltLabel = '';
            this.resultConfirmLabel = 'OK';
            this.resultAltAction = () => {};
            action();
          }
        })
          .width(this.settingsLayerWidth())
          .height('100%')
          .position({ x: this.settingsLayerTranslateX(), y: 0 })
          .zIndex(29)
          .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseInOut }))
      }

      if (this.restoreConfirmationVisible) {
        ConfirmActionOverlay({
          title: 'Restore default settings',
          message: 'All options will be reset to factory defaults. Cookies, downloads and history are not affected.',
          confirmLabel: 'Restore',
          danger: true,
          onCancel: () => {
            this.restoreConfirmationVisible = false;
          },
          onConfirm: () => {
            this.performRestoreDefaults();
          }
        })
          .width(this.settingsLayerWidth())
          .height('100%')
          .position({ x: this.settingsLayerTranslateX(), y: 0 })
          .zIndex(28)
          .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseInOut }))
      }

      if (this.clearLogConfirmationVisible) {
        ConfirmActionOverlay({
          title: 'Clear saved log',
          message: 'Saved diagnostic logs will be deleted. This cannot be undone.',
          confirmLabel: 'Clear',
          danger: true,
          onCancel: () => {
            this.clearLogConfirmationVisible = false;
          },
          onConfirm: () => {
            this.clearAppLog();
          }
        })
          .width(this.settingsLayerWidth())
          .height('100%')
          .position({ x: this.settingsLayerTranslateX(), y: 0 })
          .zIndex(28)
          .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseInOut }))
      }

      if (this.signOutConfirmationVisible) {
        ConfirmActionOverlay({
          title: 'Sign out',
          message: 'The saved login session will be removed.',
          confirmLabel: 'Sign out',
          onCancel: () => {
            this.signOutConfirmationVisible = false;
          },
          onConfirm: () => {
            this.signOut();
          }
        })
          .width(this.settingsLayerWidth())
          .height('100%')
          .position({ x: this.settingsLayerTranslateX(), y: 0 })
          .zIndex(28)
          .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseInOut }))
      }

      if (this.zipDeleteAskVisible) {
        ConfirmActionOverlay({
          title: uiText('ZIP archives processed'),
          message: this.zipDeleteMessage,
          confirmLabel: uiText('Delete'),
          altLabel: uiText('Keep'),
          showCancel: false,
          danger: true,
          onAlt: () => {
            this.zipDeleteAskVisible = false;
          },
          onCancel: () => {
            this.zipDeleteAskVisible = false;
          },
          onConfirm: () => {
            const removed = ehDownloadFileStore.removeFiles(this.zipDeletePaths);
            this.zipDeleteAskVisible = false;
            this.showFloatingStatus('Deleted processed ZIP archives: ' + removed.toString());
          }
        })
          .width(this.settingsLayerWidth())
          .height('100%')
          .position({ x: this.settingsLayerTranslateX(), y: 0 })
          .zIndex(28)
          .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseInOut }))
      }

      if (this.dockEditorVisible) {
        DockLayoutEditor({
          onClose: () => {
            this.dockEditorVisible = false;
            this.settingsRenderRevision++;
          }
        })
          .zIndex(30)
          .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseInOut }))
      }

      if (this.updateDialogVisible && this.updateRelease !== null) {
        UpdatePromptOverlay({
          release: this.updateRelease,
          currentVersion: this.updateCurrentVersion,
          onCancel: () => {
            this.updateDialogVisible = false;
          },
          onUpdate: () => {
            this.updateDialogVisible = false;
            this.saveUpdatePackage();
          }
        })
          .zIndex(SPLIT_PANE_MODAL_Z_INDEX)
          .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseOut }))
      }

      if (this.blockingBusyVisible) {
        BlockingBusyOverlay({
          message: this.blockingBusyMessage,
          progressText: this.blockingBusyProgressText,
          progressCurrent: this.blockingBusyProgressCurrent,
          progressTotal: this.blockingBusyProgressTotal,
          isDone: this.blockingBusyIsDone,
          onDismiss: () => {
            this.dismissBlockingDone();
          },
          onScrimTap: () => {
            // F-120 红线：进行中点外部不动（防误触中断），完成态关闭。
            if (this.blockingBusyIsDone) {
              this.dismissBlockingDone();
            }
          }
          , showStop: true,
          onStop: () => {
            if (this.updateDownloadControl !== null) {
              this.updateDownloadControl.cancelled = true;
            }
          },
          showMinimize: true
})
          .width(this.settingsLayerWidth())
          .height('100%')
          .position({ x: this.settingsLayerTranslateX(), y: 0 })
          .zIndex(SPLIT_PANE_MODAL_Z_INDEX)
          .transition(TransitionEffect.OPACITY.animation({ duration: 140, curve: Curve.EaseOut }))
      }
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      this.updateSceneContentWidth(areaDimensionToVp(newArea.width, (value: number) => this.getUIContext().px2vp(value)));
    })
  }
}

export {
  SettingsHomePanel,
  SettingsAccountWebPanel,
  SettingsSubToolbar,
  SettingsHeaderRow,
  SettingsTextBlock,
  SettingsDetailPanel,
  SettingsOptionPanel,
  SettingsActionRow,
  SettingsStaticRow,
} from './SettingsPanels';

function basenameOf(path: string): string {
  if (path.length === 0) {
    return '';
  }
  const normalized = path.endsWith('/') ? path.substring(0, path.length - 1) : path;
  const slash = normalized.lastIndexOf('/');
  return slash >= 0 ? normalized.substring(slash + 1) : normalized;
}


// 导出下载列表时去掉只在本机有效的字段：archiveUri 是设备绝对路径，
// 换设备必然失效；导入端会按 gid/标题重新绑定目录。其余元数据与云端状态全部保留，
// 这样红云/蓝云/本地三态也能跟着迁移。
function exportableDownloadItems(): DownloadInfo[] {
  const items = ehDownloadStore.getItems();
  const exported: DownloadInfo[] = [];
  for (let i = 0; i < items.length; i++) {
    const source = items[i];
    const copy: DownloadInfo = {
      gid: source.gid,
      token: source.token,
      title: source.title,
      titleJpn: source.titleJpn,
      thumb: source.thumb,
      category: source.category,
      posted: source.posted,
      uploader: source.uploader,
      rating: source.rating,
      rated: source.rated,
      simpleLanguage: source.simpleLanguage,
      simpleTags: source.simpleTags,
      pages: source.pages,
      thumbWidth: source.thumbWidth,
      thumbHeight: source.thumbHeight,
      favoriteSlot: source.favoriteSlot,
      favoriteName: source.favoriteName,
      tagList: source.tagList,
      detailTags: source.detailTags,
      detailLanguage: source.detailLanguage,
      state: source.state,
      cloudState: source.cloudState,
      legacy: source.legacy,
      time: source.time,
      label: source.label,
      archiveUri: '',
      speed: 0,
      remaining: 0,
      finished: source.finished,
      downloaded: source.downloaded,
      total: source.total,
      fileSize: source.fileSize
    };
    exported.push(copy);
  }
  return exported;
}

