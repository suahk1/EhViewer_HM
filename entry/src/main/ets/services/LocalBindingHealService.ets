import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { DownloadInfo, DownloadState, ehDownloadStore } from './EhDownloadStore';
import { ehDownloadFileStore } from './EhDownloadFileStore';
import { ensureLocalThumbnail } from './LocalFolderImportService';

// F-176：下载记录 ↔ 本地目录绑定自愈。
// 背景：导出备份时 archiveUri（设备绝对路径）会被剥掉，重新绑定原本只发生在
// 「导入」和「重新匹配的对账」两个入口。换机、重装、只导入不绑定之后，
// 记录上的 archiveUri 一律为空，而显示层判定「本地有没有文件」只看 archiveUri，
// 于是整批「图片明明在下载根里」的记录被判成文件缺失——用户看到的就是
// 「本地文件全丢了」。
// 这里在下载页挂载后做一遍纯本地核对：目录按 gid 前缀/标题身份解析，
// 找到就写回 archiveUri 并按目录实际页数归位，不联网、不删文件。
const HEAL_YIELD_EVERY: number = 25;

function dirExists(path: string): boolean {
  if (path.length === 0) {
    return false;
  }
  try {
    return fs.accessSync(path) && fs.statSync(path).isDirectory();
  } catch (_error) {
    return false;
  }
}

function yieldToUi(): Promise<void> {
  return new Promise<void>((resolve: () => void) => {
    setTimeout(resolve, 0);
  });
}

// 目录名自带真实 gid 前缀（"3322121-标题"）时，这条目录的归属是硬身份。
function directoryGid(path: string): number {
  if (path.length === 0) {
    return 0;
  }
  const base: string = path.substring(path.lastIndexOf('/') + 1);
  const match = /^(\d{4,})[-_\s]/.exec(base);
  if (match === null) {
    return 0;
  }
  const gid = Number.parseInt(match[1], 10);
  return Number.isNaN(gid) ? 0 : gid;
}

// 60 秒内重复调用直接跳过：启动一次 + 下载页挂载一次会连跑两遍，
// 两遍都是几百次文件系统调用，页面打开就卡。
const HEAL_MIN_INTERVAL_MS: number = 60000;
let lastHealFinishedAt: number = 0;
let lastHealElapsedMs: number = 0;

export function lastHealElapsedText(): string {
  return lastHealElapsedMs.toString() + 'ms';
}

export async function healLocalDirectoryBindings(context: common.UIAbilityContext): Promise<number> {
  const now = Date.now();
  if (now - lastHealFinishedAt < HEAL_MIN_INTERVAL_MS) {
    return 0;
  }
  const startedAt = now;
  const result = await healLocalDirectoryBindingsInner(context);
  lastHealFinishedAt = Date.now();
  lastHealElapsedMs = lastHealFinishedAt - startedAt;
  console.info('[LocalBindingHeal] done healed=' + result.toString() +
    ' elapsed=' + lastHealElapsedMs.toString() + 'ms');
  return result;
}

async function healLocalDirectoryBindingsInner(context: common.UIAbilityContext): Promise<number> {
  await ehDownloadStore.ensureLoaded(context);
  const snapshot: DownloadInfo[] = ehDownloadStore.getItems().slice();
  let healed: number = 0;
  // F-181：同一目录只能有一个"主人"。上一版自愈只按 gid/标题各自解析，
  // 三条记录（1405866 / 4023670 / 2768425）被标题匹配绑到了别人的目录上，
  // 结果两条记录共享一份图片、页数对不上。
  // 规则：目录名里的 gid 前缀 = 硬身份，先认领；其他人不得再绑这份目录；
  // 已被误绑到别人目录的记录先解绑。
  const claimedBy: Map<string, number> = new Map<string, number>();
  for (let c = 0; c < snapshot.length; c++) {
    const owner = snapshot[c];
    const dir = owner.archiveUri ?? '';
    if (dir.length > 0 && directoryGid(dir) > 0 && directoryGid(dir) === owner.gid) {
      claimedBy.set(dir, owner.gid);
    }
  }
  for (let i = 0; i < snapshot.length; i++) {
    const item = snapshot[i];
    const current: string = item.archiveUri ?? '';
    const currentOwner = claimedBy.get(current);
    if (currentOwner !== undefined && currentOwner !== item.gid) {
      // 绑在别人的目录上：解绑，交给下一轮按自己的 gid/标题重新找。
      ehDownloadStore.clearArchiveUri(item.gid);
      console.info('[LocalBindingHeal] release shared dir gid=' + item.gid.toString() +
        ' owner=' + currentOwner.toString());
      healed++;
      continue;
    }
    // 已绑定且目录还在：不再重绑，但要把进度按目录真实图片数补正。
    // F-201：备份恢复会把旧设备的 finished 带回来（比实际少），表现为「已下载 3/207」
    // 甚至「失败」；这里只向上校准，不降级、不删记录。
    if (dirExists(current)) {
      const boundImages: number = ehDownloadFileStore.listPageImagesInDirectory(current).length;
      const boundPages: number = item.total > 0 ? item.total : item.pages;
      if (boundImages > 0 && boundImages > item.finished) {
        ehDownloadStore.calibrateFinishedCount(item.gid, boundPages > 0 && boundImages > boundPages ?
          boundPages : boundImages);
        if (boundPages > 0 && boundImages >= boundPages) {
          ehDownloadStore.setState(item.gid, DownloadState.Finish);
        }
        healed++;
      }
      continue;
    }
    const resolved: string = ehDownloadFileStore.resolveLocalDirectoryFast(context, item.gid, item.title, current);
    if (resolved.length === 0 || resolved === current) {
      continue;
    }
    // F-182：归属与 gid 判定必须放在「数目录图片」之前。
    // 上一版先 listPageImagesInDirectory 再判归属，300 条无目录记录几乎都能按标题
    // 命中别人的目录，于是打开下载页要跑几百次目录全扫描——页面卡死几十秒。
    const base: string = resolved.substring(resolved.lastIndexOf('/') + 1);
    const gidMatched: boolean = item.gid > 0 && base.startsWith(item.gid.toString() + '-');
    const otherOwner = claimedBy.get(resolved);
    if (otherOwner !== undefined && otherOwner !== item.gid) {
      continue;
    }
    if (gidMatched) {
      claimedBy.set(resolved, item.gid);
    }
    // 按目录里真实的图片数归位页数：换机导入的 finished 可能是旧设备中断值，
    // 不校准会出现「已下载 3/207」这种自相矛盾的显示。
    const images: number = ehDownloadFileStore.listPageImagesInDirectory(resolved).length;
    const pages: number = item.total > 0 ? item.total : item.pages;
    // 只靠标题认回来的目录要防撞车（同作品不同语种版本标题一致）：目录页数
    // 远少于记录页数说明不是同一本，宁可不动也不能把 A 绑到 B 上。
    // gid 前缀能对上的目录是硬身份，不做这条限制（记录页数本身可能被历史 bug 改小）。
    // F-185：本地图册（无 token）没有云端来源，目录就是唯一实体——页数对不上也
    // 必须绑，否则整本掉进「文件缺失」，本地模式直接消失（真机A 实测）。
    const localOnlyItem = (item.token ?? '').length === 0;
    if (!localOnlyItem && !gidMatched && pages > 0 && images > 0 && images < pages &&
      (pages - images) > Math.max(2, Math.floor(pages * 0.2))) {
      console.info('[LocalBindingHeal] title match rejected gid=' + item.gid.toString() +
        ' record=' + pages.toString() + ' dir=' + images.toString());
      continue;
    }
    ehDownloadStore.setStorage(item.gid, resolved, item.fileSize);
    if (pages > 0 && images > 0) {
      ehDownloadStore.calibrateFinishedCount(item.gid, images > pages ? pages : images);
      if (images < pages) {
        ehDownloadStore.setState(item.gid, DownloadState.Failed);
      }
    } else if (images > 0) {
      ehDownloadStore.setProgress(item.gid, images, images, images);
      ehDownloadStore.setState(item.gid, DownloadState.Finish);
    }
    healed++;
    if (healed % HEAL_YIELD_EVERY === 0) {
      await yieldToUi();
    }
  }
  if (healed > 0) {
    await ehDownloadStore.save(context);
  }
  console.info('[LocalBindingHeal] healed=' + healed.toString() + '/' + snapshot.length.toString());
  // F-184：有目录的记录一律用沙箱内首图当封面。之前云端 thumb 覆盖了本地封面，
  // 卡片走网络 → 网络抖就永远转圈；点开详情重新生成本地封面才恢复。
  let covers = 0;
  const all = ehDownloadStore.getItems();
  for (let i = 0; i < all.length; i++) {
    const item = all[i];
    const dir = item.archiveUri ?? '';
    if (!dirExists(dir)) {
      continue;
    }
    const thumb = item.thumb ?? '';
    if (thumb.startsWith('/')) {
      try {
        if (fs.accessSync(thumb)) {
          continue;
        }
      } catch (_error) {
      }
    }
    const local = ensureLocalThumbnail(context, dir, item.title);
    if (local.length > 0 && ehDownloadStore.setThumb(item.gid, local)) {
      covers++;
    }
  }
  if (covers > 0) {
    await ehDownloadStore.save(context);
    console.info('[LocalBindingHeal] covers repaired=' + covers.toString());
  }
  return healed;
}
