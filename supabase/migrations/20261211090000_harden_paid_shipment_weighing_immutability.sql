create or replace function public.guard_paid_shipment()
returns trigger
language plpgsql
set search_path to ''
as $function$
begin
  if old.payment_status = 'paid' and (
    new.payment_status is distinct from old.payment_status
    or new.approved_amount is distinct from old.approved_amount
    or new.actual_kg is distinct from old.actual_kg
    or new.actual_items is distinct from old.actual_items
    or new.gross_kg is distinct from old.gross_kg
    or new.fire_kg is distinct from old.fire_kg
    or new.fire_percentage is distinct from old.fire_percentage
    or new.weighed_items is distinct from old.weighed_items
  ) then
    raise exception 'Ödenmiş gönderinin finansal ve tartım bilgileri değiştirilemez';
  end if;

  if old.stage = 'completed' and new.stage is distinct from old.stage then
    raise exception 'Tamamlanmış gönderinin durumu değiştirilemez';
  end if;

  return new;
end
$function$;
