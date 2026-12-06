import { GalleryComment } from '../../model/GalleryModels';
import { uiText } from '../../shared/AppRuntime';
import { DetailSectionRetry } from './DetailSectionRetry';
import { themeAccentTextColor, themePrimaryText, themeSecondaryText, themeSurface } from '../../shared/AppPalette';
import { GalleryCommentRow } from './CommentComponents';
import { uiCapsuleButtonBackground, uiRadius } from '../../shared/AppSurfaceStyle';
import {
  COMMENT_BLACKLIST_REVISION_KEY,
  ehCommentBlacklistStore
} from '../../services/EhCommentBlacklistStore';

@Component
export struct DetailComments {
  @StorageProp(COMMENT_BLACKLIST_REVISION_KEY) @Watch('refreshVisibleComments') blacklistRevision: number = 0;
  @Prop @Watch('refreshVisibleComments') comments: GalleryComment[] = [];
  @Prop isDetailLoaded: boolean = false;
  @Prop sectionFailed: boolean = false;
  @Prop sectionMessage: string = '';
  @Prop translateComments: boolean = false;
  onRetrySection: () => void = () => {};
  onComments: () => void = () => {};
  onVoteComment: (comment: GalleryComment, vote: number) => void = (_comment: GalleryComment, _vote: number) => {};
  onOpenGalleryLink: (url: string) => void = (_url: string) => {};
  @State visibleCommentItems: GalleryComment[] = [];

  aboutToAppear(): void {
    this.refreshVisibleComments();
  }

  private refreshVisibleComments(): void {
    this.visibleCommentItems = ehCommentBlacklistStore.filterComments(this.comments);
  }

  build() {
    Column() {
      Row() {
        Text(uiText('Comments'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(themePrimaryText())
          .layoutWeight(1)
        if (!this.isDetailLoaded) {
          Text(uiText('Loading...'))
            .fontSize(13)
            .fontColor(themeSecondaryText())
        } else if (this.visibleCommentItems.length > 0) {
          // F-154 合并（用户定稿）：写评论只走「全部评论」整页入口（页内输入框），
          // 详情页不再放独立的「写评论」按钮（原浮层整套已删）。
          // 用户补充：入口必须是胶囊按钮样式，让人一眼看出可点（视觉=按钮、
          // 实现仍是 Text——Button 的 onClick 在此场景不触发，F-154 已实证）。
          Text(uiText('All comments') + ' (' + this.visibleCommentItems.length.toString() + ')')
            .fontSize(13)
            .fontColor(themeAccentTextColor())
            .backgroundColor(uiCapsuleButtonBackground())
            .borderRadius(uiRadius(17))
            .padding({ left: 12, right: 12, top: 7, bottom: 7 })
            .onClick(() => {
              this.onComments();
            })
        } else {
          // 0 条评论也要有写入口：进评论页直接写（此前 0 条时无任何入口）。
          Text(uiText('Write comment'))
            .fontSize(13)
            .fontColor(themeAccentTextColor())
            .onClick(() => {
              this.onComments();
            })
        }
      }
      .width('100%')
      .margin({ bottom: 10 })

      if (this.sectionFailed) {
        DetailSectionRetry({
          sectionTitle: 'Comments',
          message: this.sectionMessage,
          onRetry: () => {
            this.onRetrySection();
          }
        })
      } else if (!this.isDetailLoaded) {
        Text(uiText('Loading comments...'))
          .fontSize(13)
          .fontColor(themeSecondaryText())
      } else if (this.visibleCommentItems.length === 0) {
        Text(uiText('No comments'))
          .fontSize(13)
          .fontColor(themeSecondaryText())
      } else {
        ForEach(this.visibleCommentItems.slice(0, 2), (comment: GalleryComment, index: number) => {
          GalleryCommentRow({
            comment: this.visibleCommentItems[index],
            maxLines: 4,
            compact: true,
            openGalleryLinksInApp: true,
            selectableText: false,
            rowClickable: true,
            translateComment: this.translateComments,
            onVoteComment: this.onVoteComment,
            onOpenGalleryLink: this.onOpenGalleryLink,
            onTapRow: this.onComments
          })
            .margin({ bottom: 6 })
        }, (comment: GalleryComment, index: number) => comment.id + ':' + index.toString())
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(16)
    .backgroundColor(themeSurface())
  }
}
