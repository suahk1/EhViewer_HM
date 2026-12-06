export function normalizeGalleryLanguageCode(value: string): string {
  // F-139：剥掉 translated 变体后缀（'English TR'/'english_tr' 等）统一查表，
  // 映射表缺某个语言的 _tr 变体时不再漏出原始长串。
  const key = value.trim().toLowerCase()
    .replace(/\s*translated\s*$/, '')
    .replace(/[_ ]tr$/, '')
    .trim();
  switch (key) {
    case 'en':
    case 'english': return 'EN';
    case 'zh':
    case 'chinese':
    case 'chinese tr':
    case 'chinese translated': return 'ZH';
    case 'n/a':
    case 'na':
    case 'speechless': return 'N/A';
    case 'es':
    case 'spanish': return 'ES';
    case 'ko':
    case 'korean': return 'KO';
    case 'ru':
    case 'russian': return 'RU';
    case 'fr':
    case 'french': return 'FR';
    case 'pt':
    case 'portuguese': return 'PT';
    case 'th':
    case 'thai': return 'TH';
    case 'de':
    case 'german': return 'DE';
    case 'it':
    case 'italian': return 'IT';
    case 'vi':
    case 'vietnamese': return 'VI';
    case 'pl':
    case 'polish': return 'PL';
    case 'hu':
    case 'hungarian': return 'HU';
    case 'nl':
    case 'dutch': return 'NL';
    case 'ja':
    case 'japanese': return 'JA';
    case 'ot':
    case 'other': return 'OT';
    default: return '';
  }
}

export function galleryLanguageCodeToName(code: string): string {
  switch (normalizeGalleryLanguageCode(code)) {
    case 'EN': return 'english';
    case 'ZH': return 'chinese';
    case 'ES': return 'spanish';
    case 'KO': return 'korean';
    case 'RU': return 'russian';
    case 'FR': return 'french';
    case 'PT': return 'portuguese';
    case 'TH': return 'thai';
    case 'DE': return 'german';
    case 'IT': return 'italian';
    case 'VI': return 'vietnamese';
    case 'PL': return 'polish';
    case 'HU': return 'hungarian';
    case 'NL': return 'dutch';
    case 'JA': return 'japanese';
    case 'N/A': return 'speechless';
    case 'OT': return 'other';
    default: return '';
  }
}
