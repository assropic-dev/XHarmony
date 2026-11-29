import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';

type RecordName = 'authorization' | 'session';

function utf8(value: string): Uint8Array {
  return util.TextEncoder.create('utf-8').encodeInto(value);
}

function asText(value: Uint8Array): string {
  return util.TextDecoder.create('utf-8').decodeToString(value);
}

function match(tag: asset.Tag, value: Uint8Array): asset.AssetMap {
  const query = new Map<asset.Tag, asset.Value>();
  query.set(tag, value);
  return query;
}

function readAsset(alias: string): Uint8Array | undefined {
  const query = match(asset.Tag.ALIAS, utf8(alias));
  query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
  try {
    const values = asset.querySync(query);
    return values.length ? values[0].get(asset.Tag.SECRET) as Uint8Array : undefined;
  } catch (err) {
    if ((err as BusinessError).code === asset.ErrorCode.NOT_FOUND) return undefined;
    throw new Error('无法读取系统安全存储，请解锁设备后重试。');
  }
}

function removeAsset(alias: string): boolean {
  try {
    asset.removeSync(match(asset.Tag.ALIAS, utf8(alias)));
    return true;
  } catch (err) {
    if ((err as BusinessError).code === asset.ErrorCode.NOT_FOUND) return false;
    throw new Error('无法清除系统安全存储中的授权记录。');
  }
}

function writeAsset(alias: string, value: Uint8Array): void {
  const attributes = match(asset.Tag.ALIAS, utf8(alias));
  attributes.set(asset.Tag.SECRET, value);
  attributes.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_UNLOCKED);
  attributes.set(asset.Tag.SYNC_TYPE, asset.SyncType.NEVER);
  attributes.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
  try {
    asset.addSync(attributes);
  } catch (_err) {
    throw new Error('无法把授权记录保存到系统安全存储。');
  }
}

interface AssetIndex {
  slot: string;
  parts: number;
}

// AssetStore allows 1024 bytes per protected value. Publish the new slot only after every piece is stored.
export class XOAuthVault {
  private prefix(name: RecordName): string {
    return 'xharmony.oauth2.v1.' + name;
  }

  private index(prefix: string): AssetIndex | undefined {
    const bytes = readAsset(prefix + '.index');
    if (!bytes) return undefined;
    const fields = asText(bytes).split('.');
    const parts = Number(fields[1]);
    if (fields.length !== 2 || !['a', 'b'].includes(fields[0]) || !Number.isInteger(parts) || parts < 1 || parts > 64) {
      throw new Error('系统安全存储中的授权索引无效。');
    }
    return { slot: fields[0], parts: parts };
  }

  private clearSlot(prefix: string, slot: string, committedParts: number = 0): void {
    const group = prefix + '.' + slot;
    const plan = readAsset(group + '.parts');
    let count = plan ? Number(asText(plan)) : committedParts;
    if (!plan && count === 0) {
      // Older uncommitted slots wrote pieces in order without a count. Remove from the tail so a retry can find the rest.
      const query = match(asset.Tag.ALIAS, utf8(group + '.0'));
      query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ATTRIBUTES);
      try {
        if (asset.querySync(query).length === 0) return;
      } catch (err) {
        if ((err as BusinessError).code === asset.ErrorCode.NOT_FOUND) return;
        throw new Error('无法检查系统安全存储中的授权分块。');
      }
      count = 64;
    }
    if (!Number.isInteger(count) || count < 1 || count > 64) count = 64;
    for (let i = count - 1; i >= 0; i--) removeAsset(group + '.' + i);
    removeAsset(group + '.parts');
  }

  read(name: RecordName): string | undefined {
    const prefix = this.prefix(name);
    const index = this.index(prefix);
    if (!index) return undefined;
    const joined = new Uint8Array(index.parts * 1024);
    let offset = 0;
    for (let i = 0; i < index.parts; i++) {
      const piece = readAsset(`${prefix}.${index.slot}.${i}`);
      if (!piece || piece.length === 0 || piece.length > 1024) throw new Error('系统安全存储中的授权记录不完整。');
      joined.set(piece, offset);
      offset += piece.length;
    }
    return asText(joined.subarray(0, offset));
  }

  write(name: RecordName, text: string): void {
    const data = utf8(text);
    const parts = Math.ceil(data.length / 1024);
    if (parts < 1 || parts > 64) throw new Error('授权记录大小超出本应用支持范围。');
    const prefix = this.prefix(name);
    const previous = this.index(prefix);
    const slot = previous?.slot === 'a' ? 'b' : 'a';
    const group = prefix + '.' + slot;
    this.clearSlot(prefix, slot);
    writeAsset(group + '.parts', utf8(String(parts)));
    for (let i = 0; i < parts; i++) {
      writeAsset(group + '.' + i, data.subarray(i * 1024, (i + 1) * 1024));
    }
    writeAsset(prefix + '.index', utf8(slot + '.' + parts));
    if (previous) {
      // If cleanup is interrupted, the inactive slot is purged on the next write or logout.
      try { this.clearSlot(prefix, previous.slot, previous.parts); } catch (_err) {}
    }
  }

  remove(name: RecordName): void {
    const prefix = this.prefix(name);
    removeAsset(prefix + '.index');
    for (const slot of ['a', 'b']) this.clearSlot(prefix, slot);
  }
}
