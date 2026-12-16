// Grants live in KV: a transaction key for idempotency and revocation, and a user key for the
// "does this person own this book" question. Keys are the migration; migrations/kv.md spells out
// the same shape as SQL if this grows into D1.

export interface Grant {
  user: string;
  productId: string;
  platform: "apple" | "google" | "debug";
  identifier: string;
  at: number;
  /** the store account the transaction was made under, when the store gives one */
  storeUser?: string;
}

export const txnKey = (platform: string, identifier: string) => `txn:${platform}:${identifier}`;
export const userKey = (user: string) => `user:${user}`;
export const notifKey = (platform: string, id: string) => `notif:${platform}:${id}`;

export async function getGrant(kv: KVNamespace, platform: string, identifier: string): Promise<Grant | null> {
  return (await kv.get(txnKey(platform, identifier), "json")) as Grant | null;
}

export async function booksFor(kv: KVNamespace, user: string): Promise<string[]> {
  return ((await kv.get(userKey(user), "json")) as string[] | null) ?? [];
}

/** Add `productId` to the user's list. Returns false if it was already there. */
export async function grantBook(kv: KVNamespace, user: string, productId: string): Promise<boolean> {
  const books = await booksFor(kv, user);
  if (books.includes(productId)) return false;
  await kv.put(userKey(user), JSON.stringify([...books, productId]));
  return true;
}

export async function recordTransaction(kv: KVNamespace, grant: Grant): Promise<void> {
  await kv.put(txnKey(grant.platform, grant.identifier), JSON.stringify(grant));
}

async function dropBook(kv: KVNamespace, user: string, productId: string): Promise<void> {
  const books = (await booksFor(kv, user)).filter((b) => b !== productId);
  if (books.length) await kv.put(userKey(user), JSON.stringify(books));
  else await kv.delete(userKey(user));
}

/**
 * A refund or a revocation: the grant goes, not just the flag. Returns the grant that was removed,
 * or null when there was nothing to remove (a notification for a transaction this service never
 * granted — idempotent by design, because stores retry notifications).
 */
export async function revoke(
  kv: KVNamespace,
  platform: string,
  identifier: string,
  seenNotificationId?: string,
): Promise<Grant | null> {
  if (seenNotificationId) {
    const seen = await kv.get(notifKey(platform, seenNotificationId));
    if (seen) return null;
    await kv.put(notifKey(platform, seenNotificationId), "1", { expirationTtl: 60 * 60 * 24 * 30 });
  }
  const grant = await getGrant(kv, platform, identifier);
  if (!grant) return null;
  await dropBook(kv, grant.user, grant.productId);
  await kv.delete(txnKey(platform, identifier));
  return grant;
}

/** Revoke every grant a user holds for a product (a refund that names the original transaction). */
export async function revokeByUser(kv: KVNamespace, user: string, productId: string): Promise<string[]> {
  const books = await booksFor(kv, user);
  if (!books.includes(productId)) return [];
  await dropBook(kv, user, productId);
  return [productId];
}
