// audit-sonuc.txt BLOK 3'teki prod politikalarindan, repo migration'larinin
// OLUSTRUMADIGI olanlari cikarir -> supabase/staging/prod_policies.sql
// (baseline'da olmayan, kayip ilk migration'lara ait canli prod politiklari)
const fs = require('fs');
const path = require('path');

const REPO = process.cwd();
const lines = fs.readFileSync('audit-sonuc.txt', 'utf8').split(/\r?\n/);
const b3Start = lines.findIndex(l => /^BLOK 3/.test(l));
const b4Start = lines.findIndex(l => /^BLOK 4/.test(l));

// migration'larin olusturdugu politika isimleri
const migNames = new Set();
const migDir = path.join(REPO, 'supabase/migrations');
for (const f of fs.readdirSync(migDir).filter(f => f.endsWith('.sql'))) {
  const sql = fs.readFileSync(path.join(migDir, f), 'utf8');
  for (const m of sql.matchAll(/create policy\s+(?:if not exists\s+)?"([^"]+)"/gi)) {
    migNames.add(m[1].replace(/\s+/g, ' ').trim().toLowerCase());
  }
}

const norm = s => s.replace(/\s+/g, ' ').trim();
const VALID_CMDS = new Set(['SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALL']);
const VALID_SCHEMAS = new Set(['public', 'storage', 'private']);
const clean = s => (s || '').replace(/<br\s*\/?>/gi, ' ').replace(/\s+/g, ' ').trim();

const out = [];
let skipped = 0, emitted = 0;

for (let i = b3Start; i < b4Start; i++) {
  const parts = lines[i].split('|').map(s => s.trim());
  if (parts.length < 9) continue;
  const [, schema, table, name, cmd, roles, qualRaw, checkRaw] = parts;
  const qual = clean(qualRaw), check = clean(checkRaw);
  if (!VALID_SCHEMAS.has(schema) || !/^[a-z_][a-z0-9_]*$/.test(table)) continue;
  if (!name || name === 'policyname' || /^-+$/.test(name)) continue;
  if (!VALID_CMDS.has(cmd)) continue;
  if (migNames.has(norm(name).toLowerCase())) { skipped++; continue; }

  const roleList = roles.replace(/[{}]/g, '').split(',').map(s => s.trim()).filter(Boolean);
  const toClause = roleList.length ? ` to ${roleList.join(', ')}` : '';
  const restrictive = /^restrict/i.test(name) ? ' as restrictive' : '';
  const qualSql = (qual && qual !== 'null') ? ` using (${qual})` : '';
  const checkSql = (check && check !== 'null') ? ` with check (${check})` : '';

  out.push(`drop policy if exists "${name}" on ${schema}.${table};`);
  out.push(`create policy "${name}" on ${schema}.${table}${restrictive} for ${cmd}${toClause}${qualSql}${checkSql};`);
  out.push('');
  emitted++;
}

const header = `-- PROD-ONLY POLICIES (staging icin)
-- Repo migration'larinin kapsamadigi, prod'da CANLI olan politikalar
-- (kayip ilk migration'lar / dashboard duzenlemeleri). Yalnizca staging'de
-- baseline + migrations sonrasi uygulanir; production'a uygulanmaz.
-- Kaynak: audit-sonuc.txt BLOK 3. ${skipped} politika migration'larda zaten var.

`;
fs.mkdirSync(path.join(REPO, 'supabase/staging'), { recursive: true });
fs.writeFileSync(path.join(REPO, 'supabase/staging/prod_policies.sql'), header + out.join('\n'));
console.log('prod-only politika:', emitted, '| migrationda olan:', skipped);
