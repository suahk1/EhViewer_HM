// 远程存储密码的系统级加密存取封装。
// 密码真身放在 asset store（随设备加密、仅本应用可读），Preferences 里只留
// `asset:<alias>` 占位符。这样手动 JSON 备份、preferences 文件、以及任何把
// 应用目录拷走的场景都拿不到明文密码。
// 不设 IS_PERSISTENT 属性：无需申请受限权限 STORE_PERSISTENT_DATA，
// 密码随应用卸载清除，重装后重输一次，符合这类凭据的预期生命周期。

import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { logRemoteStorageWarn } from './RemoteStorageLog';

const ASSET_ALIAS_PREFIX: string = 'remote_storage_pwd_';

export function remoteStorageAliasFor(profileId: string): string {
  return ASSET_ALIAS_PREFIX + profileId;
}

export function assetPasswordPlaceholder(profileId: string): string {
  return 'asset:' + remoteStorageAliasFor(profileId);
}

export function isAssetPasswordPlaceholder(password: string): boolean {
  return password.indexOf('asset:' + ASSET_ALIAS_PREFIX) === 0;
}

function textToBytes(text: string): Uint8Array {
  const encoder = util.TextEncoder.create('utf-8');
  return encoder.encodeInto(text);
}

function bytesToText(bytes: Uint8Array): string {
  const decoder = util.TextDecoder.create('utf-8');
  return decoder.decodeToString(bytes);
}

function aliasQueryMap(alias: string): asset.AssetMap {
  const attrs: asset.AssetMap = new Map<asset.Tag, asset.Value>();
  attrs.set(asset.Tag.ALIAS, textToBytes(alias));
  return attrs;
}

// 幂等写入：先删旧值再 add，覆盖同 id 的历史密码。
export function saveRemoteStoragePassword(profileId: string, password: string): boolean {
  if (password.length === 0) {
    removeRemoteStoragePassword(profileId);
    return true;
  }
  const alias = remoteStorageAliasFor(profileId);
  try {
    try {
      asset.removeSync(aliasQueryMap(alias));
    } catch (_notFound) {
      // 首次写入没有旧值，忽略。
    }
    const attrs: asset.AssetMap = new Map<asset.Tag, asset.Value>();
    attrs.set(asset.Tag.ALIAS, textToBytes(alias));
    attrs.set(asset.Tag.SECRET, textToBytes(password));
    attrs.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
    asset.addSync(attrs);
    return true;
  } catch (error) {
    logRemoteStorageWarn('asset password save failed id=' + profileId + ' error=' + String(error));
    return false;
  }
}

export function loadRemoteStoragePassword(profileId: string): string {
  const alias = remoteStorageAliasFor(profileId);
  try {
    const query: asset.AssetMap = new Map<asset.Tag, asset.Value>();
    query.set(asset.Tag.ALIAS, textToBytes(alias));
    query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
    const results: asset.AssetMap[] = asset.querySync(query);
    for (let i = 0; i < results.length; i++) {
      if (results[i].has(asset.Tag.SECRET)) {
        const value = results[i].get(asset.Tag.SECRET) as Uint8Array;
        return bytesToText(value);
      }
    }
    return '';
  } catch (error) {
    logRemoteStorageWarn('asset password load failed id=' + profileId + ' error=' + String(error));
    return '';
  }
}

export function removeRemoteStoragePassword(profileId: string): void {
  try {
    asset.removeSync(aliasQueryMap(remoteStorageAliasFor(profileId)));
  } catch (_notFound) {
    // 没有旧值，无需处理。
  }
}

// ---- 通用接口（远程存储密码之外的长凭据复用，例如 E 站登录 cookie）----

export function saveSecretText(alias: string, value: string): boolean {
  if (value.length === 0) {
    removeSecretText(alias);
    return true;
  }
  try {
    try {
      asset.removeSync(aliasQueryMap(alias));
    } catch (_notFound) {
    }
    const attrs: asset.AssetMap = new Map<asset.Tag, asset.Value>();
    attrs.set(asset.Tag.ALIAS, textToBytes(alias));
    attrs.set(asset.Tag.SECRET, textToBytes(value));
    attrs.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
    asset.addSync(attrs);
    return true;
  } catch (error) {
    logRemoteStorageWarn('asset secret save failed alias=' + alias + ' error=' + String(error));
    return false;
  }
}

export function loadSecretText(alias: string): string {
  try {
    const query: asset.AssetMap = new Map<asset.Tag, asset.Value>();
    query.set(asset.Tag.ALIAS, textToBytes(alias));
    query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
    const results: asset.AssetMap[] = asset.querySync(query);
    for (let i = 0; i < results.length; i++) {
      if (results[i].has(asset.Tag.SECRET)) {
        return bytesToText(results[i].get(asset.Tag.SECRET) as Uint8Array);
      }
    }
    return '';
  } catch (error) {
    logRemoteStorageWarn('asset secret load failed alias=' + alias + ' error=' + String(error));
    return '';
  }
}

export function removeSecretText(alias: string): void {
  try {
    asset.removeSync(aliasQueryMap(alias));
  } catch (_notFound) {
  }
}
