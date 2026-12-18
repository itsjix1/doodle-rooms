// Edge Function "voice-token": a LiveKit token for the voice room of a
// private board the signed-in user is a member of.
//
// POST { "board_id": "<uuid>" } with the user's Supabase access token as
// "Authorization: Bearer <jwt>". Answers { "token", "url" }, or
// { "error": code } (see handler.ts). The checks run in the database
// function voice_access(), called with the user's JWT.
//
// Secrets: LIVEKIT_URL, LIVEKIT_API_KEY, LIVEKIT_API_SECRET. SUPABASE_URL
// (and SUPABASE_ANON_KEY while the legacy API keys are on) are provided by
// Supabase. Without the anon key, the client's public "apikey" header (the
// publishable key the app sends) is used to reach the database.

import { createClient } from "@supabase/supabase-js";
import { createVoiceTokenHandler, VoiceAccessError } from "./handler.ts";
import { createLiveKitToken } from "./livekit.ts";

const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
const anonKey = Deno.env.get("SUPABASE_ANON_KEY") || null;
const livekitUrl = Deno.env.get("LIVEKIT_URL") || null;
const livekitKey = Deno.env.get("LIVEKIT_API_KEY") ?? "";
const livekitSecret = Deno.env.get("LIVEKIT_API_SECRET") ?? "";

/** A client acting as the user of [jwt]. */
const clientFor = (apiKey: string, jwt: string) =>
  createClient(supabaseUrl, apiKey, {
    global: { headers: { Authorization: `Bearer ${jwt}` } },
    auth: { persistSession: false, autoRefreshToken: false },
  });

const handlerFor = (apiKey: string) =>
  createVoiceTokenHandler({
    livekitUrl: livekitKey && livekitSecret ? livekitUrl : null,

    async verifyUser(jwt) {
      // Checks the signature and expiry (locally with asymmetric signing
      // keys, otherwise with the Auth server).
      const { data, error } = await clientFor(apiKey, jwt).auth.getClaims(jwt);
      const claims = data?.claims;
      if (error || !claims?.sub) return null;
      if (claims.role !== "authenticated" || claims.is_anonymous === true) {
        return null;
      }
      return { id: claims.sub };
    },

    async voiceAccess(jwt, boardId) {
      const { data, error } = await clientFor(apiKey, jwt)
        .rpc("voice_access", { p_board_id: boardId })
        .single();
      if (error) throw new VoiceAccessError(error.message);
      const row = data as { display_name: string; avatar_color: string };
      return { displayName: row.display_name, avatarColor: row.avatar_color };
    },

    createToken: (request) =>
      createLiveKitToken(livekitKey, livekitSecret, request),
  });

Deno.serve((request) =>
  handlerFor(anonKey ?? request.headers.get("apikey") ?? "")(request)
);
