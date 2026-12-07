import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const migration = await readFile(new URL('../supabase/migrations/20261207200000_customer_request_center_quality_rules.sql', import.meta.url), 'utf8');
const customerUi = await readFile(new URL('./customer-request-center.js', import.meta.url), 'utf8');
const adminUi = await readFile(new URL('./admin-customer-requests.js', import.meta.url), 'utf8');
const indexHtml = await readFile(new URL('../index.html', import.meta.url), 'utf8');

function weightedFirePercent(shipments) {
  const requested = shipments.reduce((sum, item) => sum + item.requestedKg, 0);
  const fire = shipments.reduce((sum, item) => sum + item.fireKg, 0);
  return requested === 0 ? 0 : fire / requested * 100;
}


function requestedShipmentKg(legacyColumnsKg, itemRowsKg) {
  return itemRowsKg.length
    ? itemRowsKg.reduce((sum, value) => sum + value, 0)
    : legacyColumnsKg;
}

function rollingPairs(shipments) {
  return shipments.slice(1).map((item, index) => [shipments[index], item]);
}

function suspendsForConsecutiveFire(previousFireKg, currentFireKg) {
  return previousFireKg > 0 && currentFireKg > 0;
}

function openRequestCount(requests) {
  return requests.filter(item => ['new', 'queued', 'in_progress'].includes(item.status)).length;
}

assert.match(migration, /star_membership_min_kg numeric[^\n]*default 10/i);
assert.match(migration, /star_fire_threshold_percent numeric[^\n]*default 5/i);
assert.match(migration, /if coalesce\(v_previous\.fire_kg, 0\) > 0 and v_fire_kg > 0 then/i);
assert.match(migration, /perform 1 from auth\.users where id = new\.user_id for update/i);
assert.match(migration, /v_open_count >= 2/i);
assert.match(migration, /if new\.stage <> 'completed' or new\.actual_kg is null then/i);
assert.match(migration, /after insert or update of stage, actual_kg on public\.shipment_operations[\s\S]*?when \(new\.stage = 'completed' and new\.actual_kg is not null\)/i);
assert.match(migration, /on conflict \(current_shipment_id\) do nothing/i);
assert.match(migration, /round\(\(v_pair_fire \/ nullif\(v_pair_requested, 0\)\) \* 100, 4\)/i);
assert.match(migration, /v_requested_kg := case[\s\S]*when v_has_itemized then coalesce\(v_itemized_requested_kg, 0\)[\s\S]*else coalesce\(v_base_requested_kg, 0\)/i);
assert.doesNotMatch(migration, /coalesce\(v_base_requested_kg, 0\) \+ coalesce\(v_itemized_requested_kg, 0\)/i);
assert.match(migration, /permissions <@ array\['shipments'\]::text\[\]/i);
assert.match(migration, /new\.payment_status is distinct from old\.payment_status/i);
assert.match(migration, /new\.actual_kg is distinct from old\.actual_kg/i);
assert.match(migration, /public\.guard_staff_shipment_operations\(\)/i);
assert.match(migration, /new\.shipment_id is distinct from old\.shipment_id/i);
assert.match(migration, /if new\.stage = 'weighed' then[\s\S]*v_actual_items_total is distinct from new\.actual_kg/i);
assert.match(migration, /round\(\(item\.value #>> '\{\}'\)::numeric, 2\) <> \(item\.value #>> '\{\}'\)::numeric/i);
assert.match(migration, /new\.request_type = 'suspension_appeal'[\s\S]*new\.status = 'approved'/i);
assert.match(customerUi, /const CUSTOMER_EXPERIENCE_ENABLED = false/);
assert.match(customerUi, /if \(!CUSTOMER_EXPERIENCE_ENABLED\) return/);
assert.ok(customerUi.indexOf('if (!CUSTOMER_EXPERIENCE_ENABLED) return') < customerUi.indexOf('function membershipCard'));
assert.match(customerUi, /openStatuses = new Set\(\['new','queued','in_progress'\]\)/);
assert.match(customerUi, /customer_requests/);
assert.match(customerUi, /openCustomerCallRequest/);
assert.match(indexHtml, /const CUSTOMER_SHIPMENT_PROGRESS_ENABLED = false/);
assert.match(indexHtml, /if\s*\(!CUSTOMER_SHIPMENT_PROGRESS_ENABLED\)\{/);
assert.ok(indexHtml.indexOf('if (!CUSTOMER_SHIPMENT_PROGRESS_ENABLED){') < indexHtml.indexOf('shipmentProgressStyles'));
assert.match(indexHtml, /shipment-progress-track/);
assert.match(adminUi, /payment_issue/);
assert.match(adminUi, /star_membership_min_kg/);
assert.match(adminUi, /customer_requests/);

assert.equal(weightedFirePercent([{ requestedKg: 10, fireKg: 1 }, { requestedKg: 30, fireKg: 0 }]), 2.5);
assert.equal(requestedShipmentKg(5, [5]), 5);
assert.equal(requestedShipmentKg(0, [2]), 2);
assert.equal(requestedShipmentKg(3, []), 3);
assert.equal(weightedFirePercent([{ requestedKg: 10, fireKg: 1 }, { requestedKg: 10, fireKg: 0 }]), 5);
assert.ok(weightedFirePercent([{ requestedKg: 10, fireKg: 1.01 }, { requestedKg: 10, fireKg: 0 }]) > 5);
assert.deepEqual(rollingPairs(['A','B','C','D']), [['A','B'],['B','C'],['C','D']]);
assert.equal(suspendsForConsecutiveFire(0.01, 0.02), true);
assert.equal(suspendsForConsecutiveFire(0, 0.02), false);
assert.equal(suspendsForConsecutiveFire(0.01, 0), false);
assert.equal(openRequestCount([{status:'new'},{status:'in_progress'},{status:'resolved'}]), 2);
assert.equal(openRequestCount([{status:'new'},{status:'queued'},{status:'in_progress'}]), 3);

const cumulativeKg = [4, 3, 3].reduce((sum, value) => sum + value, 0);
assert.equal(cumulativeKg, 10);

console.log('Customer request center / quality rules tests passed.');
