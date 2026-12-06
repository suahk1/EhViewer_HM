import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { ehDownloadStore, DownloadInfo } from './EhDownloadStore';
import { ehDownloadFileStore, galleryImageNames } from './EhDownloadFileStore';

// F-186：换机搬运取证工具（只在测试机上用 debug_action 触发）。
// 1) writeDirectoryIndex：把下载根下每个目录的图片数/字节数写成 JSON，先量体积再决定搬哪些。
// 2) stageLocalGalleryDirectories：把「本地图册（无 token）」绑定的目录复制到
//    files/export_stage，随后可用 hdc file recv 直接拉走（不需要打包 zip）。

interface DirIndexEntry {
  name: string;
  images: number;
  bytes: number;
  gid: number;
  token: boolean;
  linked: boolean;
}

function imageFiles(directory: string): string[] {
  try {
    return galleryImageNames(fs.listFileSync(directory));
  } catch (_error) {
    return [];
  }
}

function bytesOf(directory: string, names: string[]): number {
  let total: number = 0;
  for (let i = 0; i < names.length; i++) {
    try {
      total += fs.statSync(directory + '/' + names[i]).size;
    } catch (_error) {
    }
  }
  return total;
}

export function writeDirectoryIndex(context: common.UIAbilityContext): string {
  const root = ehDownloadFileStore.currentDownloadRoot(context);
  const items: DownloadInfo[] = ehDownloadStore.getItems();
  const linkedByDir: Map<string, DownloadInfo> = new Map<string, DownloadInfo>();
  for (let i = 0; i < items.length; i++) {
    const uri = items[i].archiveUri ?? '';
    if (uri.length > 0) {
      linkedByDir.set(uri, items[i]);
    }
  }
  const entries: DirIndexEntry[] = [];
  try {
    const names: string[] = fs.listFileSync(root);
    for (let i = 0; i < names.length; i++) {
      const name = names[i];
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
      const images = imageFiles(path);
      const match = /^(\d{4,})[-_\s]/.exec(name);
      const gid = match === null ? 0 : Number.parseInt(match[1], 10);
      const owner = linkedByDir.get(path);
      entries.push({
        name: name,
        images: images.length,
        bytes: bytesOf(path, images),
        gid: Number.isNaN(gid) ? 0 : gid,
        token: owner === undefined ? false : (owner.token ?? '').length > 0,
        linked: owner !== undefined
      });
    }
  } catch (_error) {
  }
  const path = context.filesDir + '/dir_index.json';
  const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
  try {
    fs.writeSync(file.fd, JSON.stringify(entries));
  } finally {
    fs.closeSync(file);
  }
  console.info('[DirIndex] dirs=' + entries.length.toString() + ' written=' + path);
  return path;
}

function copyDirectory(source: string, target: string): number {
  try {
    fs.mkdirSync(target, true);
  } catch (_error) {
  }
  const images = imageFiles(source);
  let copied: number = 0;
  for (let i = 0; i < images.length; i++) {
    try {
      fs.copyFileSync(source + '/' + images[i], target + '/' + images[i]);
      copied++;
    } catch (_error) {
    }
  }
  return copied;
}

export async function stageLocalGalleryDirectories(context: common.UIAbilityContext): Promise<number> {
  const stageRoot = context.filesDir + '/export_stage';
  try {
    fs.rmdirSync(stageRoot);
  } catch (_error) {
  }
  try {
    fs.mkdirSync(stageRoot, true);
  } catch (_error) {
  }
  const items: DownloadInfo[] = ehDownloadStore.getItems();
  let staged: number = 0;
  for (let i = 0; i < items.length; i++) {
    const item = items[i];
    if ((item.token ?? '').length > 0) {
      continue;
    }
    const dir = item.archiveUri ?? '';
    if (dir.length === 0) {
      continue;
    }
    const base = dir.substring(dir.lastIndexOf('/') + 1);
    const copied = copyDirectory(dir, stageRoot + '/' + base);
    if (copied > 0) {
      staged++;
      console.info('[StageDirs] copied ' + base.substring(0, 40) + ' images=' + copied.toString());
    }
  }
  console.info('[StageDirs] done dirs=' + staged.toString() + ' root=' + stageRoot);
  return staged;
}
