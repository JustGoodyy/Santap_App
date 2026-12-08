-- Run on a local Supabase stack with Vault. All changes roll back.
begin;
insert into auth.users(id,email) values
  ('71000000-0000-4000-8000-000000000001','wa-a@example.test'),
  ('71000000-0000-4000-8000-000000000002','wa-b@example.test');
set local role authenticated;
do $$
declare a uuid; b uuid;
begin
  perform set_config('request.jwt.claim.sub','71000000-0000-4000-8000-000000000001',true);
  a:=public.open_shop('WA A','wa-test-a');
  perform set_config('wa_test.shop_a',a::text,true);
  perform set_config('request.jwt.claim.sub','71000000-0000-4000-8000-000000000002',true);
  b:=public.open_shop('WA B','wa-test-b');
  perform set_config('wa_test.shop_b',b::text,true);
  assert not has_function_privilege(current_user,'public.shop_wa_sender(uuid)','EXECUTE');
  assert not has_function_privilege(current_user,'public.shop_wa_connect(uuid,uuid,text,text,text)','EXECUTE');
end $$;
set local role service_role;
do $$
declare a uuid:=current_setting('wa_test.shop_a'); b uuid:=current_setting('wa_test.shop_b');
begin
  perform public.shop_wa_connect(a,'71000000-0000-4000-8000-000000000001','6280000000001','fixture-A','http://localhost/unused-test');
  perform public.shop_wa_connect(b,'71000000-0000-4000-8000-000000000002','6280000000002','fixture-B','http://localhost/unused-test');
  begin
    perform public.shop_wa_connect(a,'71000000-0000-4000-8000-000000000002','6280000000003','fixture-other','http://localhost/unused-test');
    raise exception 'Expected foreign shop access denial';
  exception when insufficient_privilege then null; end;
  begin
    perform public.shop_wa_connect(b,'71000000-0000-4000-8000-000000000002','6280000000001','fixture-duplicate','http://localhost/unused-test');
    raise exception 'Expected unique device';
  exception when unique_violation then null; end;
  assert public.shop_wa_sender(a)->>'token'='fixture-A' and public.shop_wa_sender(b)->>'token'='fixture-B';
end $$;
set local role authenticated;
do $$
declare a uuid:=current_setting('wa_test.shop_a'); cfg jsonb;
begin
  perform set_config('request.headers',jsonb_build_object('x-santap-shop',a)::text,true);
  begin perform public.shop_wa_status(); raise exception 'Expected admin role'; exception when insufficient_privilege then null; end;
  perform set_config('request.jwt.claim.sub','71000000-0000-4000-8000-000000000001',true);
  cfg:=public.shop_wa_status();
  assert cfg->>'number'='6280000000001' and not cfg ? 'token';
  perform set_config('wa_test.hook',cfg->>'hook',true);
end $$;
set local role service_role;
do $$
declare hook uuid:=current_setting('wa_test.hook');
begin
  assert public.shop_wa_receiver(hook,'6280000000001')=current_setting('wa_test.shop_a')::uuid;
  assert public.shop_wa_receiver(hook,'6280000000002') is null;
end $$;
set local role authenticated;
select public.shop_wa_disconnect();
set local role service_role;
do $$
begin
  assert public.shop_wa_receiver(current_setting('wa_test.hook')::uuid,'6280000000001') is null;
  assert public.shop_wa_sender(current_setting('wa_test.shop_a')::uuid)->>'token' is null;
  assert public.shop_wa_sender(current_setting('wa_test.shop_b')::uuid)->>'token'='fixture-B';
end $$;
reset role;
do $$
declare shop uuid:=current_setting('wa_test.shop_b')::uuid; message bigint; job uuid;
begin
  insert into public.wa_outbox(shop_id,to_number,body)
    values(shop,'6280000000003','Fixture for rolled-back dispatch') returning id into message;
  select ticket into strict job from santap_private.wa_dispatch_tickets where outbox_id=message;
  assert exists(select 1 from public.wa_take_dispatch(job) where shop_id=shop and id=message);
  assert not exists(select 1 from public.wa_take_dispatch(job)), 'Dispatch tickets are single use';
end $$;
rollback;
