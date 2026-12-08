begin;

create table public.order_revisions (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null default public.current_shop_id() references public.catering_shops,
  order_id uuid not null references public.orders on delete cascade,
  requested_by uuid not null references auth.users,
  before_items jsonb not null, after_items jsonb not null,
  before_total integer not null, after_total integer not null,
  state text not null default 'pending' check(state in ('pending','approved','rejected')),
  created_at timestamptz not null default now(),
  resolved_by uuid references auth.users, resolved_at timestamptz,
  read_by uuid references auth.users, read_at timestamptz
);
create unique index revision_one_pending on public.order_revisions(order_id) where state='pending';
create index revisions_for_shop_order on public.order_revisions(shop_id,order_id,created_at);
alter table public.order_revisions enable row level security;
revoke all on public.order_revisions from public,anon,authenticated;
grant select on public.order_revisions to authenticated;
grant select,insert,update on public.order_revisions to santap_shop_ops;
grant delete on public.order_items to santap_shop_ops;
create policy revision_ops on public.order_revisions to santap_shop_ops
  using(shop_id=public.current_shop_id()) with check(shop_id=public.current_shop_id());
create policy revision_history on public.order_revisions for select to authenticated using (
  shop_id=public.current_shop_id() and (public.my_role()='Admin'
    or exists(select 1 from public.orders o where o.id=order_id and o.buyer_id=auth.uid())));

create function santap_private.revision_before(p_id uuid) returns jsonb
language sql stable set search_path='' as $$
  select jsonb_agg(to_jsonb(i) order by i.menu_id, i.harga) from (
    select menu_id,min(menu_nama) menu_nama,harga,sum(qty)::int qty
    from public.order_items where order_id=p_id group by menu_id,harga
  ) i;
$$;
create function santap_private.check_revision_window(o public.orders) returns void
language plpgsql stable set search_path='' as $$
declare cutoff int:=coalesce((select value::int from santap_private.app_settings where key='batas_revisi_hari'),2);
begin
  if o.status not in ('Menunggu Pembayaran','Pesanan Dikonfirmasi') or o.is_simulated is true
    or o.tgl < public.today_wib()+cutoff then raise exception 'Pesanan sudah melewati batas revisi atau mulai diproduksi.'; end if;
end $$;
revoke all on function santap_private.revision_before(uuid),santap_private.check_revision_window(public.orders) from public;
grant execute on function santap_private.revision_before(uuid),santap_private.check_revision_window(public.orders) to santap_shop_ops;

create function public.request_order_revision(p_id uuid,p_items jsonb) returns uuid
language plpgsql security definer set search_path='' as $$
declare o public.orders; old_items jsonb; new_items jsonb; new_total int; r uuid; qty_new int;
begin
  select * into o from public.orders where id=p_id for update;
  if not found or auth.uid() is null or
    (public.my_role() is distinct from 'Admin' and (public.my_role() is distinct from 'Buyer' or o.buyer_id is distinct from auth.uid())) then
    raise exception 'Pesanan tidak tersedia.'; end if;
  perform santap_private.check_revision_window(o);
  if jsonb_typeof(p_items) is distinct from 'array' or jsonb_array_length(p_items) not between 1 and 200 then
    raise exception 'Masukkan jumlah akhir per menu.'; end if;
  old_items:=santap_private.revision_before(p_id);
  if exists(select 1 from jsonb_to_recordset(p_items) i(menu_id int,qty int)
    left join public.menus m on m.id=i.menu_id
    where i.qty is null or i.qty not between 1 and 100000 or m.id is null
    or (not m.aktif and not exists(select 1 from public.order_items old where old.order_id=p_id and old.menu_id=m.id and old.qty>=i.qty)))
    or exists(select 1 from jsonb_to_recordset(p_items) i(menu_id int) group by menu_id having count(*)>1)
  then raise exception 'Menu atau jumlah porsinya tidak valid.'; end if;
  with quoted as (
    select m.id as menu_id,coalesce(old.menu_nama,m.nama) as menu_nama,coalesce(old.harga,m.harga) as harga,i.qty
    from jsonb_to_recordset(p_items) i(menu_id int,qty int) join public.menus m on m.id=i.menu_id
    left join lateral(select menu_nama,harga from public.order_items where order_id=p_id and menu_id=i.menu_id order by id limit 1) old on true
  ) select jsonb_agg(to_jsonb(q) order by q.menu_id),sum(q.qty*q.harga),sum(q.qty) into new_items,new_total,qty_new from quoted q;
  if qty_new < coalesce((select value::int from santap_private.app_settings where key='min_porsi'),50) then raise exception 'Jumlah porsi kurang dari minimum toko.'; end if;
  if new_items=old_items then raise exception 'Jumlah per menu masih sama.'; end if;
  select id into r from public.order_revisions where order_id=p_id and state='pending' and after_items=new_items;
  if found then return r; end if;
  if exists(select 1 from public.order_revisions where order_id=p_id and state='pending') then raise exception 'Masih ada revisi yang menunggu keputusan.'; end if;
  insert into public.order_revisions(order_id,requested_by,before_items,after_items,before_total,after_total)
    values(p_id,auth.uid(),old_items,new_items,o.total,new_total) returning id into r;
  return r;
end $$;

create function public.decide_order_revision(p_revision uuid,p_approve boolean,p_settled boolean default false) returns void
language plpgsql security definer set search_path='' as $$
declare r public.order_revisions; o public.orders; n int; used_qty int; cap int;
begin
  if public.my_role() is distinct from 'Admin' or p_approve is null then raise exception 'Keputusan memerlukan admin toko.'; end if;
  select * into o from public.orders where id=(select order_id from public.order_revisions where id=p_revision) for update;
  select * into r from public.order_revisions where id=p_revision for update;
  if not found then raise exception 'Revisi tidak tersedia.'; end if;
  if r.state=(case when p_approve then 'approved' else 'rejected' end) then return; end if;
  if r.state<>'pending' then raise exception 'Revisi sudah diputuskan.'; end if;
  if p_approve then
    perform santap_private.check_revision_window(o);
    if r.before_items is distinct from santap_private.revision_before(o.id) or r.before_total<>o.total then
      raise exception 'Rincian pesanan telah berubah.'; end if;
    if o.status='Pesanan Dikonfirmasi' and r.before_total<>r.after_total and p_settled is not true then
      raise exception 'Konfirmasi pelunasan atau pengembalian selisih terlebih dahulu.'; end if;
    select sum(i.qty) into n from jsonb_to_recordset(r.after_items) i(qty int);
    perform pg_advisory_xact_lock(hashtext('kap:' || o.tgl::text));
    if n < coalesce((select value::int from santap_private.app_settings where key='min_porsi'),50) then
      raise exception 'Jumlah akhir di bawah minimum toko.'; end if;
    select c.porsi into used_qty from public._operational_capacity(o.tgl,o.tgl) c;
    select coalesce((select value::int from santap_private.app_settings where key='kapasitas_harian'),500) into cap;
    if n>o.porsi and used_qty-o.porsi+n>cap then raise exception 'Tambahan porsi melebihi kapasitas toko.'; end if;
    if exists(select 1 from jsonb_to_recordset(r.after_items) i(menu_id int,qty int)
      left join public.menus m on m.id=i.menu_id where m.id is null or
      (not m.aktif and i.qty>coalesce((select sum(oi.qty) from public.order_items oi where oi.order_id=o.id and oi.menu_id=i.menu_id),0))) then
      raise exception 'Salah satu menu tidak lagi tersedia.'; end if;
    delete from public.order_items where order_id=o.id;
    insert into public.order_items(order_id,menu_id,menu_nama,harga,qty)
      select o.id,i.menu_id,i.menu_nama,i.harga,i.qty from jsonb_to_recordset(r.after_items) i(menu_id int,menu_nama text,harga int,qty int);
    update public.orders set porsi=n,total=r.after_total,updated_at=now(),
      bukti_url=case when status='Menunggu Pembayaran' and r.before_total<>r.after_total then null else bukti_url end
      where id=o.id;
    if o.status='Menunggu Pembayaran' and r.before_total<>r.after_total then
      insert into public.wa_outbox(shop_id,order_id,to_number,body) values(o.shop_id,o.id,o.wa,
        'Revisi '||o.kode||' disetujui. Total terbaru Rp'||r.after_total||'. Mohon unggah bukti sesuai total terbaru.');
    end if;
  end if;
  update public.order_revisions set state=case when p_approve then 'approved' else 'rejected' end,
    resolved_at=now(),resolved_by=auth.uid() where id=r.id;
end $$;

create function public.acknowledge_order_revision(p_revision uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
  if coalesce(public.my_role(),'') not in ('Admin','Produksi') then raise exception 'Akses dapur diperlukan.'; end if;
  update public.order_revisions set read_by=coalesce(read_by,auth.uid()),read_at=coalesce(read_at,now())
  where id=p_revision and state='approved';
  if not found then raise exception 'Revisi tidak tersedia.'; end if;
end $$;

grant create on schema public to santap_shop_ops;
alter function public.request_order_revision(uuid,jsonb) owner to santap_shop_ops;
alter function public.decide_order_revision(uuid,boolean,boolean) owner to santap_shop_ops;
alter function public.acknowledge_order_revision(uuid) owner to santap_shop_ops;
revoke create on schema public from santap_shop_ops;
revoke all on function public.request_order_revision(uuid,jsonb),public.decide_order_revision(uuid,boolean,boolean),public.acknowledge_order_revision(uuid) from public,anon;
grant execute on function public.request_order_revision(uuid,jsonb),public.decide_order_revision(uuid,boolean,boolean),public.acknowledge_order_revision(uuid) to authenticated;

create function public.kitchen_order_revisions(p_order uuid default null) returns setof jsonb
language plpgsql stable security definer set search_path='' as $$
begin
  if coalesce(public.my_role(),'') not in ('Produksi','Admin') then raise exception 'Akses dapur diperlukan.'; end if;
  if p_order is null then
    return query select jsonb_build_object('order_id',r.order_id) from public.order_revisions r
      join public.orders o on o.id=r.order_id
      where r.state='approved' and r.read_at is null and not o.siap and o.status in ('Pesanan Dikonfirmasi','Masuk Jadwal Produksi')
      group by r.order_id;
  else
    return query select jsonb_build_object('id',r.id,'state',r.state,'read_at',r.read_at,
      'before_items',(select jsonb_agg(item-'harga') from jsonb_array_elements(r.before_items) item),
      'after_items',(select jsonb_agg(item-'harga') from jsonb_array_elements(r.after_items) item))
      from public.order_revisions r where r.order_id=p_order and r.state='approved' order by r.created_at desc;
  end if;
end $$;
grant create on schema public to santap_shop_ops;
alter function public.kitchen_order_revisions(uuid) owner to santap_shop_ops;
revoke create on schema public from santap_shop_ops;
revoke all on function public.kitchen_order_revisions(uuid) from public,anon;
grant execute on function public.kitchen_order_revisions(uuid) to authenticated;
commit;
