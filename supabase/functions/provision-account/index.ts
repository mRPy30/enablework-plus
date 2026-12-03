const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Content-Type": "application/json",
};
const reply = (status: number, message: string) =>
  new Response(JSON.stringify({ message }), { status, headers });

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") return new Response(null, { headers });
  if (request.method !== "POST") return reply(405, "POST required");
  const url = Deno.env.get("SUPABASE_URL");
  const anon = Deno.env.get("SUPABASE_ANON_KEY");
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const token = request.headers.get("Authorization") ?? "";
  if (!url || !service || !anon) return reply(503, "Provisioning unavailable");
  if (!/^Bearer \S+$/.test(token)) return reply(401, "Sign in required");
  try {
    const caller = { apikey: anon, Authorization: token };
    const identity = await fetch(url + "/auth/v1/user", { headers: caller });
    if (!identity.ok) return reply(401, "Sign in required");
    const { id } = await identity.json();
    const access = await fetch(url + "/rest/v1/profiles?id=eq." + encodeURIComponent(id) +
      "&role=eq.system_administrator&account_status=eq.active&select=id", { headers: caller });
    if (!access.ok || !(await access.json()).length) return reply(403, "Administrator access required");
    const { email, full_name, role, company_id } = await request.json();
    if (typeof email !== "string" || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ||
        typeof full_name !== "string" || !full_name.trim() || full_name.length > 120 ||
        !["employer", "job_seeker"].includes(role) ||
        (role === "employer" && !/^[a-f\d]{8}(-[a-f\d]{4}){3}-[a-f\d]{12}$/i.test(company_id ?? "")))
      return reply(400, "Check name, email, role and company");
    // A generated password is never returned. Only the mailbox owner can set a usable one.
    const created = await fetch(url + "/auth/v1/admin/users", {
      method: "POST",
      headers: { apikey: service, Authorization: "Bearer " + service, "Content-Type": "application/json" },
      body: JSON.stringify({ email, password: "Aa1!" + crypto.randomUUID(),
        email_confirm: false, user_metadata: { full_name: full_name.trim() },
        app_metadata: { enablework_role: role, ...(role === "employer" ? { company_id } : {}) } }),
    });
    if (!created.ok) {
      const failure = await created.json().catch(() => ({}));
      const code = failure?.error_code;
      if (code === "email_exists" || code === "user_already_exists") {
        return reply(409, "This email already has an account.");
      }
      console.error("Auth provisioning failed", created.status,
        typeof code === "string" && /^[a-z_]{1,64}$/.test(code) ? code : "unknown");
      if (created.status === 429) return reply(429, "Too many requests. Try again later.");
      return reply(503, "Account provisioning failed. Check the Auth logs before retrying.");
    }
    return reply(201, "Account created. Ask the recipient to use Forgot password on their sign-in page to set a password by email.");
  } catch {
    return reply(503, "Unable to complete the request. Check the account before retrying.");
  }
});
