import { GalleryPreview } from '../../model/GalleryModels';
import { detailPreviewColumnSetting } from '../../shared/AppRuntime';
import { mainContentWidthFallbackVp } from '../../services/WindowChromeController';
import { fileIo as fs } from '@kit.CoreFileKit';
import {
  cachePreviewThumbnail,
  createEmptyPreview,
  readerLocalImageSource,
  uiText
} from '../../shared/AppRuntime';
import {
  themeAccentTextColor,
  themePlaceholderColor,
  themeOnPrimaryText,
  themePrimaryColor,
  themePrimaryText,
  themeSecondaryText,
  themeSurface,
  themeSurfaceVariant
} from '../../shared/AppPalette';
import {
  uiButtonMaterial,
  uiTransparentButtonBackgroundEffect,
  uiDialogBlurOptions,
  uiDialogBlurStyle,
  uiDialogMaterial,
  uiDialogSurfaceBackground,
  uiDialogSurfaceRadius,
  uiDialogSurfaceShadow,
  uiMaterialForegroundColor,
  uiRadius,
  uiMaterialBackground
} from '../../shared/AppSurfaceStyle';
import { GalleryThumb } from '../GalleryCards';
import { PopupScrim } from '../PopupScrim';
import { DetailSectionRetry } from './DetailSectionRetry';

const PREVIEW_THUMB_LOCAL_SOURCE_CACHE: Map<string, string> = new Map<string, string>();

@Component
export struct DetailPreviews {
  @Prop previews: GalleryPreview[] = [];
  // 本地页路径（host 收集）：云端单张预览图加载失败时按 preview.index 兜底（F-114）。
  @Prop localPagePaths: string[] = [];
  @Prop previewPages: number = 0;
  @Prop totalPages: number = 0;
  @Prop isDetailLoaded: boolean = false;
  @Prop sectionFailed: boolean = false;
  @Prop sectionMessage: string = '';
  onSelectPreview: (preview: GalleryPreview) => void = () => {};
  onOpenJumpPanel: () => void = () => {};
  onRetrySection: () => void = () => {};
  @State contentWidth: number = 0;

  private previewGap(): number {
    return 8;
  }

  private previewColumns(): number {
    // F-150i：详情预览列数设置——本地/云端详情场景共用同一设置。
    const fixed = detailPreviewColumnSetting();
    if (fixed >= 1) {
      return fixed;
    }
    const available = Math.max(0, this.contentWidth - 32);
    if (available <= 0 || Number.isNaN(available)) {
      return 2;
    }
    const preferred = 132;
    const gap = this.previewGap();
    return Math.max(2, Math.floor((available + gap) / (preferred + gap)));
  }

  private previewTileWidth(): number {
    const available = Math.max(0, this.contentWidth - 32);
    const columns = this.previewColumns();
    const gap = this.previewGap();
    if (available <= 0 || columns <= 0 || Number.isNaN(available)) {
      return 132;
    }
    // F-150i 修复：固定列数下按真实可用宽度均分。原 112 下限在 6 列时把每块
    // 撑到 112vp，一行只装得下 3 块且行尾留白（用户实测：设 6 显示 3 列+右侧空白）。
    const computed = Math.floor((available - gap * (columns - 1)) / columns);
    return Math.max(40, Math.min(computed, Math.floor(available / columns)));
  }

  private previewTileHeight(): number {
    return Math.round(this.previewTileWidth() * 4 / 3);
  }

  private previewTotalPages(): number {
    if (this.totalPages > 0) {
      return this.totalPages;
    }
    return this.previewPages;
  }

  private syncContentWidthFromWindow(): void {
    const width = mainContentWidthFallbackVp((value: number) => this.getUIContext().px2vp(value));
    if (width >= 240) {
      this.contentWidth = width;
    }
  }

  build() {
    Column() {
      Text(uiText('Previews'))
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(themePrimaryText())
        .width('100%')
      Text(this.sectionFailed && this.previews.length === 0 ? uiText('Previews unavailable') :
        (this.previews.length === 0 && !this.isDetailLoaded ?
          uiText('Loading previews...') :
          uiText(this.previews.length.toString() + ' thumbnails / ' + this.previewTotalPages().toString() + ' pages')))
        .fontSize(12)
        .fontColor(this.previewTotalPages() > 1 ?
          themeAccentTextColor() : themeSecondaryText())
        .width('100%')
        .margin({ top: 6, bottom: 8 })
        .onClick(() => {
          // F-268：断网本地兜底时 isDetailLoaded 为 false，但本地页同样分好页了，
          // 面板必须能打开，否则离线只能看第一页。
          if (this.previewTotalPages() > 1) {
            this.onOpenJumpPanel();
          }
        })
      if (this.sectionFailed && this.previews.length === 0) {
        DetailSectionRetry({
          sectionTitle: 'Previews',
          message: this.sectionMessage,
          onRetry: () => {
            this.onRetrySection();
          }
        })
      } else if (this.isDetailLoaded && this.previews.length === 0) {
        Text(uiText('No previews'))
          .fontSize(12)
          .fontColor(themeSecondaryText())
      } else if (!this.isDetailLoaded && this.previews.length === 0) {
        Row({ space: 8 }) {
          LoadingProgress()
            .width(24)
            .height(24)
            .color(themePlaceholderColor())
          Text(uiText('Loading previews...'))
            .fontSize(12)
            .fontColor(themeSecondaryText())
        }
        .width('100%')
        .height(52)
        .justifyContent(FlexAlign.Center)
      } else {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.previews, (preview: GalleryPreview, index: number) => {
            PreviewTile({
              preview: preview,
              tileWidth: this.previewTileWidth(),
              imageHeight: this.previewTileHeight(),
              localFallbackPath: this.localPagePaths[preview.index] ?? '',  // F-140：preview.index 是 0-based（parser 里页码-1），直接对齐本地数组
              onSelectPreview: (selected: GalleryPreview) => {
                this.onSelectPreview(selected);
              }
            })
              .margin({
                right: (index + 1) % this.previewColumns() === 0 ? 0 : this.previewGap(),
                bottom: 12
              })
          }, (preview: GalleryPreview, index: number) => index.toString() + ':' + preview.index.toString() + ':' +
            preview.imageUrl)
        }
        .width('100%')
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(16)
    .backgroundColor(themeSurface())
    .onAppear(() => {
      this.syncContentWidthFromWindow();
    })
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      const width = Math.floor(newArea.width as number);
      if (width > 0 && !Number.isNaN(width) && Math.abs(this.contentWidth - width) >= 1) {
        this.contentWidth = width;
      }
    })
  }
}

@Component
export struct DetailPreviewJumpOverlay {
  @State popupWidth: number = 0;
  @State popupHeight: number = 0;
  @Prop totalPages: number = 0;
  @Prop initialPageIndex: number = 0;
  @State draftPageIndex: number = 0;
  onClose: (pageIndex: number) => void = (_pageIndex: number) => {};

  aboutToAppear(): void {
    this.syncDraftPage();
  }

  private syncDraftPage(): void {
    const maxIndex = Math.max(0, this.totalPages - 1);
    this.draftPageIndex = Math.max(0, Math.min(this.initialPageIndex, maxIndex));
  }

  private closeWithSelection(): void {
    const maxIndex = Math.max(0, this.totalPages - 1);
    this.onClose(Math.max(0, Math.min(this.draftPageIndex, maxIndex)));
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      PopupScrim({
        showCutout: this.popupWidth > 0 && this.popupHeight > 0,
        cutoutWidth: this.popupWidth,
        cutoutHeight: this.popupHeight,
        cutoutRadius: uiDialogSurfaceRadius(),
        onDismiss: () => {
          this.closeWithSelection();
        }
      })

      Column() {
        Text(uiText('Jump'))
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor(themePrimaryText())
          .width('100%')
        Text(uiText('Page') + ' ' + (this.draftPageIndex + 1).toString() + ' / ' +
          Math.max(1, this.totalPages).toString())
          .fontSize(15)
          .fontColor(themeSecondaryText())
          .width('100%')
          .margin({ top: 12, bottom: 12 })
        Slider({
          value: this.draftPageIndex,
          min: 0,
          max: Math.max(0, this.totalPages - 1),
          step: 1,
          style: SliderStyle.OutSet
        })
          .blockColor(themeAccentTextColor())
          .selectedColor(themeAccentTextColor())
          .trackColor(themeSurfaceVariant())
          .enabled(this.totalPages > 1)
          .onChange((value: number, _mode: SliderChangeMode) => {
            this.draftPageIndex = Math.round(value);
          })
        Button(uiText('Close'), { type: ButtonType.Normal, stateEffect: true })
          .height(38)
          .fontSize(14)
          .fontColor(uiMaterialForegroundColor(themeOnPrimaryText()))
          .backgroundColor(uiMaterialBackground(themePrimaryColor()))
          .margin({ top: 16 })
          .width('100%')
          .borderRadius(uiRadius(6))
          .backgroundEffect(uiTransparentButtonBackgroundEffect())
          .systemMaterial(uiButtonMaterial())
          .onClick(() => {
            this.closeWithSelection();
          })
      }
      .width('86%')
      .constraintSize({ maxWidth: 420 })
      .padding(18)
      .backgroundColor(uiMaterialBackground(uiDialogSurfaceBackground()))
      .shadow(uiDialogSurfaceShadow())
      .borderRadius(uiDialogSurfaceRadius())
      .backgroundBlurStyle(uiDialogBlurStyle(), uiDialogBlurOptions())
      .systemMaterial(uiDialogMaterial())
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        this.popupWidth = Number.parseFloat(newArea.width.toString());
        this.popupHeight = Number.parseFloat(newArea.height.toString());
      })
    }
    .width('100%')
    .height('100%')
  }
}

@Component
export struct PreviewRow {
  @Prop preview: GalleryPreview = createEmptyPreview();
  onSelectPreview: (preview: GalleryPreview) => void = () => {};

  build() {
    Row() {
      GalleryThumb({
        url: this.preview.imageUrl,
        widthValue: 74,
        heightValue: 54
      })
      Column() {
        Text(uiText('Page') + ' ' + (this.preview.index + 1).toString())
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(themePrimaryText())
        Text(this.preview.pageUrl)
          .fontSize(11)
          .fontColor(themeSecondaryText())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 5 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ left: 10 })
    }
    .width('100%')
    .margin({ top: 8 })
    .onClick(() => {
      this.onSelectPreview(this.preview);
    })
  }
}

@Component
export struct PreviewTile {
  @Prop preview: GalleryPreview = createEmptyPreview();
  @Prop tileWidth: number = 132;
  @Prop imageHeight: number = 96;
  // 云端预览图加载失败时兜底的本地页路径（按 preview.index 对应）。
  @Prop localFallbackPath: string = '';
  onSelectPreview: (preview: GalleryPreview) => void = () => {};

  build() {
    Column() {
      PreviewThumb({
        preview: this.preview,
        widthValue: this.tileWidth,
        heightValue: this.imageHeight,
        radiusValue: 4,
        localFallbackPath: this.localFallbackPath
      })
      Text((this.preview.index + 1).toString())
        .fontSize(11)
        .fontColor(themeSecondaryText())
        .margin({ top: 6 })
    }
    .width(this.tileWidth)
    .padding({ bottom: 2 })
    .alignItems(HorizontalAlign.Center)
    .onClick(() => {
      this.onSelectPreview(this.preview);
    })
  }
}

@Component
export struct PreviewThumb {
  @Prop @Watch('onPreviewChange') preview: GalleryPreview = createEmptyPreview();
  @Prop widthValue: number = 132;
  @Prop heightValue: number = 96;
  @Prop radiusValue: number = 4;
  // 云端预览图加载失败时的本地页兜底路径（F-114）。
  @Prop localFallbackPath: string = '';
  @State localUrl: string = '';
  @State loadFailed: boolean = false;
  private cachedUrl: string = '';
  // F-168：可见性懒加载——Flex 网格不是懒加载容器，几百格同时挂载会全部
  // 触发下载+裁剪（4 并发被瞬间打满），首滚必卡。只有滚进可见区才发请求。
  @State tileVisible: boolean = false;

  aboutToAppear(): void {
    if (this.preview.imageUrl.length === 0) {
      this.loadFailed = true;
    }
    // F-168：请求统一由 onVisibleAreaChange 触发（挂载时会先回调一次初始可见性）。
  }

  onPreviewChange(): void {
    if (this.preview.imageUrl.length > 0) {
      this.cacheThumb();
    } else {
      this.cachedUrl = '';
      this.localUrl = '';
      this.loadFailed = true;
    }
  }

  private cacheThumb(): void {
    const cacheKey = this.preview.imageUrl + '#' + this.preview.xOffset.toString() + ',' +
      this.preview.yOffset.toString() + ',' + this.preview.width.toString() + 'x' + this.preview.height.toString();
    if (this.preview.imageUrl.length === 0 ||
      (cacheKey === this.cachedUrl && (this.localUrl.length > 0 || this.loadFailed))) {
      return;
    }
    this.cachedUrl = cacheKey;
    // 本地页路径直接渲染：对账后的本地预览不需要也不应该走网络缓存。
    if (this.preview.imageUrl.startsWith('/') || this.preview.imageUrl.startsWith('file://')) {
      this.localUrl = readerLocalImageSource(this.preview.imageUrl);
      PREVIEW_THUMB_LOCAL_SOURCE_CACHE.set(cacheKey, this.localUrl);
      this.loadFailed = false;
      return;
    }
    const cachedLocalSource = PREVIEW_THUMB_LOCAL_SOURCE_CACHE.get(cacheKey);
    this.localUrl = cachedLocalSource === undefined ? '' : cachedLocalSource;
    this.loadFailed = false;
    if (this.localUrl.length > 0) {
      return;
    }
    // F-138：已下载到本地的图册，本地页存在就直接渲染，不再转圈等网络
    // （旧实现先走网络缓存，失败才落本地兜底——网络慢时每格都转圈，
    // 且内存缓存重开即清，重开 APP 依旧转圈）。
    if (this.localFallbackPath.length > 0) {
      try {
        fs.accessSync(this.localFallbackPath);
        this.localUrl = readerLocalImageSource(this.localFallbackPath);
        PREVIEW_THUMB_LOCAL_SOURCE_CACHE.set(cacheKey, this.localUrl);
        this.loadFailed = false;
        return;
      } catch (_error) {
        // 本地页不存在，继续走网络。
      }
    }
    if (!this.tileVisible) {
      // F-168：不可见不请求，滚进可见区再加载。
      return;
    }
    cachePreviewThumbnail(this.preview, (localPath: string) => {
      if (this.cachedUrl !== cacheKey) {
        return;
      }
      if (localPath.length > 0) {
        this.localUrl = readerLocalImageSource(localPath);
        PREVIEW_THUMB_LOCAL_SOURCE_CACHE.set(cacheKey, this.localUrl);
        this.loadFailed = false;
      }
    }, () => {
      if (this.cachedUrl !== cacheKey) {
        return;
      }
      // 云端预览图拉取失败：本地页兜底（能阅读就说明本地页存在）。
      if (this.localFallbackPath.length > 0) {
        this.localUrl = readerLocalImageSource(this.localFallbackPath);
        PREVIEW_THUMB_LOCAL_SOURCE_CACHE.set(cacheKey, this.localUrl);
        this.loadFailed = false;
        return;
      }
      this.localUrl = '';
      this.loadFailed = true;
    });
  }

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(themeSurfaceVariant())
        .borderRadius(uiRadius(this.radiusValue))

      if (this.loadFailed) {
        Column({ space: 4 }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(20)
            .fontColor([themePlaceholderColor()])
          Text((this.preview.index + 1).toString())
            .fontSize(10)
            .fontColor(themePlaceholderColor())
        }
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.cachedUrl = '';
          this.cacheThumb();
        })
      } else if (this.localUrl.length > 0) {
        Image(this.localUrl)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .syncLoad(false)
          .onError(() => {
            this.loadFailed = true;
          })
      } else {
        LoadingProgress()
          .width(28)
          .height(28)
          .color(themePlaceholderColor())
      }
    }
    .width(this.widthValue)
    .height(this.heightValue)
    .clip(true)
    .borderRadius(uiRadius(this.radiusValue))
    // F-168：滚进可见区才发起缩略图请求（挂载时不发），滚出不再触发。
    .onVisibleAreaChange([0, 0.15], (isVisible: boolean, _currentRatio: number) => {
      const wasVisible = this.tileVisible;
      this.tileVisible = isVisible;
      if (isVisible && !wasVisible && this.preview.imageUrl.length > 0 &&
        this.localUrl.length === 0 && !this.loadFailed) {
        this.cacheThumb();
      }
    })
  }
}

