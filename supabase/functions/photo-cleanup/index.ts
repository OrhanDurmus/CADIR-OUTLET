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
  if (req.method !== "POST") {
    return new Response("method not allowed", { status: 405, headers: { Allow: "POST" } });
  }
  const secret = Deno.env.get("CLEANUP_SECRET");
  if (!secret || req.headers.get("x-cleanup-secret") !== secret) {
    return new Response("unauthorized", { status: 401 });
  }

  const results = { abandoned_deleted: 0, retention_deleted: 0, failed: 0 };
  const groups = [
    { rpcName: "abandoned_photo_candidates", reason: "abandoned_upload", count: "abandoned_deleted" },
    { rpcName: "photo_retention_candidates", reason: "paid_retention", count: "retention_deleted" },
  ] as const;

  try {
    for (const group of groups) {
      const rows = await rpc(group.rpcName);
      for (const row of rows ?? []) {
        const path = row.object_path as string;
        const error = await removeObject(path);
        try {
          await record(path, group.reason, error ? "failed" : "deleted", error);
          if (error) results.failed++;
          else results[group.count]++;
        } catch {
          results.failed++;
          console.error("Could not record photo cleanup outcome", group.reason);
        }
      }
    }
    return Response.json(results, { status: results.failed ? 500 : 200 });
  } catch {
    console.error("Photo cleanup could not complete");
    return Response.json({ ...results, error: "photo_cleanup_incomplete" }, { status: 500 });
  }
});
