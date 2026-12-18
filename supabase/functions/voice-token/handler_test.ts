import { assertEquals, assertExists } from "@std/assert";
import { TokenVerifier } from "livekit-server-sdk";
import {
  createVoiceTokenHandler,
  roomOf,
  type TokenRequest,
  VoiceAccessError,
  voiceErrorFromDatabase,
  type VoiceTokenDeps,
} from "./handler.ts";
import { createLiveKitToken } from "./livekit.ts";

const boardId = "6f1d2c3b-4a5e-4f60-8a7b-9c0d1e2f3a4b";
const userId = "11111111-2222-4333-8444-555555555555";
const goodJwt = "good.jwt.token";

interface Calls {
  verified: string[];
  access: Array<{ jwt: string; boardId: string }>;
  tokens: TokenRequest[];
  logs: string[];
}

function setUp(overrides: Partial<VoiceTokenDeps> = {}) {
  const calls: Calls = { verified: [], access: [], tokens: [], logs: [] };
  const handler = createVoiceTokenHandler({
    livekitUrl: "wss://voice.example.test",
    verifyUser(jwt) {
      calls.verified.push(jwt);
      return Promise.resolve(jwt === goodJwt ? { id: userId } : null);
    },
    voiceAccess(jwt, id) {
      calls.access.push({ jwt, boardId: id });
      return Promise.resolve({ displayName: "سارة", avatarColor: "#F07C9B" });
    },
    createToken(request) {
      calls.tokens.push(request);
      return Promise.resolve("livekit-token");
    },
    log: (message) => calls.logs.push(message),
    ...overrides,
  });
  return { handler, calls };
}

function post(
  body: unknown,
  { jwt = goodJwt as string | null, raw = false } = {},
): Request {
  const headers: Record<string, string> = {
    "Content-Type": "application/json",
  };
  if (jwt) headers.Authorization = `Bearer ${jwt}`;
  return new Request("http://localhost/voice-token", {
    method: "POST",
    headers,
    body: raw ? (body as string) : JSON.stringify(body),
  });
}

async function errorOf(response: Response) {
  return { status: response.status, body: await response.json() };
}

Deno.test("returns a token and the LiveKit URL for an allowed user", async () => {
  const { handler, calls } = setUp();
  const response = await handler(post({ board_id: boardId }));

  assertEquals(response.status, 200);
  assertEquals(await response.json(), {
    token: "livekit-token",
    url: "wss://voice.example.test",
  });
  assertEquals(response.headers.get("Cache-Control"), "no-store");
  // The database is asked as the user (their JWT).
  assertEquals(calls.access, [{ jwt: goodJwt, boardId }]);
  assertEquals(calls.tokens, [{
    room: `board-${boardId}`,
    identity: userId,
    name: "سارة",
    metadata: "#F07C9B",
  }]);
});

Deno.test("handles OPTIONS without touching anything", async () => {
  const { handler, calls } = setUp();
  const response = await handler(
    new Request("http://localhost/voice-token", { method: "OPTIONS" }),
  );
  assertEquals(response.status, 204);
  assertEquals(calls.verified.length + calls.access.length, 0);
});

Deno.test("rejects other methods", async () => {
  const { handler } = setUp();
  const response = await handler(
    new Request("http://localhost/voice-token", { method: "GET" }),
  );
  assertEquals(await errorOf(response), {
    status: 405,
    body: { error: "method_not_allowed" },
  });
});

Deno.test("rejects a missing, invalid or anonymous JWT", async () => {
  for (const jwt of [null, "bad.jwt.token"]) {
    const { handler, calls } = setUp();
    const response = await handler(post({ board_id: boardId }, { jwt }));
    assertEquals(await errorOf(response), {
      status: 401,
      body: { error: "not_authenticated" },
    });
    assertEquals(calls.access, []);
  }
  // verifyUser itself failing (network) counts as not authenticated.
  const { handler } = setUp({
    verifyUser: () => Promise.reject(new Error("offline")),
  });
  assertEquals(
    (await handler(post({ board_id: boardId }))).status,
    401,
  );
});

Deno.test("rejects a missing or malformed board id", async () => {
  for (
    const body of [{}, { board_id: 42 }, { board_id: "not-a-uuid" }, "{oops"]
  ) {
    const { handler, calls } = setUp();
    const response = await handler(
      post(body, { raw: typeof body === "string" }),
    );
    assertEquals(await errorOf(response), {
      status: 400,
      body: { error: "invalid_request" },
    });
    assertEquals(calls.access, []);
  }
});

Deno.test("passes the database refusals on as error codes", async () => {
  const cases: Array<[string, number]> = [
    ["not_a_member", 403],
    ["board_closed", 409],
    ["voice_not_available", 403],
    ["profile_required", 403],
    ["rate_limited", 429],
    ["not_authenticated", 401],
  ];
  for (const [code, status] of cases) {
    const { handler, calls } = setUp({
      voiceAccess: () => Promise.reject(new VoiceAccessError(code)),
    });
    const response = await handler(post({ board_id: boardId }));
    assertEquals(await errorOf(response), { status, body: { error: code } });
    assertEquals(calls.tokens, [], `no token for ${code}`);
  }
});

Deno.test("unexpected failures are a server error, logged without details", async () => {
  const { handler, calls } = setUp({
    voiceAccess: () =>
      Promise.reject(new VoiceAccessError("connection refused: secret-ish")),
  });
  assertEquals(await errorOf(await handler(post({ board_id: boardId }))), {
    status: 500,
    body: { error: "server_error" },
  });
  assertEquals(calls.logs.some((l) => l.includes("secret-ish")), false);

  const signing = setUp({
    createToken: () => Promise.reject(new Error("bad key")),
  });
  assertEquals(
    (await signing.handler(post({ board_id: boardId }))).status,
    500,
  );
});

Deno.test("is a server error when LiveKit is not configured", async () => {
  const { handler, calls } = setUp({ livekitUrl: null });
  assertEquals(await errorOf(await handler(post({ board_id: boardId }))), {
    status: 500,
    body: { error: "server_error" },
  });
  assertEquals(calls.access, [], "no rate limit used up");
});

Deno.test("maps database messages to codes", () => {
  assertEquals(voiceErrorFromDatabase("board_closed"), "board_closed");
  assertEquals(voiceErrorFromDatabase(" rate_limited "), "rate_limited");
  assertEquals(voiceErrorFromDatabase("server_error"), null);
  assertEquals(voiceErrorFromDatabase("permission denied"), null);
  assertEquals(voiceErrorFromDatabase(undefined), null);
  assertEquals(roomOf(boardId.toUpperCase()), `board-${boardId}`);
});

Deno.test("signs a microphone-only token for one room, valid for an hour", async () => {
  const key = "APItestkey";
  const secret = "test-secret-that-is-long-enough-for-hs256-signing";
  const jwt = await createLiveKitToken(key, secret, {
    room: `board-${boardId}`,
    identity: userId,
    name: "سارة",
    metadata: "#F07C9B",
  });

  const claims = await new TokenVerifier(key, secret).verify(jwt);
  assertEquals(claims.sub, userId);
  assertEquals(claims.name, "سارة");
  assertEquals(claims.metadata, "#F07C9B");
  assertExists(claims.exp);
  assertExists(claims.nbf);
  assertEquals((claims.exp as number) - (claims.nbf as number), 3600);

  // The raw payload, as the LiveKit server reads it.
  const payload = JSON.parse(
    new TextDecoder().decode(
      Uint8Array.from(
        atob(jwt.split(".")[1].replace(/-/g, "+").replace(/_/g, "/")),
        (c) => c.charCodeAt(0),
      ),
    ),
  );
  assertEquals(payload.video, {
    room: `board-${boardId}`,
    roomJoin: true,
    canPublish: true,
    canPublishSources: ["microphone"],
    canSubscribe: true,
    canPublishData: false,
  });
});
