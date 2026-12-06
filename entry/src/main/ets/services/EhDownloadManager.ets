import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import {
  IMAGE_DOWNLOAD_PRIORITY_DOWNLOAD,
  ImageDownloadProgress,
  readerImageCache
} from './ReaderImageCache';
import { ehDownloadFileStore } from './EhDownloadFileStore';
import { DownloadInfo, DownloadState, ehDownloadStore } from './EhDownloadStore';
import { EhHttpClient } from './EhHttpClient';
import { galleryPageCache } from './GalleryPageCache';
import { readerPageSourceGuard } from './ReaderPageSourceGuard';
import { GalleryDetail, GalleryPage, GallerySite } from '../model/GalleryModels';
import {
  cloneGalleryDetail,
  currentGallerySite,
  downloadSizeText,
  downloadImageUrlForPage,
  downloadPageIndexes,
  downloadThreadLimit,
  readerPageImageCacheKey,
  readerPageLegacyCacheKeys,
  readerPageReferer,
  invalidateLocalPresence,
  getAbilityContext
} from '../shared/AppRuntime';
import { EhUrl } from './EhUrl';
import { mergeGalleryPreviewSets } from './GalleryPreviewLoader';
import { appLog } from './AppLogService';
import { downloadPacingGuard } from './DownloadPacingGuard';
import { hathQualityStore } from './HathQualityStore';
import {
  DownloadNotificationText,
  downloadNotificationText,
  ensureDownloadNotificationEnabled,
  publishDownloadResultNotification
} from './DownloadNotificationSupport';
import { DOWNLOAD_PAGE_PROGRESS_SCALE } from '../shared/DownloadLimits';

const DOWNLOAD_PAGE_RETRY_LIMIT: number = 3;
const DOWNLOAD_IMAGE_RETRY_LIMIT: number = 1;
const DOWNLOAD_SLOW_HATH_SKIP_LIMIT: number = 2;
const DOWNLOAD_NOTIFICATION_ID: number = 8001;
const DOWNLOAD_RESULT_NOTIFICATION_ID: number = 8002;
const DOWNLOAD_NOTIFICATION_TEMPLATE: string = 'downloadTemplate';
const DOWNLOAD_NOTIFICATION_RETRY_DELAY_MS: number = 10000;
const DOWNLOAD_WORKER_START_STAGGER_MS: number = 120;
const DOWNLOAD_IMAGE_LIMIT_COOLDOWN_MS: number = 15 * 60 * 1000;
// 页级重试全失败（速度为 0、节点全超时）时不直接收尾成「完成」：
// 回到等待队列，按下面的间隔再来几轮，避免用户看到「没速度就自己关了」。
const DOWNLOAD_MISSING_RETRY_ROUNDS: number = 3;
const DOWNLOAD_MISSING_RETRY_DELAYS_MS: number[] = [15000, 30000, 60000];

interface DownloadWorkerState {
  cursor: number;
  finished: number;
  fileSize: number;
  lastBytes: number;
  lastTime: number;
  speedWindowBytes: number;
  speedWindowStartedAt: number;
  currentSpeed: number;
  averagePageBytes: number;
  speedTimer: number;
  failedMessage: string;
  // 单页失败计数：失败一页不拖垮整个任务，安卓版就是跳过继续下。
  failedPageCount: number;
}

interface DownloadedPageResult {
  page: GalleryPage;
  cachedPath: string;
}

interface DownloadProgressSnapshot {
  item: DownloadInfo;
  finished: number;
  total: number;
  speed: number;
}

interface DownloadPagePermitWaiter {
  gid: number;
  resolve: (acquired: boolean) => void;
}

type DownloadStatusListener = (status: string) => void;

class DownloadImageError extends Error {
  readonly page: GalleryPage;

  constructor(message: string, page: GalleryPage) {
    super(message);
    this.page = page;
  }
}

function wait(ms: number): Promise<void> {
  return new Promise((resolve: () => void) => {
    setTimeout(resolve, ms);
  });
}

function imageHostForLog(url: string): string {
  const match = /^https?:\/\/([^\/?#]+)/i.exec(url);
  if (match === null) {
    return '';
  }
  return match[1];
}

function isImageLimitError(message: string): boolean {
  const lower = message.toLowerCase();
  return lower.indexOf('image limit') >= 0 || lower.indexOf('509') >= 0 ||
    lower.indexOf('bandwidth limit') >= 0;
}

function mergeDownloadDetailTitles(detail: GalleryDetail, item: DownloadInfo): GalleryDetail {
  const next = cloneGalleryDetail(detail);
  if (next.title.length === 0 && item.title.length > 0) {
    next.title = item.title;
  }
  if ((next.titleJpn === undefined || next.titleJpn.length === 0) && item.titleJpn !== undefined &&
    item.titleJpn.length > 0) {
    next.titleJpn = item.titleJpn;
  }
  return next;
}

export class EhDownloadManager {
  private client: EhHttpClient = new EhHttpClient();
  private isProcessing: boolean = false;
  private shouldStop: boolean = false;
  private stoppedGids: number[] = [];
  private activeGalleryGids: number[] = [];
  // 导入后补下载：true 时队列严格串行（同一时刻只下一个图册）。
  private serialResume: boolean = false;
  private preparingGalleryGid: number = -1;
  private pageWorkerLimit: number = 1;
  private activePageWorkers: number = 0;
  private pagePermitWaiters: DownloadPagePermitWaiter[] = [];
  private queueCompletionResolve: (() => void) | null = null;
  private listeners: DownloadStatusListener[] = [];
  private backgroundRunning: boolean = false;
  private backgroundSuspended: boolean = false;
  private appInBackground: boolean = false;
  // 启动/回前台补踢队列的一次性定时器：库状态是异步加载的，回调那一刻 items 可能还是空的。
  private startupResumeTimer: number = -1;
  private notificationId: number = DOWNLOAD_NOTIFICATION_ID;
  private continuousTaskId: number = -1;
  private observerContext: common.UIAbilityContext | undefined = undefined;
  private cancelObserverRegistered: boolean = false;
  private suspendObserverRegistered: boolean = false;
  private activeObserverRegistered: boolean = false;
  private backgroundRecoveryPromise: Promise<void> | null = null;
  private notificationPublishPending: boolean = false;
  private pendingNotification: DownloadProgressSnapshot | null = null;
  private notificationRetryAfter: number = 0;
  private quotaCooldownUntil: number = 0;
  private quotaResumeTimer: number = -1;
  // 缺页自动重试：已重试轮数 / 最早可重试时间 / 排定的重试定时器。
  private missingRetryRounds: Map<number, number> = new Map<number, number>();
  private retryNotBefore: Map<number, number> = new Map<number, number>();
  private retryResumeTimer: number = -1;

  private continuousTaskCancelCallback:
    (info: backgroundTaskManager.ContinuousTaskCancelInfo) => void =
    (info: backgroundTaskManager.ContinuousTaskCancelInfo): void => {
      if (this.continuousTaskId >= 0 && info.id !== this.continuousTaskId) {
        return;
      }
      this.backgroundRunning = false;
      this.backgroundSuspended = false;
      this.continuousTaskId = -1;
      this.logContinuousTask('warn', 'Continuous task cancelled, reason=' + info.reason.toString());
    };

  private continuousTaskSuspendCallback:
    (info: backgroundTaskManager.ContinuousTaskSuspendInfo) => void =
    (info: backgroundTaskManager.ContinuousTaskSuspendInfo): void => {
      if (this.continuousTaskId >= 0 && info.continuousTaskId !== this.continuousTaskId) {
        return;
      }
      this.backgroundSuspended = info.suspendState;
      this.logContinuousTask('warn', 'Continuous task suspended, reason=' + info.suspendReason.toString());
    };

  private continuousTaskActiveCallback:
    (info: backgroundTaskManager.ContinuousTaskActiveInfo) => void =
    (info: backgroundTaskManager.ContinuousTaskActiveInfo): void => {
      if (this.continuousTaskId >= 0 && info.id !== this.continuousTaskId) {
        return;
      }
      this.backgroundSuspended = false;
      this.logContinuousTask('info', 'Continuous task resumed');
    };

  subscribe(listener: DownloadStatusListener): () => void {
    this.listeners.push(listener);
    return () => {
      const next: DownloadStatusListener[] = [];
      for (let i = 0; i < this.listeners.length; i++) {
        if (this.listeners[i] !== listener) {
          next.push(this.listeners[i]);
        }
      }
      this.listeners = next;
    };
  }

  startQueue(context: common.UIAbilityContext): void {
    this.shouldStop = false;
    this.observerContext = context;
    this.registerContinuousTaskObservers(context);
    this.runDownloadQueue(context);
  }

  onAppForeground(context: common.UIAbilityContext): void {
    this.appInBackground = false;
    this.observerContext = context;
    this.registerContinuousTaskObservers(context);
    if (!this.isProcessing) {
      // 进程重启（装包、系统回收）后队列只停在库里，没有任何人踢它：
      // 实测装包后 5 条 Wait 一条都不动，要等用户手动切到下载页才启动。
      // 用户主动停止的任务在 stopAll 里已改成 None，不会被这里拉起来。
      // 库状态是异步加载的（回调这刻 items 可能还是空的），所以延迟 2.5 秒再判断一次。
      if (!this.shouldStop && this.startupResumeTimer < 0) {
        this.startupResumeTimer = setTimeout(() => {
          this.startupResumeTimer = -1;
          if (this.isProcessing || this.shouldStop || !this.hasWaitingDownloads()) {
            return;
          }
          appLog.info(context, 'DownloadManager', 'Resume waiting queue on foreground');
          this.runDownloadQueue(context);
        }, 2500) as number;
      }
      return;
    }
    const recovery = this.reconcileBackgroundTask(context).catch((error: Error) => {
      appLog.warn(context, 'DownloadManager', 'Continuous task recovery failed: ' + error.message);
    });
    this.backgroundRecoveryPromise = recovery;
    recovery.finally(() => {
      if (this.backgroundRecoveryPromise === recovery) {
        this.backgroundRecoveryPromise = null;
      }
    });
  }

  onAppBackground(context: common.UIAbilityContext): void {
    this.appInBackground = true;
    this.observerContext = context;
  }

  // 备份/DB 导入后调用：把「本机没有文件」的记录排进队列，串行补下载。
  // 返回排入队列的条数；已经有活跃任务时只排队，不打断当前下载。
  startSerialResume(context: common.UIAbilityContext, gids: number[]): number {
    let queued = 0;
    for (let i = 0; i < gids.length; i++) {
      const index = gids[i];
      if (ehDownloadStore.getItems().findIndex((item: DownloadInfo) => item.gid === index) < 0) {
        continue;
      }
      ehDownloadStore.startGallery(index);
      queued++;
    }
    if (queued === 0) {
      return 0;
    }
    this.serialResume = true;
    this.shouldStop = false;
    if (!this.isProcessing) {
      this.runDownloadQueue(context);
    } else {
      this.startNextQueuedGallery(context);
    }
    return queued;
  }

  stopAll(): void {
    this.shouldStop = true;
    this.stoppedGids = [];
    this.cancelPageWorkerWaiters();
    // 用户明确停止后不允许缺页重试再把它踢起来。
    this.missingRetryRounds.clear();
    this.retryNotBefore.clear();
    if (this.retryResumeTimer >= 0) {
      clearTimeout(this.retryResumeTimer);
      this.retryResumeTimer = -1;
    }
    ehDownloadStore.stopAll();
    this.publishStatus('Stopped waiting downloads');
    // 停止必须落盘：ehDownloadStore.stopAll 只改内存状态，不写库。
    // 不落盘的话进程一被杀，库里还是 Wait，启动续传会把它当成没跑完的任务重新拉起来。
    this.persistStoppedState();
  }

  stopGallery(gid: number): void {
    this.addStoppedGid(gid);
    this.cancelPageWorkerWaiters(gid);
    this.clearMissingRetry(gid);
    ehDownloadStore.stopGallery(gid);
    this.persistStoppedState();
  }

  private persistStoppedState(): void {
    const context = this.observerContext !== undefined ? this.observerContext : getAbilityContext();
    if (context !== undefined) {
      this.saveDownloads(context);
    }
  }

  resumeGallery(gid: number): void {
    this.shouldStop = false;
    this.removeStoppedGid(gid);
    ehDownloadStore.startGallery(gid);
    // 恢复任务后必须自己把队列踢起来：原来只改状态不调度，调用方（详情页）如果拿不到
    // context 或者 startQueue 被跳过，任务就永远停在「等待中」不动。
    // observerContext 只有 startQueue 之后才有值；应用重启后点「恢复」时它还是空的，
    // 任务就永远停在「等待中」不动。这里用 AppStorage 里的全局 context 兜底。
    const context = this.observerContext !== undefined ? this.observerContext : getAbilityContext();
    if (context !== undefined) {
      this.observerContext = context;
      this.runDownloadQueue(context);
    }
  }

  private isQuotaPaused(): boolean {
    return Date.now() < this.quotaCooldownUntil;
  }

  private enterQuotaCooldown(context: common.UIAbilityContext): void {
    this.quotaCooldownUntil = Date.now() + DOWNLOAD_IMAGE_LIMIT_COOLDOWN_MS;
    if (this.quotaResumeTimer >= 0) {
      clearTimeout(this.quotaResumeTimer);
      this.quotaResumeTimer = -1;
    }
    const minutes = Math.round(DOWNLOAD_IMAGE_LIMIT_COOLDOWN_MS / 60000);
    this.publishStatus('Image limit reached: paused ' + minutes.toString() + ' min, then auto-resume');
    this.quotaResumeTimer = setTimeout(() => {
      this.quotaResumeTimer = -1;
      this.quotaCooldownUntil = 0;
      this.publishStatus('Image limit cooldown finished, resuming downloads');
      if (this.hasWaitingDownloads() && !this.shouldStop) {
        this.startNextQueuedGallery(context);
      }
    }, DOWNLOAD_IMAGE_LIMIT_COOLDOWN_MS);
  }

  hasWaitingDownloads(): boolean {
    const items = ehDownloadStore.getItems();
    for (let i = 0; i < items.length; i++) {
      if (items[i].state === DownloadState.Wait) {
        return true;
      }
    }
    return false;
  }

  isQueueProcessing(): boolean {
    return this.isProcessing;
  }

  private async runDownloadQueue(context: common.UIAbilityContext): Promise<void> {
    if (this.isProcessing) {
      if (this.activeGalleryGids.length === 0) {
        this.startNextQueuedGallery(context);
      }
      return;
    }

    this.isProcessing = true;
    await this.startBackgroundTask(context);
    try {
      this.pageWorkerLimit = downloadThreadLimitSafe();
      this.publishStatus('Global download workers: ' + this.pageWorkerLimit.toString());
      await new Promise<void>((resolve: () => void) => {
        this.queueCompletionResolve = resolve;
        if (!this.startNextQueuedGallery(context)) {
          this.finishQueueIfIdle(context);
        }
      });
    } finally {
      this.queueCompletionResolve = null;
      this.cancelPageWorkerWaiters();
      this.isProcessing = false;
      if (!this.hasWaitingDownloads()) {
        await this.stopBackgroundTask(context);
      }
      this.saveDownloads(context);
    }
  }

  // 队列里还有别的图册在等时，本任务少占一个槽位，把最后一个留给它们。
  // 一条 1994 页的大档会把 10 个槽位全吃满（每页 4 次重试 + 30 秒超时），
  // 缺 1~2 页的任务只能干等到它整轮跑完——实测超过 1 小时，界面全程「等待中 0 B/s」。
  private workerCountFor(gid: number): number {
    if (this.pageWorkerLimit <= 1) {
      return this.pageWorkerLimit;
    }
    const items = ehDownloadStore.getItems();
    for (let i = 0; i < items.length; i++) {
      const other = items[i];
      if (other.gid === gid || other.state !== DownloadState.Wait) {
        continue;
      }
      if (this.activeGalleryGids.indexOf(other.gid) >= 0) {
        continue;
      }
      return this.pageWorkerLimit - 1;
    }
    return this.pageWorkerLimit;
  }

  private startNextQueuedGallery(context: common.UIAbilityContext): boolean {
    if (this.shouldStop || this.preparingGalleryGid >= 0 || this.isQuotaPaused()) {
      return false;
    }
    // 备份迁移补下载模式：一个一个来，避免同时开十几个图册瞬间吃掉配额。
    if (this.serialResume && this.activeGalleryGids.length > 0) {
      return false;
    }
    if (this.activeGalleryGids.length > 0 &&
      this.activePageWorkers + this.pagePermitWaiters.length >= this.pageWorkerLimit) {
      return false;
    }
    const queue = ehDownloadStore.getItems();
    let nextItem: DownloadInfo | null = null;
    const now = Date.now();
    // 第一遍：补页任务优先，且缺口小的先跑。
    // 一次「补下缺页」经常同时排进缺 1 页的新书和缺上百页的历史大档；按库内顺序取，
    // 大档会独占唯一的工作槽一小时以上，小缺口任务全程停在「等待中 0 B/s」。
    let bestMissing = -1;
    for (let i = 0; i < queue.length; i++) {
      const candidate = queue[i];
      if (candidate.state !== DownloadState.Wait || this.activeGalleryGids.indexOf(candidate.gid) >= 0) {
        continue;
      }
      const notBefore = this.retryNotBefore.get(candidate.gid) ?? 0;
      if (now < notBefore) {
        continue;
      }
      if (candidate.finished <= 0) {
        continue;
      }
      const candidateTotal = candidate.total > 0 ? candidate.total : candidate.pages;
      if (candidateTotal <= 0) {
        continue;
      }
      const candidateMissing = Math.max(0, candidateTotal - candidate.finished);
      if (bestMissing < 0 || candidateMissing < bestMissing) {
        bestMissing = candidateMissing;
        nextItem = candidate;
      }
    }
    // 第二遍：队列里没有补页任务时按库内顺序取，保持用户连点多本时的先后。
    if (nextItem === null) {
      for (let i = 0; i < queue.length; i++) {
        if (queue[i].state !== DownloadState.Wait || this.activeGalleryGids.indexOf(queue[i].gid) >= 0) {
          continue;
        }
        // 缺页自动重试的退避门：没到时间的不许立刻重跑，否则会变成死循环狂刷同一批失败页。
        const notBefore = this.retryNotBefore.get(queue[i].gid) ?? 0;
        if (now < notBefore) {
          continue;
        }
        nextItem = queue[i];
        break;
      }
    }
    if (nextItem === null) {
      return false;
    }
    this.retryNotBefore.delete(nextItem.gid);

    const nextGid = nextItem.gid;
    this.activeGalleryGids.push(nextGid);
    this.preparingGalleryGid = nextGid;
    appLog.info(context, 'DownloadManager', 'Start queued gallery gid=' + nextGid.toString() +
      ', activeGalleries=' + this.activeGalleryGids.length.toString() +
      ', activePageWorkers=' + this.activePageWorkers.toString() +
      ', waitingPageWorkers=' + this.pagePermitWaiters.length.toString() +
      ', globalWorkerLimit=' + this.pageWorkerLimit.toString());
    this.downloadOne(context, nextItem).then(() => {
      this.onGalleryDownloadSettled(context, nextGid);
    }, () => {
      this.onGalleryDownloadSettled(context, nextGid);
    });
    return true;
  }

  private markGalleryPrepared(gid: number): void {
    if (this.preparingGalleryGid === gid) {
      this.preparingGalleryGid = -1;
    }
  }

  private onGalleryDownloadSettled(context: common.UIAbilityContext, gid: number): void {
    if (this.preparingGalleryGid === gid) {
      this.preparingGalleryGid = -1;
    }
    const nextActive: number[] = [];
    for (let i = 0; i < this.activeGalleryGids.length; i++) {
      if (this.activeGalleryGids[i] !== gid) {
        nextActive.push(this.activeGalleryGids[i]);
      }
    }
    this.activeGalleryGids = nextActive;
    if (!this.shouldStop) {
      this.startNextQueuedGallery(context);
    }
    this.finishQueueIfIdle(context);
  }

  private finishQueueIfIdle(context: common.UIAbilityContext): void {
    if (this.activeGalleryGids.length > 0) {
      return;
    }
    if (!this.shouldStop && this.hasWaitingDownloads() && this.startNextQueuedGallery(context)) {
      return;
    }
    // 还有任务在退避等待（缺页自动重试）时队列不算跑空：等定时器到点再踢一次。
    if (!this.shouldStop && this.armMissingRetry(context)) {
      return;
    }
    // 队列跑空：串行补下载模式到此结束，恢复用户平时的并发策略。
    this.serialResume = false;
    if (this.queueCompletionResolve !== null) {
      const resolve = this.queueCompletionResolve;
      this.queueCompletionResolve = null;
      resolve();
    }
  }

  // 排一轮缺页重试的定时器；没有待重试的任务则返回 false（队列可以正常收尾）。
  private armMissingRetry(context: common.UIAbilityContext): boolean {
    const now = Date.now();
    let earliest = 0;
    this.retryNotBefore.forEach((ts: number, _gid: number) => {
      if (ts > now && (earliest === 0 || ts < earliest)) {
        earliest = ts;
      }
    });
    if (earliest === 0) {
      return false;
    }
    if (this.retryResumeTimer >= 0) {
      return true;
    }
    this.retryResumeTimer = setTimeout(() => {
      this.retryResumeTimer = -1;
      if (this.shouldStop) {
        return;
      }
      if (!this.startNextQueuedGallery(context)) {
        this.finishQueueIfIdle(context);
      }
    }, Math.max(0, earliest - now)) as number;
    return true;
  }

  private clearMissingRetry(gid: number): void {
    this.missingRetryRounds.delete(gid);
    this.retryNotBefore.delete(gid);
  }

  private async downloadOne(context: common.UIAbilityContext, item: DownloadInfo): Promise<void> {
    ehDownloadStore.setState(item.gid, DownloadState.Downloading);
    ehDownloadStore.setTransfer(item.gid, 0, 0);
    this.publishStatus('Downloading: ' + item.title);
    this.saveDownloads(context);

    try {
      const detailResult = await this.client.loadGalleryDetail(item.gid, item.token, 0, currentGallerySite(),
        EhUrl.getReferer(currentGallerySite()));
      if (!detailResult.ok || detailResult.detail === null) {
        throw new Error(detailResult.message);
      }

      const detail = mergeDownloadDetailTitles(await this.loadCompleteDownloadDetail(detailResult.detail,
        detailResult.url), item);
      const existingDownloadDirectory = ehDownloadFileStore.findExistingGalleryDirectory(context, item);
      ehDownloadStore.updateGallery(detail);
      const total = Math.max(detail.pages, detail.previewSet.length);
      // 取证：详情声称的总页数、实际拿到的预览条数、预览分页数三者可能不一致。
      // 若 previews < pages，末尾页拿不到 pageUrl 就永远下不了（下载索引区间按预览长度生成）。
      appLog.info(context, 'DownloadManager', 'PageCount gid=' + item.gid.toString() +
        ' pages=' + detail.pages.toString() + ' previews=' + detail.previewSet.length.toString() +
        ' previewPages=' + detail.previewPages.toString() + ' total=' + total.toString());
      const downloadDirectory = ehDownloadFileStore.prepareGallery(context, detail, existingDownloadDirectory);
      ehDownloadStore.setStorage(item.gid, downloadDirectory, 0);
      // F-264：目录刚建出来，presence 缓存里的「无本地目录」结论立即过期，
      // 否则下完切回列表仍按旧缓存判成文件缺失。
      invalidateLocalPresence(item.gid);

      let finished = 0;
      let fileSize = ehDownloadFileStore.directorySizeByPath(downloadDirectory);
      // 统计上限必须是 total，不是 previewSet.length：多页画廊只返回前若干张预览，
      // 用预览长度会让末尾的页永远不参与计数（实测 87 页图册：目录 86 张，只报 85）。
      for (let i = 0; i < total; i++) {
        const path = ehDownloadFileStore.findPageImage(context, detail, i, downloadDirectory);
        if (path.length > 0 && !await readerPageSourceGuard.isPreview(context, path, detail.previewSet[i],
          detail.previewSet, detailResult.url)) {
          finished++;
        } else if (path.length > 0) {
          fileSize -= ehDownloadFileStore.statFileSize(path);
        }
      }
      // 先把扫描结果写回，再决定是否继续：不再一开始就把进度清零，
      // 否则已下完的项在列表上会瞬间显示 0/total，看起来像重新开始下载。
      ehDownloadStore.setProgress(item.gid, finished, total, finished * DOWNLOAD_PAGE_PROGRESS_SCALE);
      ehDownloadStore.setStorage(item.gid, downloadDirectory, fileSize);
      await this.publishProgress(item, finished, total);
      if (total > 0 && finished >= total) {
        ehDownloadStore.setState(item.gid, DownloadState.Finish);
        ehDownloadStore.setMissingPages(item.gid, 0);
        ehDownloadStore.setTransfer(item.gid, 0, 0);
        this.clearMissingRetry(item.gid);
        this.publishStatus('Download finished: ' + item.title);
        this.saveDownloads(context);
        return;
      }
      if (finished > 0) {
        this.publishStatus('Resumed ' + finished.toString() + '/' + total.toString() + ': ' + item.title);
        this.saveDownloads(context);
      }

      // 下载区间上限取「总页数」与「实际预览条数」的较小值：
      // 正常情况下 loadCompleteDownloadDetail 会把所有预览分页拉全（实测 87/87、1278/1278），
      // 两者相等；万一预览短了，提前收窄总比让 worker 取到 undefined 崩掉好，并留一条痕迹。
      const schedulablePages = Math.min(total, detail.previewSet.length);
      if (schedulablePages < total) {
        appLog.warn(context, 'DownloadManager', 'Preview shortfall gid=' + item.gid.toString() +
          ' previews=' + detail.previewSet.length.toString() + ' < pages=' + total.toString() +
          ', tail pages cannot be scheduled');
      }
      const pageIndexes = downloadPageIndexes(schedulablePages);
      const workerState: DownloadWorkerState = {
        cursor: 0,
        finished: finished,
        fileSize: fileSize,
        lastBytes: fileSize,
        lastTime: Date.now(),
        speedWindowBytes: 0,
        speedWindowStartedAt: Date.now(),
        currentSpeed: 0,
        averagePageBytes: finished > 0 ? Math.max(1, Math.round(fileSize / finished)) : 0,
        speedTimer: -1,
        failedMessage: '',
        failedPageCount: 0
      };
      const workerCount = this.workerCountFor(item.gid);
      const tasks: Promise<void>[] = [];
      workerState.speedTimer = setInterval(() => {
        // 原来每秒无条件 force 刷新一次，窗口早被上一次清零，算出来必然是 0，
        // 把刚显示出来的速度又覆盖回去 —— 这就是界面上永远看不到速率的原因。
        // 本窗口没收到字节就保留上一次的速度，不归零。
        if (workerState.speedWindowBytes > 0) {
          this.recordDownloadSpeed(item, workerState, total, 0, true);
        }
      }, 1000);
      appLog.info(context, 'DownloadManager', 'Start gallery download gid=' + item.gid.toString() +
        ', pages=' + total.toString() + ', galleryWorkers=' + workerCount.toString() +
        ', globalWorkerLimit=' + this.pageWorkerLimit.toString());
      this.markGalleryPrepared(item.gid);
      for (let i = 0; i < workerCount; i++) {
        tasks.push(this.downloadPageWorker(context, item, detail, detailResult.url, pageIndexes, total,
          downloadDirectory, workerState));
      }
      try {
        await Promise.all(tasks);
      } finally {
        if (workerState.speedTimer >= 0) {
          clearInterval(workerState.speedTimer);
          workerState.speedTimer = -1;
        }
      }

      if (this.shouldStop || this.isStopped(item.gid)) {
        ehDownloadStore.setState(item.gid, DownloadState.None);
        ehDownloadStore.setTransfer(item.gid, 0, 0);
        this.publishStatus('Stopped: ' + item.title);
        return;
      }

      // 所有页已下完（finished 到 total）时，即使中途有 worker 因配额（509）报错，
      // 文件已完整，仍视为下载完成，避免误标成 failed/wait。
      // 只要下到了图就保留成果：安卓版遇到个别页失败会跳过继续，最后按「部分完成」处理。
      // 这里只在完全一张都没拿到时才判定整个任务失败。
      if (workerState.finished <= 0 && workerState.failedMessage.length > 0) {
        throw new Error(workerState.failedMessage);
      }

      // 修复：以前无论缺多少页，这里都无条件 setState(Finish) 并把进度写成 total/total，
      // 页级失败（4 次重试全挂）被彻底掩盖——界面显示 139/139，实际只有 129 张。
      // 现在按真实成功页数写进度，并记录缺页数，由下载页提示「缺 N 页」。
      const missingPages = Math.max(0, total - workerState.finished);
      const retryRound = this.missingRetryRounds.get(item.gid) ?? 0;
      // 缺页且还有重试机会：不要立刻收尾成 Finish。原来这里无条件 Finish，
      // 状态行随之整段消失——速度 0 的任务看起来就是「没速度就自己关了」。
      // 现在回到等待队列，退避后再跑一轮（downloadOne 会跳过已有页，只补缺的）。
      if (missingPages > 0 && retryRound < DOWNLOAD_MISSING_RETRY_ROUNDS &&
        !this.shouldStop && !this.isStopped(item.gid)) {
        const delayMs = DOWNLOAD_MISSING_RETRY_DELAYS_MS[
          Math.min(retryRound, DOWNLOAD_MISSING_RETRY_DELAYS_MS.length - 1)];
        this.missingRetryRounds.set(item.gid, retryRound + 1);
        this.retryNotBefore.set(item.gid, Date.now() + delayMs);
        ehDownloadStore.setProgress(item.gid, workerState.finished, total,
          workerState.finished * DOWNLOAD_PAGE_PROGRESS_SCALE);
        ehDownloadStore.setMissingPages(item.gid, missingPages);
        ehDownloadStore.setStorage(item.gid, downloadDirectory, workerState.fileSize);
        ehDownloadStore.setTransfer(item.gid, 0, 0);
        ehDownloadStore.setState(item.gid, DownloadState.Wait);
        const retryNote = 'Download stalled: ' + missingPages.toString() + '/' + total.toString() +
          ' missing, retry ' + (retryRound + 1).toString() + '/' +
          DOWNLOAD_MISSING_RETRY_ROUNDS.toString() + ' in ' +
          Math.round(delayMs / 1000).toString() + 's, gid=' + item.gid.toString() +
          ', failedPageCount=' + workerState.failedPageCount.toString();
        this.publishStatus(retryNote);
        appLog.warn(context, 'DownloadManager', retryNote);
        this.saveDownloads(context);
        return;
      }
      if (missingPages === 0) {
        this.clearMissingRetry(item.gid);
      }
      ehDownloadStore.setState(item.gid, DownloadState.Finish);
      ehDownloadStore.setProgress(item.gid, workerState.finished, total,
        workerState.finished * DOWNLOAD_PAGE_PROGRESS_SCALE);
      ehDownloadStore.setMissingPages(item.gid, missingPages);
      ehDownloadStore.setStorage(item.gid, downloadDirectory, workerState.fileSize);
      ehDownloadStore.setTransfer(item.gid, 0, 0);
      if (missingPages > 0) {
        const note = 'Download incomplete: ' + missingPages.toString() + ' of ' + total.toString() +
          ' pages missing after ' + retryRound.toString() + ' retries, gid=' + item.gid.toString() +
          ', failedPageCount=' + workerState.failedPageCount.toString();
        this.publishStatus(note);
        appLog.warn(context, 'DownloadManager', note);
      } else {
        this.publishStatus('Download finished: ' + item.title);
      }
      if (this.activeGalleryGids.length <= 1) {
        await this.finishProgressNotificationUpdates();
      }
      await publishDownloadResultNotification(context, DOWNLOAD_RESULT_NOTIFICATION_ID, item.title,
        missingPages > 0 ? 'Download incomplete: ' + missingPages.toString() + ' pages missing' :
          'Download completed');
      this.saveDownloads(context);
    } catch (error) {
      const message = String(error);
      if (isImageLimitError(message)) {
        ehDownloadStore.setState(item.gid, DownloadState.Wait);
        ehDownloadStore.setTransfer(item.gid, 0, 0);
        this.publishStatus('Image limit reached, requeued: ' + item.title);
        appLog.warn(context, 'DownloadManager', 'Image limit reached, requeue gid=' + item.gid.toString());
        this.enterQuotaCooldown(context);
      } else {
        ehDownloadStore.setState(item.gid, DownloadState.Failed);
        ehDownloadStore.setTransfer(item.gid, 0, 0);
        this.publishStatus('Download failed: ' + message);
        appLog.error(context, 'DownloadManager', 'Download failed: ' + message);
      }
      if (this.activeGalleryGids.length <= 1) {
        await this.finishProgressNotificationUpdates();
      }
      if (!isImageLimitError(message)) {
        await publishDownloadResultNotification(context, DOWNLOAD_RESULT_NOTIFICATION_ID, item.title,
          'Download failed');
      }
      this.saveDownloads(context);
    }
  }

  private async downloadPageWorker(context: common.UIAbilityContext, item: DownloadInfo, detail: GalleryDetail,
    detailUrl: string, pageIndexes: number[], total: number, downloadDirectory: string,
    state: DownloadWorkerState): Promise<void> {
    while (!this.shouldStop && !this.isStopped(item.gid)) {
      const orderIndex = state.cursor;
      state.cursor++;
      if (orderIndex >= pageIndexes.length) {
        this.startNextQueuedGallery(context);
        return;
      }
      if (orderIndex > 0 && orderIndex < 4) {
        await wait(orderIndex * DOWNLOAD_WORKER_START_STAGGER_MS);
      }

      const pageIndex = pageIndexes[orderIndex];
      const preview = detail.previewSet[pageIndex];
      const existingPath = ehDownloadFileStore.findPageImage(context, detail, pageIndex, downloadDirectory);
      if (preview.pageUrl.length === 0 || (existingPath.length > 0 &&
        !await readerPageSourceGuard.isPreview(context, existingPath, preview, detail.previewSet, detailUrl))) {
        continue;
      }

      const acquired = await this.acquirePageWorker(item.gid);
      if (!acquired) {
        return;
      }
      try {
        if (this.shouldStop || this.isStopped(item.gid)) {
          return;
        }
        // F-178：全局节流 + 封禁暂停。所有页面请求在这里排队，避免把 IP 打到限速阈值。
        await downloadPacingGuard.waitTurn();
        const downloaded = await this.downloadPageWithRetry(context, item, detail, detailUrl, pageIndex, total, state);
        downloadPacingGuard.noteSuccess();
        const savedPath = existingPath.length > 0 ?
          await readerPageSourceGuard.repairDownload(existingPath, downloaded.cachedPath) :
          ehDownloadFileStore.savePageImage(context, detail, downloaded.page, pageIndex,
            downloaded.cachedPath, downloadDirectory);
        if (existingPath.length > 0 && savedPath === downloaded.cachedPath) {
          throw new Error('Unable to repair downloaded page; original retained');
        }
        state.fileSize += ehDownloadFileStore.statFileSize(savedPath);
        state.finished++;
        state.averagePageBytes = state.finished > 0 ? Math.max(1, Math.round(state.fileSize / state.finished)) :
          state.averagePageBytes;

        const remaining = state.currentSpeed > 0 ?
          Math.round(Math.max(0, total - state.finished) * state.averagePageBytes / state.currentSpeed) : 0;

        ehDownloadStore.setProgress(item.gid, state.finished, total, state.finished * DOWNLOAD_PAGE_PROGRESS_SCALE);
        ehDownloadStore.setStorage(item.gid, downloadDirectory, state.fileSize);
        ehDownloadStore.setTransfer(item.gid, state.currentSpeed, remaining);
        this.publishStatus('Downloaded ' + state.finished.toString() + '/' + total.toString() + ': ' + item.title);
        await this.publishProgress(item, state.finished, total);
        this.saveDownloads(context);
      } catch (error) {
        // 原来这里写 failedMessage 会让所有 worker 集体停摆，一页挂掉整任务就失败。
        // 改成计数后继续，剩余页面照常下载。
        state.failedPageCount++;
        state.failedMessage = String(error);
        appLog.error(context, 'DownloadManager', 'Page worker failed gid=' + item.gid.toString() +
          ', page=' + (pageIndex + 1).toString() + '/' + total.toString() + ': ' + state.failedMessage);
      } finally {
        this.releasePageWorker();
      }
    }
  }

  private acquirePageWorker(gid: number): Promise<boolean> {
    if (this.shouldStop || this.isStopped(gid)) {
      return Promise.resolve(false);
    }
    if (this.pagePermitWaiters.length === 0 && this.activePageWorkers < this.pageWorkerLimit) {
      this.activePageWorkers++;
      return Promise.resolve(true);
    }
    return new Promise<boolean>((resolve: (acquired: boolean) => void) => {
      this.pagePermitWaiters.push({
        gid: gid,
        resolve: resolve
      });
    });
  }

  private releasePageWorker(): void {
    if (this.activePageWorkers > 0) {
      this.activePageWorkers--;
    }
    this.grantPageWorkerPermits();
  }

  private grantPageWorkerPermits(): void {
    while (this.activePageWorkers < this.pageWorkerLimit && this.pagePermitWaiters.length > 0) {
      const waiter = this.pagePermitWaiters.shift();
      if (waiter === undefined) {
        return;
      }
      if (this.shouldStop || this.isStopped(waiter.gid)) {
        waiter.resolve(false);
        continue;
      }
      this.activePageWorkers++;
      waiter.resolve(true);
    }
  }

  private cancelPageWorkerWaiters(gid: number = -1): void {
    const retained: DownloadPagePermitWaiter[] = [];
    for (let i = 0; i < this.pagePermitWaiters.length; i++) {
      const waiter = this.pagePermitWaiters[i];
      if (gid < 0 || waiter.gid === gid) {
        waiter.resolve(false);
      } else {
        retained.push(waiter);
      }
    }
    this.pagePermitWaiters = retained;
  }

  private async downloadPageWithRetry(context: common.UIAbilityContext, item: DownloadInfo, detail: GalleryDetail,
    detailUrl: string, pageIndex: number, total: number, state: DownloadWorkerState): Promise<DownloadedPageResult> {
    let lastError = '';
    let previousPage: GalleryPage | null = null;
    for (let attempt = 0; attempt <= DOWNLOAD_PAGE_RETRY_LIMIT; attempt++) {
      await this.waitForDownloadExecution(item.gid);
      if (this.shouldStop || this.isStopped(item.gid)) {
        throw new Error('Download stopped');
      }
      try {
        const downloaded = await this.downloadPageOnce(context, item, detail, detailUrl, pageIndex, total, state,
          attempt > 0, previousPage);
        return downloaded;
      } catch (error) {
        lastError = String(error);
        previousPage = error instanceof DownloadImageError ? error.page : null;
        appLog.warn(context, 'DownloadManager', 'Page attempt failed gid=' + item.gid.toString() +
          ', page=' + (pageIndex + 1).toString() + '/' + total.toString() + ', attempt=' +
          (attempt + 1).toString() + '/' + (DOWNLOAD_PAGE_RETRY_LIMIT + 1).toString() + ': ' + lastError);
        if (attempt >= DOWNLOAD_PAGE_RETRY_LIMIT) {
          break;
        }
        this.publishStatus('Retry ' + (attempt + 1).toString() + '/' + DOWNLOAD_PAGE_RETRY_LIMIT.toString() +
          ' page ' + (pageIndex + 1).toString() + ': ' + item.title);
        await this.waitForDownloadExecution(item.gid);
        await wait(500 * (attempt + 1) + pageIndex % 4 * 120);
      }
    }
    throw new Error('Page ' + (pageIndex + 1).toString() + ' failed after ' +
      (DOWNLOAD_PAGE_RETRY_LIMIT + 1).toString() + ' attempts: ' + lastError);
  }

  private async downloadPageOnce(context: common.UIAbilityContext, item: DownloadInfo, detail: GalleryDetail,
    detailUrl: string, pageIndex: number, total: number, state: DownloadWorkerState,
    forceReloadPage: boolean = false, previousPage: GalleryPage | null = null): Promise<DownloadedPageResult> {
    const preview = detail.previewSet[pageIndex];
    if (forceReloadPage) {
      galleryPageCache.remove(preview.pageUrl);
    }
    let page = forceReloadPage ? null : galleryPageCache.get(preview.pageUrl);
    if (page !== null && page.imageUrl === preview.imageUrl) {
      galleryPageCache.remove(preview.pageUrl);
      page = null;
    }
    if (page === null) {
      const referer = readerPageReferer(detailUrl, detail.previewSet, pageIndex, currentGallerySite());
      const pageResult = previousPage !== null && previousPage.skipHathKey.length > 0 ?
        await this.client.skipHathAndReloadPage(previousPage.pageUrl.length > 0 ? previousPage.pageUrl : preview.pageUrl,
          previousPage.skipHathKey, currentGallerySite(), referer) :
        await this.client.loadGalleryPage(preview.pageUrl, currentGallerySite(), referer);
      if (!pageResult.ok || pageResult.page === null) {
        throw new Error(pageResult.message);
      }
      page = pageResult.page;
      const cacheUrl = page.pageUrl.length > 0 ? page.pageUrl : preview.pageUrl;
      galleryPageCache.put(cacheUrl, page);
      galleryPageCache.put(preview.pageUrl, page);
      appLog.info(context, 'DownloadManager', (forceReloadPage ? 'Reloaded' : 'Loaded') + ' page gid=' +
        item.gid.toString() + ', page=' + (pageIndex + 1).toString() + '/' + total.toString() +
        this.reloadedPageHostLog(previousPage, page));
    }

    page = await this.skipSlowHathPageIfNeeded(context, page, preview.pageUrl, currentGallerySite(),
      readerPageReferer(detailUrl, detail.previewSet, pageIndex, currentGallerySite()), item, pageIndex, total);
    const imageUrl = downloadImageUrlForPage(page);
    if (imageUrl.length === 0) {
      throw new Error('Image URL missing');
    }

    const cacheKey = readerPageImageCacheKey(page, page.originImageUrl.length > 0 && imageUrl === page.originImageUrl);
    // F-261：同一页在旧 key 方案下可能已有缓存（pageUrl + '#image' / '#origin'），
    // 先按别名探测命中直接复用，缓存有图就不必再联网——「点补下」因此可 0 流量补齐。
    const legacyCacheKeys = readerPageLegacyCacheKeys(page);
    let existingCachedPath = readerImageCache.getCachedPath(context, imageUrl, cacheKey, legacyCacheKeys);
    if (existingCachedPath.length > 0 && await readerPageSourceGuard.isPreview(context, existingCachedPath,
      preview, detail.previewSet, detailUrl)) {
      readerImageCache.removeCached(context, imageUrl, cacheKey);
      existingCachedPath = '';
    }
    let lastProgressBytes = 0;
    const onProgress = (progress: ImageDownloadProgress): void => {
      const receivedBytes = Math.max(0, progress.receivedBytes);
      const deltaBytes = Math.max(0, receivedBytes - lastProgressBytes);
      lastProgressBytes = Math.max(lastProgressBytes, receivedBytes);
      this.recordDownloadSpeed(item, state, total, deltaBytes);
    };
    let cachedPath = existingCachedPath;
    if (cachedPath.length === 0) {
      try {
        cachedPath = await readerImageCache.ensureCached(context, imageUrl, page.pageUrl,
          IMAGE_DOWNLOAD_PRIORITY_DOWNLOAD, onProgress, cacheKey,
          { retryLimit: DOWNLOAD_IMAGE_RETRY_LIMIT }, legacyCacheKeys);
      } catch (error) {
        throw new DownloadImageError(String(error), page);
      }
    }
    if (await readerPageSourceGuard.isPreview(context, cachedPath, preview, detail.previewSet, detailUrl)) {
      throw new DownloadImageError('Server returned a preview instead of a full page', page);
    }
    const downloadedBytes = Math.max(readerImageCache.cachedSize(context, imageUrl, cacheKey), lastProgressBytes);
    if (downloadedBytes > lastProgressBytes) {
      this.recordDownloadSpeed(item, state, total, downloadedBytes - lastProgressBytes, true);
    }
    return {
      page: page,
      cachedPath: cachedPath
    };
  }

  private reloadedPageHostLog(previousPage: GalleryPage | null, page: GalleryPage): string {
    if (previousPage === null) {
      return ', imageHost=' + imageHostForLog(downloadImageUrlForPage(page));
    }
    const previousHost = imageHostForLog(downloadImageUrlForPage(previousPage));
    const nextHost = imageHostForLog(downloadImageUrlForPage(page));
    const skipText = previousPage.skipHathKey.length > 0 ? ', nl=on' : ', nl=missing';
    return skipText + ', imageHost=' + previousHost + ' -> ' + nextHost;
  }

  private async skipSlowHathPageIfNeeded(context: common.UIAbilityContext, page: GalleryPage, previewPageUrl: string,
    site: GallerySite, referer: string, item: DownloadInfo, pageIndex: number, total: number): Promise<GalleryPage> {
    let current = page;
    for (let i = 0; i < DOWNLOAD_SLOW_HATH_SKIP_LIMIT; i++) {
      const imageUrl = downloadImageUrlForPage(current);
      // 不再为了「躲慢节点」反复用 nl 参数重载页面：实测重载后拿到的还是 hath.network，
      // 只是换了个 H@H 节点（日志 Skipped slow H@H A -> B），白白多耗 10 秒以上。
      // 阅读器用的是页面原始地址，同一张图能在阅读器里出，下载器照用即可。
      if (current.skipHathKey.length === 0) {
        return current;
      }
      const pageUrl = current.pageUrl.length > 0 ? current.pageUrl : previewPageUrl;
      const pageResult = await this.client.skipHathAndReloadPage(pageUrl, current.skipHathKey, site, referer);
      if (!pageResult.ok || pageResult.page === null) {
        return current;
      }
      const nextPage = pageResult.page;
      const cacheUrl = nextPage.pageUrl.length > 0 ? nextPage.pageUrl : previewPageUrl;
      galleryPageCache.put(cacheUrl, nextPage);
      galleryPageCache.put(previewPageUrl, nextPage);
      appLog.info(context, 'DownloadManager', 'Skipped slow H@H gid=' + item.gid.toString() +
        ', page=' + (pageIndex + 1).toString() + '/' + total.toString() + ', ' +
        hathQualityStore.hostSummary(context, imageUrl) + ', imageHost=' + imageHostForLog(imageUrl) +
        ' -> ' + imageHostForLog(downloadImageUrlForPage(nextPage)));
      current = nextPage;
    }
    return current;
  }

  private recordDownloadSpeed(item: DownloadInfo, state: DownloadWorkerState, total: number, deltaBytes: number,
    force: boolean = false): void {
    if (deltaBytes > 0) {
      state.speedWindowBytes += deltaBytes;
    }
    const now = Date.now();
    const elapsedMs = Math.max(1, now - state.speedWindowStartedAt);
    if (!force && elapsedMs < 1000) {
      return;
    }
    state.currentSpeed = Math.round(state.speedWindowBytes * 1000 / elapsedMs);
    state.speedWindowBytes = 0;
    state.speedWindowStartedAt = now;
    const averageBytes = state.averagePageBytes > 0 ? state.averagePageBytes : Math.max(1, deltaBytes);
    const remaining = state.currentSpeed > 0 ?
      Math.round(Math.max(0, total - state.finished) * averageBytes / state.currentSpeed) : 0;
    ehDownloadStore.setProgress(item.gid, state.finished, total, state.finished * DOWNLOAD_PAGE_PROGRESS_SCALE);
    appLog.info(undefined, 'DownloadSpeed', 'gid=' + item.gid.toString() + ' delta=' + deltaBytes.toString() + ' window=' + state.speedWindowBytes.toString() + ' speed=' + state.currentSpeed.toString() + ' finished=' + state.finished.toString());
    ehDownloadStore.setTransfer(item.gid, state.currentSpeed, remaining);
    this.publishProgress(item, state.finished, total, state.currentSpeed).catch(() => {});
  }

  private async loadCompleteDownloadDetail(initial: GalleryDetail, referer: string): Promise<GalleryDetail> {
    let detail = cloneGalleryDetail(initial);
    if (detail.previewPages <= 1 || detail.gid <= 0 || detail.token.length === 0) {
      return detail;
    }
    for (let pageIndex = 1; pageIndex < detail.previewPages; pageIndex++) {
      const result = await this.client.loadGalleryDetail(detail.gid, detail.token, pageIndex, currentGallerySite(),
        referer);
      if (!result.ok || result.detail === null) {
        throw new Error('Preview page ' + (pageIndex + 1).toString() + ' load failed: ' + result.message);
      }
      detail = mergeGalleryPreviewSets(detail, result.detail).detail;
      this.publishStatus('Loaded preview page ' + (pageIndex + 1).toString() + '/' +
        detail.previewPages.toString() + ': ' + detail.title);
    }
    return detail;
  }

  private async startBackgroundTask(context: common.UIAbilityContext): Promise<void> {
    if (this.backgroundRunning) {
      return;
    }
    try {
      // 通知拿不到也继续申请长时任务，否则关掉通知就等于关掉后台下载。
      await ensureDownloadNotificationEnabled(context).catch(() => false);
      const agentInfo: wantAgent.WantAgentInfo = {
        wants: [
          {
            bundleName: context.abilityInfo !== undefined ? context.abilityInfo.bundleName : '',
            moduleName: 'entry',
            abilityName: 'EntryAbility'
          }
        ],
        actionType: wantAgent.OperationType.START_ABILITY,
        requestCode: DOWNLOAD_NOTIFICATION_ID,
        actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      };
      const agent: WantAgent = await wantAgent.getWantAgent(agentInfo);
      const notification = await backgroundTaskManager.startBackgroundRunning(context, ['dataTransfer'], agent);
      if (notification.notificationId !== undefined) {
        this.notificationId = notification.notificationId;
      }
      this.continuousTaskId = notification.continuousTaskId ?? -1;
      this.backgroundRunning = true;
      this.backgroundSuspended = false;
      this.notificationRetryAfter = 0;
      appLog.info(context, 'DownloadManager', 'Continuous task started, notificationId=' +
        this.notificationId.toString() + ', continuousTaskId=' + this.continuousTaskId.toString());
    } catch (error) {
      this.backgroundRunning = false;
      this.backgroundSuspended = false;
      this.continuousTaskId = -1;
      appLog.error(context, 'DownloadManager', 'Continuous task start failed: ' + String(error));
    }
  }

  private async stopBackgroundTask(context: common.UIAbilityContext): Promise<void> {
    if (this.backgroundRecoveryPromise !== null) {
      const recovery: Promise<void> = this.backgroundRecoveryPromise;
      await recovery;
    }
    if (!this.backgroundRunning) {
      return;
    }
    try {
      await backgroundTaskManager.stopBackgroundRunning(context);
    } catch (error) {
    }
    this.backgroundRunning = false;
    this.backgroundSuspended = false;
    this.continuousTaskId = -1;
  }

  private async publishProgress(item: DownloadInfo, finished: number, total: number,
    speed: number = 0): Promise<void> {
    this.pendingNotification = {
      item: item,
      finished: finished,
      total: total,
      speed: speed
    };
    if (this.notificationPublishPending) {
      return;
    }
    this.notificationPublishPending = true;
    try {
      while (this.pendingNotification !== null) {
        const snapshot = this.pendingNotification;
        this.pendingNotification = null;
        await this.publishProgressNow(snapshot);
      }
    } finally {
      this.notificationPublishPending = false;
    }
  }

  private async publishProgressNow(snapshot: DownloadProgressSnapshot): Promise<void> {
    if (!this.backgroundRunning || Date.now() < this.notificationRetryAfter) {
      return;
    }
    const item = snapshot.item;
    const finished = snapshot.finished;
    const total = snapshot.total;
    const speed = snapshot.speed;
    const progress = total > 0 ? Math.max(0, Math.min(100, Math.round(finished * 100 / total))) : 0;
    const progressText = finished.toString() + '/' + total.toString();
    let transferText = progressText;
    if (speed > 0) {
      transferText += ' · ' + downloadSizeText(speed) + '/s';
    }
    try {
      const notificationText: DownloadNotificationText =
        downloadNotificationText(item.title, 'Downloading', transferText);
      const request: notificationManager.NotificationRequest = {
        id: this.notificationId,
        updateOnly: true,
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_SYSTEM_LIVE_VIEW,
          systemLiveView: {
            typeCode: 8,
            title: notificationText.title,
            text: notificationText.fileName
          }
        },
        notificationSlotType: notificationManager.SlotType.LIVE_VIEW,
        template: {
          name: DOWNLOAD_NOTIFICATION_TEMPLATE,
          data: {
            title: notificationText.title,
            fileName: notificationText.fileName,
            progressValue: progress
          }
        }
      };
      await notificationManager.publish(request);
      this.notificationRetryAfter = 0;
    } catch (error) {
      this.notificationRetryAfter = Date.now() + DOWNLOAD_NOTIFICATION_RETRY_DELAY_MS;
      if (this.observerContext !== undefined) {
        appLog.warn(this.observerContext, 'DownloadManager', 'Progress notification failed: ' + String(error));
      }
    }
  }

  private async finishProgressNotificationUpdates(): Promise<void> {
    this.pendingNotification = null;
    const deadline = Date.now() + 3000;
    while (this.notificationPublishPending && Date.now() < deadline) {
      await wait(10);
    }
    this.pendingNotification = null;
  }

  private registerContinuousTaskObservers(context: common.UIAbilityContext): void {
    if (!this.cancelObserverRegistered) {
      try {
        backgroundTaskManager.on('continuousTaskCancel', this.continuousTaskCancelCallback);
        this.cancelObserverRegistered = true;
      } catch (error) {
        appLog.warn(context, 'DownloadManager', 'Register continuous task cancel observer failed: ' + String(error));
      }
    }
    if (!this.suspendObserverRegistered) {
      try {
        backgroundTaskManager.on('continuousTaskSuspend', this.continuousTaskSuspendCallback);
        this.suspendObserverRegistered = true;
      } catch (error) {
        appLog.warn(context, 'DownloadManager', 'Register continuous task suspend observer failed: ' + String(error));
      }
    }
    if (!this.activeObserverRegistered) {
      try {
        backgroundTaskManager.on('continuousTaskActive', this.continuousTaskActiveCallback);
        this.activeObserverRegistered = true;
      } catch (error) {
        appLog.warn(context, 'DownloadManager', 'Register continuous task active observer failed: ' + String(error));
      }
    }
  }

  private async reconcileBackgroundTask(context: common.UIAbilityContext): Promise<void> {
    let tasks: backgroundTaskManager.ContinuousTaskInfo[] = [];
    try {
      tasks = await backgroundTaskManager.getAllContinuousTasks(context);
    } catch (error) {
      appLog.warn(context, 'DownloadManager', 'Query continuous task failed: ' + String(error));
      if (!this.backgroundRunning) {
        await this.startBackgroundTask(context);
      }
      return;
    }
    let matched: backgroundTaskManager.ContinuousTaskInfo | null = null;
    for (let i = 0; i < tasks.length; i++) {
      if (tasks[i].abilityName === 'EntryAbility' && tasks[i].backgroundModes.indexOf('dataTransfer') >= 0) {
        matched = tasks[i];
        break;
      }
    }
    if (matched !== null) {
      this.backgroundRunning = true;
      this.backgroundSuspended = matched.suspendState;
      this.notificationId = matched.notificationId;
      this.continuousTaskId = matched.continuousTaskId;
      return;
    }
    this.backgroundRunning = false;
    this.backgroundSuspended = false;
    this.continuousTaskId = -1;
    await this.startBackgroundTask(context);
  }

  private async waitForDownloadExecution(gid: number): Promise<void> {
    while (this.appInBackground && (!this.backgroundRunning || this.backgroundSuspended)) {
      if (this.shouldStop || this.isStopped(gid)) {
        throw new Error('Download stopped');
      }
      await wait(500);
    }
    if (this.backgroundRecoveryPromise !== null) {
      const recovery: Promise<void> = this.backgroundRecoveryPromise;
      await recovery;
    }
  }

  private logContinuousTask(level: string, message: string): void {
    const context = this.observerContext;
    if (context === undefined) {
      return;
    }
    if (level === 'warn') {
      appLog.warn(context, 'DownloadManager', message);
      return;
    }
    appLog.info(context, 'DownloadManager', message);
  }

  private publishStatus(status: string): void {
    for (let i = 0; i < this.listeners.length; i++) {
      this.listeners[i](status);
    }
  }

  private saveDownloads(context: common.UIAbilityContext): void {
    ehDownloadStore.save(context).catch(() => {});
  }

  private addStoppedGid(gid: number): void {
    if (this.stoppedGids.indexOf(gid) < 0) {
      this.stoppedGids.push(gid);
    }
  }

  private removeStoppedGid(gid: number): void {
    const next: number[] = [];
    for (let i = 0; i < this.stoppedGids.length; i++) {
      if (this.stoppedGids[i] !== gid) {
        next.push(this.stoppedGids[i]);
      }
    }
    this.stoppedGids = next;
  }

  private isStopped(gid: number): boolean {
    return this.stoppedGids.indexOf(gid) >= 0;
  }
}

function downloadThreadLimitSafe(): number {
  return downloadThreadLimit();
}

export const ehDownloadManager: EhDownloadManager = new EhDownloadManager();
