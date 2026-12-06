// F-178：下载节流与封禁退避。
// 上一轮批量下载以约 1.1 页/秒跑了 17 分钟后被 e-hentai 限速封禁，
// 封禁期间队列里剩下的 361 条「刚启动就被拒」，秒标失败——队列被烧空，
// 已下好的文件不受影响，但进度全停。这里做两件事：
// 1) 全局节流：任意两次页面请求之间保持最小间隔；
// 2) 封禁退避：检出封禁页后暂停全部 worker 到解封时刻，并把间隔拉大，
//    连续成功若干次后再缓慢收回，避免反复撞墙。
const PACING_START_INTERVAL_MS: number = 1500;
const PACING_MIN_INTERVAL_MS: number = 1200;
const PACING_MAX_INTERVAL_MS: number = 6000;
const PACING_RELAX_EVERY_SUCCESS: number = 200;
const PACING_PAUSE_MARGIN_MS: number = 15000;

export class DownloadPacingGuard {
  private intervalMs: number = PACING_START_INTERVAL_MS;
  private lastStartAt: number = 0;
  private pausedUntil: number = 0;
  private successSinceRelax: number = 0;
  private banCount: number = 0;

  currentIntervalMs(): number {
    return this.intervalMs;
  }

  isPaused(): boolean {
    return Date.now() < this.pausedUntil;
  }

  pauseRemainingMs(): number {
    return Math.max(0, this.pausedUntil - Date.now());
  }

  totalBans(): number {
    return this.banCount;
  }

  // 封禁页里能读到剩余时间时按实际时长暂停，读不到就按 45 分钟保守处理。
  noteBan(seconds: number): void {
    const safeSeconds: number = seconds > 0 ? seconds : 45 * 60;
    const until: number = Date.now() + safeSeconds * 1000 + PACING_PAUSE_MARGIN_MS;
    if (until > this.pausedUntil) {
      this.pausedUntil = until;
    }
    this.banCount++;
    this.intervalMs = Math.min(PACING_MAX_INTERVAL_MS, Math.round(this.intervalMs * 1.5));
    this.successSinceRelax = 0;
    console.info('[Pacing] ban detected, pause ' + safeSeconds.toString() + 's, interval=' +
      this.intervalMs.toString());
  }

  noteSuccess(): void {
    this.successSinceRelax++;
    if (this.successSinceRelax >= PACING_RELAX_EVERY_SUCCESS &&
      this.intervalMs > PACING_MIN_INTERVAL_MS) {
      this.successSinceRelax = 0;
      this.intervalMs = Math.max(PACING_MIN_INTERVAL_MS, Math.round(this.intervalMs * 0.85));
      console.info('[Pacing] relax interval=' + this.intervalMs.toString());
    }
  }

  // 每次页面请求前调用：先等解封，再保证与其他页面请求的间隔。
  async waitTurn(): Promise<void> {
    while (true) {
      const now: number = Date.now();
      if (now < this.pausedUntil) {
        const sleepMs: number = Math.min(this.pausedUntil - now, 5000);
        await sleep(sleepMs);
        continue;
      }
      const waitMs: number = this.intervalMs - (now - this.lastStartAt);
      if (waitMs > 0) {
        await sleep(waitMs);
        continue;
      }
      this.lastStartAt = Date.now();
      return;
    }
  }
}

function sleep(ms: number): Promise<void> {
  return new Promise<void>((resolve: () => void) => {
    setTimeout(resolve, ms);
  });
}

export const downloadPacingGuard: DownloadPacingGuard = new DownloadPacingGuard();

// 从封禁页原文里解析剩余时长：「expires in 44 minutes and 46 seconds」/「expires in 52 seconds」
export function banSecondsFromBody(body: string): number {
  if (body.indexOf('temporarily banned') < 0) {
    return -1;
  }
  const minutes = /(\d+)\s*minute/.exec(body);
  const seconds = /(\d+)\s*second/.exec(body);
  let total: number = 0;
  if (minutes !== null) {
    total += Number.parseInt(minutes[1], 10) * 60;
  }
  if (seconds !== null) {
    total += Number.parseInt(seconds[1], 10);
  }
  return total > 0 ? total : 0;
}
