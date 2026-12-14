
create or replace function public.require_payment_proof_for_paid_shipment()
returns trigger
language plpgsql
security definer
set search_path to 'pg_catalog','public','storage'
as $function$
declare
  v_payment_method text;
  v_card_number text;
  v_proof_path text;
begin
  if new.payment_status = 'paid'
     and (tg_op = 'INSERT' or old.payment_status is distinct from 'paid') then
    select s.payment_method into v_payment_method
    from public.shipments s
    where s.id = new.shipment_id and s.cancelled = false;

    if v_payment_method = 'BİM alışveriş kartı' then
      v_card_number := nullif(btrim(new.payment_reference), '');
      if v_card_number is not null and v_card_number !~ '^[0-9]{8,20}$' then
        raise exception 'BİM kart numarası yalnızca 8-20 rakamdan oluşmalıdır.';
      end if;
      if v_card_number is null then
        v_proof_path := new.shipment_id::text || '/bim-card';
        if not exists (
          select 1 from storage.objects so
          where so.bucket_id = 'payment-receipts'
            and so.name = v_proof_path
            and coalesce(so.metadata->>'mimetype','') in ('image/jpeg','image/png')
        ) then
          raise exception 'BİM ödemesi için kart fotoğrafı veya geçerli kart numarası gereklidir.';
        end if;
      end if;
    elsif v_payment_method in ('Banka havalesi','PTT havale') then
      v_proof_path := new.shipment_id::text || '/receipt';
      if not exists (
        select 1 from storage.objects so
        where so.bucket_id = 'payment-receipts'
          and so.name = v_proof_path
          and coalesce(so.metadata->>'mimetype','') in ('application/pdf','image/jpeg','image/png')
      ) then
        raise exception 'Banka veya PTT ödemesi için dekont yüklenmelidir.';
      end if;
    else
      raise exception 'Ödeme yöntemi tanınmıyor; ödeme onaylanamaz.';
    end if;
  end if;
  return new;
end;
$function$;
