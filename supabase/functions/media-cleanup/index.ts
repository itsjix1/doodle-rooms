// Edge Function "media-cleanup": deletes scrapbook image files that no item
// uses any more (deleted items, boards and accounts, and uploads that were
// never finished).
//
// Files have to be deleted through the Storage API. Deleting the rows of
// storage.objects with SQL is blocked, and would leave the files behind:
// https://supabase.com/docs/guides/storage/management/delete-objects
//
// Called every hour by the cron job "media-cleanup" with
//
//   POST, header x-media-cleanup-secret: <MEDIA_CLEANUP_SECRET>
//
// and answers { "deleted": <count> }. Errors are { "error": code } (see
// handler.ts). Deploy it with "Verify JWT" off: the caller is the database,
// not a user, and the secret above is checked instead.
//
// Secrets: MEDIA_CLEANUP_SECRET. SUPABASE_URL and SUPABASE_SECRET_KEYS (or the
// legacy SUPABASE_SERVICE_ROLE_KEY) are provided by Supabase.

import { createClient } from "@supabase/supabase-js";
import { createMediaCleanupHandler } from "./handler.ts";
import { adminKey } from "./keys.ts";

const bucket = "board-media";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL") ?? "",
  adminKey((name) => Deno.env.get(name)) ?? "missing",
  { auth: { persistSession: false, autoRefreshToken: false } },
);

Deno.serve(createMediaCleanupHandler({
  secret: Deno.env.get("MEDIA_CLEANUP_SECRET") || null,

  async listUnused(limit) {
    const { data, error } = await supabase
      .rpc("media_cleanup_batch", { p_limit: limit });
    if (error) throw new Error(`media_cleanup_batch: ${error.message}`);
    return data as string[];
  },

  async remove(names) {
    const { data, error } = await supabase.storage.from(bucket).remove(names);
    if (error) throw new Error(`storage: ${error.message}`);
    return data.length;
  },
}));
