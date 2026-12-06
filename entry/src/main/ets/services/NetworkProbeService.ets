import { http } from '@kit.NetworkKit';
import { EhHttpClient } from './EhHttpClient';
import { EhUrl } from './EhUrl';
import { currentGallerySite, downloadImageUrlForPage } from '../shared/AppRuntime';

// 排查用：验证「绕过 H@H 节点、直接向主站取同一张图」是否可行。
// 取真实页面给出的图片地址，再把 host 换成主站域名逐个请求，记录状态码与字节数。
// 只在 --ps debug_action probe_url 下执行，不参与任何正式下载路径。

function swapHost(url: string, host: string): string {
  const schemeEnd = url.indexOf('://');
  if (schemeEnd < 0) {
    return '';
  }
  const pathStart = url.indexOf('/', schemeEnd + 3);
  if (pathStart < 0) {
    return '';
  }
  return url.substring(0, schemeEnd + 3) + host + url.substring(pathStart);
}

function hostOf(url: string): string {
  const schemeEnd = url.indexOf('://');
  if (schemeEnd < 0) {
    return url;
  }
  const pathStart = url.indexOf('/', schemeEnd + 3);
  return pathStart < 0 ? url.substring(schemeEnd + 3) : url.substring(schemeEnd + 3, pathStart);
}

async function probeOnce(url: string, timeoutMs: number): Promise<string> {
  const request = http.createHttp();
  const started = Date.now();
  try {
    const response = await request.request(url, {
      method: http.RequestMethod.GET,
      connectTimeout: Math.min(timeoutMs, 8000),
      readTimeout: timeoutMs,
      header: {
        'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36',
        'Accept': 'image/avif,image/webp,image/*,*/*;q=0.8'
      },
      expectDataType: http.HttpDataType.ARRAY_BUFFER
    });
    let bytes = -1;
    if (response.result instanceof ArrayBuffer) {
      bytes = response.result.byteLength;
    }
    return 'status=' + response.responseCode.toString() + ' bytes=' + bytes.toString() +
      ' t=' + (Date.now() - started).toString() + 'ms';
  } catch (error) {
    const text = String(error);
    return 'ERR ' + (text.length > 100 ? text.substring(0, 100) : text) +
      ' t=' + (Date.now() - started).toString() + 'ms';
  } finally {
    request.destroy();
  }
}

export async function probePageImageHosts(gid: number, token: string, pageIndex: number): Promise<string[]> {
  const lines: string[] = [];
  const site = currentGallerySite();
  const client = new EhHttpClient();
  const detailResult = await client.loadGalleryDetail(gid, token, 0, site, EhUrl.getReferer(site));
  if (!detailResult.ok || detailResult.detail === null) {
    lines.push('detail failed: ' + detailResult.message);
    return lines;
  }
  const preview = detailResult.detail.previewSet[pageIndex];
  if (preview === undefined) {
    lines.push('no preview at index ' + pageIndex.toString() +
      ' (total ' + detailResult.detail.previewSet.length.toString() + ')');
    return lines;
  }
  const referer = EhUrl.getReferer(site);
  const pageResult = await client.loadGalleryPage(preview.pageUrl, site, referer);
  if (!pageResult.ok || pageResult.page === null) {
    lines.push('page failed: ' + pageResult.message);
    return lines;
  }
  const raw = downloadImageUrlForPage(pageResult.page);
  lines.push('image=' + raw);
  const hosts: string[] = [hostOf(raw), 'e-hentai.org', 'exhentai.org', 'lofi.e-hentai.org'];
  const seen: string[] = [];
  for (let i = 0; i < hosts.length; i++) {
    const host = hosts[i];
    if (seen.indexOf(host) >= 0) {
      continue;
    }
    seen.push(host);
    const variant = swapHost(raw, host);
    if (variant.length === 0) {
      continue;
    }
    const result = await probeOnce(variant, 12000);
    lines.push('[' + host + '] ' + result);
  }
  return lines;
}
