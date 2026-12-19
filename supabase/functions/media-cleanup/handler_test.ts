import { assertEquals } from "@std/assert";
import {
  batchSize,
  createMediaCleanupHandler,
  maxBatches,
  type MediaCleanupDeps,
  sameSecret,
  secretHeader,
} from "./handler.ts";
import { adminKey } from "./keys.ts";

const secret = "a-long-random-test-secret";

/** A bucket with [files] unused files. */
function setUp(files: number, overrides: Partial<MediaCleanupDeps> = {}) {
  let unused = Array.from({ length: files }, (_, i) => `board/${i}.jpg`);
  const removed: string[][] = [];
  const logs: string[] = [];
  let lists = 0;
  const handler = createMediaCleanupHandler({
    secret,
    listUnused(limit) {
      lists++;
      return Promise.resolve(unused.slice(0, limit));
    },
    remove(names) {
      removed.push(names);
      unused = unused.filter((name) => !names.includes(name));
      return Promise.resolve(names.length);
    },
    log: (message) => logs.push(message),
    ...overrides,
  });
  return {
    handler,
    removed,
    logs,
    lists: () => lists,
    left: () => unused.length,
  };
}

const call = (given: string | null = secret, method = "POST") =>
  new Request("https://example.test/functions/v1/media-cleanup", {
    method,
    headers: given === null ? {} : { [secretHeader]: given },
    body: method === "POST" ? "{}" : undefined,
  });

async function answer(response: Response) {
  return { status: response.status, body: await response.json() };
}

Deno.test("deletes the files no item uses", async () => {
  const { handler, removed, left } = setUp(3);
  assertEquals(await answer(await handler(call())), {
    status: 200,
    body: { deleted: 3 },
  });
  assertEquals(removed, [["board/0.jpg", "board/1.jpg", "board/2.jpg"]]);
  assertEquals(left(), 0);
});

Deno.test("does not call Storage when there is nothing to delete", async () => {
  const { handler, removed } = setUp(0);
  assertEquals((await answer(await handler(call()))).body, { deleted: 0 });
  assertEquals(removed, []);
});

Deno.test("goes on until everything is deleted", async () => {
  const { handler, removed, left } = setUp(batchSize + 7);
  assertEquals((await answer(await handler(call()))).body, {
    deleted: batchSize + 7,
  });
  assertEquals(removed.map((names) => names.length), [batchSize, 7]);
  assertEquals(left(), 0);
});

Deno.test("leaves the rest of a huge backlog to the next run", async () => {
  const { handler, removed, left } = setUp(batchSize * maxBatches + 1);
  assertEquals((await handler(call())).status, 200);
  assertEquals(removed.length, maxBatches);
  assertEquals(left(), 1);
});

Deno.test("stops when Storage deletes nothing", async () => {
  const { handler, lists, logs } = setUp(batchSize * 2, {
    remove: () => Promise.resolve(0),
  });
  assertEquals((await answer(await handler(call()))).body, { deleted: 0 });
  assertEquals(lists(), 1);
  assertEquals(logs.length, 1);
});

Deno.test("a missing or wrong secret does nothing", async () => {
  for (const given of [null, "", "wrong", secret + "x", secret.slice(1)]) {
    const { handler, lists, removed } = setUp(3);
    assertEquals(await answer(await handler(call(given))), {
      status: 401,
      body: { error: "not_authorized" },
    });
    assertEquals(lists(), 0);
    assertEquals(removed, []);
  }
});

Deno.test("without a configured secret nobody gets in", async () => {
  for (const given of [null, "", "null", "undefined"]) {
    const { handler, lists } = setUp(3, { secret: null });
    assertEquals(await answer(await handler(call(given))), {
      status: 503,
      body: { error: "not_configured" },
    });
    assertEquals(lists(), 0);
  }
});

Deno.test("only POST is allowed", async () => {
  const { handler, lists } = setUp(3);
  assertEquals((await handler(call(secret, "GET"))).status, 405);
  assertEquals(lists(), 0);
});

Deno.test("database errors are reported without details", async () => {
  const { handler, logs } = setUp(3, {
    listUnused: () => Promise.reject(new Error("permission denied for x")),
  });
  assertEquals(await answer(await handler(call())), {
    status: 500,
    body: { error: "cleanup_failed", deleted: 0 },
  });
  assertEquals(logs, ["cleanup failed after 0 files: permission denied for x"]);
});

Deno.test("a Storage error keeps the count of what was deleted", async () => {
  let calls = 0;
  const { handler } = setUp(batchSize * 2, {
    remove(names) {
      if (++calls > 1) return Promise.reject(new Error("storage is down"));
      return Promise.resolve(names.length);
    },
  });
  assertEquals(await answer(await handler(call())), {
    status: 500,
    body: { error: "cleanup_failed", deleted: batchSize },
  });
});

Deno.test("secrets only match when they are equal", async () => {
  assertEquals(await sameSecret("abc", "abc"), true);
  assertEquals(await sameSecret("abc", "abd"), false);
  assertEquals(await sameSecret("abc", "abcd"), false);
  assertEquals(await sameSecret("", "abc"), false);
});

Deno.test("prefers the new secret key over the legacy one", () => {
  const key = (env: Record<string, string>) => adminKey((name) => env[name]);
  assertEquals(
    key({
      SUPABASE_SECRET_KEYS: '{"default": "sb_secret_test"}',
      SUPABASE_SERVICE_ROLE_KEY: "legacy",
    }),
    "sb_secret_test",
  );
  assertEquals(key({ SUPABASE_SERVICE_ROLE_KEY: "legacy" }), "legacy");
  assertEquals(
    key({ SUPABASE_SECRET_KEYS: "{}", SUPABASE_SERVICE_ROLE_KEY: "legacy" }),
    "legacy",
  );
  assertEquals(
    key({ SUPABASE_SECRET_KEYS: "oops", SUPABASE_SERVICE_ROLE_KEY: "legacy" }),
    "legacy",
  );
  assertEquals(key({}), null);
});
