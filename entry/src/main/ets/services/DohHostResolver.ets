import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { acquireHttpRequest, retireHttpRequest } from './HttpRequestLifecycle';

// F-179：用 DoH（IP 直连）拿真实 A 记录，绕开被投毒的系统 DNS。
// 关键点：请求本体直接打到 DoH 服务器的 IP 上（1.1.1.1 / 8.8.8.8 / 9.9.9.9），
// 不经过任何域名解析，因此投毒中间设备没有下手的机会；
// SNI 阻断针对的是 e-hentai/exhentai 域名，与这些 DoH 服务器无关。
const DOH_ENDPOINTS: string[] = [
  'https://1.1.1.1/dns-query',
  'https://8.8.8.8/dns-query',
  'https://9.9.9.9/dns-query'
];

const DOH_TIMEOUT_MS: number = 6000;
const DOH_CACHE_TTL_MS: number = 10 * 60 * 1000;
// 失败冷却：网络受限时 DoH 必然超时（单次 6s × 3 个 endpoint）。
// 不做冷却的话，列表里每一张图都会各打一遍，25 张图就是 75 个并发 native 请求，
// 既拖慢出图、又把网络线程压到极限（本次 SIGSEGV 就发生在 OS_NET_HttpWork）。
//
// 60 秒太短：网络环境不变时冷却一过必然又全灭，等于每分钟给首图白送一次 6 秒等待。
// 实测华为路由器这条线路上 1.1.1.1 / 8.8.8.8 / 9.9.9.9 的 443 全不通（PC 侧 curl
// 三个端点均超时、TLS 未建立），属于长时间稳定的封锁，冷却拉到 10 分钟。
const DOH_FAIL_COOLDOWN_MS: number = 10 * 60 * 1000;
// 全端点同时失败时置位：告诉上层「这条网络没有 DoH」，别再让每个请求都先试一遍。
const DOH_GLOBAL_COOLDOWN_MS: number = 10 * 60 * 1000;

interface DohAnswerEntry {
  type?: number;
  data?: string;
}

interface DohJsonResponse {
  Status?: number;
  Answer?: DohAnswerEntry[];
}

interface DohCacheEntry {
  host: string;
  ips: string[];
  at: number;
}

const dohCache: Map<string, DohCacheEntry> = new Map<string, DohCacheEntry>();
// 同一 host 失败后的冷却时间点；以及同一 host 正在进行的查询（并发去重）。
const dohFailAt: Map<string, number> = new Map<string, number>();
const dohInflight: Map<string, Promise<string[]>> = new Map<string, Promise<string[]>>();
// 全端点失败的时间点（0 表示没失败过）。上层据此直接放弃 DoH。
let dohGlobalFailAt: number = 0;

// 这条网络当前是否没有可用的 DoH（全端点都打不通且在冷却期内）。
// 上层拿到 true 时不要把 dnsOverHttps 塞进请求选项——否则 Network Kit 会先做一次
// 注定失败的 DoH 解析，图片才回退系统 DNS，每张图白等一轮。
export function isDohGloballyUnavailable(): boolean {
  return dohGlobalFailAt > 0 && Date.now() - dohGlobalFailAt < DOH_GLOBAL_COOLDOWN_MS;
}

function isIpv4(value: string): boolean {
  return /^\d{1,3}(\.\d{1,3}){3}$/.test(value);
}

function parseDohJson(body: string): string[] {
  const ips: string[] = [];
  try {
    const parsed = JSON.parse(body) as DohJsonResponse;
    if (parsed.Answer === undefined) {
      return ips;
    }
    for (let i = 0; i < parsed.Answer.length; i++) {
      const entry = parsed.Answer[i];
      const data = entry.data ?? '';
      if (isIpv4(data) && ips.indexOf(data) < 0) {
        ips.push(data);
      }
    }
  } catch (error) {
  }
  return ips;
}

async function queryOneEndpoint(endpoint: string, host: string): Promise<string[]> {
  const url = endpoint + '?name=' + encodeURIComponent(host) + '&type=A';
  // 走统一的生命周期管理：DoH 在 SNI 阻断网络下必然频繁超时，
  // 以前这里 finally 里直接 destroy()，句柄会在 native curl 线程收尾前被释放，
  // 与 HttpRequestLifecycle 里记录过的 socket dispatch 竞态同源（表现为 SIGSEGV）。
  const request = acquireHttpRequest();
  try {
    const response = await request.request(url, {
      method: http.RequestMethod.GET,
      header: {
        'accept': 'application/dns-json'
      },
      connectTimeout: DOH_TIMEOUT_MS,
      readTimeout: DOH_TIMEOUT_MS,
      expectDataType: http.HttpDataType.STRING,
      usingCache: false
    });
    if (response.responseCode >= 200 && response.responseCode < 300 &&
      typeof response.result === 'string') {
      return parseDohJson(response.result as string);
    }
    return [];
  } catch (error) {
    return [];
  } finally {
    retireHttpRequest(request);
  }
}

// 依次尝试多个 DoH 服务器，第一个拿到 A 记录的即返回；全部失败返回空数组。
async function queryAllEndpoints(host: string): Promise<string[]> {
  // 并发打三个端点：串行时全灭要 3 × 6s = 18s，首屏图全卡在这条链上。
  // queryOneEndpoint 内部已 catch，不会 reject，Promise.all 最坏 6s。
  const tasks: Promise<string[]>[] = [];
  for (let i = 0; i < DOH_ENDPOINTS.length; i++) {
    tasks.push(queryOneEndpoint(DOH_ENDPOINTS[i], host));
  }
  let results: string[][] = [];
  try {
    results = await Promise.all(tasks);
  } catch (error) {
    return [];
  }
  for (let i = 0; i < results.length; i++) {
    if (results[i].length > 0) {
      return results[i];
    }
  }
  return [];
}

export async function resolveHostViaDoh(host: string): Promise<string[]> {
  const cached = dohCache.get(host);
  if (cached !== undefined && Date.now() - cached.at < DOH_CACHE_TTL_MS) {
    return cached.ips;
  }
  // 刚失败过：冷却期内直接认命，交给系统 DNS/直连兜底，不再重复打 DoH。
  const failedAt = dohFailAt.get(host);
  if (failedAt !== undefined && Date.now() - failedAt < DOH_FAIL_COOLDOWN_MS) {
    return [];
  }
  // 全端点已判定不可用：本 host 也不必再撞一次。
  if (isDohGloballyUnavailable()) {
    return [];
  }
  // 同一 host 并发查询只发一次：图片列表会同时问同一个域名的几十张图。
  const inflight = dohInflight.get(host);
  if (inflight !== undefined) {
    return inflight;
  }
  const task = queryAllEndpoints(host);
  dohInflight.set(host, task);
  try {
    const ips = await task;
    if (ips.length > 0) {
      dohCache.set(host, { host: host, ips: ips, at: Date.now() });
      dohFailAt.delete(host);
      dohGlobalFailAt = 0;
    } else {
      dohFailAt.set(host, Date.now());
      dohGlobalFailAt = Date.now();
    }
    return ips;
  } finally {
    dohInflight.delete(host);
  }
}

export function cachedDohIps(host: string): string[] {
  const cached = dohCache.get(host);
  return cached === undefined ? [] : cached.ips;
}

export function invalidateDohCache(): void {
  dohCache.clear();
  dohFailAt.clear();
  dohGlobalFailAt = 0;
}
