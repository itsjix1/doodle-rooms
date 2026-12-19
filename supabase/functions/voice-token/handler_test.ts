import { assertEquals, assertExists, assertRejects } from "@std/assert";
import { TokenVerifier } from "livekit-server-sdk";
import {
  createVoiceTokenHandler,
  type RemoveRequest,
  roomOf,
  type TokenRequest,
  VoiceAccessError,
  voiceErrorFromDatabase,
  type VoiceTokenDeps,
} from "./handler.ts";
import {
  createLiveKitToken,
  createRoomService,
  removeFromRoom,
} from "./livekit.ts";

const boardId = "6f1d2c3b-4a5e-4f60-8a7b-9c0d1e2f3a4b";
const userId = "11111111-2222-4333-8444-555555555555";
const targetId = "99999999-8888-4777-8666-555555555555";
const goodJwt = "good.jwt.token";

// Dummy LiveKit credentials.
const key = "APItestkey";
const secret = "test-secret-that-is-long-enough-for-hs256-signing";

interface Calls {
  verified: string[];
  access: Array<{ jwt: string; boardId: string }>;
  kicks: Array<{ jwt: string; boardId: string; targetId: string }>;
  tokens: TokenRequest[];
  removed: RemoveRequest[];
  logs: string[];
}

function setUp(overrides: Partial<VoiceTokenDeps> = {}) {
  const calls: Calls = {
    verified: [],
    access: [],
    kicks: [],
    tokens: [],
    removed: [],
    logs: [],
  };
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
    kickAccess(jwt, id, target) {
      calls.kicks.push({ jwt, boardId: id, targetId: target });
      return Promise.resolve();
    },
    createToken(request) {
      calls.tokens.push(request);
      return Promise.resolve("livekit-token");
    },
    removeParticipant(request) {
      calls.removed.push(request);
      return Promise.resolve();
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
    const body of [
      {},
      { board_id: 42 },
      { board_id: "not-a-uuid" },
      { action: "dance", board_id: boardId },
      { action: null, board_id: boardId },
      "{oops",
      "null",
    ]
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

const kickBody = { action: "kick", board_id: boardId, user_id: targetId };

Deno.test("the token action can be named", async () => {
  const { handler, calls } = setUp();
  const response = await handler(
    post({ action: "token", board_id: boardId }),
  );
  assertEquals(response.status, 200);
  assertEquals(calls.tokens.length, 1);
  assertEquals(calls.removed, []);
});

Deno.test("kick removes the participant after the database allows it", async () => {
  const { handler, calls } = setUp();
  const response = await handler(
    post({ ...kickBody, user_id: targetId.toUpperCase() }),
  );
  assertEquals(response.status, 200);
  assertEquals(await response.json(), { removed: true });
  // The database is asked as the caller (their JWT).
  assertEquals(calls.kicks, [{ jwt: goodJwt, boardId, targetId }]);
  assertEquals(calls.removed, [{
    room: `board-${boardId}`,
    identity: targetId,
  }]);
  assertEquals(calls.tokens, [], "no token on a kick");
});

Deno.test("kick needs a signed-in user and a valid target", async () => {
  const { handler, calls } = setUp();
  assertEquals((await handler(post(kickBody, { jwt: null }))).status, 401);
  assertEquals((await handler(post(kickBody, { jwt: "bad" }))).status, 401);
  for (const user_id of [undefined, 42, "someone", ""]) {
    assertEquals(
      await errorOf(await handler(post({ ...kickBody, user_id }))),
      { status: 400, body: { error: "invalid_request" } },
    );
  }
  assertEquals(calls.kicks, []);
  assertEquals(calls.removed, []);
});

Deno.test("kick never reaches LiveKit when the database refuses", async () => {
  const cases: Array<[string, number, string]> = [
    ["not_admin", 403, "not_admin"],
    ["not_a_member", 403, "not_a_member"],
    ["still_a_member", 409, "still_a_member"],
    ["rate_limited", 429, "rate_limited"],
    ["function voice_kick_access does not exist", 500, "server_error"],
  ];
  for (const [message, status, error] of cases) {
    const { handler, calls } = setUp({
      kickAccess: () => Promise.reject(new VoiceAccessError(message)),
    });
    assertEquals(await errorOf(await handler(post(kickBody))), {
      status,
      body: { error },
    });
    assertEquals(calls.removed, [], message);
  }
});

Deno.test("a kick LiveKit fails is a server error, logged without details", async () => {
  const { handler, calls } = setUp({
    removeParticipant: () => Promise.reject(new Error("secret-ish")),
  });
  assertEquals(await errorOf(await handler(post(kickBody))), {
    status: 500,
    body: { error: "server_error" },
  });
  assertEquals(calls.logs.length, 1);
  assertEquals(calls.logs[0].includes("secret-ish"), false);
});

Deno.test("removing also refuses the tokens issued before", async () => {
  const seen: unknown[] = [];
  await removeFromRoom(
    {
      removeParticipant(room, identity, options) {
        seen.push([room, identity, options]);
        return Promise.resolve();
      },
    },
    { room: "board-1", identity: targetId },
    () => 1_800_000_000_999,
  );
  assertEquals(seen, [["board-1", targetId, {
    revokeTokenTs: 1_800_000_000n,
  }]]);
});

Deno.test("removing someone who is not in the room is fine", async () => {
  const failing = (error: unknown) => ({
    removeParticipant: () => Promise.reject(error),
  });
  const request = { room: "board-1", identity: targetId };
  await removeFromRoom(
    failing(Object.assign(new Error("gone"), { status: 404 })),
    request,
  );
  await removeFromRoom(
    failing(Object.assign(new Error("gone"), { code: "not_found" })),
    request,
  );
  await assertRejects(
    () =>
      removeFromRoom(
        failing(Object.assign(new Error("denied"), { status: 401 })),
        request,
      ),
    Error,
    "denied",
  );
});

Deno.test("calls RemoveParticipant on the LiveKit server as room admin", async () => {
  const requests: Array<{ url: string; auth: string; body: unknown }> = [];
  const realFetch = globalThis.fetch;
  globalThis.fetch = async (input, init) => {
    const request = new Request(input, init);
    requests.push({
      url: request.url,
      auth: request.headers.get("Authorization") ?? "",
      body: await request.json(),
    });
    return Response.json({});
  };
  try {
    await removeFromRoom(
      createRoomService("wss://voice.example.test", key, secret),
      { room: `board-${boardId}`, identity: targetId },
      () => 1_800_000_000_000,
    );
  } finally {
    globalThis.fetch = realFetch;
  }

  assertEquals(requests.length, 1);
  assertEquals(
    requests[0].url,
    "https://voice.example.test/twirp/livekit.RoomService/RemoveParticipant",
  );
  assertEquals(requests[0].body, {
    room: `board-${boardId}`,
    identity: targetId,
    revokeTokenTs: "1800000000",
  });
  const claims = await new TokenVerifier(key, secret).verify(
    requests[0].auth.replace("Bearer ", ""),
  );
  assertEquals(claims.video?.roomAdmin, true);
  assertEquals(claims.video?.room, `board-${boardId}`);
});
