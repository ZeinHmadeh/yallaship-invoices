-- Additive upgrade: preserves invoice documents and revision numbers.
begin;
create schema if not exists yallaship_private;
revoke all on schema yallaship_private from public;

create or replace function public.yallaship_customer_key(p_name text)
returns text language sql immutable set search_path = '' as $$
  select lower(regexp_replace(btrim(coalesce(p_name,'')), '\s+', ' ', 'g'));
$$;
revoke all on function public.yallaship_customer_key(text) from public, anon;
grant execute on function public.yallaship_customer_key(text) to authenticated;

create table public.customers (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (length(btrim(name)) between 1 and 150),
  name_key text generated always as (public.yallaship_customer_key(name)) stored,
  share_token text unique check (share_token is null or share_token ~ '^[a-f0-9]{64}$'),
  share_enabled boolean not null default false,
  created_at timestamptz not null default now(),
  unique(owner_id,name_key),
  check (not share_enabled or share_token is not null)
);
alter table public.customers enable row level security;
revoke all on public.customers from anon, authenticated;
grant select, insert on public.customers to authenticated;
grant update(share_token,share_enabled) on public.customers to authenticated;
create policy customers_select_own on public.customers for select to authenticated
  using ((select auth.uid())=owner_id);
create policy customers_insert_own on public.customers for insert to authenticated
  with check ((select auth.uid())=owner_id);
create policy customers_update_own on public.customers for update to authenticated
  using ((select auth.uid())=owner_id) with check ((select auth.uid())=owner_id);

insert into public.customers(owner_id,name)
select distinct on(owner_id,public.yallaship_customer_key(document->>'buyer'))
  owner_id,btrim(document->>'buyer') from public.invoices
where length(btrim(document->>'buyer')) between 1 and 150
order by owner_id,public.yallaship_customer_key(document->>'buyer'),created_at
on conflict(owner_id,name_key) do nothing;

create or replace function public.yallaship_register_customer()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  insert into public.customers(owner_id,name) values(new.owner_id,btrim(new.document->>'buyer'))
  on conflict(owner_id,name_key) do nothing;
  return new;
end;
$$;
revoke all on function public.yallaship_register_customer() from public, anon;
create trigger yallaship_register_customer after insert or update of document on public.invoices
  for each row execute function public.yallaship_register_customer();

create or replace function public.yallaship_validate_tracking()
returns trigger language plpgsql security invoker set search_path = '' as $$
declare t jsonb; previous jsonb;
begin
  if tg_op='UPDATE' then previous:=old.document->'tracking'; end if;
  if not(new.document ? 'tracking') and previous is not null then
    new.document:=jsonb_set(new.document,'{tracking}',previous);
    return new;
  end if;
  t:=new.document->'tracking';
  if t is null then return new; end if;
  if jsonb_typeof(t)<>'object' or coalesce(t->>'status','') not in ('pending','ordered','production','ready','shipping','lebanon','delivered')
    or coalesce(t->>'method','') not in ('','sea','air')
    or length(coalesce(t->>'note',''))>2000 then
    raise exception 'Invalid order tracking details';
  end if;
  if t->>'status'='shipping' and coalesce(t->>'method','')='' then
    raise exception 'Choose sea or air shipping';
  end if;
  if coalesce(t->>'etaFrom','')<>'' then
    if t->>'etaFrom' !~ '^\d{4}-\d{2}-\d{2}$' then raise exception 'Invalid estimated delivery date'; end if;
    perform (t->>'etaFrom')::date;
  end if;
  if coalesce(t->>'etaTo','')<>'' then
    if coalesce(t->>'etaFrom','')='' or t->>'etaTo' !~ '^\d{4}-\d{2}-\d{2}$' then raise exception 'Invalid delivery date range'; end if;
    if (t->>'etaTo')::date < (t->>'etaFrom')::date then raise exception 'Invalid delivery date range'; end if;
  end if;
  t:=jsonb_build_object('status',t->>'status','method',coalesce(t->>'method',''),
    'etaFrom',coalesce(t->>'etaFrom',''),'etaTo',coalesce(t->>'etaTo',''),'note',coalesce(t->>'note',''));
  t:=t||jsonb_build_object('updatedAt',case when (previous-'updatedAt') is not distinct from t
    then coalesce(previous->>'updatedAt',now()::text) else now()::text end);
  new.document:=jsonb_set(new.document,'{tracking}',t);
  return new;
end;
$$;
revoke all on function public.yallaship_validate_tracking() from public, anon;
create trigger yallaship_validate_tracking before insert or update of document on public.invoices
  for each row execute function public.yallaship_validate_tracking();

create index invoices_customer_lookup_idx on public.invoices
  (owner_id,public.yallaship_customer_key(document->>'buyer'));

-- Capability-token lookup. No direct anonymous table access or invoice writes.
create function yallaship_private.customer_orders(p_token text,p_offset integer)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.customers%rowtype; result jsonb; total bigint;
begin
  if p_token is null or p_token !~ '^[a-f0-9]{64}$' or p_offset<0 or p_offset>100000 then return null; end if;
  select * into c from public.customers where share_token=p_token and share_enabled;
  if not found then return null; end if;
  select count(*) into total from public.invoices i where i.owner_id=c.owner_id
    and public.yallaship_customer_key(i.document->>'buyer')=c.name_key;
  select coalesce(jsonb_agg(x.payload order by x.created_at desc,x.id),'[]'::jsonb) into result from (
    select i.id,i.created_at,jsonb_build_object(
      'invoiceNo',i.invoice_no,'date',i.document->>'date',
      'invoiceType',coalesce(i.document->>'invoiceType','commercial'),
      'tracking',jsonb_build_object('status',coalesce(i.document#>>'{tracking,status}','ordered'),
        'method',coalesce(i.document#>>'{tracking,method}',''),
        'etaFrom',coalesce(i.document#>>'{tracking,etaFrom}',''),
        'etaTo',coalesce(i.document#>>'{tracking,etaTo}',''),
        'note',coalesce(i.document#>>'{tracking,note}',''),
        'updatedAt',i.document#>>'{tracking,updatedAt}'),
      'shipment',case when i.document->>'invoiceType'='shipping' then jsonb_build_object(
        'description',i.document#>>'{shipment,description}','cartons',i.document#>>'{shipment,cartons}',
        'cbm',i.document#>>'{shipment,cbm}','weightKg',i.document#>>'{shipment,weightKg}') else null end,
      'items',case when i.document->>'invoiceType'='shipping' then '[]'::jsonb else (
        select coalesce(jsonb_agg(jsonb_build_object('name',item->>'name','details',item->>'details',
          'qty',item->>'qty','unit',item->>'unit')),'[]'::jsonb)
        from jsonb_array_elements(i.document->'items') item) end
    ) payload from public.invoices i where i.owner_id=c.owner_id
    and public.yallaship_customer_key(i.document->>'buyer')=c.name_key
    order by i.created_at desc,i.id limit 50 offset p_offset
  )x;
  return jsonb_build_object('customerName',c.name,'invoices',result,'total',total,'hasMore',p_offset+50<total);
end;
$$;
revoke all on function yallaship_private.customer_orders(text,integer) from public,anon,authenticated;
grant usage on schema yallaship_private to anon,authenticated;
grant execute on function yallaship_private.customer_orders(text,integer) to anon,authenticated;
create function public.get_customer_orders(p_token text,p_offset integer default 0)
returns jsonb language sql stable security invoker set search_path = '' as $$
  select yallaship_private.customer_orders(p_token,p_offset);
$$;
revoke all on function public.get_customer_orders(text,integer) from public,anon,authenticated;
grant execute on function public.get_customer_orders(text,integer) to anon,authenticated;
notify pgrst,'reload schema';
commit;
