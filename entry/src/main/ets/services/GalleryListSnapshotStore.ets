import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { GalleryInfo } from '../model/GalleryModels';

// F-194：列表快照持久化。用户要求：主页/热门/收藏/搜索结果这类列表，重启后
// 尽量保留上次内容，联网刷新只由用户手动触发。
// 设计约束（用户明确反对「大量 json」）：
//   · 全部路由共用**一个** preferences 文件、一个 key；
//   · 每条记录只存列表渲染必需字段，且每个路由最多 120 条（当前页为主）；
//   · 只保存，不做增量日志。

const PREFERENCES_NAME: string = 'ehviewer_list_snapshots';
const VALUES_KEY: string = 'snapshots';
const MAX_ENTRIES_PER_ROUTE: number = 120;
const SAVE_DELAY_MS: number = 800;

export interface SnapshotGallery {
  gid: number;
  token: string;
  title: string;
  titleJpn: string;
  thumb: string;
  category: number;
  posted: string;
  uploader: string;
  rating: number;
  rated: boolean;
  simpleLanguage: string;
  simpleTags: string[];
  pages: number;
  thumbWidth: number;
  thumbHeight: number;
  favoriteSlot: number;
}

export interface ListSnapshot {
  keyword: string;
  requestUrl: string;
  resultCount: string;
  pageIndex: number;
  totalPages: number;
  scrollOffset: number;
  savedAt: number;
  galleries: SnapshotGallery[];
}

type SnapshotMap = Record<string, ListSnapshot>;

function toSnapshotGallery(item: GalleryInfo): SnapshotGallery {
  return {
    gid: item.gid,
    token: item.token ?? '',
    title: item.title ?? '',
    titleJpn: item.titleJpn ?? '',
    thumb: item.thumb ?? '',
    category: item.category ?? 0,
    posted: item.posted ?? '',
    uploader: item.uploader ?? '',
    rating: item.rating ?? 0,
    rated: item.rated === true,
    simpleLanguage: item.simpleLanguage ?? '',
    simpleTags: item.simpleTags === undefined ? [] : item.simpleTags,
    pages: item.pages ?? 0,
    thumbWidth: item.thumbWidth ?? 0,
    thumbHeight: item.thumbHeight ?? 0,
    favoriteSlot: item.favoriteSlot ?? 0
  };
}

export function snapshotToGallery(item: SnapshotGallery): GalleryInfo {
  return {
    gid: item.gid,
    token: item.token,
    title: item.title,
    titleJpn: item.titleJpn,
    thumb: item.thumb,
    category: item.category,
    posted: item.posted,
    uploader: item.uploader,
    rating: item.rating,
    rated: item.rated,
    simpleLanguage: item.simpleLanguage,
    simpleTags: item.simpleTags,
    pages: item.pages,
    thumbWidth: item.thumbWidth,
    thumbHeight: item.thumbHeight,
    favoriteSlot: item.favoriteSlot
  };
}

class GalleryListSnapshotStore {
  private data: SnapshotMap = {};
  private context?: common.UIAbilityContext;
  private loaded: boolean = false;
  private loadPromise: Promise<void> | null = null;
  private saveTimer: number = -1;
  private saveChain: Promise<void> = Promise.resolve();

  async ensureLoaded(context: common.UIAbilityContext): Promise<void> {
    this.context = context;
    if (this.loaded) {
      return;
    }
    if (this.loadPromise !== null) {
      await this.loadPromise;
      return;
    }
    this.loadPromise = this.load(context);
    await this.loadPromise;
  }

  isLoaded(): boolean {
    return this.loaded;
  }

  private async load(context: common.UIAbilityContext): Promise<void> {
    try {
      const prefs = await preferences.getPreferences(context, { name: PREFERENCES_NAME });
      const raw = await prefs.get(VALUES_KEY, '');
      if (typeof raw === 'string' && raw.length > 0) {
        this.data = JSON.parse(raw) as SnapshotMap;
      }
      console.info('[ListSnapshot] loaded routes=' + Object.keys(this.data).length.toString());
    } catch (_error) {
      this.data = {};
    }
    this.loaded = true;
  }

  get(key: string): ListSnapshot | undefined {
    return this.data[key];
  }

  put(key: string, snapshot: ListSnapshot): void {
    const galleries = snapshot.galleries.length > MAX_ENTRIES_PER_ROUTE ?
      snapshot.galleries.slice(0, MAX_ENTRIES_PER_ROUTE) : snapshot.galleries;
    this.data[key] = {
      keyword: snapshot.keyword,
      requestUrl: snapshot.requestUrl,
      resultCount: snapshot.resultCount,
      pageIndex: snapshot.pageIndex,
      totalPages: snapshot.totalPages,
      scrollOffset: snapshot.scrollOffset,
      savedAt: Date.now(),
      galleries: galleries
    };
    this.scheduleSave();
  }

  saveFromItems(key: string, keyword: string, requestUrl: string, resultCount: string,
    pageIndex: number, totalPages: number, scrollOffset: number, items: GalleryInfo[]): void {
    const compact: SnapshotGallery[] = [];
    const limit = items.length > MAX_ENTRIES_PER_ROUTE ? MAX_ENTRIES_PER_ROUTE : items.length;
    for (let i = 0; i < limit; i++) {
      compact.push(toSnapshotGallery(items[i]));
    }
    this.put(key, {
      keyword: keyword,
      requestUrl: requestUrl,
      resultCount: resultCount,
      pageIndex: pageIndex,
      totalPages: totalPages,
      scrollOffset: scrollOffset,
      savedAt: Date.now(),
      galleries: compact
    });
  }

  private scheduleSave(): void {
    if (this.saveTimer !== -1) {
      return;
    }
    this.saveTimer = setTimeout(() => {
      this.saveTimer = -1;
      this.flush().catch(() => {
      });
    }, SAVE_DELAY_MS) as number;
  }

  async flush(): Promise<void> {
    const context = this.context;
    if (context === undefined) {
      return;
    }
    const payload = JSON.stringify(this.data);
    this.saveChain = this.saveChain.then(async () => {
      try {
        const prefs = await preferences.getPreferences(context, { name: PREFERENCES_NAME });
        await prefs.put(VALUES_KEY, payload);
        await prefs.flush();
      } catch (_error) {
      }
    });
    await this.saveChain;
  }
}

export const galleryListSnapshotStore: GalleryListSnapshotStore = new GalleryListSnapshotStore();
