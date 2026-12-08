begin;
create extension if not exists supabase_vault with schema vault;
create extension if not exists pg_net with schema extensions;
create table santap_private.shop_whatsapp (
  shop_id uuid primary key references public.catering_shops(id),
  phone text unique check (phone ~ '^[1-9][0-9]{7,14}$'),
  token_id uuid references vault.secrets(id),
  hook uuid unique,
  send_from timestamptz,
  check ((phone is null) = (token_id is null) and (phone is null) = (hook is null))
);
revoke all on santap_private.shop_whatsapp from public, anon, authenticated;
create table santap_private.wa_dispatch_config (id boolean primary key check(id), endpoint text not null);

create function public.shop_wa_status() returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
  if public.my_role() is distinct from 'Admin' then raise insufficient_privilege; end if;
  return coalesce((select jsonb_build_object('number',phone,'hook',hook)
    from santap_private.shop_whatsapp where shop_id=public.current_shop_id()), '{}'::jsonb);
end $$;

-- Only the device verification function can bind a number. Recheck the
-- owner's active membership within the transaction that stores the token.
create function public.shop_wa_connect(p_shop uuid,p_user uuid,p_number text,p_token text,p_endpoint text) returns void
language plpgsql security definer set search_path='' as $$
declare cfg santap_private.shop_whatsapp; secret uuid;
begin
  if not exists(select 1 from public.shop_staff m join public.profiles p on p.id=m.user_id
    where m.shop_id=p_shop and m.user_id=p_user and p.aktif and m.role='Admin') then raise insufficient_privilege; end if;
  if p_number is null or p_number !~ '^[1-9][0-9]{7,14}$' or p_token is null or length(trim(p_token)) not between 1 and 512 then
    raise exception 'Nomor atau token tidak valid.'; end if;
  insert into santap_private.shop_whatsapp(shop_id) values(p_shop) on conflict do nothing;
  select * into strict cfg from santap_private.shop_whatsapp where shop_id=p_shop for update;
  if cfg.token_id is null then
    secret:=vault.create_secret(trim(p_token));
  else
    secret:=cfg.token_id;
    perform vault.update_secret(secret,trim(p_token));
  end if;
  update santap_private.shop_whatsapp set phone=p_number, token_id=secret,
    send_from=case when cfg.phone=p_number then cfg.send_from else now() end,
    hook=case when cfg.phone=p_number then cfg.hook else gen_random_uuid() end where shop_id=p_shop;
  insert into santap_private.wa_dispatch_config(id,endpoint) values(true,p_endpoint) on conflict do nothing;
end $$;

create function public.shop_wa_disconnect() returns void
language plpgsql security definer set search_path='' as $$
declare old_token_id uuid; shop uuid:=public.current_shop_id();
begin
  if public.my_role() is distinct from 'Admin' then raise insufficient_privilege; end if;
  insert into santap_private.shop_whatsapp(shop_id) values(shop) on conflict do nothing;
  select token_id into old_token_id from santap_private.shop_whatsapp where shop_id=shop for update;
  update santap_private.shop_whatsapp set phone=null,token_id=null,hook=null where shop_id=shop;
  delete from vault.secrets where id=old_token_id;
end $$;

create function public.shop_wa_sender(p_shop uuid) returns jsonb
language sql stable security definer set search_path='' as $$
  select coalesce((select jsonb_build_object('token',s.decrypted_secret,'legacy',false,'since',c.send_from)
    from santap_private.shop_whatsapp c left join vault.decrypted_secrets s on s.id=c.token_id
    where c.shop_id=p_shop), jsonb_build_object('legacy',p_shop='00000000-0000-4000-8000-000000000001'))
$$;
create function public.shop_wa_receiver(p_hook uuid,p_number text) returns uuid
language sql stable security definer set search_path='' as $$
  select shop_id from santap_private.shop_whatsapp where hook=p_hook and phone=p_number
$$;

-- Each automatic invocation can claim only the message that caused it.
create table santap_private.wa_dispatch_tickets (
  ticket uuid primary key default gen_random_uuid(), outbox_id bigint not null references public.wa_outbox(id) on delete cascade,
  expires timestamptz not null default now()+interval '10 minutes'
);
create index wa_ticket_expiry on santap_private.wa_dispatch_tickets(expires);
revoke all on santap_private.wa_dispatch_config,santap_private.wa_dispatch_tickets from public,anon,authenticated;
create function public.wa_take_dispatch(p_ticket uuid) returns table(id bigint, shop_id uuid)
language sql security definer set search_path='' as $$
  with t as (delete from santap_private.wa_dispatch_tickets where ticket=p_ticket and expires>now() returning outbox_id)
  select w.id,w.shop_id from t join public.wa_outbox w on w.id=t.outbox_id
$$;
create function santap_private.notify_wa_worker() returns trigger
language plpgsql security definer set search_path='' as $$
declare endpoint text; job uuid;
begin
  select c.endpoint into endpoint from santap_private.wa_dispatch_config c where id=true;
  if endpoint is null then return new; end if;
  delete from santap_private.wa_dispatch_tickets where expires<=now();
  insert into santap_private.wa_dispatch_tickets(outbox_id) values(new.id) returning ticket into job;
  perform net.http_post(url:=endpoint,body:=jsonb_build_object('ticket',job));
  return new;
exception when others then
  raise warning 'WhatsApp dispatch unavailable; message % remains queued',new.id;
  return new;
end $$;
revoke all on function santap_private.notify_wa_worker() from public,anon,authenticated;
drop trigger if exists wa_dispatch_trg on public.wa_outbox;
create trigger wa_dispatch_trg after insert on public.wa_outbox for each row execute function santap_private.notify_wa_worker();

alter table public.wa_inbox drop constraint if exists wa_inbox_inboxid_key;
create unique index wa_inbox_shop_message on public.wa_inbox(shop_id,inboxid);
revoke all on function public.shop_wa_status(),public.shop_wa_disconnect(),public.shop_wa_sender(uuid),
 public.shop_wa_receiver(uuid,text),public.shop_wa_connect(uuid,uuid,text,text,text),public.wa_take_dispatch(uuid) from public,anon,authenticated;
grant execute on function public.shop_wa_status(),public.shop_wa_disconnect() to authenticated;
grant execute on function public.shop_wa_sender(uuid),public.shop_wa_receiver(uuid,text),public.shop_wa_connect(uuid,uuid,text,text,text),
 public.wa_take_dispatch(uuid) to service_role;
notify pgrst,'reload schema';
commit;
