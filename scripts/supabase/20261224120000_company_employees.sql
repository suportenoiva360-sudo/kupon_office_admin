-- Cadastro central de funcionários internos do KupON.
-- Não cria contas de autenticação nem altera os perfis de clientes/motoristas.
create table if not exists public.company_employees (
  id uuid primary key default gen_random_uuid(),
  full_name text not null check (length(trim(full_name)) > 0),
  email text,
  phone text,
  photo_url text,
  department text not null,
  position text not null,
  province_id uuid references public.provinces(id) on delete set null,
  employment_type text not null default 'permanent'
    check (employment_type in ('permanent','contract','temporary')),
  status text not null default 'active'
    check (status in ('active','leave','inactive')),
  notes text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists company_employees_province_idx on public.company_employees(province_id);
create index if not exists company_employees_status_idx on public.company_employees(status);
create index if not exists company_employees_department_idx on public.company_employees(department);
create index if not exists company_employees_name_idx on public.company_employees using gin (to_tsvector('simple', full_name));

alter table public.company_employees enable row level security;
drop policy if exists "Admins manage company employees" on public.company_employees;
create policy "Admins manage company employees" on public.company_employees
  for all to authenticated
  using (exists (select 1 from public.users u where u.id = auth.uid() and u.role = 'admin'))
  with check (exists (select 1 from public.users u where u.id = auth.uid() and u.role = 'admin'));

grant select, insert, update, delete on public.company_employees to authenticated;
