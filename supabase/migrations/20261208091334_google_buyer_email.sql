create table santap_private.buyer_email_checks (
  user_id uuid primary key references auth.users(id) on delete cascade,
  verified_email text
);
alter table santap_private.buyer_email_checks enable row level security;
revoke all on santap_private.buyer_email_checks from public, anon, authenticated;

create function santap_private.require_google_email_check() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into santap_private.buyer_email_checks(user_id) values (new.user_id)
    on conflict do nothing;
  return new;
end $$;
revoke all on function santap_private.require_google_email_check() from public, anon, authenticated;
create trigger santap_google_email_check after insert on auth.identities
for each row when (new.provider = 'google') execute function santap_private.require_google_email_check();
insert into santap_private.buyer_email_checks(user_id)
select user_id from auth.identities where provider = 'google' on conflict do nothing;

create function santap_private.reset_buyer_email_check() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update santap_private.buyer_email_checks set verified_email=null where user_id=new.id;
  return new;
end $$;
revoke all on function santap_private.reset_buyer_email_check() from public, anon, authenticated;
create trigger santap_reset_email_check after update of email on auth.users
for each row when (old.email is distinct from new.email) execute function santap_private.reset_buyer_email_check();

create function santap_private.my_buyer_email_status() returns text
language sql stable security definer set search_path = '' as $$
  select case when c.user_id is null then 'not_required'
              when c.verified_email=u.email then 'verified' else 'pending' end
  from auth.users u left join santap_private.buyer_email_checks c on c.user_id=u.id
  where u.id=auth.uid()
$$;
revoke all on function santap_private.my_buyer_email_status() from public, anon;
grant execute on function santap_private.my_buyer_email_status() to authenticated;
create function public.buyer_email_status() returns text
language sql stable security invoker set search_path = '' as $$
  select santap_private.my_buyer_email_status()
$$;
revoke all on function public.buyer_email_status() from public, anon;
grant execute on function public.buyer_email_status() to authenticated;

-- Only the email verifier calls this after Auth has validated the mailbox proof.
create function public.confirm_buyer_email(p_user uuid, p_email text) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  perform 1 from auth.users where id=p_user and email=p_email for share;
  if not found then return false; end if;
  update santap_private.buyer_email_checks set verified_email=p_email where user_id=p_user;
  return found;
end $$;
revoke all on function public.confirm_buyer_email(uuid,text) from public, anon, authenticated;
grant execute on function public.confirm_buyer_email(uuid,text) to service_role;

create function santap_private.check_order_buyer_email() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists(select 1 from santap_private.buyer_email_checks c join auth.users u on u.id=c.user_id
            where c.user_id=new.buyer_id and (c.verified_email is null or c.verified_email is distinct from u.email)) then
    raise exception 'Verifikasi email di pengaturan akun sebelum memesan.';
  end if;
  return new;
end $$;
revoke all on function santap_private.check_order_buyer_email() from public, anon, authenticated;
create trigger santap_check_order_email before insert on public.orders
for each row when (new.buyer_id is not null) execute function santap_private.check_order_buyer_email();
notify pgrst, 'reload schema';
