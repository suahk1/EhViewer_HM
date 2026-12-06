import { common } from '@kit.AbilityKit';
import { zlib } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { zipHasUnsafeEntry } from './ZipEntrySafety';
import { ehDownloadFileStore, DOWNLOAD_LOCATION_APP_FILES } from './EhDownloadFileStore';
import { appSettingsStore } from './AppSettingsStore';

// F-200：rawfile 目录树导入（换机/补文件专用）。
// 与 ZIP 导入的区别：只解包落地，不注册记录、不联网补元数据。
// 落地后由 LocalBindingHeal 按目录名/标题把已有记录绑上去，避免产生重复记录。
//
// HAP 里放 rawfile/ehviewer_tree_1.zip、_2.zip ……（每包 ≤ 700MB，避免安装失败）。

const PREFIX: string = 'ehviewer_tree_';
const SUFFIX: string = '.zip';

export interface RawTreeImportResult {
  archives: number;
  directories: number;
  files: number;
  skippedDirectories: number;
  targetRoot: string;
}

function listRawTreeNames(context: common.UIAbilityContext): string[] {
  const out: string[] = [];
  try {
    const names: string[] = context.resourceManager.getRawFileListSync('');
    for (let i = 0; i < names.length; i++) {
      const name = names[i];
      if (name.startsWith(PREFIX) && name.endsWith(SUFFIX)) {
        out.push(name);
      }
    }
  } catch (_error) {
  }
  out.sort();
  return out;
}

async function writeRawToFile(context: common.UIAbilityContext, name: string, target: string): Promise<void> {
  const raw: Uint8Array = await context.resourceManager.getRawFileContent(name);
  const exact = raw.buffer.slice(raw.byteOffset, raw.byteOffset + raw.byteLength) as ArrayBuffer;
  const file = fs.openSync(target, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
  try {
    fs.writeSync(file.fd, exact);
  } finally {
    fs.closeSync(file.fd);
  }
}

function copyTree(source: string, target: string, counter: RawTreeImportResult): void {
  const names: string[] = fs.listFileSync(source);
  for (let i = 0; i < names.length; i++) {
    const src = source + '/' + names[i];
    const dst = target + '/' + names[i];
    const stat = fs.statSync(src);
    if (stat.isDirectory()) {
      if (!fs.accessSync(dst)) {
        fs.mkdirSync(dst, true);
      }
      copyTree(src, dst, counter);
    } else {
      // 目标已存在就跳过：OHOS 覆盖写已存在文件会 EPERM，且源与目标内容一致。
      if (fs.accessSync(dst)) {
        continue;
      }
      try {
        fs.copyFileSync(src, dst);
        counter.files++;
      } catch (error) {
        console.info('[RawTree] file skip ' + dst.slice(-40) + ': ' + String(error));
      }
    }
  }
}

export async function importRawTreeArchives(context: common.UIAbilityContext): Promise<RawTreeImportResult> {
  const result: RawTreeImportResult = {
    archives: 0, directories: 0, files: 0, skippedDirectories: 0, targetRoot: ''
  };
  let galleryRoot = '';
  try {
    galleryRoot = ehDownloadFileStore.rootForLocation(context,
      appSettingsStore.getValue('download_location', DOWNLOAD_LOCATION_APP_FILES));
  } catch (_error) {
    return result;
  }
  result.targetRoot = galleryRoot;
  const names = listRawTreeNames(context);
  if (names.length === 0) {
    return result;
  }
  const workDir = context.cacheDir + '/rawtree';
  try {
    fs.mkdirSync(workDir, true);
  } catch (_error) {
  }
  for (let i = 0; i < names.length; i++) {
    const zipPath = workDir + '/' + names[i];
    // 每次用唯一目录：zlib 解包到已存在目录会报 File exists。
    const extractDir = workDir + '/extract_' + Date.now().toString() + '_' + i.toString();
    try {
      await writeRawToFile(context, names[i], zipPath);
      fs.mkdirSync(extractDir, true);
      const options: zlib.Options = {
        pathSeparatorStrategy: zlib.PathSeparatorStrategy.PATH_SEPARATOR_STRATEGY_REPLACE_BACKSLASH
      };
      if (zipHasUnsafeEntry(zipPath)) {
        console.info('[RawTree] archive skipped: unsafe entry ' + names[i]);
        continue;
      }
      await zlib.decompressFile(zipPath, extractDir, options);
      result.archives++;
    } catch (error) {
      console.info('[RawTree] archive failed ' + names[i] + ': ' + String(error));
      continue;
    }
    // 解包目录的顶层就是各个图册目录
    let top: string[] = [];
    try {
      top = fs.listFileSync(extractDir);
    } catch (_error) {
      top = [];
    }
    for (let d = 0; d < top.length; d++) {
      const src = extractDir + '/' + top[d];
      const dst = galleryRoot + '/' + top[d];
      try {
        if (!fs.statSync(src).isDirectory()) {
          continue;
        }
        // 目标目录已存在也要合并：上一轮可能只建了空目录就中断了。
        if (fs.accessSync(dst)) {
          result.skippedDirectories++;
        } else {
          fs.mkdirSync(dst, true);
        }
        copyTree(src, dst, result);
        result.directories++;
      } catch (error) {
        console.info('[RawTree] copy failed ' + top[d] + ': ' + String(error));
      }
    }
  }
  try {
    fs.rmdirSync(workDir);
  } catch (_error) {
  }
  console.info('[RawTree] done archives=' + result.archives.toString() +
    ' dirs=' + result.directories.toString() +
    ' files=' + result.files.toString() +
    ' skipped=' + result.skippedDirectories.toString());
  return result;
}
