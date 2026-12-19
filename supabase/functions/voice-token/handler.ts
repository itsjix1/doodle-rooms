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
  | "not_admin"
  | "still_a_member"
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
  not_admin: 403,
  still_a_member: 409,
  rate_limited: 429,
  server_error: 500,
};

/** Codes voice_access() and voice_kick_access() raise (see the migrations
 * of the same names). */
const databaseCodes = new Set<VoiceErrorCode>([
  "not_authenticated",
  "profile_required",
  "not_a_member",
  "board_closed",
  "voice_not_available",
  "not_admin",
  "still_a_member",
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

/** A failed voice_access() or voice_kick_access() call, with the database
 * error message. */
export class VoiceAccessError extends Error {}

export interface TokenRequest {
  room: string;
  identity: string;
  name: string;
  metadata: string;
}

/** Someone to take out of a voice room. */
export interface RemoveRequest {
  room: string;
  identity: string;
}

export interface VoiceTokenDeps {
  /** The LiveKit server URL the app connects to; null when not set. */
  livekitUrl: string | null;

  /** The user of a valid JWT, or null (invalid, expired or anonymous). */
  verifyUser(jwt: string): Promise<VerifiedUser | null>;

  /** Runs voice_access() as the user (their JWT, so RLS and auth.uid()
   * apply). Throws VoiceAccessError with the database message. */
  voiceAccess(jwt: string, boardId: string): Promise<VoiceAccess>;

  /** Runs voice_kick_access() as the user: are they an admin of the board,
   * and is the target no longer a member? Throws VoiceAccessError with the
   * database message when not. */
  kickAccess(jwt: string, boardId: string, targetId: string): Promise<void>;

  /** Signs a LiveKit access token. */
  createToken(request: TokenRequest): Promise<string>;

  /** Disconnects someone from a LiveKit room and refuses the tokens they
   * still have. Someone who is not in the room is not an error. */
  removeParticipant(request: RemoveRequest): Promise<void>;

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

type VoiceRequest =
  | { action: "token"; boardId: string }
  | { action: "kick"; boardId: string; targetId: string };

const uuidOf = (value: unknown): string | null =>
  typeof value === "string" && uuidPattern.test(value)
    ? value.toLowerCase()
    : null;

/** The request in the body; null when malformed. Without an action it asks
 * for a token (what the app sent before there were actions). */
async function parseRequest(request: Request): Promise<VoiceRequest | null> {
  let body;
  try {
    body = await request.json();
  } catch {
    return null;
  }
  const boardId = uuidOf(body?.board_id);
  if (!boardId) return null;
  switch (body.action) {
    case undefined:
    case "token":
      return { action: "token", boardId };
    case "kick": {
      const targetId = uuidOf(body.user_id);
      return targetId ? { action: "kick", boardId, targetId } : null;
    }
    default:
      return null;
  }
}

export function createVoiceTokenHandler(deps: VoiceTokenDeps) {
  const log = deps.log ?? ((message: string) => console.log(message));

  /** The answer to a failed database check. */
  const refusal = (error: unknown, name: string): Response => {
    const code = error instanceof VoiceAccessError
      ? voiceErrorFromDatabase(error.message)
      : null;
    if (code) return fail(code);
    log(`voice-token: ${name} failed unexpectedly`);
    return fail("server_error");
  };

  const giveToken = async (
    user: VerifiedUser,
    jwt: string,
    boardId: string,
  ): Promise<Response> => {
    let access: VoiceAccess;
    try {
      access = await deps.voiceAccess(jwt, boardId);
    } catch (error) {
      return refusal(error, "voice_access");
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

  const kick = async (
    jwt: string,
    boardId: string,
    targetId: string,
  ): Promise<Response> => {
    try {
      await deps.kickAccess(jwt, boardId, targetId);
    } catch (error) {
      return refusal(error, "voice_kick_access");
    }

    try {
      await deps.removeParticipant({
        room: roomOf(boardId),
        identity: targetId,
      });
      return json({ removed: true });
    } catch {
      log("voice-token: removing the participant failed");
      return fail("server_error");
    }
  };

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

    const voiceRequest = await parseRequest(request);
    if (!voiceRequest) return fail("invalid_request");

    if (!deps.livekitUrl) {
      log("voice-token: LiveKit is not configured");
      return fail("server_error");
    }

    return voiceRequest.action === "kick"
      ? kick(jwt, voiceRequest.boardId, voiceRequest.targetId)
      : giveToken(user, jwt, voiceRequest.boardId);
  };
}
