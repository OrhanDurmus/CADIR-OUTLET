// photo-cleanup edge function — gunluk pg_cron job'u tarafindan cagrilir.
// Kullanim: POST /functions/v1/photo-cleanup  Header: x-cleanup-secret: <CLEANUP_SECRET>
// verify_jwt=false olarak deploy edilmistir (cron JWT tasimaz); erisim
// CLEANUP_SECRET ortam degiskeni ile korunur. Supabase secret olarak eklenmistir.
const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

function headers() {
  return {
    apikey: SERVICE_KEY,
    Authorization: `Bearer ${SERVICE_KEY}`,
    "Content-Type": "application/json",
  };
}

async function rpc(fn: string) {
  const r = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${fn}`, {
    method: "POST",
    headers: headers(),
    body: "{}",
  });
  if (!r.ok) throw new Error(`${fn}: HTTP ${r.status} ${await r.text()}`);
  return r.json();
}

async function record(path: string, reason: string, outcome: string, error: string | null) {
  const r = await fetch(`${SUPABASE_URL}/rest/v1/rpc/record_photo_cleanup`, {
    method: "POST",
    headers: headers(),
    body: JSON.stringify({ p_path: path, p_reason: reason, p_outcome: outcome, p_error: error }),
  });
  if (!r.ok) throw new Error(`record_photo_cleanup: HTTP ${r.status} ${await r.text()}`);
}

async function removeObject(path: string): Promise<string | null> {
  const r = await fetch(`${SUPABASE_URL}/storage/v1/object/garment-photos`, {
    method: "DELETE",
    headers: headers(),
    body: JSON.stringify({ prefixes: [path] }),
  });
  if (!r.ok) return `HTTP ${r.status}: ${(await r.text()).slice(0, 200)}`;
  return null;
}

Deno.serve(async (req) => {
  const secret = Deno.env.get("CLEANUP_SECRET");
  if (!secret || req.headers.get("x-cleanup-secret") !== secret) {
    return new Response("unauthorized", { status: 401 });
  }
  const results = { abandoned_deleted: 0, retention_deleted: 0, failed: 0, errors: [] as string[] };

  try {
    const abandoned = await rpc("abandoned_photo_candidates");
    for (const row of abandoned ?? []) {
      const path = row.object_path as string;
      const err = await removeObject(path);
      try {
        await record(path, "abandoned_upload", err ? "failed" : "deleted", err);
        if (err) { results.failed++; results.errors.push(`${path}: ${err}`); }
        else results.abandoned_deleted++;
      } catch (recErr) {
        results.failed++;
        results.errors.push(`${path}: record: ${(recErr as Error).message}`);
      }
    }

    const retention = await rpc("photo_retention_candidates");
    for (const row of retention ?? []) {
      const path = row.object_path as string;
      const err = await removeObject(path);
      try {
        await record(path, "paid_retention", err ? "failed" : "deleted", err);
        if (err) { results.failed++; results.errors.push(`${path}: ${err}`); }
        else results.retention_deleted++;
      } catch (recErr) {
        results.failed++;
        results.errors.push(`${path}: record: ${(recErr as Error).message}`);
      }
    }
  } catch (e) {
    return new Response(JSON.stringify({ fatal: (e as Error).message }), { status: 500 });
  }

  return new Response(JSON.stringify(results), { headers: { "content-type": "application/json" } });
});
