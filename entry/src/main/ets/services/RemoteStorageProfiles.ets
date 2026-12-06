import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import {
  createRemoteStorageProfileId,
  isValidRemoteStorageUrl,
  normalizeRemoteStorageBasePath,
  normalizeRemoteStoragePort,
  normalizeRemoteStorageUrl,
  remoteStorageApplyPort,
  remoteStorageHost,
  remoteStoragePortFromUrl
} from './RemoteStorageSupport';
import { syncTombstoneStore } from './SyncTombstoneStore';
import {
  assetPasswordPlaceholder,
  isAssetPasswordPlaceholder,
  loadRemoteStoragePassword,
  removeRemoteStoragePassword,
  saveRemoteStoragePassword
} from './RemoteStorageAssetStore';

const SYNC_SECTION_REMOTE_STORAGE: string = 'remoteStorage';

export const REMOTE_STORAGE_KIND_WEBDAV: string = 'webdav';
export const REMOTE_STORAGE_PURPOSE_BACKUP: string = 'backup';
export const REMOTE_STORAGE_PURPOSE_SYNC: string = 'sync';
export const REMOTE_STORAGE_PURPOSE_DOWNLOADS: string = 'downloads';
export const REMOTE_STORAGE_REVISION_KEY: string = 'remoteStorageRevision';

const PREFERENCES_NAME: string = 'ehviewer_remote_storage';
const PROFILES_KEY: string = 'profiles';
const MAX_REMOTE_STORAGE_PROFILES: number = 12;

export interface RemoteStorageProfile {
  id: string;
  name: string;
  kind: string;
  url: string;
  port: string;
  username: string;
  password: string;
  basePath: string;
  useForBackup: boolean;
  useForSync: boolean;
  useForDownloads: boolean;
  ignoreCertificate: boolean;
  updatedAt: number;
}

export function remoteStorageKindLabel(kind: string): string {
  return kind === REMOTE_STORAGE_KIND_WEBDAV ? 'WebDAV' : kind;
}

export function normalizeRemoteStorageProfile(profile: RemoteStorageProfile): RemoteStorageProfile {
  const url = normalizeRemoteStorageUrl(profile.url);
  const urlPort = remoteStoragePortFromUrl(url);
  let port = typeof profile.port === 'string' ? normalizeRemoteStoragePort(profile.port) : '';
  // 端口优先级：地址里的显式端口 > 端口框 > 默认表（HTTP 5005 / HTTPS 5006）。
  // 之前端口框的值会无条件覆盖地址里的端口，粘贴 https://host:5006 的地址
  // 却按默认 5005 连不上的问题就出在这里。
  if (urlPort.length > 0) {
    port = urlPort;
  } else if (port.length === 0) {
    port = url.toLowerCase().indexOf('https://') === 0 ? '5006' : '5005';
  }
  return {
    id: profile.id.trim().length > 0 ? profile.id.trim() : createRemoteStorageProfileId(),
    name: profile.name.trim(),
    kind: profile.kind === REMOTE_STORAGE_KIND_WEBDAV ? profile.kind : REMOTE_STORAGE_KIND_WEBDAV,
    url: url,
    port: port,
    username: profile.username.trim(),
    password: profile.password,
    basePath: normalizeRemoteStorageBasePath(profile.basePath),
    useForBackup: profile.useForBackup,
    useForSync: profile.useForSync,
    useForDownloads: profile.useForDownloads,
    ignoreCertificate: profile.ignoreCertificate === true,
    updatedAt: profile.updatedAt > 0 ? profile.updatedAt : Date.now()
  };
}

export function remoteStorageProfileDisplayName(profile: RemoteStorageProfile): string {
  if (profile.name.length > 0) {
    return profile.name;
  }
  const host = remoteStorageHost(profile.url);
  return host.length > 0 ? host : remoteStorageKindLabel(profile.kind);
}
export function remoteStorageProfileSummary(profile: RemoteStorageProfile): string {
  const host = remoteStorageHost(remoteStorageApplyPort(profile.url, profile.port));
  const base = profile.basePath.length > 0 ? profile.basePath : '/';
  return host.length > 0 ? host + ' · ' + base : base;
}

export function remoteStorageProfileForPurpose(profiles: RemoteStorageProfile[], purpose: string): RemoteStorageProfile | null {
  for (let i = 0; i < profiles.length; i++) {
    const profile = profiles[i];
    if ((purpose === REMOTE_STORAGE_PURPOSE_BACKUP && profile.useForBackup) ||
      (purpose === REMOTE_STORAGE_PURPOSE_SYNC && profile.useForSync) ||
      (purpose === REMOTE_STORAGE_PURPOSE_DOWNLOADS && profile.useForDownloads)) {
      return profile;
    }
  }
  return null;
}

export function cloneRemoteStorageProfiles(profiles: RemoteStorageProfile[]): RemoteStorageProfile[] {
  const cloned: RemoteStorageProfile[] = [];
  for (let i = 0; i < profiles.length; i++) {
    cloned.push(normalizeRemoteStorageProfile(profiles[i]));
  }
  return cloned;
}

export function parseRemoteStorageProfiles(raw: string): RemoteStorageProfile[] {
  const parsed: RemoteStorageProfile[] = [];
  if (raw.trim().length === 0) {
    return parsed;
  }
  try {
    const value = JSON.parse(raw) as RemoteStorageProfile[] | null;
    if (value === null || !Array.isArray(value)) {
      return parsed;
    }
    for (let i = 0; i < value.length && parsed.length < MAX_REMOTE_STORAGE_PROFILES; i++) {
      const item = value[i];
      if (item === null || item === undefined || typeof item !== 'object') {
        continue;
      }
      const profile = normalizeRemoteStorageProfile(item);
      if (isValidRemoteStorageUrl(profile.url)) {
        parsed.push(profile);
      }
    }
  } catch (error) {
    return parsed;
  }
  return parsed;
}

export class RemoteStorageProfileStore {
  private items: RemoteStorageProfile[] = [];
  private loaded: boolean = false;
  private loadPromise: Promise<void> | null = null;
  private mutations: Promise<void> = Promise.resolve();

  async ensureLoaded(context: common.UIAbilityContext): Promise<void> {
    if (this.loaded) {
      return;
    }
    const loading: Promise<void> = this.loadPromise ?? this.loadNow(context);
    this.loadPromise = loading;
    try {
      await loading;
    } finally {
      if (this.loadPromise === loading) this.loadPromise = null;
    }
  }

  private async loadNow(context: common.UIAbilityContext): Promise<void> {
    const prefs = await preferences.getPreferences(context, { name: PREFERENCES_NAME });
    const raw = await prefs.get(PROFILES_KEY, '[]');
    const parsed = parseRemoteStorageProfiles(typeof raw === 'string' ? raw : '[]');
    let migrated = false;
    for (let i = 0; i < parsed.length; i++) {
      const profile = parsed[i];
      if (profile.password.length === 0) {
        continue;
      }
      if (isAssetPasswordPlaceholder(profile.password)) {
        // Preferences 里是占位符：从 asset 取回真身放进内存（不回写文件）。
        const aliasId = profile.password.substring('asset:'.length).replace('remote_storage_pwd_', '');
        profile.password = loadRemoteStoragePassword(aliasId);
      } else {
        // 旧格式明文：一次性迁入 asset，文件里改回占位符。
        if (saveRemoteStoragePassword(profile.id, profile.password)) {
          profile.password = assetPasswordPlaceholder(profile.id);
          migrated = true;
        }
        // asset 写入失败时保留明文（降级为旧行为），下次加载再试。
      }
    }
    this.items = parsed;
    this.loaded = true;
    if (migrated) {
      await this.persist(context, this.items);
    }
  }

  getProfiles(): RemoteStorageProfile[] {
    return cloneRemoteStorageProfiles(this.items);
  }

  getProfile(id: string): RemoteStorageProfile | null {
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].id === id) {
        return normalizeRemoteStorageProfile(this.items[i]);
      }
    }
    return null;
  }

  profileForPurpose(purpose: string): RemoteStorageProfile | null {
    return remoteStorageProfileForPurpose(this.items, purpose);
  }

  async upsert(context: common.UIAbilityContext, profile: RemoteStorageProfile,
    recordClear: boolean = true): Promise<RemoteStorageProfile | null> {
    const snapshot = normalizeRemoteStorageProfile(profile);
    const operation = this.mutations.then(() => this.upsertNow(context, snapshot, recordClear));
    this.mutations = operation.then(() => {}, () => {});
    return operation;
  }

  private async upsertNow(context: common.UIAbilityContext, profile: RemoteStorageProfile,
    recordClear: boolean): Promise<RemoteStorageProfile | null> {
    await this.ensureLoaded(context);
    const normalized = normalizeRemoteStorageProfile(profile);
    if (!isValidRemoteStorageUrl(normalized.url)) {
      return null;
    }
    let replaced = false;
    const next: RemoteStorageProfile[] = [];
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].id === normalized.id) {
        next.push(normalized);
        replaced = true;
      } else {
        next.push(normalizeRemoteStorageProfile(this.items[i]));
      }
    }
    if (!replaced) {
      if (next.length >= MAX_REMOTE_STORAGE_PROFILES) {
        return null;
      }
      next.push(normalized);
    }
    await this.persist(context, next);
    this.items = next;
    if (recordClear) {
      syncTombstoneStore.recordClear(context, SYNC_SECTION_REMOTE_STORAGE, normalized.id);
    }
    this.notifyChanged();
    return normalized;
  }

  async remove(context: common.UIAbilityContext, id: string): Promise<boolean> {
    const operation = this.mutations.then(() => this.removeNow(context, id));
    this.mutations = operation.then(() => {}, () => {});
    return operation;
  }

  private async removeNow(context: common.UIAbilityContext, id: string): Promise<boolean> {
    await this.ensureLoaded(context);
    const next: RemoteStorageProfile[] = [];
    let removed = false;
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].id === id) {
        removed = true;
      } else {
        next.push(this.items[i]);
      }
    }
    if (!removed) {
      return false;
    }
    removeRemoteStoragePassword(id);
    await this.persist(context, next);
    this.items = next;
    syncTombstoneStore.recordDeletion(context, SYNC_SECTION_REMOTE_STORAGE, id);
    this.notifyChanged();
    return true;
  }

  private async persist(context: common.UIAbilityContext, profiles: RemoteStorageProfile[]): Promise<void> {
    // 落盘前把明文密码移进 asset store，序列化到 Preferences 的只有占位符。
    // asset 写入失败的 profile 保留明文（降级为旧行为），不阻断保存。
    const serialized: RemoteStorageProfile[] = [];
    for (let i = 0; i < profiles.length; i++) {
      const profile = profiles[i];
      if (profile.password.length > 0 && !isAssetPasswordPlaceholder(profile.password)) {
        if (saveRemoteStoragePassword(profile.id, profile.password)) {
          const placeholderProfile: RemoteStorageProfile = {
            id: profile.id,
            name: profile.name,
            kind: profile.kind,
            url: profile.url,
            port: profile.port,
            username: profile.username,
            password: assetPasswordPlaceholder(profile.id),
            basePath: profile.basePath,
            useForBackup: profile.useForBackup,
            useForSync: profile.useForSync,
            useForDownloads: profile.useForDownloads,
            ignoreCertificate: profile.ignoreCertificate,
            updatedAt: profile.updatedAt
          };
          serialized.push(placeholderProfile);
          continue;
        }
      }
      serialized.push(profile);
    }
    const prefs = await preferences.getPreferences(context, { name: PREFERENCES_NAME });
    const previous = await prefs.get(PROFILES_KEY, '[]');
    try {
      await prefs.put(PROFILES_KEY, JSON.stringify(serialized));
      await prefs.flush();
    } catch (error) {
      // put() updates the Preferences cache before flush(); undo it on failure.
      await prefs.put(PROFILES_KEY, previous);
      throw new Error('Remote storage save failed');
    }
  }

  private notifyChanged(): void {
    const revision = AppStorage.get<number>(REMOTE_STORAGE_REVISION_KEY) ?? 0;
    AppStorage.setOrCreate<number>(REMOTE_STORAGE_REVISION_KEY, revision + 1);
  }
}

export const remoteStorageProfileStore = new RemoteStorageProfileStore();
