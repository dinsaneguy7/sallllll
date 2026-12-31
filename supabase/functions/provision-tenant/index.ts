import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function slugify(name: string): string {
  const cleaned = name
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "")
    .slice(0, 32);
  return cleaned || `shop-${Date.now().toString(36)}`;
}

function randomCode(len: number): string {
  const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  const bytes = new Uint8Array(len);
  crypto.getRandomValues(bytes);
  let out = "";
  for (let i = 0; i < len; i++) {
    out += alphabet[bytes[i] % alphabet.length];
  }
  return out;
}

function generatePassword(): string {
  return `KK-${randomCode(4)}-${randomCode(4)}`;
}

function basePrefixFromName(name: string, slug: string): string {
  const lettersOnly = (name || slug).toUpperCase().replace(/[^A-Z]/g, "");
  if (lettersOnly.length >= 3) return lettersOnly.slice(0, 3);
  return lettersOnly.padEnd(3, "X");
}

function nextPrefixCandidate(base: string, idx: number): string {
  if (idx === 0) return base;
  const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ";
  if (idx <= 26) {
    return `${base.slice(0, 2)}${alphabet[(idx - 1) % 26]}`;
  }
  const second = alphabet[Math.floor((idx - 1) / 26) % 26];
  const third = alphabet[(idx - 1) % 26];
  return `${base.slice(0, 1)}${second}${third}`;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return jsonResponse({ error: "Method not allowed." }, 405);
  }

  try {
    const authHeader = req.headers.get("Authorization") ?? "";
    if (!authHeader.startsWith("Bearer ")) {
      return jsonResponse({ error: "Missing authorization token." }, 401);
    }
    const jwt = authHeader.slice("Bearer ".length).trim();

    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    if (!supabaseUrl || !serviceRoleKey) {
      return jsonResponse({ error: "Server configuration missing." }, 500);
    }

    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });

    // 1. Verify caller identity & active platform_admins status
    const { data: userData, error: userErr } = await admin.auth.getUser(jwt);
    if (userErr || !userData?.user) {
      return jsonResponse({ error: "Invalid or expired session." }, 401);
    }

    const { data: paRow, error: paErr } = await admin
      .from("platform_admins")
      .select("user_id, is_active")
      .eq("user_id", userData.user.id)
      .eq("is_active", true)
      .maybeSingle();

    if (paErr || !paRow) {
      return jsonResponse(
        { error: "Only active platform superadmins can provision tenants." },
        403,
      );
    }

    // 2. Parse minimal input (only shop name is required!)
    const body = await req.json();
    const name = String(body?.name ?? "").trim();
    if (!name) {
      return jsonResponse({ error: "Shop / Tenant name is required." }, 400);
    }

    const planRaw = String(body?.plan ?? "free").trim().toLowerCase();
    const plan = ["free", "starter", "pro", "enterprise"].includes(planRaw)
      ? planRaw
      : "free";

    const syncRaw = String(body?.sync_mode_default ?? "hybrid")
      .trim()
      .toLowerCase();
    const syncMode = ["offline_only", "hybrid", "cloud_only"].includes(syncRaw)
      ? syncRaw
      : "hybrid";

    const phoneRaw = String(body?.phone ?? "").replace(/\D/g, "");
    const phone = phoneRaw.length === 10 ? phoneRaw : "9800000000";
    const location = String(body?.location ?? "").trim() || "Main Branch";
    const openTime = String(body?.open_time ?? "").trim() || "09:00";
    const closeTime = String(body?.close_time ?? "").trim() || "20:00";

    // 3. Auto-generate unique slug, branch_id, login email & password
    let slug = body?.slug ? slugify(String(body.slug)) : slugify(name);
    const { data: existingSlug } = await admin
      .from("tenants")
      .select("id")
      .eq("slug", slug)
      .maybeSingle();
    if (existingSlug) {
      slug = `${slug}-${randomCode(3).toLowerCase()}`;
    }

    const branchId = `br_${slug.replace(/-/g, "_")}`;
    const customEmail = String(body?.owner_email ?? "").trim().toLowerCase();
    const loginEmail = customEmail || `${slug}@kioskkhata.local`;
    const generatedPassword = generatePassword();

    // Auto-generate unique 3-letter tenant prefix (e.g. SAL)
    const rawRequestedPrefix = String(body?.prefix ?? "")
      .trim()
      .toUpperCase()
      .replace(/[^A-Z]/g, "")
      .slice(0, 3);
    const prefixBase = rawRequestedPrefix.length === 3
      ? rawRequestedPrefix
      : basePrefixFromName(name, slug);
    let prefix = prefixBase;
    for (let i = 0; i < 100; i++) {
      const candidate = nextPrefixCandidate(prefixBase, i);
      const { data: existingPfx } = await admin
        .from("tenants")
        .select("id")
        .eq("prefix", candidate)
        .maybeSingle();
      if (!existingPfx) {
        prefix = candidate;
        break;
      }
    }
    const ownerCode = `${prefix}-A01`;

    // 4. Create Supabase Auth user (auto-confirmed, no email verification wait)
    const { data: createdAuth, error: authErr } =
      await admin.auth.admin.createUser({
        email: loginEmail,
        password: generatedPassword,
        email_confirm: true,
        user_metadata: { tenant_slug: slug, shop_name: name },
      });

    if (authErr || !createdAuth?.user) {
      return jsonResponse(
        { error: authErr?.message ?? "Failed to create owner login." },
        400,
      );
    }

    const ownerUserId = createdAuth.user.id;

    // 5. Insert tenant -> default branch -> owner membership
    const { data: tenant, error: tenantErr } = await admin
      .from("tenants")
      .insert({ name, slug, prefix, plan, is_active: true })
      .select("*")
      .single();

    if (tenantErr || !tenant) {
      await admin.auth.admin.deleteUser(ownerUserId);
      return jsonResponse(
        { error: tenantErr?.message ?? "Failed to create tenant." },
        400,
      );
    }

    const { data: branch, error: branchErr } = await admin
      .from("branches")
      .insert({
        id: branchId,
        tenant_id: tenant.id,
        name: `${name} - Main`,
        location,
        phone,
        open_time: openTime,
        close_time: closeTime,
        sync_mode_default: syncMode,
        is_live: false,
      })
      .select("*")
      .single();

    if (branchErr || !branch) {
      await admin.from("tenants").delete().eq("id", tenant.id);
      await admin.auth.admin.deleteUser(ownerUserId);
      return jsonResponse(
        { error: branchErr?.message ?? "Failed to create default branch." },
        400,
      );
    }

    const { error: memberErr } = await admin
      .from("tenant_memberships")
      .insert({
        tenant_id: tenant.id,
        user_id: ownerUserId,
        branch_id: null,
        role: "owner",
        is_active: true,
      });

    if (memberErr) {
      await admin.from("tenants").delete().eq("id", tenant.id);
      await admin.auth.admin.deleteUser(ownerUserId);
      return jsonResponse(
        { error: memberErr.message ?? "Failed to assign owner membership." },
        400,
      );
    }

    return jsonResponse(
      {
        tenant,
        branch,
        prefix,
        owner_code: ownerCode,
        owner_user_id: ownerUserId,
        login_email: loginEmail,
        password: generatedPassword,
      },
      201,
    );
  } catch (err) {
    return jsonResponse({ error: String(err) }, 500);
  }
});
