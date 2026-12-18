// Request handling for the "voice-token" function, with its outside
// dependencies (JWT check, database, token signing) passed in, so tests can
// stub them. index.ts wires the real ones.

/** Error codes the app understands, sent as `{ "error": code }`. */
export type VoiceErrorCode =
  | "method_not_allowed"
  | "not_authenticated"
  | "invalid_request"
  | "profile_required"
  | "not_a_member"
  | "board_closed"
  | "voice_not_available"
  | "rate_limited"
  | "server_error";

const statusOf: Record<VoiceErrorCode, number> = {
  method_not_allowed: 405,
  not_authenticated: 401,
  invalid_request: 400,
  profile_required: 403,
  not_a_member: 403,
  board_closed: 409,
  voice_not_available: 403,
  rate_limited: 429,
  server_error: 500,
};

/** Codes voice_access() raises (see the voice_access migration). */
const databaseCodes = new Set<VoiceErrorCode>([
  "not_authenticated",
  "profile_required",
  "not_a_member",
  "board_closed",
  "voice_not_available",
  "rate_limited",
]);

/** The app's code for a database error message; null when unexpected. */
export function voiceErrorFromDatabase(
  message: string | undefined,
): VoiceErrorCode | null {
  const code = message?.trim() as VoiceErrorCode | undefined;
  return code && databaseCodes.has(code) ? code : null;
}

/** A signed-in (not anonymous) user, from a verified JWT. */
export interface VerifiedUser {
  id: string;
}

/** What the database says about the user for this board's voice room. */
export interface VoiceAccess {
  displayName: string;
  avatarColor: string;
}

/** A failed voice_access() call, with the database error message. */
export class VoiceAccessError extends Error {}

export interface TokenRequest {
  room: string;
  identity: string;
  name: string;
  metadata: string;
}

export interface VoiceTokenDeps {
  /** The LiveKit server URL the app connects to; null when not set. */
  livekitUrl: string | null;

  /** The user of a valid JWT, or null (invalid, expired or anonymous). */
  verifyUser(jwt: string): Promise<VerifiedUser | null>;

  /** Runs voice_access() as the user (their JWT, so RLS and auth.uid()
   * apply). Throws VoiceAccessError with the database message. */
  voiceAccess(jwt: string, boardId: string): Promise<VoiceAccess>;

  /** Signs a LiveKit access token. */
  createToken(request: TokenRequest): Promise<string>;

  /** Logs a line without secrets or tokens. */
  log?(message: string): void;
}

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** The LiveKit room of a board. */
export const roomOf = (boardId: string) => `board-${boardId.toLowerCase()}`;

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "Content-Type": "application/json",
      "Cache-Control": "no-store",
    },
  });
}

const fail = (code: VoiceErrorCode) => json({ error: code }, statusOf[code]);

function bearerToken(request: Request): string | null {
  const header = request.headers.get("Authorization") ?? "";
  const match = /^Bearer\s+(\S+)$/i.exec(header);
  return match ? match[1] : null;
}

async function boardIdOf(request: Request): Promise<string | null> {
  try {
    const body = await request.json();
    const id = body?.board_id;
    return typeof id === "string" && uuidPattern.test(id) ? id : null;
  } catch {
    return null;
  }
}

export function createVoiceTokenHandler(deps: VoiceTokenDeps) {
  const log = deps.log ?? ((message: string) => console.log(message));

  return async (request: Request): Promise<Response> => {
    // The app calls from mobile only (no browser CORS), but a preflight
    // must not reach the token logic.
    if (request.method === "OPTIONS") {
      return new Response(null, {
        status: 204,
        headers: { Allow: "POST, OPTIONS" },
      });
    }
    if (request.method !== "POST") return fail("method_not_allowed");

    const jwt = bearerToken(request);
    if (!jwt) return fail("not_authenticated");

    let user: VerifiedUser | null;
    try {
      user = await deps.verifyUser(jwt);
    } catch {
      user = null;
    }
    if (!user) return fail("not_authenticated");

    const boardId = await boardIdOf(request);
    if (!boardId) return fail("invalid_request");

    if (!deps.livekitUrl) {
      log("voice-token: LiveKit is not configured");
      return fail("server_error");
    }

    let access: VoiceAccess;
    try {
      access = await deps.voiceAccess(jwt, boardId);
    } catch (error) {
      const code = error instanceof VoiceAccessError
        ? voiceErrorFromDatabase(error.message)
        : null;
      if (code) return fail(code);
      log("voice-token: voice_access failed unexpectedly");
      return fail("server_error");
    }

    try {
      const token = await deps.createToken({
        room: roomOf(boardId),
        identity: user.id,
        name: access.displayName,
        metadata: access.avatarColor,
      });
      return json({ token, url: deps.livekitUrl });
    } catch {
      log("voice-token: signing the token failed");
      return fail("server_error");
    }
  };
}
