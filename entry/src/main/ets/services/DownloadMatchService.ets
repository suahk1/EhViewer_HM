import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { GallerySite, GalleryInfo } from '../model/GalleryModels';
import {
  CLOUD_STATE_GONE,
  CLOUD_STATE_OK,
  DownloadInfo,
  ehDownloadStore,
  normalizeGalleryIdentity
} from './EhDownloadStore';
import { ehDownloadFileStore } from './EhDownloadFileStore';
import { appKeepAlive } from './AppKeepAlive';
import { EhHttpClient, EhTextRequestOptions, GalleryListLoadResult } from './EhHttpClient';
import { ListUrlBuilder, gallerySiteCandidates, EhUrl } from './EhUrl';
import { mergeGalleryApiMetadata } from './GalleryApiParser';
import { galleryIdFromName } from './LocalFolderImportService';

// F-115：下载页后台云端匹配服务（全局单例）。
//
// 目标（用户定稿的方案，F-134 修订触发方式）：
// 1. 扫描导入只做本地登记（不联网），云端身份补齐由用户点「重新匹配」显式发起
//    （F-134 前曾设计为进下载页自动触发，用户否决：扫描后不许自己开跑）；
// 2. 匹配成功 → 云端数据回写，列表实时刷新；云端确认删除 → 转手机图标纯本地；
// 3. 网络波动 ≠ 云端删除：失败保留待重试，轮次收敛（本轮失败集进下一轮，
//    直到全部成功 / 拿到「云端不存在」的决定性证据 / 达到轮次上限）；
// 4. 任务挂在模块级单例上，切到其它界面、应用切后台（continuous task 保活）
//    都不中断；进度经 AppStorage 广播，下载页弹窗只是它的观察者。

export const DOWNLOAD_MATCH_STATE_KEY: string = 'downloadMatchState';
// 最小化状态跨组件挂载存活（后台锁定，F-124）：切界面回来不重新弹窗。
export const MATCH_DIALOG_MINIMIZED_KEY: string = 'downloadMatchDialogMinimized';
export const DOWNLOAD_MATCH_PROGRESS_KEY: string = 'downloadMatchProgress';
export const DOWNLOAD_MATCH_REPORT_KEY: string = 'downloadMatchReport';
// F-151：逐条清单视图——弹窗里展示每条候选的实时状态（排队/转圈/√/X）。
export const DOWNLOAD_MATCH_ITEMS_KEY: string = 'downloadMatchItems';

// status: pending 排队 / running 匹配中 / ok 成功 / gone 云端已删 / none 无结果 / network 网络失败
export interface MatchItemView {
  title: string;
  status: string;
}

// state: '' 空闲 / 'matching' 进行中 / 'done' 完成
export interface DownloadMatchProgress {
  state: string;
  current: number;
  total: number;
  round: number;
  phase: string;
}

function buildMatchProgress(state: string, current: number, total: number, round: number,
  phase: string): DownloadMatchProgress {
  const p: DownloadMatchProgress = {
    state: state,
    current: current,
    total: total,
    round: round,
    phase: phase
  };
  return p;
}

function buildMatchReport(total: number, matched: number, cloudGone: number, unchanged: number,
  pendingNetwork: number, rounds: number, cloudOk: number = 0): DownloadMatchReport {
  const r: DownloadMatchReport = {
    total: total,
    matched: matched,
    cloudGone: cloudGone,
    unchanged: unchanged,
    cloudOk: cloudOk,
    pendingNetwork: pendingNetwork,
    rounds: rounds
  };
  return r;
}

export interface DownloadMatchReport {
  // 候选总数：与弹窗进度里的 total 同源，报告/弹窗数据一致性由它保证。
  total: number;
  matched: number;
  cloudGone: number;
  unchanged: number;
  // F-172：云端确认数——C 段勾（ok）与报告一一对应，用户可直接核对。
  cloudOk: number;
  pendingNetwork: number;
  rounds: number;
}

// 探测请求专用选项：短超时 + 不重试（默认每请求 3 次重试会把「停止」拖到 2 分钟）。
// 单请求 ≤18s，一条候选最多 4 请求 ≈ 72s 封顶，「停止」按钮快速生效（F-116）。
// F-150e：标题四特征（语言/数字序列/组名/核心标题）——智能匹配的判定依据。
// 用户需求：语言硬条件（不同语言版本=不同 gid）、数字序列硬条件（同系列分卷）、
// 组名确认（汉化组/作者）、页数强特征（本地张数 vs 云端页数）。
interface MatchScore {
  ok: boolean;
  score: number;
}

interface TitleFeatures {
  language: string;
  numbers: number[];
  groups: string[];
  core: string;
  truncated: boolean;
}

function cutAtSpace(text: string, limit: number): string {
  if (text.length <= limit) {
    return text;
  }
  const cut = text.lastIndexOf(' ', limit);
  return cut >= Math.floor(limit * 0.5) ? text.substring(0, cut) : text.substring(0, limit);
}

function extractTitleFeatures(rawTitle: string): TitleFeatures {
  const title = rawTitle.trim();
  let language = '';
  if (/\[Chinese\]|中文|漢化|汉化|中国翻[訳译]|簡體|简体|繁體|繁体/i.test(title)) {
    language = 'chinese';
  } else if (/\[Spanish\]|Espa[ñn]ol/i.test(title)) {
    language = 'spanish';
  } else if (/\[Korean\]|한국/i.test(title)) {
    language = 'korean';
  } else if (/\[Japanese\]|日本語/i.test(title)) {
    language = 'japanese';
  }
  const numbers: number[] = [];
  const numTokens = title.match(/\d+/g) ?? [];
  for (let i = 0; i < numTokens.length; i++) {
    if (numTokens[i].length >= 5) {
      continue;
    }
    const n = parseInt(numTokens[i], 10);
    if (n >= 1900 && n <= 2100) {
      continue;
    }
    if (numbers.indexOf(n) < 0 && numbers.length < 8) {
      numbers.push(n);
    }
  }
  const groups: string[] = [];
  const groupPattern = /\[([^\[\]]+)\]/g;
  let gm: RegExpExecArray | null = groupPattern.exec(title);
  while (gm !== null) {
    const g = normalizeGalleryIdentity(gm[1]);
    if (g.length >= 2 && groups.length < 6) {
      groups.push(g);
    }
    gm = groupPattern.exec(title);
  }
  const coreRaw = title.replace(/\[[^\[\]]*\]/g, ' ');
  const core = normalizeGalleryIdentity(coreRaw);
  return { language: language, numbers: numbers, groups: groups, core: core, truncated: title.length >= 110 };
}

function compareTitleFeatures(local: TitleFeatures, cand: TitleFeatures,
  localPages: number, candPages: number): MatchScore {
  if (local.language !== '' && cand.language !== '' && local.language !== cand.language) {
    return { ok: false, score: -1 };
  }
  let score = 0;
  if (local.numbers.length > 0 && cand.numbers.length > 0) {
    const same = local.numbers.length === cand.numbers.length &&
      local.numbers.every((n: number, i: number) => cand.numbers[i] === n);
    if (same) {
      score += 2;
    } else {
      return { ok: false, score: -1 };
    }
  }
  if (local.groups.some((g: string) => g.length >= 3 && cand.groups.indexOf(g) >= 0)) {
    score += 1;
  }
  const li = local.core;
  const ci = cand.core;
  if (li.length >= 15 && ci.length >= 15) {
    if (ci.startsWith(li) || li.startsWith(ci)) {
      score += 2;
    }
  } else if (li.length >= 8 && ci.length >= 8 && (ci.startsWith(li) || li.startsWith(ci))) {
    score += 1;
  }
  if (localPages > 0 && candPages > 0) {
    const diff = Math.abs(candPages - localPages);
    if (diff <= Math.max(2, Math.round(localPages * 0.02))) {
      score += 2;
    } else if (diff > Math.round(localPages * 0.15)) {
      score -= 1;
    }
  }
  return { ok: score >= 3, score: score };
}

const MATCH_PROBE_OPTIONS: EhTextRequestOptions = {
  connectTimeoutMs: 8000,
  readTimeoutMs: 10000,
  attempts: 1,
  includeUConfig: true
};

// F-150j：请求限速——匹配请求过频会触发 e-hentai 的 IP 临时封禁
 // （实测：「This IP address has been temporarily banned」25 分钟），
 // 封禁期间整个应用的云端请求全部返回封禁页。每个探测请求之间至少
 // 间隔 1200ms，检测到封禁页立即停止整轮并提示。
const MATCH_REQUEST_GAP_MS: number = 1200;
export const MATCH_BANNED_FLAG_KEY: string = 'download_match_banned';

function sleepMs(ms: number): Promise<void> {
  return new Promise<void>((resolve: () => void) => {
    setTimeout(resolve, ms);
  });
}

function isBannedBody(body: string): boolean {
  return body.indexOf('temporarily banned') >= 0 || body.indexOf('excessive request rate') >= 0;
}

// 云端探测结果：found=画廊还在；definitiveGone=拿到 404/Not found 决定性证据。
export interface GalleryProbeResult {
  found: boolean;
  definitiveGone: boolean;
}

// ArkTS 禁止对象字面量当返回值，统一走显式构造。
export class GalleryProbeResultFix {
  static foundResult(): GalleryProbeResult {
    const r: GalleryProbeResult = { found: true, definitiveGone: false };
    return r;
  }

  static goneResult(): GalleryProbeResult {
    const r: GalleryProbeResult = { found: false, definitiveGone: true };
    return r;
  }

  static networkFailure(): GalleryProbeResult {
    const r: GalleryProbeResult = { found: false, definitiveGone: false };
    return r;
  }
}

class DownloadMatchService {
  private running: boolean = false;
  private forceMode: boolean = false;
  // 标题匹配统计（F-136）：整轮跑完输出正确率（正确率 = matched/(matched+none)，
  // 网络失败不进分母）。
  private titleMatched: number = 0;
  private titleNone: number = 0;
  private titleNetwork: number = 0;
  // 用户可手动停止（弹窗停止按钮）：置位后循环在下一候选前退出。
  private stopRequested: boolean = false;
  private wasStoppedFlag: boolean = false;

  wasStopped(): boolean {
    return this.wasStoppedFlag;
  }
  private progress: DownloadMatchProgress = {
    state: '', current: 0, total: 0, round: 0, phase: ''
  };
  // F-151：逐条清单——startMatch 时按候选建全量列表（全 pending），处理时逐条改状态。
  private itemViews: MatchItemView[] = [];

  isRunning(): boolean {
    return this.running;
  }

  requestStop(): void {
    this.stopRequested = true;
    this.wasStoppedFlag = true;
  }

  currentProgress(): DownloadMatchProgress {
    return this.progress;
  }

  private publish(state: string, current: number, total: number, round: number, phase: string): void {
    this.progress = buildMatchProgress(state, current, total, round, phase);
    AppStorage.setOrCreate<DownloadMatchProgress>(DOWNLOAD_MATCH_PROGRESS_KEY, this.progress);
    const revision = AppStorage.get<number>(DOWNLOAD_MATCH_STATE_KEY) ?? 0;
    AppStorage.setOrCreate<number>(DOWNLOAD_MATCH_STATE_KEY, revision + 1);
  }

  // F-151：按候选建全量清单（排队态），发布快照供弹窗渲染。
  private initItemViews(gidGids: number[], titleCandidates: DownloadInfo[],
    cloudGids: number[]): void {
    this.itemViews = [];
    for (let i = 0; i < gidGids.length; i++) {
      const rec = ehDownloadStore.getItemByGid(gidGids[i]);
      this.itemViews.push({ title: rec !== undefined ? rec.title : 'gid:' + gidGids[i].toString(), status: 'pending' });
    }
    for (let i = 0; i < titleCandidates.length; i++) {
      this.itemViews.push({ title: titleCandidates[i].title, status: 'pending' });
    }
    for (let i = 0; i < cloudGids.length; i++) {
      const rec = ehDownloadStore.getItemByGid(cloudGids[i]);
      this.itemViews.push({ title: rec !== undefined ? rec.title : 'gid:' + cloudGids[i].toString(), status: 'pending' });
    }
    AppStorage.setOrCreate<MatchItemView[]>(DOWNLOAD_MATCH_ITEMS_KEY, this.itemViews.slice());
  }

  // F-151：更新单条状态并发布快照（slice 拷贝触发 @StorageProp 刷新）。
  private markItemView(index: number, status: string): void {
    if (index < 0 || index >= this.itemViews.length) {
      return;
    }
    this.itemViews[index] = { title: this.itemViews[index].title, status: status };
    AppStorage.setOrCreate<MatchItemView[]>(DOWNLOAD_MATCH_ITEMS_KEY, this.itemViews.slice());
  }

  private static lastMatchFailureWasNotFound: boolean = false;

  // 按 gid 探测云端：区分「确认不存在（决定性证据）」与「网络失败（待重试）」。
  // 关键规则（F-115 教训）：单个站点 404 不能判定 gone——Ex 站未登录/无权限也会 404。
  // 必须所有候选站点都返回明确的 Not found，才算决定性证据；其余一律按待重试处理。
  private static async probeGalleryOnServer(client: EhHttpClient, site: GallerySite,
    gid: number): Promise<GalleryProbeResult> {
    const sites = gallerySiteCandidates(site);
    for (let i = 0; i < sites.length; i++) {
      const builder = new ListUrlBuilder();
      builder.keyword = 'gid:' + gid.toString();
      let result: GalleryListLoadResult;
      try {
        result = await client.loadGalleryList(builder, sites[i], false, MATCH_PROBE_OPTIONS);
      } catch (error) {
        continue;
      }
      if (!result.ok) {
        continue;
      }
      for (let j = 0; j < result.galleries.length; j++) {
        if (result.galleries[j].gid === gid && result.galleries[j].token.length > 0) {
          return GalleryProbeResultFix.foundResult();
        }
      }
    }
    // 搜索命不中时逐站开 /g/{gid}/：站点对已删除画廊返回 404 + Not found 文案。
    // 全部站点都明确 Not found 才算决定性证据；任何一站给出其它响应（403/登录页）
    // 都说明「查不到 ≠ 不存在」，按待重试处理，绝不误清用户的云端身份。
    let sawExplicitNotFound = false;
    let sawAnyResponse = false;
    for (let i = 0; i < sites.length; i++) {
      try {
        const detailResult = await client.loadGalleryDetailByGid(gid, sites[i],
          EhUrl.getReferer(sites[i]), MATCH_PROBE_OPTIONS);
        sawAnyResponse = true;
        if (detailResult.ok && detailResult.detail !== null && detailResult.detail.token.length > 0) {
          return GalleryProbeResultFix.foundResult();
        }
        if (detailResult.message.indexOf('Not found') >= 0 || detailResult.statusCode === 404) {
          sawExplicitNotFound = true;
          continue;
        }
        // 非明确 404 的其它失败（403/登录跳转/限流）：单站如此就不足以判定 gone。
        sawExplicitNotFound = false;
        break;
      } catch (error) {
        sawExplicitNotFound = false;
        break;
      }
    }
    if (sawAnyResponse && sawExplicitNotFound) {
      return GalleryProbeResultFix.goneResult();
    }
    return GalleryProbeResultFix.networkFailure();
  }

  // 哨兵防线（F-128）：force 轮开始先探测一条已知正常的云朵记录。
  // 连它都探不到 → 本轮网络/登录环境异常（镜像站假 404 等），所有 gone 判定
  // 一律按待重试处理，绝不允许本轮清云端身份。返回本轮是否允许 gone 降级。
  private async probeSentinel(client: EhHttpClient, site: GallerySite): Promise<boolean> {
    const snapshot = ehDownloadStore.getItems();
    for (let i = 0; i < snapshot.length; i++) {
      const item = snapshot[i];
      if (item.token.length === 0 || item.cloudState !== CLOUD_STATE_OK) {
        continue;
      }
      const probe = await DownloadMatchService.probeGalleryOnServer(client, site, item.gid);
      if (probe.found) {
        return true;
      }
      console.info('[DownloadMatch] sentinel probe failed gid=' + item.gid.toString() +
        ', cloud-gone downgrade disabled this round');
      return false;
    }
    // 没有 ok 哨兵可用：退回双轮确认防线兜底。
    return true;
  }

  // 主入口：幂等，重复调用直接复用进行中的任务。
  // 「重新匹配」手动触发（F-134 起扫描/进页不再自动跑：用户要求匹配动作
  // 必须显式发起，避免扫描完挂在下载页被悄悄开跑一轮）。
  // force=true（手动）重置误判并重探待复核；force=false 仅处理从未校验的记录。
  async startMatch(context: common.UIAbilityContext, force: boolean = false): Promise<void> {
    if (this.running) {
      return;
    }
    this.running = true;
    this.forceMode = force;
    this.stopRequested = false;
    this.wasStoppedFlag = false;
    await appKeepAlive.acquire(context);
    try {
      await this.runSinglePass(context);
    } finally {
      this.running = false;
      // 标题匹配整轮汇总（F-136）：正确率 = matched/(matched+none)，网络失败不进分母。
      const decided = this.titleMatched + this.titleNone;
      const accuracy = decided > 0 ? Math.round(this.titleMatched * 100 / decided) : -1;
      console.info('[TitleMatch] SUMMARY: candidates=' + decided.toString() +
        ' matched=' + this.titleMatched.toString() + ' none=' + this.titleNone.toString() +
        ' networkFailed=' + this.titleNetwork.toString() + ' accuracy=' +
        (accuracy >= 0 ? accuracy.toString() + '%' : 'n/a'));
      await appKeepAlive.release();
    }
  }

  private async runSinglePass(context: common.UIAbilityContext): Promise<void> {
    // F-139 匹配重写（用户要求：从底层重写）——单轮直跑，删掉多轮收敛循环。
    // 流程：一次收集候选（gid 探测 / 标题搜索 / 云端校验）→ 顺序各处理一次 →
    // 网络失败的记录标 probed、不计入判定、报告里列明数量，重跑一次即可续传。
    // gone 判定防线保留：哨兵环境检查 + 404 二次探测（间隔 2 秒再探一次），
    // 两次都拿到决定性 404 且哨兵确认环境可信，才清云端身份。
    if (this.forceMode) {
      const snapshotForReset = ehDownloadStore.getItems();
      for (let i = 0; i < snapshotForReset.length; i++) {
        const item = snapshotForReset[i];
        const marked = item.cloudState === CLOUD_STATE_GONE || item.cloudState === 'probed';
        if (marked && item.archiveUri.length > 0) {
          ehDownloadStore.setCloudState(item.gid, '');
        }
      }
    }
    const site: GallerySite = this.currentSite();
    const client = new EhHttpClient();
    const snapshot = ehDownloadStore.getItems();

    // ---- 候选 1：目录名带 gid 的纯本地记录（token 空）----
    const gidCandidates: number[] = [];
    // ---- 候选 2：无 gid 的纯本地记录按标题搜云端（F-135）----
    const titleCandidates: DownloadInfo[] = [];
    // ---- 候选 3：云端记录校验（token 非空且未确认过或元数据缺失）----
    const cloudCandidates: number[] = [];
    // F-172：gid→token 映射，云端校验通过后批量 gdata 补元数据用。
    const cloudCandidateTokens: Map<number, string> = new Map<number, string>();
    for (let i = 0; i < snapshot.length; i++) {
      const item = snapshot[i];
      if (item.token.length === 0) {
        // F-175：archiveUri 空不再直接跳过——迁移/清理留下的无文件无身份记录
        // 一样走标题搜索补云端身份，补上后变「等待中」（可重新下载），不再是死壳。
        if (item.cloudState === CLOUD_STATE_GONE && !this.forceMode) {
          continue;
        }
        // F-150c：纯本地记录一律走标题搜索。原 gid 探测路径（gid: 关键字搜索——
        // 站点不支持该语法，永远空结果；无 token 的 /g/{gid}/——必然 404）对
        // 「补身份」场景不可能成功，且 404 会被误判成云端已删（130 条误标 gone 的根因）。
        if (item.title.trim().length > 0) {
          if (!this.forceMode && item.cloudState === 'probed') {
            continue;
          }
          titleCandidates.push(item);
        }
      } else {
        const unverified = item.cloudState === undefined || item.cloudState.length === 0;
        const retry = item.cloudState === 'probed';
        // F-172（用户质问 3/5，17:54）：cloudState='ok' 只代表「上次确认过云端还在」，
        // 不代表元数据完整——真机A 上 116 条无 uploader/84 无 category+rating 的记录
        // 大多 cloudState='ok'，被这里排除后永远轮不到检测（用户被迫手动点一次详情
        // 才回写；391 全选 vs 匹配 290 的差值 101 正是这批）。元数据缺失必须重检。
        const metadataIncomplete = (item.uploader ?? '').length === 0 ||
          (item.category ?? 0) <= 0 || (item.rating ?? 0) <= 0;
        if (unverified || retry || metadataIncomplete) {
          cloudCandidates.push(item.gid);
          cloudCandidateTokens.set(item.gid, item.token);
        }
      }
    }

    const total = gidCandidates.length + titleCandidates.length + cloudCandidates.length;
    // F-151：候选定稿后建逐条清单，弹窗实时展示每条状态。
    this.initItemViews(gidCandidates, titleCandidates, cloudCandidates);
    let matched = 0;
    let cloudGone = 0;
    let unchanged = 0;
    let cloudOk = 0;
    let pendingNetwork = 0;
    let processed = 0;
    console.info('[DownloadMatch] single pass, candidates=' + gidCandidates.length.toString() +
      ' local + ' + titleCandidates.length.toString() + ' title + ' + cloudCandidates.length.toString() + ' cloud');
    if (total === 0) {
      const emptyReport = buildMatchReport(0, 0, 0, 0, 0, 1);
      AppStorage.setOrCreate<DownloadMatchReport>(DOWNLOAD_MATCH_REPORT_KEY, emptyReport);
      this.publish('done', 0, 0, 1, '');
      return;
    }
    // 哨兵：环境可信度检查（只约束 gone 降级，其他动作无破坏）。
    let downgradeAllowed = true;
    if (this.forceMode) {
      downgradeAllowed = await this.probeSentinel(client, site);
    }

    // ---- A. gid 探测：本地记录补云端身份 ----
    for (let i = 0; i < gidCandidates.length; i++) {
      if (this.stopRequested) {
        break;
      }
      processed++;
      this.publish('matching', processed, total, 1, 'local');
      this.markItemView(i, 'running');
      // F-139：每 10 条分段落盘——长时任务也可能被用户手动杀，已处理的进度不丢。
      if (processed % 10 === 0) {
        await ehDownloadStore.save(context);
      }
      const gid = gidCandidates[i];
      const probe = await DownloadMatchService.probeGalleryOnServer(client, site, gid);
      if (!probe.found) {
        if (probe.definitiveGone) {
          // F-150c：补哨兵守卫——环境不可信（哨兵失败）时绝不打 GONE。
          if (downgradeAllowed) {
            ehDownloadStore.setCloudState(gid, CLOUD_STATE_GONE);
          } else {
            ehDownloadStore.setCloudState(gid, 'probed');
          }
          this.markItemView(i, downgradeAllowed ? 'gone' : 'network');
          unchanged++;
        } else {
          ehDownloadStore.setCloudState(gid, 'probed');
          this.markItemView(i, 'network');
          unchanged++;
          pendingNetwork++;
        }
        continue;
      }
      const item = ehDownloadStore.getItemByGid(gid);
      if (item === undefined) {
        this.markItemView(i, 'ok');
        unchanged++;
        continue;
      }
      const tokenProbe = await this.fetchGalleryInfo(client, site, gid);
      if (tokenProbe === null) {
        ehDownloadStore.setCloudState(gid, 'probed');
        this.markItemView(i, 'network');
        unchanged++;
        pendingNetwork++;
        continue;
      }
      const pageCount = item.total > 0 ? item.total : item.pages;
      const outcome = ehDownloadStore.bindMatchedGallery(tokenProbe, item.archiveUri, pageCount,
        item.fileSize, item.time);
      if (outcome === 'added' || outcome === 'merged') {
        matched++;
      } else {
        unchanged++;
      }
      this.markItemView(i, 'ok');
    }

    // ---- B. 标题搜索：无 gid 本地记录 ----
    for (let i = 0; i < titleCandidates.length; i++) {
      if (this.stopRequested) {
        break;
      }
      processed++;
      this.publish('matching', processed, total, 1, 'local');
      this.markItemView(gidCandidates.length + i, 'running');
      // F-139：每 10 条分段落盘——长时任务也可能被用户手动杀，已处理的进度不丢。
      if (processed % 10 === 0) {
        await ehDownloadStore.save(context);
      }
      const localItem = titleCandidates[i];
      const titleOutcome = await this.matchLocalByTitle(client, site, localItem);
      if (titleOutcome === 'merged' || titleOutcome === 'added') {
        matched++;
        this.titleMatched++;
        this.markItemView(gidCandidates.length + i, 'ok');
      } else if (titleOutcome === 'network') {
        ehDownloadStore.setCloudState(localItem.gid, 'probed');
        unchanged++;
        pendingNetwork++;
        this.titleNetwork++;
        this.markItemView(gidCandidates.length + i, 'network');
        console.info('[TitleMatch] title="' + localItem.title + '" outcome=network');
      } else {
        ehDownloadStore.setCloudState(localItem.gid, 'probed');
        unchanged++;
        this.titleNone++;
        this.markItemView(gidCandidates.length + i, 'none');
        console.info('[TitleMatch] title="' + localItem.title + '" outcome=none');
      }
    }

    // ---- C. 云端校验：token 非空记录确认服务器上还在 ----
    const cloudBase = gidCandidates.length + titleCandidates.length;
    const confirmedGids: number[] = [];
    for (let i = 0; i < cloudCandidates.length; i++) {
      if (this.stopRequested) {
        break;
      }
      processed++;
      this.publish('matching', processed, total, 1, 'cloud');
      this.markItemView(cloudBase + i, 'running');
      // F-139：每 10 条分段落盘——长时任务也可能被用户手动杀，已处理的进度不丢。
      if (processed % 10 === 0) {
        await ehDownloadStore.save(context);
      }
      const gid = cloudCandidates[i];
      const probe = await DownloadMatchService.probeGalleryOnServer(client, site, gid);
      if (this.stopRequested) {
        break;
      }
      if (!probe.found) {
        if (probe.definitiveGone && this.forceMode) {
          // gone 二次探测：间隔 2 秒重探一次，两次都拿到决定性 404 且哨兵
          // 确认环境可信，才清云端身份（防假 404 误删，替代旧多轮确认）。
          let confirmed = false;
          if (downgradeAllowed) {
            await new Promise<void>((resolve: () => void) => {
              setTimeout(resolve, 2000);
            });
            const second = await DownloadMatchService.probeGalleryOnServer(client, site, gid);
            confirmed = !second.found && second.definitiveGone;
          }
          if (confirmed) {
            ehDownloadStore.setCloudState(gid, CLOUD_STATE_GONE);
            ehDownloadStore.clearCloudIdentity(gid);
            this.markItemView(cloudBase + i, 'gone');
            cloudGone++;
          } else {
            ehDownloadStore.setCloudState(gid, 'probed');
            this.markItemView(cloudBase + i, 'network');
            pendingNetwork++;
          }
        } else if (probe.definitiveGone) {
          ehDownloadStore.setCloudState(gid, 'probed');
          this.markItemView(cloudBase + i, 'network');
        } else {
          this.markItemView(cloudBase + i, 'network');
          pendingNetwork++;
        }
        continue;
      }
      // 云端还在：标 OK。报告计数与弹窗勾一一对应（F-172：云端校验成功计入
      // unchanged——用户实测第二轮 32 个勾报告却全 0，勾与计数脱节让人无法信报告）。
      // 元数据补全不再逐条拉详情（每条多一次网络往返是「卡在云端匹配」的根因）：
      // 启动元数据自愈（F-171）已统一批量补齐，详情打开时 onDetailLoaded 也会回写。
      ehDownloadStore.setCloudState(gid, 'ok');
      cloudOk++;
      this.markItemView(cloudBase + i, 'ok');
      confirmedGids.push(gid);
    }

    // F-172：本轮确认「云端还在」的记录批量 gdata 补元数据（25/批一次请求，
    // 比逐条拉详情快 25 倍——第三轮「卡在云端匹配」的根因就是逐条详情解析）。
    // 合并走 mergeGalleryApiMetadata 全字段，store 保守回填（只填缺失不覆盖），
    // 手动点详情回写的数据不会被刷掉。
    if (confirmedGids.length > 0) {
      const healed: DownloadInfo[] = [];
      const pageSize = 25;
      for (let start = 0; start < confirmedGids.length; start += pageSize) {
        if (this.stopRequested) {
          break;
        }
        const slice = confirmedGids.slice(start, Math.min(start + pageSize, confirmedGids.length));
        const gidlist: (number | string)[][] = [];
        for (let i = 0; i < slice.length; i++) {
          const token = cloudCandidateTokens.get(slice[i]) ?? '';
          gidlist.push(token.length > 0 ? [slice[i], token] : [slice[i]]);
        }
        try {
          const payload = JSON.stringify({ method: 'gdata', gidlist: gidlist, namespace: 1 });
          const response = await client.postJson(EhUrl.getApiUrl(site), payload, EhUrl.getReferer(site),
            EhUrl.getOrigin(site));
          if (response.statusCode >= 200 && response.statusCode < 300) {
            const healedBatch: DownloadInfo[] = [];
            for (let i = 0; i < slice.length; i++) {
              const original = snapshot.find((candidate: DownloadInfo) => candidate.gid === slice[i]);
              if (original !== undefined) {
                healedBatch.push(original);
              }
            }
            mergeGalleryApiMetadata(response.body, healedBatch);
            for (let i = 0; i < healedBatch.length; i++) {
              healed.push(healedBatch[i]);
            }
          }
          if (start + pageSize < confirmedGids.length) {
            await new Promise<void>((resolve: () => void) => {
              setTimeout(resolve, 1200);
            });
          }
        } catch (_error) {
          continue;
        }
      }
      ehDownloadStore.applyHealedMetadata(healed);
    }

    await ehDownloadStore.save(context);
    const report = buildMatchReport(total, matched, cloudGone, unchanged, pendingNetwork, 1, cloudOk);
    AppStorage.setOrCreate<DownloadMatchReport>(DOWNLOAD_MATCH_REPORT_KEY, report);
    this.publish('done', 0, 0, 1, '');

  }

  private async fetchGalleryInfo(client: EhHttpClient, site: GallerySite,
    gid: number): Promise<GalleryInfo | null> {
    const sites = gallerySiteCandidates(site);
    for (let i = 0; i < sites.length; i++) {
      try {
        const detailResult = await client.loadGalleryDetailByGid(gid, sites[i]);
        if (detailResult.ok && detailResult.detail !== null && detailResult.detail.token.length > 0) {
          return detailResult.detail;
        }
        if (detailResult.message.indexOf('Not found') >= 0) {
          return null;
        }
      } catch (error) {
        continue;
      }
    }
    return null;
  }

  // 标题匹配（F-135）：按记录标题做精确短语搜索，命中同标题画廊后补云端身份。
  // 返回 mergeImportedItem 的 outcome；'none' = 站点正常但搜不到，'network' = 网络失败。
  private async matchLocalByTitle(client: EhHttpClient, site: GallerySite,
    item: DownloadInfo): Promise<string> {
    const hit = await this.searchTitleHit(client, site, item.title, item.total > 0 ? item.total : item.pages);
    if (hit === 'none' || hit === 'network') {
      return hit;
    }
    // 拉完整详情补全元数据；detail 失败就用搜索结果本身（gid/token 齐全）。
    const detail = await this.fetchGalleryInfo(client, site, hit.gid);
    const gallery: GalleryInfo = detail !== null ? detail : hit;
    // 该 gid 已有记录（用户已从云端下载过一份）：删掉本地合成记录即完成合并，
    // 目录绑定不动云端那条。
    // F-158（用户定稿方案 A）：被删记录有自己独立的磁盘目录时**不能删**——
    // 目录绑定没有转移，图片会变孤儿被「清理冗余」清掉（实锤：真机A 匹配后
    // 8 条记录消失、目录成孤儿）。仅当被删记录无目录、或目录与已有记录
    // 相同时才合并；独立目录保留原记录（outcome=skipped，不进匹配统计）。
    if (ehDownloadStore.contains(gallery.gid)) {
      const existing = ehDownloadStore.getItemByGid(gallery.gid);
      const existingUri = existing !== undefined ? existing.archiveUri : '';
      if (item.archiveUri.length > 0 && existingUri !== item.archiveUri) {
        console.info('[TitleMatch] title="' + item.title + '" outcome=kept-separate(own-directory) gid=' +
          item.gid.toString() + ' existingGid=' + gallery.gid.toString());
        return 'skipped';
      }
      ehDownloadStore.removeGallery(item.gid);
      console.info('[TitleMatch] title="' + item.title + '" outcome=merged(dupe) gid=' +
        gallery.gid.toString());
      return 'merged';
    }
    const bindOutcome = ehDownloadStore.bindMatchedGallery(gallery, item.archiveUri, item.finished,
      item.fileSize, item.time);
    console.info('[TitleMatch] title="' + item.title + '" outcome=' + bindOutcome + ' gid=' +
      gallery.gid.toString());
    return bindOutcome;
  }

  // F-150e：标题智能匹配——多轮降级搜索 + 四特征评分。
  // 命中返回画廊；'network' = 所有站点网络失败；'none' = 站点正常但无同标题结果。
  private async searchTitleHit(client: EhHttpClient, site: GallerySite,
    rawTitle: string, localPages: number): Promise<GalleryInfo | 'none' | 'network'> {
    const local = extractTitleFeatures(rawTitle);
    if (local.core.length < 8) {
      return 'none';
    }
    const coreNorm = local.core;
    const phrases: string[] = [];
    const p40 = cutAtSpace(coreNorm, 40);
    const p25 = cutAtSpace(coreNorm, 25);
    phrases.push('"' + p40 + '"');
    if (local.language === 'chinese') {
      phrases.push('language:"chinese" "' + p40 + '"');
    }
    phrases.push('"' + p25 + '"');
    if (local.language !== '') {
      phrases.push('language:"' + local.language + '" "' + p25 + '"');
    }
    const sites = gallerySiteCandidates(site);
    let sawNormalResponse = false;
    for (let pi = 0; pi < phrases.length; pi++) {
      for (let i = 0; i < sites.length; i++) {
        if (this.stopRequested) {
          break;
        }
        await sleepMs(MATCH_REQUEST_GAP_MS);
        const builder = new ListUrlBuilder();
        builder.keyword = phrases[pi];
        let result: GalleryListLoadResult;
        try {
          result = await client.loadGalleryList(builder, sites[i], false, MATCH_PROBE_OPTIONS);
        } catch (error) {
          continue;
        }
        if (result.statusCode === 403) {
          // F-150j：403 = IP 封禁/禁止访问——立即停止整轮（继续打只会延长封禁），
          // 提示用户换节点或等待。
          AppStorage.setOrCreate<string>(MATCH_BANNED_FLAG_KEY,
            'IP 已被 e-hentai 临时封禁（请求过频或共享 IP 被封），约 25 分钟后自动解除；换 VPN 节点可立即恢复');
          this.stopRequested = true;
          return 'network';
        }
        if (!result.ok) {
          continue;
        }
        sawNormalResponse = true;
        let best: GalleryInfo | null = null;
        let bestScore = -999;
        for (let j = 0; j < result.galleries.length; j++) {
          const candidate = result.galleries[j];
          if (candidate.token.length === 0) {
            continue;
          }
          const cand = extractTitleFeatures(candidate.title);
          const match = compareTitleFeatures(local, cand, localPages, candidate.pages);
          if (match.ok && match.score > bestScore) {
            bestScore = match.score;
            best = candidate;
          }
        }
        if (best !== null) {
          return best;
        }
      }
      if (this.stopRequested) {
        break;
      }
    }
    return sawNormalResponse ? 'none' : 'network';
  }

  // F-136 只读复核：把已识别为本地的记录（token 空，含 gone/probed）全部按
  // 标题在云端搜索一遍，不修改任何记录。逐条结果落盘 + 汇总正确率，
  // 正确率 = found/(found+none)，网络失败不进分母。
  async verifyLocalTitles(context: common.UIAbilityContext,
    onProgress: (current: number, total: number, name: string) => void): Promise<string> {
    await ehDownloadStore.load(context);
    const snapshot = ehDownloadStore.getItems();
    const targets: DownloadInfo[] = [];
    for (let i = 0; i < snapshot.length; i++) {
      if (snapshot[i].token.length === 0 && snapshot[i].archiveUri.length > 0 &&
        snapshot[i].title.trim().length > 0) {
        targets.push(snapshot[i]);
      }
    }
    const client = new EhHttpClient();
    const site = this.currentSite();
    let found = 0;
    let none = 0;
    let network = 0;
    const lines: string[] = [];
    lines.push('F-136 本地标题云端复核 · ' + new Date().toISOString());
    lines.push('对象: token 为空的记录 ' + targets.length.toString() + ' 条（含被标记 gone 的）');
    lines.push('方法: 标题精确短语搜索（APP 搜索同管线），只读，不修改任何记录');
    for (let i = 0; i < targets.length; i++) {
      if (onProgress !== undefined) {
        onProgress(i + 1, targets.length, targets[i].title);
      }
      const item = targets[i];
      const hit = await this.searchTitleHit(client, site, item.title, item.total > 0 ? item.total : item.pages);
      if (hit === 'network') {
        network++;
        lines.push('[network] ' + item.title);
        console.info('[TitleVerify] ' + (i + 1).toString() + '/' + targets.length.toString() +
          ' network title="' + item.title + '"');
        continue;
      }
      if (hit === 'none') {
        none++;
        lines.push('[none   ] ' + item.title);
        console.info('[TitleVerify] ' + (i + 1).toString() + '/' + targets.length.toString() +
          ' none title="' + item.title + '"');
        continue;
      }
      found++;
      lines.push('[found  ] ' + item.title + '  -> gid=' + hit.gid.toString() +
        ' cloudTitle=' + hit.title);
      console.info('[TitleVerify] ' + (i + 1).toString() + '/' + targets.length.toString() +
        ' found gid=' + hit.gid.toString() + ' title="' + item.title + '"');
    }
    const decided = found + none;
    const accuracy = decided > 0 ? Math.round(found * 100 / decided) : -1;
    lines.push('');
    lines.push('汇总: 对象 ' + targets.length.toString() + ' · 云端存在 ' + found.toString() +
      ' · 确认不存在 ' + none.toString() + ' · 网络失败 ' + network.toString());
    lines.push('正确率: ' + (accuracy >= 0 ? accuracy.toString() + '%' : 'n/a') +
      '（found ' + found.toString() + ' / 有效判定 ' + decided.toString() + '，网络失败不计入）');
    // 明细落盘：hdc 可拉取作为报告证据。
    const stamp = new Date().toISOString().replace(/[-:T]/g, '').substring(0, 14);
    const reportPath = context.filesDir + '/title_verify_' + stamp + '.txt';
    const file = fs.openSync(reportPath, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
    try {
      fs.writeSync(file.fd, lines.join('\n'));
    } finally {
      fs.closeSync(file.fd);
    }
    console.info('[TitleVerify] SUMMARY: total=' + targets.length.toString() + ' found=' + found.toString() +
      ' none=' + none.toString() + ' network=' + network.toString() + ' accuracy=' +
      (accuracy >= 0 ? accuracy.toString() + '%' : 'n/a') + ' report=' + reportPath);
    return lines.join('\n');
  }

  private currentSite(): GallerySite {
    const value = AppStorage.get<number>('currentGallerySiteIndex') ?? 0;
    return value === 1 ? GallerySite.Ex : GallerySite.E;
  }
}

export const downloadMatchService: DownloadMatchService = new DownloadMatchService();
