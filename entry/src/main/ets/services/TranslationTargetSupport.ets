import { GalleryInfo } from '../model/GalleryModels';
import { appSettingsStore } from './AppSettingsStore';
import { normalizeGalleryLanguageCode } from './GalleryLanguageSupport';

// 目标语言判定：翻译的「已是目标语言就跳过」必须跟着设置里的目标语言走，
// 不能写死中文——否则目标语言切到 English 后，英文图册照翻不误、中文图册反而被误跳过。

export function translationTargetCode(): string {
  const target = appSettingsStore.getValue('translation_target_language', 'Simplified Chinese');
  if (target === 'English') {
    return 'EN';
  }
  if (target === 'Japanese') {
    return 'JA';
  }
  if (target === 'Korean') {
    return 'KO';
  }
  return 'ZH';
}

export function gallerySkipNoticeText(): string {
  switch (translationTargetCode()) {
    case 'EN': return 'This gallery is already in English';
    case 'JA': return 'This gallery is already in Japanese';
    case 'KO': return 'This gallery is already in Korean';
    default: return 'This gallery is already in Chinese';
  }
}

export function pageSkipNoticeText(): string {
  switch (translationTargetCode()) {
    case 'EN': return 'Detected English page, translation skipped';
    case 'JA': return 'Detected Japanese page, translation skipped';
    case 'KO': return 'Detected Korean page, translation skipped';
    default: return 'Detected Chinese page, translation skipped';
  }
}

interface ScriptCounts {
  han: number;
  kana: number;
  korean: number;
  latin: number;
  letters: number;
}

function countScripts(text: string): ScriptCounts {
  let han = 0;
  let kana = 0;
  let korean = 0;
  let latin = 0;
  let letters = 0;
  for (let i = 0; i < text.length; i++) {
    const code = text.charCodeAt(i);
    if ((code >= 0x4e00 && code <= 0x9fff) || (code >= 0x3400 && code <= 0x4dbf)) {
      han++;
      letters++;
    } else if (code >= 0xac00 && code <= 0xd7af) {
      korean++;
      letters++;
    } else if (code >= 0x3040 && code <= 0x30ff) {
      kana++;
      letters++;
    } else if ((code >= 0x61 && code <= 0x7a) || (code >= 0x41 && code <= 0x5a)) {
      latin++;
      letters++;
    }
  }
  return { han: han, kana: kana, korean: korean, latin: latin, letters: letters };
}

// 标题 / 评论这种短文本：目标语言已是主要文字就跳过，不送翻译。
// 保留原中文口径（韩文占比过两成不当中文），避免原本能翻的韩文/日文标题被误拦。
export function titleMatchesTargetLanguage(text: string): boolean {
  const code = translationTargetCode();
  const c = countScripts(text);
  if (c.letters === 0) {
    return false;
  }
  if (code === 'ZH') {
    if (c.korean * 4 >= c.letters) {
      return false;
    }
    return c.han * 2 >= c.letters;
  }
  if (code === 'KO') {
    return c.korean * 2 >= c.letters;
  }
  if (code === 'JA') {
    // 日文需有假名，汉字+假名一起算
    return c.kana > 0 && (c.han + c.kana) * 2 >= c.letters;
  }
  // EN：拉丁字母过半且中日韩文字占比很低
  return c.latin * 2 >= c.letters && (c.han + c.kana + c.korean) * 8 <= c.letters;
}

// 整页 OCR 文本：目标语言已是本页主要文字时整页跳过。
// 原中文页判定（汉字 ≥75% 且无假名/韩文）保持不变。
export function pageMatchesTargetLanguage(value: string): boolean {
  const code = translationTargetCode();
  const c = countScripts(value);
  if (c.letters === 0) {
    return false;
  }
  if (code === 'ZH') {
    if (c.korean > 0 || c.kana > 0) {
      return false;
    }
    return c.han * 4 >= c.letters * 3;
  }
  if (code === 'KO') {
    return c.korean * 2 >= c.letters;
  }
  if (code === 'JA') {
    return c.kana > 0 && (c.han + c.kana) * 2 >= c.letters;
  }
  return c.latin * 2 >= c.letters && (c.han + c.kana + c.korean) * 10 <= c.letters;
}

// 标题里的语言标记（[Chinese]/[English]/汉化组 等）对应的语言码；无标记返回 ''。
export function titleLanguageMarker(text: string): string {
  if (/\[(?:chinese|中文|汉化|漢化|汉化组|简体|繁体)\]|\((?:chinese|中文|汉化)\)/i.test(text)) {
    return 'ZH';
  }
  if (/\[(?:english|英文)\]|\((?:english|英文)\)/i.test(text)) {
    return 'EN';
  }
  if (/\[(?:japanese|日本語|日文)\]|\((?:japanese|日文)\)/i.test(text)) {
    return 'JA';
  }
  if (/\[(?:korean|한글|한국|韩文|韓文)\]|\((?:korean|韩文)\)/i.test(text)) {
    return 'KO';
  }
  return '';
}

function normalizedLanguageCode(gallery: GalleryInfo): string {
  const detailLang = typeof gallery.detailLanguage === 'string' ? gallery.detailLanguage : '';
  const listLang = typeof gallery.simpleLanguage === 'string' ? gallery.simpleLanguage : '';
  return normalizeGalleryLanguageCode(detailLang.length > 0 ? detailLang : listLang);
}

// 图册级判定：语言字段 > 标题语言标记 > （仅中文）标题字符特征。
// 非中文目标语言不靠标题字符猜（罗马字日文标题满大街都是），避免误跳过。
export function galleryMatchesTargetLanguage(gallery: GalleryInfo): boolean {
  const target = translationTargetCode();
  const code = normalizedLanguageCode(gallery);
  if (code === target) {
    return true;
  }
  if (code.length > 0 && code !== 'OT' && code !== 'N/A') {
    return false;
  }
  const title = typeof gallery.title === 'string' ? gallery.title : '';
  if (title.length === 0) {
    return false;
  }
  const marker = titleLanguageMarker(title);
  if (marker.length > 0) {
    return marker === target;
  }
  if (target === 'ZH') {
    return looksLikeChineseTitle(title);
  }
  return false;
}

function looksLikeChineseTitle(title: string): boolean {
  const simplifiedOnly = '这个没么样东见说话时过还们吗对会来实现发开关应该给从问题让点觉爱阅读书页见贵买卖头长门问间图览标记下载选择设有错误删除更新闻';
  let han = 0;
  let kana = 0;
  let korean = 0;
  let simplified = 0;
  for (let i = 0; i < title.length; i++) {
    const ch = title.charAt(i);
    const code = title.charCodeAt(i);
    if ((code >= 0x4e00 && code <= 0x9fff) || (code >= 0x3400 && code <= 0x4dbf)) {
      han++;
      if (simplifiedOnly.indexOf(ch) >= 0) {
        simplified++;
      }
    } else if (code >= 0x3040 && code <= 0x30ff) {
      kana++;
    } else if (code >= 0xac00 && code <= 0xd7af) {
      korean++;
    }
  }
  if (kana > 0 || korean > 0 || han < 2) {
    return false;
  }
  if (simplified > 0) {
    return true;
  }
  return /[，。？！、“”‘’；：（）]/.test(title);
}
