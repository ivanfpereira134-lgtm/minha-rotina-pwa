-- Minha Rotina 2.0 — migração de compatibilidade e sincronização
-- Execute no SQL Editor do projeto Supabase, uma única vez.
-- Esta etapa mantém o acesso restrito ao responsável autenticado.

begin;

-- Compatibilidade com as frequências e campos usados pelo aplicativo atual.
alter table public.tasks
  drop constraint if exists tasks_frequency_check;

alter table public.tasks
  add column if not exists category text not null default 'Organização',
  add column if not exists task_time time,
  add column if not exists days integer[] not null default '{}',
  add column if not exists monthly_value numeric(8,2) not null default 0,
  add column if not exists note text;

alter table public.tasks
  add constraint tasks_frequency_check
  check (frequency in ('daily', 'weekdays', 'weekly', 'custom'));

-- O aplicativo enviará tarefas para aprovação; somente o responsável aprova.
alter table public.task_logs
  drop constraint if exists task_logs_status_check;

alter table public.task_logs
  alter column status set default 'pending_review';

alter table public.task_logs
  add constraint task_logs_status_check
  check (status in ('pending_review', 'approved', 'rejected'));

-- Preferências da família (teto mensal e limite diário de tela).
create table if not exists public.family_settings (
  family_id uuid primary key references public.families(id) on delete cascade,
  monthly_reward_cap numeric(8,2) not null default 100
    check (monthly_reward_cap >= 0),
  daily_screen_limit integer not null default 60
    check (daily_screen_limit >= 0 and daily_screen_limit <= 1440),
  updated_at timestamptz not null default now()
);

-- Registro diário de tempo de tela por perfil.
create table if not exists public.screen_time_logs (
  id uuid primary key default gen_random_uuid(),
  family_id uuid not null references public.families(id) on delete cascade,
  child_id uuid not null,
  log_date date not null default current_date,
  minutes integer not null default 0
    check (minutes >= 0 and minutes <= 1440),
  updated_at timestamptz not null default now(),
  foreign key (child_id, family_id)
    references public.children(id, family_id) on delete cascade,
  unique (child_id, log_date)
);

create index if not exists idx_screen_time_child_date
  on public.screen_time_logs(child_id, log_date);

-- RLS também nas novas tabelas.
alter table public.family_settings enable row level security;
alter table public.screen_time_logs enable row level security;

drop policy if exists "Responsavel gerencia configuracoes" on public.family_settings;
create policy "Responsavel gerencia configuracoes"
on public.family_settings for all
using (
  exists (
    select 1 from public.families f
    where f.id = family_id and f.owner_id = auth.uid()
  )
)
with check (
  exists (
    select 1 from public.families f
    where f.id = family_id and f.owner_id = auth.uid()
  )
);

drop policy if exists "Responsavel gerencia tempo de tela" on public.screen_time_logs;
create policy "Responsavel gerencia tempo de tela"
on public.screen_time_logs for all
using (
  exists (
    select 1 from public.families f
    where f.id = family_id and f.owner_id = auth.uid()
  )
)
with check (
  exists (
    select 1 from public.families f
    where f.id = family_id and f.owner_id = auth.uid()
  )
);

grant select, insert, update, delete on public.family_settings to authenticated;
grant select, insert, update, delete on public.screen_time_logs to authenticated;
grant select, insert, update, delete on public.families to authenticated;
grant select, insert, update, delete on public.children to authenticated;
grant select, insert, update, delete on public.tasks to authenticated;
grant select, insert, update, delete on public.task_logs to authenticated;
grant select, insert, update, delete on public.rewards to authenticated;

-- Inicializa as preferências da família já cadastrada.
insert into public.family_settings (family_id, monthly_reward_cap, daily_screen_limit)
select id, 100, 60
from public.families
on conflict (family_id) do nothing;

commit;
