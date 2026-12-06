// ZIP 条目安全检查：解压前扫中央目录里的条目名，拒绝会造成 zip slip 的包。
// zlib.decompressFile 不支持条目名校验，也不保证拒绝 `../` 条目，
// 一旦有恶意包被导入，解压过程可能把文件写到工作目录之外（应用沙盒内）。
// 这里按 ZIP 规范解析 EOCD + 中央目录，只做文件名判定，不改动压缩包本身。

import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';

const EOCD_SIGNATURE: number = 0x06054b50;
const CENTRAL_SIGNATURE: number = 0x02014b50;
const MAX_COMMENT_SCAN: number = 66560; // EOCD(22) + 最长注释(65535)

function readUint32(bytes: Uint8Array, offset: number): number {
  return (bytes[offset] | (bytes[offset + 1] << 8) | (bytes[offset + 2] << 16) |
    (bytes[offset + 3] << 24)) >>> 0;
}

function readUint16(bytes: Uint8Array, offset: number): number {
  return bytes[offset] | (bytes[offset + 1] << 8);
}

// 绝对路径、盘符、含 `..` 段的条目一律视为不安全。
export function isUnsafeZipEntryName(name: string): boolean {
  const normalized = name.replace(/\\/g, '/');
  if (normalized.length === 0) {
    return false;
  }
  if (normalized.startsWith('/')) {
    return true;
  }
  if (/^[a-zA-Z]:/.test(normalized)) {
    return true;
  }
  const parts = normalized.split('/');
  for (let i = 0; i < parts.length; i++) {
    if (parts[i] === '..') {
      return true;
    }
  }
  return false;
}

// 返回 true 表示压缩包含有越界条目，应拒绝解压。
// 解析不了（ZIP64、损坏包、非标准结构）时返回 false：不阻断正常导入，
// 由 zlib 自身的解压校验兜底，只记日志。
export function zipHasUnsafeEntry(zipPath: string): boolean {
  let file: fs.File | null = null;
  try {
    const size = fs.statSync(zipPath).size;
    if (size <= 22) {
      return false;
    }
    file = fs.openSync(zipPath, fs.OpenMode.READ_ONLY);
    const tailLength = Math.min(size, MAX_COMMENT_SCAN);
    const tailBuffer = new ArrayBuffer(tailLength);
    fs.readSync(file.fd, tailBuffer, { offset: size - tailLength, length: tailLength });
    const tail = new Uint8Array(tailBuffer);
    let eocdOffset = -1;
    for (let i = tail.length - 22; i >= 0; i--) {
      if (readUint32(tail, i) === EOCD_SIGNATURE) {
        eocdOffset = i;
        break;
      }
    }
    if (eocdOffset < 0) {
      console.info('[ZipSafety] eocd not found, skip check');
      return false;
    }
    const centralSize = readUint32(tail, eocdOffset + 12);
    const centralOffset = readUint32(tail, eocdOffset + 16);
    if (centralSize === 0 || centralSize === 0xFFFFFFFF || centralOffset === 0xFFFFFFFF) {
      console.info('[ZipSafety] zip64 or empty central dir, skip check');
      return false;
    }
    if (centralOffset + centralSize > size) {
      console.info('[ZipSafety] central dir out of range, skip check');
      return false;
    }
    const centralBuffer = new ArrayBuffer(centralSize);
    fs.readSync(file.fd, centralBuffer, { offset: centralOffset, length: centralSize });
    const central = new Uint8Array(centralBuffer);
    const decoder = util.TextDecoder.create('utf-8');
    let pointer = 0;
    while (pointer + 46 <= central.length && readUint32(central, pointer) === CENTRAL_SIGNATURE) {
      const nameLength = readUint16(central, pointer + 28);
      const extraLength = readUint16(central, pointer + 30);
      const commentLength = readUint16(central, pointer + 32);
      const nameStart = pointer + 46;
      const nameEnd = nameStart + nameLength;
      if (nameEnd > central.length) {
        break;
      }
      const name = decoder.decodeToString(central.subarray(nameStart, nameEnd));
      if (isUnsafeZipEntryName(name)) {
        console.info('[ZipSafety] unsafe entry: ' + name.substring(0, 120));
        return true;
      }
      pointer = nameEnd + extraLength + commentLength;
    }
    return false;
  } catch (error) {
    console.info('[ZipSafety] check failed, skip: ' + String(error));
    return false;
  } finally {
    if (file !== null) {
      try {
        fs.closeSync(file);
      } catch (_closeError) {
      }
    }
  }
}
