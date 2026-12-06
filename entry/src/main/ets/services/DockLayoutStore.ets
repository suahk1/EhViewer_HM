import { appSettingsStore } from './AppSettingsStore';

// F-198：底坞（dock）布局配置。
// 模式一 Fixed：现在这套固定四项（主页/收藏/下载/设置），其余四项走右侧箭头。
// 模式二 Custom：8 个一级页面里任选 4 个放底栏并可拖动排序，其余自动进箭头菜单。

export const DOCK_MODE_FIXED: string = 'Fixed';
export const DOCK_MODE_CUSTOM: string = 'Custom';
export const DOCK_MODE_SETTING_KEY: string = 'dock_mode';
export const DOCK_ITEMS_SETTING_KEY: string = 'dock_items';
export const DOCK_REVISION_KEY: string = 'dockLayoutRevision';
export const DOCK_SIZE: number = 4;

export interface DockPageDef {
  key: string;
  routeName: string;
  label: string;
  icon: string;
  symbol: string;
  symbolActive: string;
}

// 顺序即成设置面板里的默认展示顺序。
// routeName 必须与 GalleryRoute 枚举值逐字一致（小写）：FloatingDock 用它 as 成
// 枚举后做选中态比较与路由切换，写错大小写会让所有 dock 点击落进 RouteContent
// 的 else 分支（表现为点什么都进设置页）。
export const DOCK_ALL_PAGES: DockPageDef[] = [
  { key: 'home', routeName: 'home', label: 'Homepage', icon: 'home',
    symbol: 'sys.symbol.house', symbolActive: 'sys.symbol.house_fill' },
  { key: 'favorites', routeName: 'favorites', label: 'Favourite', icon: 'favorites',
    symbol: 'sys.symbol.heart', symbolActive: 'sys.symbol.heart_fill' },
  { key: 'downloads', routeName: 'downloads', label: 'Download', icon: 'downloads',
    symbol: 'sys.symbol.arrow_down_circle', symbolActive: 'sys.symbol.arrow_down_to_line_circle_fill' },
  { key: 'settings', routeName: 'settings', label: 'Settings', icon: 'settings',
    symbol: 'sys.symbol.gearshape', symbolActive: 'sys.symbol.gearshape_fill' },
  { key: 'subscription', routeName: 'subscription', label: 'Subscription', icon: 'subscription',
    symbol: 'sys.symbol.book', symbolActive: 'sys.symbol.book' },
  { key: 'whatshot', routeName: 'whats_hot', label: "What's Hot", icon: 'whatshot',
    symbol: 'sys.symbol.flame', symbolActive: 'sys.symbol.flame' },
  { key: 'toplists', routeName: 'top_lists', label: 'Top Lists', icon: 'toplist',
    symbol: 'sys.symbol.list_number', symbolActive: 'sys.symbol.list_number' },
  { key: 'history', routeName: 'history', label: 'History', icon: 'history',
    symbol: 'sys.symbol.clock', symbolActive: 'sys.symbol.clock' }
];

const DEFAULT_DOCK_ITEMS: string[] = ['home', 'favorites', 'downloads', 'settings'];

export function dockMode(): string {
  const value = appSettingsStore.getValue(DOCK_MODE_SETTING_KEY, DOCK_MODE_FIXED);
  return value === DOCK_MODE_CUSTOM ? DOCK_MODE_CUSTOM : DOCK_MODE_FIXED;
}

export function dockPageByKey(key: string): DockPageDef | undefined {
  for (let i = 0; i < DOCK_ALL_PAGES.length; i++) {
    if (DOCK_ALL_PAGES[i].key === key) {
      return DOCK_ALL_PAGES[i];
    }
  }
  return undefined;
}

// 底栏顺序：自定义模式下按保存顺序；固定模式用默认四项。
// 只保留合法 key、去重、最多 DOCK_SIZE 个；不足时用剩余页面补齐，避免空槽。
export function dockItemKeys(): string[] {
  const raw: string = appSettingsStore.getValue(DOCK_ITEMS_SETTING_KEY, '');
  const parsed: string[] = [];
  if (dockMode() === DOCK_MODE_CUSTOM && raw.length > 0) {
    const parts: string[] = raw.split(',');
    for (let i = 0; i < parts.length; i++) {
      const key = parts[i].trim();
      if (key.length > 0 && dockPageByKey(key) !== undefined && parsed.indexOf(key) < 0) {
        parsed.push(key);
      }
    }
  } else {
    for (let i = 0; i < DEFAULT_DOCK_ITEMS.length; i++) {
      parsed.push(DEFAULT_DOCK_ITEMS[i]);
    }
  }
  if (parsed.length > DOCK_SIZE) {
    parsed.length = DOCK_SIZE;
  }
  for (let i = 0; i < DOCK_ALL_PAGES.length && parsed.length < DOCK_SIZE; i++) {
    const key = DOCK_ALL_PAGES[i].key;
    if (parsed.indexOf(key) < 0) {
      parsed.push(key);
    }
  }
  return parsed;
}

export function dockMoreKeys(): string[] {
  const dock = dockItemKeys();
  const rest: string[] = [];
  for (let i = 0; i < DOCK_ALL_PAGES.length; i++) {
    if (dock.indexOf(DOCK_ALL_PAGES[i].key) < 0) {
      rest.push(DOCK_ALL_PAGES[i].key);
    }
  }
  return rest;
}

export function saveDockItemKeys(keys: string[]): void {
  appSettingsStore.setValue(DOCK_ITEMS_SETTING_KEY, keys.join(','));
  bumpDockRevision();
}

export function saveDockMode(mode: string): void {
  appSettingsStore.setValue(DOCK_MODE_SETTING_KEY,
    mode === DOCK_MODE_CUSTOM ? DOCK_MODE_CUSTOM : DOCK_MODE_FIXED);
  bumpDockRevision();
}

export function resetDockItems(): void {
  saveDockItemKeys(DEFAULT_DOCK_ITEMS);
}

export function dockLayoutRevision(): number {
  return AppStorage.get<number>(DOCK_REVISION_KEY) ?? 0;
}

export function bumpDockRevision(): void {
  const current = dockLayoutRevision();
  AppStorage.setOrCreate<number>(DOCK_REVISION_KEY, current + 1);
}
