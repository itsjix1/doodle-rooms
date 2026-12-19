/**
 * The key that may list and delete every file: the default secret key, or the
 * legacy service_role key while the project still has one.
 * https://supabase.com/docs/guides/getting-started/migrating-to-new-api-keys
 */
export function adminKey(
  env: (name: string) => string | undefined,
): string | null {
  try {
    const keys = JSON.parse(env("SUPABASE_SECRET_KEYS") ?? "{}");
    if (typeof keys?.default === "string" && keys.default) return keys.default;
  } catch {
    // Not JSON: use the legacy key.
  }
  return env("SUPABASE_SERVICE_ROLE_KEY") || null;
}
