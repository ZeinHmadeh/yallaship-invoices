-- YallaShip Commercial Invoices - run once in the Supabase SQL Editor.
-- Uses Supabase Auth. No public read/write access is granted.
begin;

create table if not exists public.invoices (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  invoice_no text not null check (length(btrim(invoice_no)) between 1 and 100),
  document jsonb not null check (jsonb_typeof(document) = 'object'),
  revision bigint not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint invoices_owner_number_unique unique (owner_id, invoice_no),
  constraint invoices_document_id_matches check (document->>'id' = id::text),
  constraint invoices_document_number_matches check (btrim(document->>'invoiceNo') = invoice_no),
  constraint invoices_document_shape check (
    document ?& array['id','invoiceNo','date','seller','buyer','items','payments']
    and jsonb_typeof(document->'items') = 'array'
    and jsonb_typeof(document->'payments') = 'array'
  )
);

create index if not exists invoices_owner_updated_idx
  on public.invoices (owner_id, updated_at desc, id);

create or replace function public.yallaship_invoice_revision()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.id is distinct from old.id or new.owner_id is distinct from old.owner_id then
    raise exception 'Invoice identity and owner cannot be changed';
  end if;
  new.revision := old.revision + 1;
  new.created_at := old.created_at;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists yallaship_invoice_revision on public.invoices;
create trigger yallaship_invoice_revision
  before update on public.invoices
  for each row execute function public.yallaship_invoice_revision();

alter table public.invoices enable row level security;
revoke all on public.invoices from anon;
revoke all on public.invoices from authenticated;
grant select, insert, update on public.invoices to authenticated;

drop policy if exists invoices_select_own on public.invoices;
create policy invoices_select_own on public.invoices
  for select to authenticated using ((select auth.uid()) = owner_id);

drop policy if exists invoices_insert_own on public.invoices;
create policy invoices_insert_own on public.invoices
  for insert to authenticated with check ((select auth.uid()) = owner_id);

drop policy if exists invoices_update_own on public.invoices;
create policy invoices_update_own on public.invoices
  for update to authenticated
  using ((select auth.uid()) = owner_id)
  with check ((select auth.uid()) = owner_id);

-- Intentionally no DELETE grant or policy. The app retains invoices.
commit;
