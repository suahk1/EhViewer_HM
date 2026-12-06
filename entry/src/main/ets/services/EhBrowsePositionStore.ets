import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PREFERENCES_NAME: string = 'ehviewer_browse_positions';
const VALUES_KEY: string = 'positions';

export interface BrowsePosition {
  anchorId: string;
  anchorIndex: number;
  offset: number;
}

export interface BrowsePositionsBackupInfo {
  bookmarkDrawer?: BrowsePosition;
  downloads?: BrowsePosition;
  // 通用列表（主页/收藏等）按场景 key 持久化（F-135）。
  routes?: Record<string, BrowsePosition>;
}

function emptyBrowsePosition(): BrowsePosition {
  return { anchorId: '', anchorIndex: 0, offset: 0 };
}

function normalizeBrowsePosition(value: BrowsePosition | undefined): BrowsePosition {
  if (value === undefined) {
    return emptyBrowsePosition();
  }
  return {
    anchorId: typeof value.anchorId === 'string' ? value.anchorId : '',
    anchorIndex: Number.isFinite(value.anchorIndex) ? Math.max(0, Math.floor(value.anchorIndex)) : 0,
    offset: Number.isFinite(value.offset) ? Math.max(0, value.offset) : 0
  };
}

function cloneBrowsePosition(value: BrowsePosition): BrowsePosition {
  return { anchorId: value.anchorId, anchorIndex: value.anchorIndex, offset: value.offset };
}

export class EhBrowsePositionStore {
  private bookmarkDrawer: BrowsePosition = emptyBrowsePosition();
  private downloads: BrowsePosition = emptyBrowsePosition();
  private routes: Record<string, BrowsePosition> = {};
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

  getBookmarkDrawerPosition(): BrowsePosition {
    return cloneBrowsePosition(this.bookmarkDrawer);
  }

  getDownloadPosition(): BrowsePosition {
    return cloneBrowsePosition(this.downloads);
  }

  getRoutePosition(key: string): BrowsePosition {
    const value = this.routes[key];
    return cloneBrowsePosition(value === undefined ? emptyBrowsePosition() : value);
  }

  updateRoutePosition(key: string, anchorId: string, anchorIndex: number, offset: number): void {
    if (key.length === 0) {
      return;
    }
    this.routes[key] = normalizeBrowsePosition({
      anchorId: anchorId,
      anchorIndex: anchorIndex,
      offset: offset
    });
    this.scheduleSave();
  }

  getBackupInfo(): BrowsePositionsBackupInfo {
    const routes: Record<string, BrowsePosition> = {};
    const keys = Object.keys(this.routes);
    for (let i = 0; i < keys.length; i++) {
      routes[keys[i]] = cloneBrowsePosition(this.routes[keys[i]]);
    }
    return {
      bookmarkDrawer: cloneBrowsePosition(this.bookmarkDrawer),
      downloads: cloneBrowsePosition(this.downloads),
      routes: routes
    };
  }

  importBackupInfo(value: BrowsePositionsBackupInfo): void {
    if (value.bookmarkDrawer !== undefined) {
      this.bookmarkDrawer = normalizeBrowsePosition(value.bookmarkDrawer);
    }
    if (value.downloads !== undefined) {
      this.downloads = normalizeBrowsePosition(value.downloads);
    }
    if (value.routes !== undefined) {
      const keys = Object.keys(value.routes);
      for (let i = 0; i < keys.length; i++) {
        this.routes[keys[i]] = normalizeBrowsePosition(value.routes[keys[i]]);
      }
    }
    this.scheduleSave();
  }

  updateBookmarkDrawerPosition(anchorId: string, anchorIndex: number, offset: number): void {
    this.bookmarkDrawer = normalizeBrowsePosition({
      anchorId: anchorId,
      anchorIndex: anchorIndex,
      offset: offset
    });
    this.scheduleSave();
  }

  updateDownloadPosition(anchorId: string, anchorIndex: number, offset: number): void {
    this.downloads = normalizeBrowsePosition({
      anchorId: anchorId,
      anchorIndex: anchorIndex,
      offset: offset
    });
    this.scheduleSave();
  }

  flush(): void {
    if (this.saveTimer >= 0) {
      clearTimeout(this.saveTimer);
      this.saveTimer = -1;
    }
    this.queueSave();
  }

  async save(context: common.UIAbilityContext): Promise<void> {
    this.context = context;
    if (this.saveTimer >= 0) {
      clearTimeout(this.saveTimer);
      this.saveTimer = -1;
    }
    const pending = this.enqueueSave(context, this.getBackupInfo());
    await pending;
  }

  private async load(context: common.UIAbilityContext): Promise<void> {
    try {
      const prefs = await preferences.getPreferences(context, { name: PREFERENCES_NAME });
      const raw = await prefs.get(VALUES_KEY, '');
      if (typeof raw === 'string' && raw.length > 0) {
        const parsed = JSON.parse(raw) as BrowsePositionsBackupInfo;
        this.bookmarkDrawer = normalizeBrowsePosition(parsed.bookmarkDrawer);
        this.downloads = normalizeBrowsePosition(parsed.downloads);
        if (parsed.routes !== undefined) {
          const keys = Object.keys(parsed.routes);
          for (let i = 0; i < keys.length; i++) {
            this.routes[keys[i]] = normalizeBrowsePosition(parsed.routes[keys[i]]);
          }
        }
      }
    } catch (error) {
      this.bookmarkDrawer = emptyBrowsePosition();
      this.downloads = emptyBrowsePosition();
      this.routes = {};
    } finally {
      this.loaded = true;
      this.loadPromise = null;
    }
  }

  private scheduleSave(): void {
    if (!this.loaded || this.context === undefined) {
      return;
    }
    if (this.saveTimer >= 0) {
      clearTimeout(this.saveTimer);
    }
    this.saveTimer = setTimeout(() => {
      this.saveTimer = -1;
      this.queueSave();
    }, 240);
  }

  private queueSave(): void {
    const context = this.context;
    if (!this.loaded || context === undefined) {
      return;
    }
    this.enqueueSave(context, this.getBackupInfo());
  }

  private enqueueSave(context: common.UIAbilityContext, snapshot: BrowsePositionsBackupInfo): Promise<void> {
    const pending = this.saveChain.then(async () => {
      const prefs = await preferences.getPreferences(context, { name: PREFERENCES_NAME });
      await prefs.put(VALUES_KEY, JSON.stringify(snapshot));
      await prefs.flush();
    });
    this.saveChain = pending.catch(() => {});
    return pending;
  }
}

export const ehBrowsePositionStore: EhBrowsePositionStore = new EhBrowsePositionStore();
