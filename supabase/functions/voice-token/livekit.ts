// LiveKit access tokens for board voice rooms, and removing people from them.

import {
  AccessToken,
  RoomServiceClient,
  TrackSource,
} from "livekit-server-sdk";
import type { RemoveRequest, TokenRequest } from "./handler.ts";

/** How long a token may be used to connect. LiveKit refreshes the token
 * of a connected participant by itself, so the app only needs a new one to
 * join again. */
export const voiceTokenTtl = "1h";

/** A token that lets the user join [request.room], talk with the
 * microphone (no camera, screen share or data messages) and listen. */
export function createLiveKitToken(
  apiKey: string,
  apiSecret: string,
  request: TokenRequest,
): Promise<string> {
  const token = new AccessToken(apiKey, apiSecret, {
    identity: request.identity,
    name: request.name,
    metadata: request.metadata,
    ttl: voiceTokenTtl,
  });
  token.addGrant({
    room: request.room,
    roomJoin: true,
    canPublish: true,
    canPublishSources: [TrackSource.MICROPHONE],
    canSubscribe: true,
    canPublishData: false,
  });
  return token.toJwt();
}

/** The part of RoomServiceClient used here, so tests can stub it. */
export type ParticipantRemover = Pick<RoomServiceClient, "removeParticipant">;

/** The LiveKit server API for the server the app connects to. */
export const createRoomService = (
  livekitUrl: string,
  apiKey: string,
  apiSecret: string,
): ParticipantRemover =>
  // The app connects with wss://, the API is on https://.
  new RoomServiceClient(
    livekitUrl.replace(/^ws/, "http"),
    apiKey,
    apiSecret,
  );

/** Disconnects [request.identity] from [request.room].
 *
 * Their token would still be valid for up to an hour. LiveKit Cloud refuses
 * every token issued before revokeTokenTs, also when the person is not in
 * the room right now. Self-hosted servers ignore it.
 *
 * Someone who is not in the room (or a room that does not exist) counts as
 * removed. */
export async function removeFromRoom(
  service: ParticipantRemover,
  request: RemoveRequest,
  now: () => number = Date.now,
): Promise<void> {
  try {
    await service.removeParticipant(request.room, request.identity, {
      revokeTokenTs: BigInt(Math.floor(now() / 1000)),
    });
  } catch (error) {
    const { status, code } = error as { status?: number; code?: string };
    if (status === 404 || code === "not_found") return;
    throw error;
  }
}
