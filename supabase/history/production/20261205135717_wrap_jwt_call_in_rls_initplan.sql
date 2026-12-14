do $$
declare
  p record;
  v_using text;
  v_check text;
  v_sql text;
begin
  for p in
    select n.nspname, c.relname, pol.polname,
           pg_get_expr(pol.polqual, pol.polrelid) as using_expr,
           pg_get_expr(pol.polwithcheck, pol.polrelid) as check_expr
    from pg_policy pol
    join pg_class c on c.oid = pol.polrelid
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and (
        coalesce(pg_get_expr(pol.polqual, pol.polrelid), '') like '%auth.jwt()%'
        or coalesce(pg_get_expr(pol.polwithcheck, pol.polrelid), '') like '%auth.jwt()%'
      )
  loop
    v_using := p.using_expr;
    v_check := p.check_expr;
    if v_using is not null then
      v_using := replace(v_using, '( SELECT (auth.jwt() ->> ''aal''::text))', '( SELECT auth.jwt()) ->> ''aal''::text');
    end if;
    if v_check is not null then
      v_check := replace(v_check, '( SELECT (auth.jwt() ->> ''aal''::text))', '( SELECT auth.jwt()) ->> ''aal''::text');
    end if;
    v_sql := format('ALTER POLICY %I ON %I.%I', p.polname, p.nspname, p.relname);
    if v_using is not null then
      v_sql := v_sql || format(' USING (%s)', v_using);
    end if;
    if v_check is not null then
      v_sql := v_sql || format(' WITH CHECK (%s)', v_check);
    end if;
    execute v_sql;
  end loop;
end $$;