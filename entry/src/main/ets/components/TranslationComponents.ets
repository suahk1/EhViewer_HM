import { ehTranslationService } from '../services/EhTranslationService';

@Component
export struct TranslationText {
  @Prop @Watch('onSourceChanged') sourceText: string = '';
  @Prop @Watch('onEnabledChanged') translationEnabled: boolean = false;
  @Prop @Watch('onPriorityChanged') translationPriority: number = 2;
  @Prop contentKind: string = 'gallery title';
  @Prop fontSizeValue: number = 15;
  @Prop fontColorValue: ResourceColor = Color.Black;
  @Prop fontWeightValue: number = FontWeight.Regular;
  @Prop maxLinesValue: number = 3;
  @Prop lineHeightValue: number = 20;
  @Prop textAlignValue: TextAlign = TextAlign.Start;
  @Prop selectable: boolean = false;
  @State translatedText: string = '';
  private requestVersion: number = 0;

  aboutToAppear(): void {
    this.resetTranslation();
  }

  onSourceChanged(): void {
    this.resetTranslation();
  }

  onEnabledChanged(): void {
    this.resetTranslation();
  }

  onPriorityChanged(): void {
    this.requestTranslationIfNeeded();
  }

  private resetTranslation(): void {
    this.requestVersion++;
    this.translatedText = '';
    this.requestTranslationIfNeeded();
  }

  // 已经是中文为主的文本不再送翻（F-135）：纯中文标题/评论被强行翻译
  // 是用户点名的问题。判据：中文字符占全部「文字字符」的一半以上即视为中文。
  private isMostlyChinese(text: string): boolean {
    let cjk = 0;
    let letters = 0;
    let korean = 0;
    for (let i = 0; i < text.length; i++) {
      const code = text.charCodeAt(i);
      const isCjk = (code >= 0x4e00 && code <= 0x9fff) || (code >= 0x3400 && code <= 0x4dbf);
      const isKorean = code >= 0xac00 && code <= 0xd7af;
      if (isCjk) {
        cjk++;
        letters++;
      } else if (isKorean) {
        // F-166：韩文单独统计——韩漫正文汉字混排常见，汉字占比容易过阈值
        // 导致整段韩文被误判中文直接拦掉（「韩文不怎么翻译」的根因）。
        korean++;
        letters++;
      } else if ((code >= 0x61 && code <= 0x7a) || (code >= 0x41 && code <= 0x5a) ||
        (code >= 0x3040 && code <= 0x30ff)) {
        letters++;
      }
    }
    if (letters > 0 && korean * 4 >= letters) {
      // 韩文占两成以上视为韩文文本，不拦。
      return false;
    }
    return letters > 0 && cjk * 2 >= letters;
  }

  // F-166：纯拟声词/超短语气文本不送翻（「啊啊」「ドキドキ」「……！」之类，
  // 翻出来没有信息量还占请求额度）。
  private isOnomatopoeiaOnly(text: string): boolean {
    const trimmed = text.trim();
    if (trimmed.length === 0 || trimmed.length > 6) {
      return false;
    }
    let meaningful = 0;
    for (let i = 0; i < trimmed.length; i++) {
      const code = trimmed.charCodeAt(i);
      const isLetter = (code >= 0x61 && code <= 0x7a) || (code >= 0x41 && code <= 0x5a) ||
        (code >= 0x3040 && code <= 0x30ff) || (code >= 0xac00 && code <= 0xd7af) ||
        (code >= 0x4e00 && code <= 0x9fff);
      if (isLetter) {
        meaningful++;
      }
    }
    if (meaningful <= 2) {
      return true;
    }
    // 同一字符重复 2 次以上占比过半（啊啊啊、ドキドキ）也跳过。
    const counts: Map<string, number> = new Map<string, number>();
    for (let i = 0; i < trimmed.length; i++) {
      const ch = trimmed.charAt(i);
      counts.set(ch, (counts.get(ch) ?? 0) + 1);
    }
    let maxCount = 0;
    counts.forEach((value: number) => {
      maxCount = Math.max(maxCount, value);
    });
    return maxCount * 2 >= trimmed.length && meaningful > 0;
  }

  private requestTranslationIfNeeded(): void {
    // F-124 诊断日志：定位「列表标题不翻译」。F-205 降为 debug：列表每张卡每次都会走到这里，
    // 用 info 会在滑动时每秒刷几十条同步日志（关闭翻译时也在刷）。
    if (this.translationEnabled) {
      console.debug('[TranslationDiag] request gate: enabled=' + this.translationEnabled.toString() +
        ' priority=' + this.translationPriority.toString() +
        ' sourceLen=' + this.sourceText.trim().length.toString() +
        ' kind=' + this.contentKind);
    }
    if (!this.translationEnabled || this.translationPriority <= 0 || this.sourceText.trim().length === 0) {
      return;
    }
    if (this.isMostlyChinese(this.sourceText)) {
      return;
    }
    if (this.isOnomatopoeiaOnly(this.sourceText)) {
      return;
    }
    // F-139：标题带中文版标记（[Chinese]/汉化/中文）的本子已经是中文版，
    // 假名占比高会让 isMostlyChinese 放行——显式拦截，不再发起翻译。
    const lowered = this.sourceText.toLowerCase();
    if (lowered.indexOf('[chinese]') >= 0 || lowered.indexOf('[chinese ') >= 0 ||
      this.sourceText.indexOf('汉化') >= 0 || this.sourceText.indexOf('漢化') >= 0 ||
      this.sourceText.indexOf('中文') >= 0) {
      return;
    }
    if (this.translatedText.length > 0) {
      return;
    }
    this.requestVersion++;
    const version = this.requestVersion;
    const request = this.contentKind === 'gallery comment' ?
      ehTranslationService.translateComment(this.sourceText, this.translationPriority) :
      ehTranslationService.translateTitle(this.sourceText, this.translationPriority);
    request.then((translated: string) => {
      if (version === this.requestVersion && this.translationEnabled) {
        this.translatedText = translated;
      }
    }).catch((error: Error) => {
      console.info('[TranslationDiag] request failed: ' + error.message);
      if (version !== this.requestVersion) {
        return;
      }
      // F-124 用户反馈「点了翻译没作用」：六源降级后仍失败多为限流抖动，
      // 静默放弃会让整列表维持原文。可见条目（优先级 2）延迟 3 秒重试一次。
      if (this.translationPriority >= 2) {
        setTimeout(() => {
          if (version !== this.requestVersion || !this.translationEnabled ||
            this.translatedText.length > 0) {
            return;
          }
          this.requestVersion++;
          const retryVersion = this.requestVersion;
          // force=true：绕过首个请求的 pending key，强制重发（失败不缓存）。
          const retry = ehTranslationService.translate(this.sourceText, this.contentKind,
            this.translationPriority, true, false, true);
          retry.then((translated: string) => {
            if (retryVersion === this.requestVersion && this.translationEnabled) {
              this.translatedText = translated;
            }
          }).catch(() => {
            if (retryVersion === this.requestVersion && this.translatedText.length === 0) {
              this.translatedText = '';
            }
          });
        }, 3000);
      } else if (this.translatedText.length === 0) {
        this.translatedText = '';
      }
    });
  }

  private displayText(): string {
    return this.translationEnabled && this.translatedText.length > 0 ? this.translatedText : this.sourceText;
  }

  build() {
    Text(this.displayText())
      .fontSize(this.fontSizeValue)
      .fontColor(this.fontColorValue)
      .fontWeight(this.fontWeightValue)
      .lineHeight(this.lineHeightValue)
      .textAlign(this.textAlignValue)
      .maxLines(this.maxLinesValue)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .copyOption(this.selectable ? CopyOptions.LocalDevice : CopyOptions.None)
      .width('100%')
  }
}
