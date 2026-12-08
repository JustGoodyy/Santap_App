begin;

-- Supabase owns the auth schema. Keep the shop role's only dependency on
-- that schema behind a function that can read the current request identity.
create function santap_private.request_user_id() returns uuid
language sql stable security definer set search_path = '' as $$
  select auth.uid()
$$;
revoke all on function santap_private.request_user_id() from public, anon, authenticated;
grant execute on function santap_private.request_user_id() to santap_shop_ops;

do $$
declare f record;
begin
  for f in select pg_get_functiondef(p.oid) as definition from pg_proc p
    where p.pronamespace = 'public'::regnamespace
      and p.proowner = 'santap_shop_ops'::regrole
      and position('auth.uid()' in p.prosrc) > 0
  loop
    execute replace(f.definition, 'auth.uid()', 'santap_private.request_user_id()');
  end loop;
end $$;

notify pgrst, 'reload schema';
commit;
