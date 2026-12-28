-- Reversible customer removal. Invoice records and balances are retained.
begin;
alter table public.customers add column archived_at timestamptz;
grant update(archived_at) on public.customers to authenticated;
create or replace function public.yallaship_customer_archive()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  if new.archived_at is not null then
    new.share_enabled:=false;
    new.share_token:=null;
  end if;
  return new;
end;
$$;
revoke all on function public.yallaship_customer_archive() from public,anon;
create trigger yallaship_customer_archive before insert or update on public.customers
  for each row execute function public.yallaship_customer_archive();
alter table public.customers add constraint archived_customers_not_shared
  check (archived_at is null or (not share_enabled and share_token is null));
notify pgrst,'reload schema';
commit;
