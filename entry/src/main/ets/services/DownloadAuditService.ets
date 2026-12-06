import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { DownloadInfo, DownloadState, ehDownloadStore, normalizeGalleryIdentity } from './EhDownloadStore';
import { ehDownloadFileStore, galleryImageNames } from './EhDownloadFileStore';
import { downloadDisplayLabel, downloadDisplayState, DownloadDisplayState } from '../shared/AppRuntime';

// 一次性审计：把下载列表 424 条的口径全部导出成 JSON（记录侧 + 磁盘侧事实），
// 供离线逐条核对。只读，不改任何数据。
export interface AuditRecordRow {
  gid: number;
  title: string;
  tokenLength: number;
  state: DownloadState;
  display: DownloadDisplayState;
  displayLabel: string;
  cloudState: string;
  archiveUri: string;
  dirExists: boolean;
  dirImages: number;
  total: number;
  finished: number;
  pages: number;
  thumbKind: string;
  thumbExists: boolean;
  uploader: string;
  category: number;
  rating: number;
  posted: string;
  label: string;
  time: number;
  fileSize: number;
  legacy: number;
}

export interface AuditDirectoryRow {
  name: string;
  gid: number;
  images: number;
  owners: number;
}

export interface DownloadAuditReport {
  generatedAt: number;
  root: string;
  altRoot: string;
  records: AuditRecordRow[];
  directories: AuditDirectoryRow[];
  duplicateGids: number[];
  duplicateDirs: number[];
  duplicateIdentities: number[];
}

function thumbKindOf(value: string): string {
  if (value.length === 0) {
    return 'empty';
  }
  if (value.startsWith('http://') || value.startsWith('https://')) {
    return 'http';
  }
  return 'local';
}

function thumbExists(value: string): boolean {
  if (value.length === 0 || value.startsWith('http')) {
    return true;
  }
  try {
    return fs.accessSync(value);
  } catch (_error) {
    return false;
  }
}

export function buildDownloadAudit(context: common.UIAbilityContext): DownloadAuditReport {
  const root = ehDownloadFileStore.currentDownloadRoot(context);
  const items: DownloadInfo[] = ehDownloadStore.getItems();
  const rows: AuditRecordRow[] = [];
  const ownerCount: Map<string, number> = new Map<string, number>();
  const gidSeen: Map<number, number> = new Map<number, number>();
  const identitySeen: Map<string, number> = new Map<string, number>();
  const duplicateGids: number[] = [];
  const duplicateDirs: number[] = [];
  const duplicateIdentities: number[] = [];

  for (let i = 0; i < items.length; i++) {
    const item = items[i];
    const uri: string = item.archiveUri ?? '';
    const display: DownloadDisplayState = downloadDisplayState(item);
    let dirExists: boolean = false;
    let dirImages: number = 0;
    if (uri.length > 0) {
      try {
        dirExists = fs.accessSync(uri);
      } catch (_error) {
        dirExists = false;
      }
      if (dirExists) {
        dirImages = ehDownloadFileStore.listPageImagesInDirectory(uri).length;
      }
      const owner = ownerCount.get(uri);
      ownerCount.set(uri, owner === undefined ? 1 : owner + 1);
      if (owner !== undefined) {
        duplicateDirs.push(item.gid);
      }
    }
    const gidHits: number = (gidSeen.get(item.gid) ?? 0) + 1;
    gidSeen.set(item.gid, gidHits);
    if (gidHits === 2) {
      duplicateGids.push(item.gid);
    }
    const identity: string = normalizeGalleryIdentity(item.title);
    if (identity.length >= 8) {
      const hits: number = (identitySeen.get(identity) ?? 0) + 1;
      identitySeen.set(identity, hits);
      if (hits === 2) {
        duplicateIdentities.push(item.gid);
      }
    }
    rows.push({
      gid: item.gid,
      title: item.title,
      tokenLength: (item.token ?? '').length,
      state: item.state,
      display: display,
      displayLabel: downloadDisplayLabel(display),
      cloudState: item.cloudState ?? '',
      archiveUri: uri,
      dirExists: dirExists,
      dirImages: dirImages,
      total: item.total,
      finished: item.finished,
      pages: item.pages,
      thumbKind: thumbKindOf(item.thumb ?? ''),
      thumbExists: thumbExists(item.thumb ?? ''),
      uploader: item.uploader ?? '',
      category: item.category,
      rating: item.rating,
      posted: item.posted ?? '',
      label: item.label ?? '',
      time: item.time,
      fileSize: item.fileSize,
      legacy: item.legacy
    });
  }

  const directories: AuditDirectoryRow[] = [];
  try {
    const names: string[] = fs.listFileSync(root);
    for (let i = 0; i < names.length; i++) {
      const name = names[i];
      if (name.startsWith('.')) {
        continue;
      }
      const path = root + '/' + name;
      let isDir: boolean = false;
      try {
        isDir = fs.statSync(path).isDirectory();
      } catch (_error) {
        isDir = false;
      }
      if (!isDir) {
        continue;
      }
      let images: number = 0;
      try {
        images = galleryImageNames(fs.listFileSync(path)).length;
      } catch (_error) {
        images = 0;
      }
      const match = /^(\d{4,})[-_\s]/.exec(name);
      const gid = match === null ? 0 : Number.parseInt(match[1], 10);
      directories.push({
        name: name,
        gid: Number.isNaN(gid) ? 0 : gid,
        images: images,
        owners: ownerCount.get(path) ?? 0
      });
    }
  } catch (_error) {
  }

  return {
    generatedAt: Date.now(),
    root: root,
    altRoot: '',
    records: rows,
    directories: directories,
    duplicateGids: duplicateGids,
    duplicateDirs: duplicateDirs,
    duplicateIdentities: duplicateIdentities
  };
}

export function writeDownloadAudit(context: common.UIAbilityContext): string {
  const report = buildDownloadAudit(context);
  const path = context.filesDir + '/download_audit.json';
  const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
  try {
    fs.writeSync(file.fd, JSON.stringify(report));
  } finally {
    fs.closeSync(file);
  }
  console.info('[DownloadAudit] written ' + path + ' records=' + report.records.length.toString() +
    ' dirs=' + report.directories.length.toString());
  return path;
}
