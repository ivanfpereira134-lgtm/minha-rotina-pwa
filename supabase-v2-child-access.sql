-- Minha Rotina 2.0 — acesso individual da criança
-- Execute UMA vez no SQL Editor, depois de criar a conta Auth infantil.
-- A conta infantil deve ser criada pelo responsável no painel Authentication.
-- Não use service_role no aplicativo.

begin;

create table if not exists public.child_accounts (
  user_id uuid primary key references auth.users(id) on delete cascade,
  child_id uuid not null unique,
  family_id uuid not null references public.families(id) on delete cascade,
  created_at timestamptz not null default now(),
  foreign key (child_id, family_id)
    references public.children(id, family_id) on delete cascade
);

create index if not exists idx_child_accounts_child_family
  on public.child_accounts(child_id, family_id);

alter table public.child_accounts enable row level security;

drop policy if exists "Responsavel e crianca consultam vinculo" on public.child_accounts;
create policy "Responsavel e crianca consultam vinculo"
on public.child_accounts for select
to authenticated
using (
  user_id = auth.uid()
  or exists (
    select 1 from public.families f
    where f.id = family_id and f.owner_id = auth.uid()
  )
);

-- Criança só enxerga o próprio perfil; o responsável mantém acesso total.
drop policy if exists "Crianca consulta proprio perfil" on public.children;
create policy "Crianca consulta proprio perfil"
on public.children for select
to authenticated
using (
  exists (
    select 1 from public.child_accounts ca
    where ca.child_id = id and ca.family_id = family_id
      and ca.user_id = auth.uid()
  )
);

-- Criança consulta apenas as tarefas atribuídas ao próprio perfil.
drop policy if exists "Crianca consulta proprias tarefas" on public.tasks;
create policy "Crianca consulta proprias tarefas"
on public.tasks for select
to authenticated
using (
  child_id is not null
  and exists (
    select 1 from public.child_accounts ca
    where ca.child_id = tasks.child_id
      and ca.family_id = tasks.family_id
      and ca.user_id = auth.uid()
  )
);

-- Criança pode registrar conclusão pendente, nunca aprovar/rejeitar.
drop policy if exists "Crianca registra conclusao pendente" on public.task_logs;
create policy "Crianca registra conclusao pendente"
on public.task_logs for insert
to authenticated
with check (
  status = 'pending_review'
  and completed_at is not null
  and exists (
    select 1 from public.child_accounts ca
    where ca.child_id = task_logs.child_id
      and ca.family_id = task_logs.family_id
      and ca.user_id = auth.uid()
  )
  and exists (
    select 1 from public.tasks t
    where t.id = task_logs.task_id
      and t.family_id = task_logs.family_id
      and t.child_id = task_logs.child_id
      and t.active = true
  )
);

drop policy if exists "Crianca consulta proprio historico" on public.task_logs;
create policy "Crianca consulta proprio historico"
on public.task_logs for select
to authenticated
using (
  exists (
    select 1 from public.child_accounts ca
    where ca.child_id = task_logs.child_id
      and ca.family_id = task_logs.family_id
      and ca.user_id = auth.uid()
  )
);

-- Criança consulta o limite familiar e registra o próprio tempo de tela.
drop policy if exists "Crianca consulta limite familiar" on public.family_settings;
create policy "Crianca consulta limite familiar"
on public.family_settings for select
to authenticated
using (
  exists (
    select 1 from public.child_accounts ca
    where ca.family_id = family_settings.family_id
      and ca.user_id = auth.uid()
  )
);

drop policy if exists "Crianca consulta proprio tempo de tela" on public.screen_time_logs;
create policy "Crianca consulta proprio tempo de tela"
on public.screen_time_logs for select
to authenticated
using (
  exists (
    select 1 from public.child_accounts ca
    where ca.child_id = screen_time_logs.child_id
      and ca.family_id = screen_time_logs.family_id
      and ca.user_id = auth.uid()
  )
);

drop policy if exists "Crianca registra proprio tempo de tela" on public.screen_time_logs;
create policy "Crianca registra proprio tempo de tela"
on public.screen_time_logs for insert
to authenticated
with check (
  exists (
    select 1 from public.child_accounts ca
    where ca.child_id = screen_time_logs.child_id
      and ca.family_id = screen_time_logs.family_id
      and ca.user_id = auth.uid()
  )
);

drop policy if exists "Crianca atualiza proprio tempo de tela" on public.screen_time_logs;
create policy "Crianca atualiza proprio tempo de tela"
on public.screen_time_logs for update
to authenticated
using (
  exists (
    select 1 from public.child_accounts ca
    where ca.child_id = screen_time_logs.child_id
      and ca.family_id = screen_time_logs.family_id
      and ca.user_id = auth.uid()
  )
)
with check (
  exists (
    select 1 from public.child_accounts ca
    where ca.child_id = screen_time_logs.child_id
      and ca.family_id = screen_time_logs.family_id
      and ca.user_id = auth.uid()
  )
);

-- Criança só pode consultar as próprias recompensas.
drop policy if exists "Crianca consulta proprias recompensas" on public.rewards;
create policy "Crianca consulta proprias recompensas"
on public.rewards for select
to authenticated
using (
  exists (
    select 1 from public.child_accounts ca
    where ca.child_id = rewards.child_id
      and ca.family_id = rewards.family_id
      and ca.user_id = auth.uid()
  )
);

grant select on public.child_accounts to authenticated;
grant select on public.children to authenticated;
grant select on public.tasks to authenticated;
grant select, insert on public.task_logs to authenticated;
grant select on public.family_settings to authenticated;
grant select, insert, update on public.screen_time_logs to authenticated;
grant select on public.rewards to authenticated;

commit;
