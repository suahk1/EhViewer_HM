import { DownloadInfo } from './EhDownloadStore';
import { compareDownloadSortKeys, DownloadSortKey } from './DownloadSortKeys';

export const DOWNLOAD_SORT_SETTING_KEY: string = 'download_sort_mode';
export const DOWNLOAD_SORT_OPTIONS: string[] = [
  'Default', 'GID asc', 'GID desc', 'Time asc', 'Time desc', 'Author asc', 'Author desc',
  'Name asc', 'Name desc', 'Rating asc', 'Rating desc', 'Size asc', 'Size desc'
];

export function normalizeDownloadSortMode(value: string): string {
  return DOWNLOAD_SORT_OPTIONS.indexOf(value) >= 0 ? value : 'Default';
}

function padSix(value: number): string {
  let text = value.toString();
  while (text.length < 6) {
    text = '0' + text;
  }
  return text;
}

// 系列键：把「同一部作品的不同卷 / 不同语言版」收进同一个键，供名称排序把它们拉成相邻。
// 依据 E 站标题惯例「[社团 (作者)] 原题 | 译名 [语言] [汉化组] [格式]」：
// 1) 只取 | 之前的原题——英文版与中文版前半段相同、后半段一个有译名一个没有；
// 2) 全角括号统一成半角；
// 3) 去掉语言 / AI / 数字版标记，再去掉全部括号段（场次 C103、FF40、社团、汉化组都在括号里）；
// 4) 数字归一成 #（同名不同卷归到同键），标点压成空格。
export function downloadSeriesKey(title: string): string {
  let base: string = title;
  const bar: number = base.indexOf('|');
  if (bar > 0 && bar >= 4) {
    base = base.substring(0, bar);
  }
  let text: string = ' ' + base.toLowerCase() + ' ';
  text = text.replace(/（/g, '(').replace(/）/g, ')').replace(/【/g, '[').replace(/】/g, ']');
  text = text.replace(/\[(?:chinese|english|japanese|korean|translated|digital|decensored|uncensored|ai generated|dl)[^\]]*\]/g, ' ');
  text = text.replace(/\((?:chinese|english|japanese|korean|translated|digital|decensored|uncensored|ai generated)\)/g, ' ');
  text = text.replace(/\[[^\]]*\]/g, ' ');
  text = text.replace(/\([^)]*\)/g, ' ');
  text = text.replace(/汉化|漢化|中文|無修正|无修正|中国翻訳|中国翻译|重嵌|嵌字|全彩/g, ' ');
  text = text.replace(/\d+/g, '#');
  text = text.replace(/[^0-9a-z#\u3040-\u30ff\u4e00-\u9fff]+/g, ' ').trim();
  return text.replace(/\s+/g, ' ');
}

// 卷号：优先认 Part / Ch. / Vol. / 第N 这类明确写法，其次取去掉括号后的第一个数字。
// 只用来给同系列排先后（1 < 2 < 10），不参与跨系列比较。
export function downloadSeriesVolume(title: string): number {
  const named = title.match(/(?:part|chapter|ch\.?|vol\.?|第)\s*(\d+)/i);
  if (named !== null) {
    return Number.parseInt(named[1], 10);
  }
  let stripped: string = title;
  stripped = stripped.replace(/\[[^\]]*\]/g, ' ');
  stripped = stripped.replace(/\([^)]*\)/g, ' ');
  stripped = stripped.replace(/（[^）]*）/g, ' ');
  stripped = stripped.replace(/【[^】]*】/g, ' ');
  const first = stripped.match(/\d+/);
  if (first !== null) {
    return Number.parseInt(first[0], 10);
  }
  const any = title.match(/\d+/);
  return any !== null ? Number.parseInt(any[0], 10) : 0;
}

// 名称排序键 = 系列键 + 卷号 + 原标题。
// 三段都用 \u0001 分隔：比较器比较到分隔符会走文本段，越过分隔符再比数字段，
// 于是「同系列 → 卷号递增 → 标题兜底」这个顺序是稳定的。
export function downloadSeriesSortText(title: string): string {
  return downloadSeriesKey(title) + '\u0001' + padSix(downloadSeriesVolume(title)) + '\u0001' +
    title.toLowerCase();
}

function downloadAuthor(item: DownloadInfo): string {
  const authors: string[] = [];
  if (item.detailTags !== undefined) {
    for (const group of item.detailTags) {
      if (group.namespace.toLowerCase() === 'artist') {
        for (const tag of group.tags) {
          const author = tag.replace(/^artist:/i, '').trim().toLowerCase();
          if (author.length > 0 && authors.indexOf(author) < 0) {
            authors.push(author);
          }
        }
      }
    }
  }
  for (const tag of (item.tagList ?? []).concat(item.simpleTags ?? [])) {
    if (/^artist:/i.test(tag)) {
      const author = tag.substring(tag.indexOf(':') + 1).trim().toLowerCase();
      if (author.length > 0 && authors.indexOf(author) < 0) {
        authors.push(author);
      }
    }
  }
  // Uploader is not the artist. Keep unknown authors last in either direction.
  return authors.sort().join('\u0000');
}

export function downloadSortKey(item: DownloadInfo, mode: string): DownloadSortKey {
  let value = item.time;
  let text = '';
  if (mode.startsWith('Author')) {
    text = downloadAuthor(item);
  } else if (mode.startsWith('Name')) {
    // 名称排序按系列归并：同一部作品的各卷/各语言版相邻，组内按卷号递增。
    text = downloadSeriesSortText(item.title);
  } else if (mode.startsWith('GID')) {
    value = item.gid;
  } else if (mode.startsWith('Rating')) {
    value = item.rating;
  } else if (mode.startsWith('Size')) {
    value = item.fileSize;
  }
  return { gid: item.gid, value: value, text: text };
}

export function sortDownloadItems(items: DownloadInfo[], sortMode: string): void {
  // 与下载列表投影共用同一套比较器：标题按自然序（1<2<10<16）、未知评分/大小排末尾。
  const keys: DownloadSortKey[] = [];
  for (let i = 0; i < items.length; i++) {
    keys.push(downloadSortKey(items[i], sortMode));
  }
  const order: number[] = [];
  for (let i = 0; i < items.length; i++) {
    order.push(i);
  }
  order.sort((leftIndex: number, rightIndex: number): number =>
    compareDownloadSortKeys(keys[leftIndex], keys[rightIndex], sortMode));
  const sorted: DownloadInfo[] = [];
  for (let i = 0; i < order.length; i++) {
    sorted.push(items[order[i]]);
  }
  for (let i = 0; i < sorted.length; i++) {
    items[i] = sorted[i];
  }
}
