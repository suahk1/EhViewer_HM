import { fileIo as fs } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { EhHttpClient } from './EhHttpClient';
import { EhUrl } from './EhUrl';
import { GallerySite } from '../model/GalleryModels';
import { ehDownloadStore, DownloadInfo } from './EhDownloadStore';
import { mergeGalleryApiMetadata } from './GalleryApiParser';

// F-167：换机导入后缩略图自愈。备份里的 thumb 字段是旧设备沙箱内的本地路径
// （files/local_thumbs/{gid}），新设备上文件不存在 → 列表/详情封面全黑。
// 按 gid+token 走 ehapi gdata 批量拿云端 thumb_url 直接写回记录
// （列表卡片对 http URL 自带网络缩略图管线，无需重建本地缓存）。
interface GdataEntry {
  gid?: number;
  thumb?: string;
}

interface GdataResponse {
  gmetadata?: GdataEntry[];
}

const HEAL_BATCH_SIZE: number = 25;

function fileExists(path: string): boolean {
  try {
    return fs.accessSync(path);
  } catch (_error) {
    return false;
  }
}
const HEAL_BATCH_DELAY_MS: number = 1200;

// F-205：页数全量核对（394 条 → 16 批 gdata，限速 1.2s/批，约 25 秒）每进程只跑一次。
// 上一版每次下载页挂载都跑：启动阶段组件连挂 3 次 → 三轮核对并发，48 个请求同时在线，
// 且每轮都把 265 条记录写回 + 落盘。页数是慢变量，冷启动核一次已足够；
// 需要立刻重核的入口（导入备份后）传 force 绕过。
let pageAuditDoneThisSession: boolean = false;

export function resetSessionPageAudit(): void {
  pageAuditDoneThisSession = false;
}

export async function healMissingThumbnailUrls(context: common.UIAbilityContext, site: GallerySite,
  client: EhHttpClient, force: boolean = false): Promise<number> {
  await ehDownloadStore.ensureLoaded(context);
  const items: DownloadInfo[] = ehDownloadStore.getItems();
  // F-171：扫描条件从「thumb 断链」扩展到「任何关键元数据缺失」——
  // thumb 断链（黑封面）/uploader 空（未知作者）/category 或 rating 缺失（列表显示未知）。
  // 有 token 才能走 ehapi 补全；无 token 的 30 条保持现状（列表排序聚底可接受）。
  const broken: DownloadInfo[] = [];
  for (let i = 0; i < items.length; i++) {
    const item = items[i];
    const t = item.thumb ?? '';
    const thumbBroken = t.length === 0 || (t.startsWith('/') && !fileExists(t));
    const uploaderMissing = (item.uploader ?? '').length === 0;
    const categoryMissing = (item.category ?? 0) <= 0;
    const ratingMissing = (item.rating ?? 0) <= 0;
    if ((thumbBroken || uploaderMissing || categoryMissing || ratingMissing) && (item.token ?? '').length > 0) {
      broken.push(item);
    }
  }
  console.info('[ThumbnailHeal] scan done broken=' + broken.length.toString() + '/' + items.length.toString());
  // F-173：页数核对——total 被历史 bug 改小（几十页变几页）的记录没有任何
  // 元数据缺失特征，上面的扫描条件抓不到它们。只要存在有 token 的记录，
  // 全量跑一遍 gdata 页数核对（16 批约 25 秒），filecount>total 的直接修复
  // （applyHealedMetadata 只升不降）。没有差异时 applyHealedMetadata 返回 0，
  // 不触发 save，日常启动无额外落盘。
  const auditCandidates: DownloadInfo[] = [];
  for (let i = 0; i < items.length; i++) {
    if ((items[i].token ?? '').length > 0) {
      auditCandidates.push(items[i]);
    }
  }
  if (auditCandidates.length > 0 && (force || !pageAuditDoneThisSession)) {
    pageAuditDoneThisSession = true;
    let auditAppliedTotal = 0;
    for (let start = 0; start < auditCandidates.length; start += HEAL_BATCH_SIZE) {
      const auditBatch = auditCandidates.slice(start, Math.min(start + HEAL_BATCH_SIZE, auditCandidates.length));
      const auditGidlist: (number | string)[][] = [];
      for (let i = 0; i < auditBatch.length; i++) {
        auditGidlist.push([auditBatch[i].gid, auditBatch[i].token]);
      }
      try {
        const auditPayload = JSON.stringify({ method: 'gdata', gidlist: auditGidlist, namespace: 1 });
        const auditResponse = await client.postJson(EhUrl.getApiUrl(site), auditPayload, EhUrl.getReferer(site),
          EhUrl.getOrigin(site));
        if (auditResponse.statusCode >= 200 && auditResponse.statusCode < 300) {
          mergeGalleryApiMetadata(auditResponse.body, auditBatch);
          auditAppliedTotal += ehDownloadStore.applyHealedMetadata(auditBatch);
        }
        if (start + HEAL_BATCH_SIZE < auditCandidates.length) {
          await new Promise<void>((resolve: () => void) => {
            setTimeout(() => {
              resolve();
            }, HEAL_BATCH_DELAY_MS);
          });
        }
      } catch (_auditError) {
        continue;
      }
    }
    console.info('[ThumbnailHeal] page audit applied=' + auditAppliedTotal.toString() +
      '/' + auditCandidates.length.toString());
    if (auditAppliedTotal > 0) {
      await ehDownloadStore.save(context);
      return auditAppliedTotal;
    }
  }
  if (broken.length === 0) {
    return 0;
  }
  let healed = 0;
  const client2 = client;
  for (let start = 0; start < broken.length; start += HEAL_BATCH_SIZE) {
    const batch = broken.slice(start, Math.min(start + HEAL_BATCH_SIZE, broken.length));
    const gidlist: (number | string)[][] = [];
    for (let i = 0; i < batch.length; i++) {
      gidlist.push([batch[i].gid, batch[i].token]);
    }
    try {
      const payload = JSON.stringify({ method: 'gdata', gidlist: gidlist, namespace: 1 });
      const response = await client2.postJson(EhUrl.getApiUrl(site), payload, EhUrl.getReferer(site),
        EhUrl.getOrigin(site));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        console.info('[ThumbnailHeal] batch http ' + response.statusCode.toString());
        continue;
      }
      // F-171：全字段合并——复用列表解析的 mergeGalleryApiMetadata（title/category/
      // thumb/uploader/posted/rating/titleJpn 一次填满副本），再把副本写回 store。
      mergeGalleryApiMetadata(response.body, batch);
      const applied = ehDownloadStore.applyHealedMetadata(batch);
      healed += applied;
      console.info('[ThumbnailHeal] batch applied=' + applied.toString() + ' requested=' + batch.length.toString());
      // ehapi 限速：连批之间 1.2 秒，避免触发封禁（记忆红线：过频封 IP 25 分钟）。
      if (start + HEAL_BATCH_SIZE < broken.length) {
        await new Promise<void>((resolve: () => void) => {
          setTimeout(() => {
            resolve();
          }, HEAL_BATCH_DELAY_MS);
        });
      }
    } catch (batchError) {
      console.info('[ThumbnailHeal] batch exception: ' + String(batchError));
      continue;
    }
  }
  if (healed > 0) {
    await ehDownloadStore.save(context);
  }
  return healed;
}
