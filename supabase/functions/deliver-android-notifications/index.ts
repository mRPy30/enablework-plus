import { SignJWT, importPKCS8 } from "npm:jose@5.10.0";
import { deliverBatch } from "./dispatch.mjs";

function setting(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error("Missing notification service configuration");
  return value;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response(null, { status: 405 });
  try {
    if (req.headers.get("authorization") !== "Bearer " + setting("PUSH_DISPATCH_SECRET")) {
      return new Response(null, { status: 401 });
    }
    const account = JSON.parse(setting("FCM_SERVICE_ACCOUNT_JSON"));
    const backend = setting("SUPABASE_URL");
    const serviceKey = setting("SUPABASE_SERVICE_ROLE_KEY");
    const rpc = async (name: string, args: object = {}) => {
      const res = await fetch(backend + "/rest/v1/rpc/" + name, {
        method: "POST", headers: { apikey: serviceKey, authorization: "Bearer " + serviceKey, "content-type": "application/json" },
        body: JSON.stringify(args), signal: AbortSignal.timeout(12000),
      });
      if (!res.ok) throw new Error("Delivery store unavailable");
      return res;
    };
    let access: Promise<string> | undefined;
    async function getAccessToken() {
      const endpoint = "https://oauth2.googleapis.com/token";
      const assertion = await new SignJWT({ scope: "https://www.googleapis.com/auth/firebase.messaging" })
        .setProtectedHeader({ alg: "RS256", typ: "JWT" }).setIssuer(account.client_email)
        .setAudience(endpoint).setIssuedAt().setExpirationTime("5m")
        .sign(await importPKCS8(account.private_key, "RS256"));
      const res = await fetch(endpoint, { method: "POST", body: new URLSearchParams({
        grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion,
      }), signal: AbortSignal.timeout(12000) });
      if (!res.ok) throw new Error("Messaging credentials unavailable");
      const {access_token} = await res.json();
      if (typeof access_token !== "string" || !access_token) throw new Error("Missing access token");
      return access_token;
    }
    const summary = await deliverBatch({
      claim: async () => (await rpc("claim_android_deliveries")).json(),
      finish: (id: string, attempt: number, outcome: string) =>
        rpc("finish_android_delivery", {p_id: id, p_attempt: attempt, p_outcome: outcome}),
      send: async (body: object) => {
        const token = await (access ??= getAccessToken());
        return fetch("https://fcm.googleapis.com/v1/projects/" + encodeURIComponent(account.project_id) + "/messages:send", {
          method: "POST", headers: { authorization: "Bearer " + token, "content-type": "application/json" },
          body: JSON.stringify(body), signal: AbortSignal.timeout(12000),
        });
      },
    });
    return Response.json(summary, {status: summary.retry ? 503 : 200});
  } catch { return new Response("Notification delivery unavailable", {status: 503}); }
});
