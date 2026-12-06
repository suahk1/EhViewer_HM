// Thread-safe sorting data: no UI, store singleton, tags, or image resources.
export interface DownloadSortKey {
  gid: number;
  value: number;
  text: string;
}

function isDigitCode(code: number): boolean {
  return code >= 48 && code <= 57;
}

// 自然序：数字段按数值比（1 < 2 < 10 < 16），文字段按当前语言排序（中文按拼音）。
// 纯 localeCompare 会把「16」排在「2」前面，续集序号整个乱掉。
// F-265：旧实现在「一边是数字、一边是文字」时会落到文字分支，拿空串去和对方的文字段比，
// 比较关系不满足排序所需的一致性，同一批数据的结果会随输入顺序漂移（表现为同系列图册跳开）。
// 现在定死规则：同一位置上数字段永远排在文字段之前，逐段推进，任一侧走完即结束。
export function compareNaturalText(left: string, right: string): number {
  const a: string = left ?? '';
  const b: string = right ?? '';
  if (a === b) {
    return 0;
  }
  let i = 0;
  let j = 0;
  while (i < a.length || j < b.length) {
    if (i >= a.length) {
      return -1;
    }
    if (j >= b.length) {
      return 1;
    }
    const digitA = isDigitCode(a.charCodeAt(i));
    const digitB = isDigitCode(b.charCodeAt(j));
    if (digitA !== digitB) {
      return digitA ? -1 : 1;
    }
    if (digitA) {
      const startA = i;
      const startB = j;
      while (i < a.length && isDigitCode(a.charCodeAt(i))) {
        i++;
      }
      while (j < b.length && isDigitCode(b.charCodeAt(j))) {
        j++;
      }
      const numA = a.substring(startA, i).replace(/^0+(?=\d)/, '');
      const numB = b.substring(startB, j).replace(/^0+(?=\d)/, '');
      if (numA.length !== numB.length) {
        return numA.length - numB.length;
      }
      if (numA !== numB) {
        return numA < numB ? -1 : 1;
      }
    } else {
      const startA = i;
      const startB = j;
      while (i < a.length && !isDigitCode(a.charCodeAt(i))) {
        i++;
      }
      while (j < b.length && !isDigitCode(b.charCodeAt(j))) {
        j++;
      }
      const compared = a.substring(startA, i).localeCompare(b.substring(startB, j));
      if (compared !== 0) {
        return compared;
      }
    }
  }
  return 0;
}

export function compareDownloadSortKeys(left: DownloadSortKey, right: DownloadSortKey, mode: string): number {
  let result = 0;
  const descending = mode === 'Default' || mode.endsWith(' desc');
  // 作者排序：没有作者信息的条目永远排在末尾，升序降序一致。
  if (mode.startsWith('Author') && (left.text.length === 0 || right.text.length === 0)) {
    if (left.text.length !== right.text.length) {
      return left.text.length === 0 ? 1 : -1;
    }
  }
  // 评分/大小未知（0）同样固定排末尾，否则升序第一屏全是 0。
  if (mode.startsWith('Rating') || mode.startsWith('Size')) {
    const leftUnknown = left.value <= 0;
    const rightUnknown = right.value <= 0;
    if (leftUnknown !== rightUnknown) {
      return leftUnknown ? 1 : -1;
    }
  }
  if (mode.startsWith('Author') || mode.startsWith('Name')) {
    result = compareNaturalText(left.text, right.text);
  } else {
    result = left.value - right.value;
  }
  if (descending) {
    result = -result;
  }
  return result !== 0 ? result : right.gid - left.gid;
}

export function sortDownloadKeys(keys: DownloadSortKey[], mode: string): number[] {
  keys.sort((left: DownloadSortKey, right: DownloadSortKey): number => compareDownloadSortKeys(left, right, mode));
  return keys.map((key: DownloadSortKey): number => key.gid);
}
