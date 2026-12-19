// The request handling of media-cleanup, without Supabase (see index.ts).

/** Files per call of the Storage API, which allows at most 1000. */
export const batchSize = 500;

/** Batches per run. What is left is deleted by the next run. */
export const maxBatches = 10;

export const secretHeader = "x-media-cleanup-secret";

export interface MediaCleanupDeps {
  /** MEDIA_CLEANUP_SECRET; null when it is not set. */
  secret: string | null;

  /** Files no item uses any more, at most [limit] (media_cleanup_batch()). */
  listUnused(limit: number): Promise<string[]>;

  /** Deletes files through the Storage API and returns how many it deleted. */
  remove(names: string[]): Promise<number>;

  log?: (message: string) => void;
}

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });

/**
 * Compares without revealing, through timing, how much of the secret was
 * right: hashes have the same length and are always compared completely.
 */
export async function sameSecret(a: string, b: string): Promise<boolean> {
  const hash = async (text: string) =>
    new Uint8Array(
      await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)),
    );
  const [x, y] = await Promise.all([hash(a), hash(b)]);
  let difference = 0;
  for (let i = 0; i < x.length; i++) difference |= x[i] ^ y[i];
  return difference === 0;
}

/**
 * Errors are { "error": code }:
 *
 *   405 method_not_allowed   not a POST
 *   503 not_configured       MEDIA_CLEANUP_SECRET is not set
 *   401 not_authorized       the secret is missing or wrong
 *   500 cleanup_failed       the database or Storage failed
 */
export function createMediaCleanupHandler(deps: MediaCleanupDeps) {
  const log = deps.log ?? ((message: string) => console.error(message));

  return async (request: Request): Promise<Response> => {
    if (request.method !== "POST") {
      return json(405, { error: "method_not_allowed" });
    }
    if (!deps.secret) {
      log("MEDIA_CLEANUP_SECRET is not set");
      return json(503, { error: "not_configured" });
    }
    const given = request.headers.get(secretHeader) ?? "";
    if (!await sameSecret(given, deps.secret)) {
      return json(401, { error: "not_authorized" });
    }

    let deleted = 0;
    try {
      for (let i = 0; i < maxBatches; i++) {
        const names = await deps.listUnused(batchSize);
        if (names.length === 0) break;
        const count = await deps.remove(names);
        deleted += count;
        if (names.length < batchSize) break;
        // The same files would be listed again.
        if (count === 0) {
          log("Storage deleted none of the listed files");
          break;
        }
      }
    } catch (error) {
      log(
        `cleanup failed after ${deleted} files: ${
          error instanceof Error ? error.message : error
        }`,
      );
      return json(500, { error: "cleanup_failed", deleted });
    }
    return json(200, { deleted });
  };
}
