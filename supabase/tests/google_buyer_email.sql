begin;
create temporary table email_order_probe (buyer_id uuid);
create trigger email_order_probe before insert on email_order_probe
for each row execute function santap_private.check_order_buyer_email();
do $$
declare
  buyer uuid := gen_random_uuid();
  mailbox text := buyer::text || '@example.test';
begin
  insert into auth.users(id,email,email_confirmed_at) values(buyer,mailbox,now());
  perform set_config('request.jwt.claim.sub', buyer::text, true);
  if public.buyer_email_status() is distinct from 'not_required' then raise exception 'Password account regression'; end if;
  insert into auth.identities(provider_id,user_id,identity_data,provider)
  values(buyer::text,buyer,jsonb_build_object('sub',buyer,'email',mailbox),'google');
  if not exists(select 1 from public.profiles where id=buyer and role='Buyer')
     or exists(select 1 from public.shop_staff where user_id=buyer) then raise exception 'Unexpected staff membership'; end if;
  if public.buyer_email_status() is distinct from 'pending' then raise exception 'OAuth confirmation bypassed check'; end if;
  begin
    insert into email_order_probe values(buyer);
    raise exception 'Unverified order accepted';
  exception when raise_exception then
    if sqlerrm <> 'Verifikasi email di pengaturan akun sebelum memesan.' then raise; end if;
  end;
  if has_function_privilege('authenticated','public.confirm_buyer_email(uuid,text)','EXECUTE')
     or has_function_privilege('anon','public.confirm_buyer_email(uuid,text)','EXECUTE')
     or public.confirm_buyer_email(buyer,'different@example.test') then raise exception 'Unexpected confirmation access'; end if;
  if not public.confirm_buyer_email(buyer,mailbox) then raise exception 'Valid confirmation rejected'; end if;
  if public.buyer_email_status() is distinct from 'verified' then raise exception 'Missing verification'; end if;
  insert into email_order_probe values(buyer);
  update auth.users set email='changed-' || mailbox where id=buyer;
  if public.buyer_email_status() is distinct from 'pending' then raise exception 'Email change retained verification'; end if;
  if not exists(select 1 from pg_trigger where tgrelid='public.orders'::regclass
      and tgname='santap_check_order_email' and tgenabled='O') then raise exception 'Order trigger missing'; end if;
end $$;
rollback;
