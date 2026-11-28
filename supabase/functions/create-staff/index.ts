// Supabase Edge Function: create-staff
//
// Lets a logged-in owner/manager create a staff login from inside the app
// while public sign-ups stay DISABLED. Runs on Supabase's servers with the
// service-role key (provided automatically as an env var — never in the app).
//
// Request (POST, called via supabase.functions.invoke('create-staff')):
//   { "full_name": "...", "email": "...", "password": "...",
//     "role": "cashier" | "baker" | "helper" | "manager", "pin": "1234"? }
// Response: { "id": "<new user uuid>" }  or  { "error": "..." } with 4xx/5xx

import { createClient } from "npm:@supabase/supabase-js@2.45.4";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json(405, { error: "Method not allowed" });

  const admin = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false, autoRefreshToken: false } },
  );

  // 1. Who is calling? Must be a signed-in user.
  const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: userData, error: userErr } = await admin.auth.getUser(jwt);
  if (userErr || !userData?.user) return json(401, { error: "Please log in again." });
  const caller = userData.user;

  // 2. Caller must be an active owner or manager.
  const { data: callerProfile } = await admin
    .from("profiles")
    .select("role, owner_id, is_active")
    .eq("id", caller.id)
    .maybeSingle();
  const callerRole = callerProfile?.role;
  if (!callerProfile || callerProfile.is_active === false ||
      (callerRole !== "owner" && callerRole !== "manager")) {
    return json(403, { error: "Only the owner or a manager can add staff." });
  }
  // Staff belong to the bakery owner (a manager adds staff for their owner).
  const ownerId = callerRole === "owner" ? caller.id : callerProfile.owner_id;
  if (!ownerId) return json(403, { error: "Your account isn't linked to an owner." });

  // 3. Validate input.
  let body: Record<string, unknown>;
  try { body = await req.json(); } catch { return json(400, { error: "Invalid request." }); }
  const fullName = String(body.full_name ?? "").trim();
  const email    = String(body.email ?? "").trim().toLowerCase();
  const password = String(body.password ?? "");
  const role     = String(body.role ?? "cashier");
  const pin      = body.pin == null || body.pin === "" ? null : String(body.pin);

  const allowedRoles = callerRole === "owner"
    ? ["cashier", "baker", "helper", "manager"]
    : ["cashier", "baker", "helper"];
  if (!fullName) return json(400, { error: "Enter the staff member's name." });
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return json(400, { error: "Invalid email address." });
  if (password.length < 6) return json(400, { error: "Password must be at least 6 characters." });
  if (!allowedRoles.includes(role)) return json(400, { error: `You can't create a "${role}" account.` });
  if (pin !== null && !/^\d{4,6}$/.test(pin)) return json(400, { error: "PIN must be 4–6 digits." });

  // 4. Create the login (confirmed immediately — the owner vouches for them).
  const { data: created, error: createErr } = await admin.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
    user_metadata: { full_name: fullName },
  });
  if (createErr || !created?.user) {
    const msg = createErr?.message ?? "Could not create the account.";
    const exists = /already|registered|exists/i.test(msg);
    return json(exists ? 409 : 400, {
      error: exists ? "That email is already registered." : msg,
    });
  }

  // 5. Create their profile, linked to the owner. Roll back the login if this fails.
  const { error: profileErr } = await admin.from("profiles").upsert({
    id: created.user.id,
    full_name: fullName,
    role,
    pin,
    is_active: true,
    owner_id: ownerId,
  });
  if (profileErr) {
    await admin.auth.admin.deleteUser(created.user.id);
    return json(500, { error: `Could not save the staff profile: ${profileErr.message}` });
  }

  return json(200, { id: created.user.id });
});
