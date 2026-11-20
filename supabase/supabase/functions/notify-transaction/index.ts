import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const admin = createClient(supabaseUrl, supabaseServiceKey, {
  auth: { persistSession: false },
});

Deno.serve(async (req: Request) => {
  const auth = req.headers.get("authorization") ?? "";
  const token = auth.replace(/^Bearer\s+/i, "");

  const { data: cfg } = await admin
    .from("app_config")
    .select("value")
    .eq("key", "fcm_push_secret")
    .maybeSingle();
  const secret = cfg?.value as string | undefined;

  if (!token || !secret || token !== secret) {
    return new Response(JSON.stringify({ error: "unauthorized" }), {
      status: 401,
      headers: { "Content-Type": "application/json" },
    });
  }

  let transactionId: string | null = null;
  let type = "transaction_created";
  try {
    const body = await req.json();
    transactionId = (body?.transaction_id as string) ?? null;
    if (typeof body?.type === "string") type = body.type;
  } catch {
    // Malformed payloads are still accepted by the pipeline.
  }

  if (transactionId) {
    await sendPushForTransaction(transactionId, type).catch(() => {
      // A push failure must never make the upsert pipeline surface an error.
    });
  }

  return new Response(JSON.stringify({ ok: true }), {
    status: 200,
    headers: { "Content-Type": "application/json" },
  });
});

async function sendPushForTransaction(
  transactionId: string,
  type: string,
): Promise<void> {
  const { data: tx } = await admin
    .from("transactions")
    .select("id, customer_id, shop_id, product_name, total_price")
    .eq("id", transactionId)
    .maybeSingle();
  if (!tx || !tx.customer_id) return;

  const { data: shop } = await admin
    .from("shops")
    .select("shop_name")
    .eq("id", tx.shop_id)
    .maybeSingle();

  const { data: tokens } = await admin
    .from("device_tokens")
    .select("fcm_token")
    .eq("user_id", tx.customer_id);
  const fcmTokens = (tokens ?? [])
    .map((t: { fcm_token?: string }) => t.fcm_token)
    .filter((t): t is string => Boolean(t));
  if (fcmTokens.length === 0) return;

  const title =
    type === "payment_received" ? "Payment received" : "New credit sale";
  const shopName = shop?.shop_name as string | undefined;
  const amount = tx.total_price;
  const product = tx.product_name as string | undefined;
  const body = shopName
    ? `${shopName}: $${amount}${product ? ` — ${product}` : ""}`
    : (product ?? "Dube update");

  const { data: cfg } = await admin
    .from("app_config")
    .select("value")
    .eq("key", "fcm_push_secret")
    .maybeSingle();
  const fcmKey = cfg?.value as string | undefined;
  if (!fcmKey) return;

  await fetch("https://fcm.googleapis.com/fcm/send", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `key=${fcmKey}`,
    },
    body: JSON.stringify({
      registration_ids: fcmTokens,
      notification: { title, body },
      data: { transaction_id: transactionId, type },
    }),
  });
}