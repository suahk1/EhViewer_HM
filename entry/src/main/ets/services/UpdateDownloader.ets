import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { http } from '@kit.NetworkKit';
import { acquireHttpRequest, retireHttpRequest } from './HttpRequestLifecycle';
import { getAbilityContext } from '../shared/AppRuntime';
import { ehDownloadFileStore } from './EhDownloadFileStore';
import { exists } from '../shared/FileUtils';

// 应用内下载 hap 到用户选择的目录（默认「下载」），不尝试安装：
// 系统没有 hap 安装器，安装交给 HDC 或调试助手。
export class UpdateSaveResult {
  ok: boolean = false;
  path: string = '';
  message: string = '';
}

function pickFileName(url: string): string {
  const slash = url.lastIndexOf('/');
  const raw = slash >= 0 ? url.substring(slash + 1) : 'update.hap';
  const clean = raw.split('?')[0];
  return clean.length > 0 ? clean : 'update.hap';
}

export interface UpdateDownloadControl {
  cancelled: boolean;
}

const UPDATE_CHUNK_BYTES: number = 4 * 1024 * 1024;

// Range 分块下载：http.request 的响应是一次性返回的，拿不到中途进度，
// 原实现下载 20MB 期间阻塞弹窗一直显示「正在下载安装包」且无法取消。
// 改为按块请求并逐块落盘：每块结束更新一次进度、检查一次取消标志。
export async function saveUpdateHap(url: string,
  onProgress: (received: number, total: number) => void,
  control?: UpdateDownloadControl): Promise<UpdateSaveResult> {
  const result = new UpdateSaveResult();
  const context = getAbilityContext();
  if (context === undefined) {
    result.message = 'No ability context';
    return result;
  }
  if (url.length === 0) {
    result.message = 'Update URL is empty';
    return result;
  }
  const fileName = pickFileName(url);
  let request: http.HttpRequest | null = null;
  let tempFile: fs.File | null = null;
  try {
    const tempPath = context.cacheDir + '/update_download_' + Date.now().toString() + '.hap';
    // 首块请求同时拿到总大小
    request = acquireHttpRequest();
    const head = await request.request(url, {
      method: http.RequestMethod.GET,
      header: { 'Range': 'bytes=0-' + (UPDATE_CHUNK_BYTES - 1).toString() },
      connectTimeout: 20000,
      readTimeout: 300000,
      expectDataType: http.HttpDataType.ARRAY_BUFFER
    });
    if (Number(head.responseCode) !== 206 && Number(head.responseCode) !== 200) {
      result.message = 'HTTP ' + head.responseCode;
      return result;
    }
    const rangeHeader = head.header !== undefined ? String(head.header['content-range'] ?? head.header['Content-Range'] ?? '') : '';
    const totalMatch = /\/(\d+)\s*$/.exec(rangeHeader);
    const total = totalMatch !== null ? Number(totalMatch[1]) : 0;
    let received = 0;
    tempFile = fs.openSync(tempPath, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
    const writeChunk = (data: ArrayBuffer): void => {
      fs.writeSync(tempFile !== null ? tempFile.fd : -1, data);
      received += data.byteLength;
      onProgress(received, total > 0 ? total : received);
    };
    writeChunk(head.result as ArrayBuffer);
    // 200 表示服务器不支持 Range（一次性返回了全量），直接收尾
    if (Number(head.responseCode) === 200) {
      onProgress(received, received);
    } else {
      while (received < total) {
        if (control !== undefined && control.cancelled) {
          result.message = 'Download cancelled';
          return result;
        }
        const start = received;
        const end = Math.min(start + UPDATE_CHUNK_BYTES - 1, total - 1);
        retireHttpRequest(request);
        request = acquireHttpRequest();
        const chunk = await request.request(url, {
          method: http.RequestMethod.GET,
          header: { 'Range': 'bytes=' + start.toString() + '-' + end.toString() },
          connectTimeout: 20000,
          readTimeout: 300000,
          expectDataType: http.HttpDataType.ARRAY_BUFFER
        });
        if (Number(chunk.responseCode) !== 206) {
          result.message = 'HTTP ' + chunk.responseCode;
          return result;
        }
        writeChunk(chunk.result as ArrayBuffer);
      }
    }
    fs.closeSync(tempFile);
    tempFile = null;
    // 落盘位置优先用公共下载根下的 EhViewerUpdates 子目录：
    // 用户当初授权过该目录，文件管理器和调试助手都能直接看到，
    // 指引弹窗可以给出明确路径；目录未授权时才回退到系统保存选择器。
    try {
      const updatesDir = ehDownloadFileStore.publicDownloadRoot(context) + '/EhViewerUpdates';
      if (!exists(updatesDir)) {
        fs.mkdirSync(updatesDir, true);
      }
      const target = updatesDir + '/' + fileName;
      fs.copyFileSync(tempPath, target);
      result.ok = true;
      result.path = target;
      return result;
    } catch (_publicDirError) {
      // 公共目录未授权或写入失败：回退为用户手选位置
    }
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = [fileName];
    const viewPicker = new picker.DocumentViewPicker(context);
    const uris = await viewPicker.save(options);
    if (uris.length === 0) {
      result.message = 'Save cancelled';
      return result;
    }
    fs.copyFile(tempPath, uris[0]);
    result.ok = true;
    result.path = uris[0];
    return result;
  } catch (error) {
    const err = error as BusinessError;
    result.message = err.code + ' ' + (err.message ?? '');
    return result;
  } finally {
    if (tempFile !== null) {
      try {
        fs.closeSync(tempFile);
      } catch (_closeError) {
      }
    }
    if (request !== null) {
      // 统一延迟销毁，避免与 native 网络线程收尾抢同一个句柄。
      retireHttpRequest(request);
    }
  }
}
