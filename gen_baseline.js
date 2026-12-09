// audit-sonuc.txt BLOK 2 + BLOK 8'den gercek prod semasindan baseline SQL uretir.
const fs = require('fs');
const lines = [
  ...fs.readFileSync('audit-sonuc.txt', 'utf8').split(/\r?\n/),
  ...fs.readFileSync('audit-sonuc-2.txt', 'utf8').split(/\r?\n/)
];

// BLOK 2 araligi: 'BLOK 2' satirindan 'BLOK 3' oncesine kadar
const b2Start = lines.findIndex(l => /^BLOK 2/.test(l));
const b3Start = lines.findIndex(l => /^BLOK 3/.test(l));
const b8Start = lines.findIndex(l => /^BLOK 8/.test(l));

const TYPE_MAP = {
  'timestamp with time zone': 'timestamptz',
  'ARRAY': 'text[]',
  'USER-DEFINED': 'text'
};

const tables = new Map(); // schema.table -> {cols:[], pk:[]}
const ensure = k => tables.get(k) || tables.set(k, { cols: [], pk: [] }).get(k);

const colLines = [
  ...lines.slice(b2Start, b3Start),
  ...fs.readFileSync('audit-sonuc-2.txt', 'utf8').split(/\r?\n/)
];
for (const line of colLines) {
  const m = line.match(/^\|\s*(\w+)\s*\|\s*(\w+)\s*\|\s*([^|]+?)\s*\|\s*([^|]+?)\s*\|\s*(YES|NO)\s*\|\s*(.*?)\s*\|?\s*$/);
  if (!m) continue;
  const [, schema, table, col, dtype, nullable, def] = m;
  const t = ensure(`${schema}.${table}`);
  const type = TYPE_MAP[dtype.trim()] || dtype.trim();
  let coldef = `  ${col.trim()} ${type}`;
  if (nullable === 'NO') coldef += ' NOT NULL';
  const d = def.trim();
  if (d && d !== 'null') coldef += ` DEFAULT ${d}`;
  t.cols.push(coldef);
}

// BLOK 8: pkey indexlerinden PK kolonlarini cikar
const pks = new Map(); // tablo -> [cols]
for (let i = b8Start; i < lines.length; i++) {
  const m = lines[i].match(/\|\s*(\w+)\s*\|\s*(\w+)\s*\|\s*(\S+)\s*\|\s*CREATE (?:UNIQUE )?INDEX \S+ ON (?:ONLY )?(\w+)\.(\w+) USING btree \(([^)]+)\)/);
  if (!m) continue;
  const [, , , idx, schema, table, colsRaw] = m;
  if (!idx.endsWith('_pkey')) continue;
  const cols = colsRaw.split(',').map(c => c.trim().replace(/"/g, ''));
  pks.set(`${schema}.${table}`, cols);
}

const b6Start = lines.findIndex(l => /^BLOK 6/.test(l));
const b7Start = lines.findIndex(l => /^BLOK 7/.test(l));

let out = `-- Production semasinin birebir envanteri (audit-sonuc.txt BLOK 2+6+8'den uretildi).\n-- Yalnizca staging/bos veritabanlar icin referanstir; production'a uygulanmaz.\n-- FK kisitlamalari ve IDENTITY detaylari icermiyor olabilir.\n\ncreate schema if not exists private;\n\n`;

const sorted = [...tables.keys()].sort();
for (const key of sorted) {
  const [schema, table] = key.split('.');
  const t = tables.get(key);
  out += `create table if not exists ${schema}.${table} (\n${t.cols.join(',\n')}\n);\n\n`;
  const pk = pks.get(key);
  if (pk && pk.length) {
    out += `alter table ${schema}.${table} add primary key (${pk.join(', ')});\n\n`;
  }
  out += `alter table ${schema}.${table} enable row level security;\n\n`;
}

// PK disi unique indexler (partial dahil) — indexdef'i oldugu gibi kullan
out += `\n-- Unique/non-pkey indexler\n`;
for (let i = b8Start; i < lines.length; i++) {
  const m = lines[i].match(/\|\s*(\w+)\s*\|\s*(\w+)\s*\|\s*(\S+)\s*\|\s*(CREATE (?:UNIQUE )?INDEX \S+ ON (?:ONLY )?\w+\.\w+ USING btree \([\s\S]+?\))(?:\s*\|)?\s*$/);
  if (!m) continue;
  const [, , , idx, def] = m;
  if (idx.endsWith('_pkey')) continue;
  const fixed = def.replace(/CREATE (UNIQUE )?INDEX /, 'CREATE $1INDEX IF NOT EXISTS ');
  out += `${fixed};\n`;
}

// BLOK 6: rol_bazli tablo yetkileri (anon/authenticated)
out += `\n-- Tablo yetkileri (prod BLOK 6)\n`;
const seen = new Set();
for (let i = b6Start; i < b7Start; i++) {
  const m = lines[i].match(/^\|\s*(anon|authenticated|service_role)\s*\|\s*(\w+)\s*\|\s*(\w+)\s*\|\s*(\w+)\s*\|/);
  if (!m) continue;
  const [, grantee, schema, table, priv] = m;
  const key = `${grantee}|${schema}.${table}|${priv}`;
  if (seen.has(key)) continue;
  seen.add(key);
  out += `grant ${priv} on ${schema}.${table} to ${grantee};\n`;
}

fs.writeFileSync('supabase/schema_baseline.sql', out);
console.log('tablolar:', sorted.length, '| pks:', pks.size, '| grant:', seen.size);
console.log(sorted.join('\n'));
