import { common } from '@kit.AbilityKit';
import { zlib } from '@kit.BasicServicesKit';
import { fileIo as fs, storageStatistics } from '@kit.CoreFileKit';
import { GalleryInfo, GallerySite } from '../model/GalleryModels';
import { ehDownloadFileStore, RestoredDownloadGallery } from './EhDownloadFileStore';
import { DownloadState, ehDownloadStore } from './EhDownloadStore';
import { ehHistoryStore } from './EhHistoryStore';
import { ehCookieStore } from './EhCookieStore';
import { EhHttpClient, GalleryListLoadResult } from './EhHttpClient';
import { ListUrlBuilder } from './EhUrl';
import { rebuildRestoredDownloadMetadata } from './DownloadMetadataRestore';
import { zipHasUnsafeEntry } from './ZipEntrySafety';
import { gallerySiteCandidates } from './EhUrl';
import { appKeepAlive } from './AppKeepAlive';
import {
  directoryModifiedTimeMs,
  ensureDirectory,
  exists,
  isDirectory
} from '../shared/FileUtils';
import { DOWNLOAD_PAGE_PROGRESS_SCALE } from '../shared/DownloadLimits';

const ZIP_EXTENSION: string = '.zip';
const MAX_METADATA_SEARCH_DEPTH: number = 5;
const MAX_ZIP_UNCOMPRESSED_BYTES: number = 16 * 1024 * 1024 * 1024;

// 最近一次 ZIP 导入因空间不足放弃时的缺口字节数（需要 - 可用）；成功路径重置为 0。
// 不放进返回值：函数返回类型是 RestoredDownloadGallery[]，ArkTS 严格类型不允许塞别的对象。
let lastZipImportShortageBytes: number = 0;
// 最近一次导入是否因压缩包含越界路径被拒绝。
let zipImportUnsafe: boolean = false;

export function lastZipImportShortage(): number {
  return lastZipImportShortageBytes;
}

export function lastZipImportUnsafe(): boolean {
  return zipImportUnsafe;
}

export interface DownloadZipImportResult {
  found: number;
  processed: number;
  skipped: number;
  processedPaths: string[];
  importedGalleries: RestoredDownloadGallery[];
}

export async function importPublicDownloadArchives(context: common.UIAbilityContext, site: GallerySite,
  selectedPaths?: string[], seedGallery?: GalleryInfo): Promise<DownloadZipImportResult> {
  const paths = selectedPaths === undefined ? listPublicZipFiles(context) : filterZipFiles(selectedPaths);
  const result: DownloadZipImportResult = {
    found: paths.length,
    processed: 0,
    skipped: 0,
    processedPaths: [],
    importedGalleries: []
  };
  if (paths.length <= 0) {
    return result;
  }

  await ehCookieStore.ensureLoaded(context);
  await ehHistoryStore.ensureLoaded(context);
  const client = new EhHttpClient();
  for (let i = 0; i < paths.length; i++) {
    const imported = await importOneArchive(context, paths[i], site, client, seedGallery);
    if (imported.length <= 0) {
      result.skipped++;
      continue;
    }
    result.processed++;
    result.processedPaths.push(paths[i]);
    appendUniqueRestored(result.importedGalleries, imported);
  }
  return result;
}

// 解包结果的统一入库：补元数据 → 写记录/状态/进度/目录 → 落盘。
// 原来这段逻辑在已删除的扫描登记循环里，ZIP 入口与单包导入共用。
async function registerImportedGalleries(context: common.UIAbilityContext,
  galleries: RestoredDownloadGallery[], site: GallerySite): Promise<number> {
  if (galleries.length <= 0) {
    return 0;
  }
  await rebuildRestoredDownloadMetadata(context, galleries, site);
  let restored = 0;
  for (let i = 0; i < galleries.length; i++) {
    const imported = galleries[i];
    const item = ehDownloadStore.addGallery(imported.gallery, '', directoryModifiedTimeMs(imported.directory));
    if (item === null) {
      continue;
    }
    const total = Math.max(imported.total, imported.finished);
    ehDownloadStore.setState(item.gid, total > 0 && imported.finished >= total ?
      DownloadState.Finish : DownloadState.None);
    ehDownloadStore.setProgress(item.gid, imported.finished, total,
      imported.finished * DOWNLOAD_PAGE_PROGRESS_SCALE);
    ehDownloadStore.setStorage(item.gid, imported.directory, imported.fileSize);
    restored++;
  }
  await ehDownloadStore.save(context);
  return restored;
}

export async function importDownloadedArchiveAndRegister(context: common.UIAbilityContext, zipPath: string,
  site: GallerySite, gallery: GalleryInfo): Promise<number> {
  const result = await importPublicDownloadArchives(context, site, [zipPath], gallery);
  return await registerImportedGalleries(context, result.importedGalleries, site);
}

// 手动指定文件夹：扫该文件夹顶层的 *.zip（不递归），解包后入库。
// F-134 起这是 ZIP 导入唯一入口（原「默认扫下载根上一级」的路径已删——
// 用户要求点进去必须显式选文件夹，不做任何无确认的自动扫描）。
export async function importZipArchivesFromFolder(context: common.UIAbilityContext, site: GallerySite,
  folderPath: string): Promise<DownloadZipImportResult> {
  const paths = listZipFilesInFolder(folderPath);
  if (paths.length <= 0) {
    return emptyZipImportResult();
  }
  await appKeepAlive.acquire(context);
  try {
    const result = await importPublicDownloadArchives(context, site, paths);
    await registerImportedGalleries(context, result.importedGalleries, site);
    return result;
  } finally {
    await appKeepAlive.release();
  }
}

function listZipFilesInFolder(folderPath: string): string[] {
  if (folderPath.length === 0) {
    return [];
  }
  try {
    const names = fs.listFileSync(folderPath);
    const paths: string[] = [];
    for (let i = 0; i < names.length; i++) {
      const path = folderPath + '/' + names[i];
      if (names[i].toLowerCase().endsWith(ZIP_EXTENSION) && !isDirectory(path)) {
        paths.push(path);
      }
    }
    paths.sort();
    return paths;
  } catch (error) {
    return [];
  }
}

function emptyZipImportResult(): DownloadZipImportResult {
  return {
    found: 0,
    processed: 0,
    skipped: 0,
    processedPaths: [],
    importedGalleries: []
  };
}


function listPublicZipFiles(context: common.UIAbilityContext): string[] {
  try {
    const root = ehDownloadFileStore.publicArchiveDownloadRoot(context);
    const names = fs.listFileSync(root);
    const paths: string[] = [];
    for (let i = 0; i < names.length; i++) {
      const path = root + '/' + names[i];
      if (names[i].toLowerCase().endsWith(ZIP_EXTENSION) && !isDirectory(path)) {
        paths.push(path);
      }
    }
    paths.sort();
    return paths;
  } catch (error) {
    return [];
  }
}

function filterZipFiles(paths: string[]): string[] {
  const filtered: string[] = [];
  for (let i = 0; i < paths.length; i++) {
    if (paths[i].toLowerCase().endsWith(ZIP_EXTENSION) && exists(paths[i]) && !isDirectory(paths[i])) {
      filtered.push(paths[i]);
    }
  }
  return filtered;
}

async function importOneArchive(context: common.UIAbilityContext, zipPath: string, site: GallerySite,
  client: EhHttpClient, seedGallery?: GalleryInfo): Promise<RestoredDownloadGallery[]> {
  const workRoot = context.cacheDir + '/download_zip_import_' + Date.now().toString() + '_' +
    Math.floor(Math.random() * 100000).toString();
  const sandboxZip = workRoot + '/archive.zip';
  const extractedRoot = workRoot + '/extracted';
  removeDirectoryTree(workRoot);
  // 不走 ensureDirectory（其 accessSync/mkdirSync 组合在部分路径上抛
  // 「No such file or directory」导致 ZIP 导入静默跳过）——直接用与
  // SettingsScene rawzip 通道同款的 mkdirSync(recursive) 两连击。
  try {
    fs.mkdirSync(workRoot, true);
  } catch (_error) {
    console.info('[ZipImport] mkdir workRoot failed: ' + String(_error));
  }
  try {
    fs.mkdirSync(extractedRoot, true);
  } catch (_error) {
    console.info('[ZipImport] mkdir extractedRoot failed: ' + String(_error));
  }
  console.info('[ZipImport] dirs ready workRootExists=' + fs.accessSync(workRoot).toString());
  try {
    // 先量体积再决定是否复制：旧顺序是先把整个 ZIP 拷进缓存再判断大小，
    // 几百 MB 的包在主线程同步复制就是几秒白卡（B-01 的 ZIP 分支）。
    let compressedSize = 0;
    try {
      compressedSize = fs.statSync(zipPath).size;
    } catch (error) {
      console.info('[ZipImport] skip: stat failed path=' + zipPath);
      return [];
    }
    if (compressedSize <= 0) {
      console.info('[ZipImport] skip: empty zip size=' + compressedSize.toString());
      return [];
    }
    console.info('[ZipImport] step1 stat ok size=' + compressedSize.toString());
    const originalSize = await zlib.getOriginalSize(zipPath);
    console.info('[ZipImport] step2 originalSize=' + originalSize.toString());
    if (originalSize <= 0 || originalSize > MAX_ZIP_UNCOMPRESSED_BYTES) {
      console.info('[ZipImport] skip: originalSize out of range');
      return [];
    }
    // 空间预检：解压期间原包 + ZIP 副本 + 解压内容三份同时占盘，爆盘会留下
    // 无法恢复的半包并拖垮整台设备。zlib.decompressFile 没有进度回调，
    // 没法逐段中止，所以预检缓冲放宽到解压总量的 20%。
    const requiredBytes = Math.floor((originalSize + compressedSize) * 1.2) + 64 * 1024 * 1024;
    let freeBytes = -1;
    try {
      freeBytes = await storageStatistics.getFreeSize();
    } catch (error) {
      // 查不到剩余空间时不拦截（保持旧行为），只记录，让导入继续。
      console.info('[ZipImport] free size query failed: ' + String(error));
    }
    if (freeBytes >= 0 && freeBytes < requiredBytes) {
      console.info('[ZipImport] skip: not enough free space free=' + freeBytes.toString() +
        ' required=' + requiredBytes.toString());
      lastZipImportShortageBytes = requiredBytes - freeBytes;
      return [];
    }
    if (zipHasUnsafeEntry(zipPath)) {
      console.info('[ZipImport] skip: unsafe entry in zip');
      zipImportUnsafe = true;
      return [];
    }
    console.info('[ZipImport] step3 pre-copy srcExists=' + fs.accessSync(zipPath).toString() +
      ' workRootExists=' + fs.accessSync(workRoot).toString());
    fs.copyFileSync(zipPath, sandboxZip);
    const options: zlib.Options = {
      pathSeparatorStrategy: zlib.PathSeparatorStrategy.PATH_SEPARATOR_STRATEGY_REPLACE_BACKSLASH
    };
    await zlib.decompressFile(sandboxZip, extractedRoot, options);
    lastZipImportShortageBytes = 0;
    zipImportUnsafe = false;
    console.info('[ZipImport] step4 decompress ok');
    const metadataRoots: string[] = [];
    findMetadataRoots(extractedRoot, 0, metadataRoots);
    if (metadataRoots.length > 0) {
      console.info('[ZipImport] metadata roots=' + metadataRoots.length.toString());
      return importMetadataRoots(context, metadataRoots);
    }

    const gid = galleryIdFromArchiveName(pathBaseName(zipPath));
    if (gid <= 0) {
      console.info('[ZipImport] skip: no gid in name=' + pathBaseName(zipPath));
      return [];
    }
    const imageRoot = findSingleImageRoot(extractedRoot);
    if (imageRoot.length === 0) {
      console.info('[ZipImport] skip: no single image root gid=' + gid.toString());
      return [];
    }
    const gallery = await resolveArchiveGallery(client, site, gid, pathBaseName(zipPath), seedGallery);
    if (gallery === null || gallery.token.length === 0) {
      console.info('[ZipImport] skip: resolve failed gid=' + gid.toString() +
        ' local=' + (findLocalGallery(gid) !== null ? 'yes' : 'no'));
      return [];
    }
    const target = ehDownloadFileStore.importGalleryDirectory(context, imageRoot, gallery);
    const restored = ehDownloadFileStore.inspectRestoredGalleryDirectory(target);
    console.info('[ZipImport] import done gid=' + gid.toString() + ' restored=' + (restored !== null ? 'yes' : 'null'));
    return restored === null ? [] : [restored];
  } catch (error) {
    const err = error as Error;
    console.info('[ZipImport] skip: exception msg=' + err.message + ' stack=' + (err.stack ?? 'none'));
    return [];
  } finally {
    removeDirectoryTree(workRoot);
  }
}

function importMetadataRoots(context: common.UIAbilityContext, roots: string[]): RestoredDownloadGallery[] {
  const imported: RestoredDownloadGallery[] = [];
  for (let i = 0; i < roots.length; i++) {
    const source = ehDownloadFileStore.inspectRestoredGalleryDirectory(roots[i]);
    if (source === null) {
      console.info('[ZipImport] meta root[' + i.toString() + '] inspect=null dir=' + roots[i]);
      continue;
    }
    if (source.gallery.gid <= 0) {
      console.info('[ZipImport] meta root[' + i.toString() + '] gid=0 dir=' + roots[i]);
      continue;
    }
    // F-160（用户定稿方案 A）：目录名 fallback 只有 gid 没有 token——原过滤在
    // 「按 gid 从本地记录补全」之前就把 token 空的丢了，导致无元数据的图片包
    // 全部被误跳过。token 空时按 gid 从本地已导入记录/历史补全（先导入备份
    // 再导入 ZIP 的换机流程必然命中）；本地也没有才跳过。
    if (source.gallery.token.length === 0) {
      const local = findLocalGallery(source.gallery.gid);
      if (local === null || local.token.length === 0) {
        console.info('[ZipImport] meta root[' + i.toString() + '] gid=' + source.gallery.gid.toString() +
          ' no local token, skip');
        continue;
      }
      source.gallery.token = local.token;
      if (local.title.length > 0) {
        source.gallery.title = local.title;
      }
      if (local.uploader !== undefined && local.uploader.length > 0) {
        source.gallery.uploader = local.uploader;
      }
      if (local.category !== undefined && local.category > 0) {
        source.gallery.category = local.category;
      }
      if (local.posted !== undefined && local.posted.length > 0) {
        source.gallery.posted = local.posted;
      }
      console.info('[ZipImport] meta root[' + i.toString() + '] token filled from local gid=' +
        source.gallery.gid.toString());
    }
    const target = ehDownloadFileStore.importGalleryDirectory(context, roots[i], source.gallery);
    const restored = ehDownloadFileStore.inspectRestoredGalleryDirectory(target);
    console.info('[ZipImport] meta root[' + i.toString() + '] imported target=' + target +
      ' restored=' + (restored !== null ? 'yes' : 'null'));
    if (restored !== null) {
      appendUniqueRestored(imported, [restored]);
    }
  }
  return imported;
}

function findMetadataRoots(directory: string, depth: number, roots: string[]): void {
  if (depth > MAX_METADATA_SEARCH_DEPTH || !isDirectory(directory)) {
    return;
  }
  if (ehDownloadFileStore.inspectRestoredGalleryDirectory(directory) !== null) {
    roots.push(directory);
    return;
  }
  try {
    const names = fs.listFileSync(directory);
    for (let i = 0; i < names.length; i++) {
      const child = directory + '/' + names[i];
      if (isDirectory(child)) {
        findMetadataRoots(child, depth + 1, roots);
      }
    }
  } catch (error) {
  }
}

function findSingleImageRoot(root: string): string {
  const candidates: string[] = [];
  collectImageRoots(root, 0, candidates);
  return candidates.length === 1 ? candidates[0] : '';
}

function collectImageRoots(directory: string, depth: number, roots: string[]): void {
  if (depth > MAX_METADATA_SEARCH_DEPTH || !isDirectory(directory)) {
    return;
  }
  let imageCount = 0;
  try {
    const names = fs.listFileSync(directory);
    for (let i = 0; i < names.length; i++) {
      if (isSupportedImageFile(names[i])) {
        imageCount++;
      }
    }
    if (imageCount > 0) {
      roots.push(directory);
      return;
    }
    for (let i = 0; i < names.length; i++) {
      const child = directory + '/' + names[i];
      if (isDirectory(child)) {
        collectImageRoots(child, depth + 1, roots);
      }
    }
  } catch (error) {
  }
}

async function resolveArchiveGallery(client: EhHttpClient, site: GallerySite,
  gid: number, archiveName: string, seedGallery?: GalleryInfo): Promise<GalleryInfo | null> {
  if (seedGallery !== undefined && seedGallery.gid === gid && seedGallery.token.length > 0) {
    return seedGallery;
  }
  const local = findLocalGallery(gid);
  if (local !== null && local.token.length > 0) {
    return local;
  }

  const candidates = gallerySiteCandidates(site);
  const gidResult = await searchGalleryCandidates(client, candidates, 'gid:' + gid.toString(), gid);
  if (gidResult !== null) {
    return gidResult;
  }
  let title = archiveSearchTitle(archiveName, gid);
  if (title.length > 120) {
    title = title.substring(0, 120).trim();
  }
  if (title.length <= 0) {
    return null;
  }
  return searchGalleryCandidates(client, candidates, title, gid);
}

async function searchGalleryCandidates(client: EhHttpClient, sites: GallerySite[], keyword: string,
  gid: number): Promise<GalleryInfo | null> {
  for (let i = 0; i < sites.length; i++) {
    const gallery = await searchGallery(client, sites[i], keyword, gid);
    if (gallery !== null) {
      return gallery;
    }
  }
  return null;
}

function findLocalGallery(gid: number): GalleryInfo | null {
  const downloads = ehDownloadStore.getItems();
  for (let i = 0; i < downloads.length; i++) {
    if (downloads[i].gid === gid) {
      return downloads[i];
    }
  }
  const history = ehHistoryStore.getItems();
  for (let i = 0; i < history.length; i++) {
    if (history[i].gid === gid) {
      return history[i];
    }
  }
  return null;
}

async function searchGallery(client: EhHttpClient, site: GallerySite, keyword: string,
  gid: number): Promise<GalleryInfo | null> {
  const builder = new ListUrlBuilder();
  builder.keyword = keyword;
  const result: GalleryListLoadResult = await client.loadGalleryList(builder, site);
  if (!result.ok) {
    return null;
  }
  for (let i = 0; i < result.galleries.length; i++) {
    if (result.galleries[i].gid === gid && result.galleries[i].token.length > 0) {
      return result.galleries[i];
    }
  }
  return null;
}

function galleryIdFromArchiveName(name: string): number {
  const match = /\((\d{4,})\)\s*\.zip$/i.exec(name);
  if (match === null) {
    return 0;
  }
  const gid = Number.parseInt(match[1], 10);
  return Number.isNaN(gid) ? 0 : gid;
}

function archiveSearchTitle(name: string, gid: number): string {
  let title = name.replace(/\.zip$/i, '');
  title = title.replace(new RegExp('\\s*\\(' + gid.toString() + '\\)\\s*$'), '');
  title = title.replace(/^\[\d{4}(?:[.\-]\d{1,2})?\]\s*/, '');
  return title.trim();
}

function appendUniqueRestored(target: RestoredDownloadGallery[], source: RestoredDownloadGallery[]): void {
  for (let i = 0; i < source.length; i++) {
    let index = -1;
    for (let j = 0; j < target.length; j++) {
      if (target[j].gallery.gid === source[i].gallery.gid) {
        index = j;
        break;
      }
    }
    if (index >= 0) {
      target[index] = source[i];
    } else {
      target.push(source[i]);
    }
  }
}

function isSupportedImageFile(name: string): boolean {
  const lower = name.toLowerCase();
  return lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.png') ||
    lower.endsWith('.webp') || lower.endsWith('.gif');
}

function pathBaseName(path: string): string {
  const normalized = path.replace(/\\/g, '/');
  const slash = normalized.lastIndexOf('/');
  return slash >= 0 ? normalized.substring(slash + 1) : normalized;
}

function removeDirectoryTree(path: string): void {
  try {
    const stat = fs.statSync(path);
    if (!stat.isDirectory()) {
      fs.unlinkSync(path);
      return;
    }
    const names = fs.listFileSync(path);
    for (let i = 0; i < names.length; i++) {
      removeDirectoryTree(path + '/' + names[i]);
    }
    fs.rmdirSync(path);
  } catch (error) {
  }
}
