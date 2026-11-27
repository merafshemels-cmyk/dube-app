import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

/**
 * Free "Forgot password?" flow: a 6-digit code is delivered through the DUBE
 * Telegram bot (already used for phone verification), then the password is
 * changed with the service-role key. No SMS provider is needed.
 *
 * Public function: the caller is not signed in, so it does its own validation
 * and only ever changes the password for a profile matching the phone number.
 */

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const admin = createClient(supabaseUrl, serviceKey, {
  auth: { persistSession: false },
});

const OTP_TTL_SECONDS = 5 * 60;
const OTP_SEND_COOLDOWN_MS = 60 * 1000;
const OTP_MAX_ATTEMPTS = 5;

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function fail(code: string, message: string, status: number, extra: Record<string, unknown> = {}) {
  return json({ ok: false, code, message, ...extra }, status);
}

/** Mirrors AuthService.normalizePhone: 09... / 9... / +251... -> 251... */
function normalizePhone(value: unknown): string {
  let digits = String(value ?? "").replace(/\D/g, "");
  if (digits.length > 12 && digits.startsWith("00")) digits = digits.slice(2);
  if (digits.length === 10 && digits.startsWith("0")) return `251${digits.slice(1)}`;
  if (digits.length === 9 && /^[97]/.test(digits)) return `251${digits}`;
  return digits;
}

function maskPhone(phone: string): string {
  if (phone.length <= 4) return phone;
  return `${phone.slice(0, 4)}${"*".repeat(Math.max(2, phone.length - 6))}${phone.slice(-2)}`;
}

async function sha256(text: string): Promise<string> {
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(text),
  );
  return Array.from(new Uint8Array(digest))
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("");
}

function generateCode(): string {
  const random = crypto.getRandomValues(new Uint32Array(1))[0];
  return String(random % 1_000_000).padStart(6, "0");
}

async function findProfile(phone: string) {
  const { data, error } = await admin
    .from("profiles")
    .select("id, chat_id, phone")
    .eq("phone", phone)
    .maybeSingle();
  if (error) throw error;
  return data;
}

async function sendCode(phone: string): Promise<Response> {
  const profile = await findProfile(phone);
  if (!profile) {
    return fail(
      "NO_ACCOUNT",
      "No account is registered with this phone number.",
      404,
    );
  }

  const { data: existing } = await admin
    .from("password_reset_otps")
    .select("created_at")
    .eq("phone", phone)
    .maybeSingle();
  if (existing) {
    const elapsed = Date.now() - new Date(existing.created_at).getTime();
    if (elapsed < OTP_SEND_COOLDOWN_MS) {
      return fail(
        "OTP_COOLDOWN",
        "Please wait a minute before asking for another code.",
        429,
      );
    }
  }

  const botToken = Deno.env.get("TELEGRAM_BOT_TOKEN");
  if (!botToken) {
    return fail(
      "TELEGRAM_NOT_CONFIGURED",
      "The Telegram bot is not configured yet. Please try again later.",
      500,
    );
  }
  if (!profile.chat_id) {
    return fail(
      "TELEGRAM_NOT_LINKED",
      "Open the DUBE bot in Telegram, press /start and share your phone number first.",
      404,
    );
  }

  const code = generateCode();
  const expiresAt = new Date(Date.now() + OTP_TTL_SECONDS * 1000).toISOString();
  const { error: storeError } = await admin.from("password_reset_otps").upsert(
    {
      phone,
      code_hash: await sha256(code),
      attempts: 0,
      expires_at: expiresAt,
      created_at: new Date().toISOString(),
    },
    { onConflict: "phone" },
  );
  if (storeError) {
    return fail("OTP_STORE_FAILED", "Could not prepare the code.", 500);
  }

  const text = [
    "DUBE password reset",
    "",
    `Your code for ${maskPhone(phone)} is: ${code}`,
    "It expires in 5 minutes. Do not share this code with anyone.",
  ].join("\n");

  let delivered = false;
  try {
    const response = await fetch(
      `https://api.telegram.org/bot${botToken}/sendMessage`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          chat_id: profile.chat_id,
          text,
          disable_notification: false,
        }),
      },
    );
    delivered = response.ok;
  } catch {
    delivered = false;
  }

  if (!delivered) {
    await admin.from("password_reset_otps").delete().eq("phone", phone);
    return fail(
      "OTP_DELIVERY_FAILED",
      "Could not deliver the code. Please try again.",
      502,
    );
  }

  return json({
    ok: true,
    phoneMasked: maskPhone(phone),
    message: "Code sent to your Telegram.",
  });
}

async function confirmPassword(
  phone: string,
  code: unknown,
  newPassword: unknown,
): Promise<Response> {
  if (typeof code !== "string" || !/^\d{6}$/.test(code)) {
    return fail("INVALID_CODE", "Enter the 6-digit code.", 400);
  }
  if (typeof newPassword !== "string" || !/^\d{6}$/.test(newPassword)) {
    return fail("INVALID_PASSWORD", "Your password must be exactly 6 digits.", 400);
  }

  const profile = await findProfile(phone);
  if (!profile) {
    return fail("NO_ACCOUNT", "No account is registered with this phone number.", 404);
  }

  const { data: record } = await admin
    .from("password_reset_otps")
    .select("code_hash, attempts, expires_at")
    .eq("phone", phone)
    .maybeSingle();

  if (!record) {
    return fail("INVALID_OTP", "No code was requested. Please request one first.", 400);
  }
  if (Date.now() > new Date(record.expires_at).getTime()) {
    await admin.from("password_reset_otps").delete().eq("phone", phone);
    return fail("OTP_EXPIRED", "The code expired. Please request a new one.", 400);
  }
  if (record.attempts >= OTP_MAX_ATTEMPTS) {
    await admin.from("password_reset_otps").delete().eq("phone", phone);
    return fail("TOO_MANY_ATTEMPTS", "Too many wrong codes. Please request a new one.", 429);
  }

  if ((await sha256(code)) !== record.code_hash) {
    const attempts = record.attempts + 1;
    if (attempts >= OTP_MAX_ATTEMPTS) {
      await admin.from("password_reset_otps").delete().eq("phone", phone);
    } else {
      await admin.from("password_reset_otps").update({ attempts }).eq("phone", phone);
    }
    return fail("INVALID_OTP", "That code is incorrect.", 400, {
      attemptsLeft: OTP_MAX_ATTEMPTS - attempts,
    });
  }

  const { error: updateError } = await admin.auth.admin.updateUserById(
    profile.id,
    { password: newPassword },
  );
  if (updateError) {
    return fail("PASSWORD_UPDATE_FAILED", "Could not change the password. Please try again.", 500);
  }

  // One-time code: remove it only after the password has actually changed.
  await admin.from("password_reset_otps").delete().eq("phone", phone);
  return json({ ok: true, message: "Password changed. Sign in with your new password." });
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return fail("METHOD_NOT_ALLOWED", "Use POST.", 405);
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return fail("BAD_REQUEST", "Invalid request.", 400);
  }

  const phone = normalizePhone(body.phone);
  if (!/^251[97]\d{8}$/.test(phone)) {
    return fail("INVALID_PHONE", "Enter a valid Ethiopian phone number.", 400);
  }

  try {
    switch (body.action) {
      case "send":
        return await sendCode(phone);
      case "confirm":
        return await confirmPassword(phone, body.code, body.new_password);
      default:
        return fail("BAD_REQUEST", "Unknown action.", 400);
    }
  } catch (error) {
    console.error("password-reset failed", error);
    return fail("SERVER_ERROR", "Something went wrong. Please try again.", 500);
  }
});
