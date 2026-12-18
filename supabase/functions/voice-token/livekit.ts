// LiveKit access tokens for board voice rooms.

import { AccessToken, TrackSource } from "livekit-server-sdk";
import type { TokenRequest } from "./handler.ts";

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
