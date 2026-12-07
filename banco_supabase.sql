-- =============================================================================
-- EVAGA: SQL do Supabase reconstruído a partir do index.html
-- Rode inteiro no SQL Editor. Pode ser rodado de novo (usa "if not exists" / "or replace").
-- Perfis: c = Cidadão, o = Operador, g = Gestor público, a = Administrador.
-- =============================================================================

-- 1) TABELAS -----------------------------------------------------------------
create table if not exists public.orgs (
  name    text primary key,
  blocked boolean not null default false
);

create table if not exists public.profiles (
  id      uuid primary key references auth.users(id) on delete cascade,
  nome    text not null default 'Usuário',
  role    text not null default 'c' check (role in ('c','o','g','a')),
  org     text,
  veiculo jsonb,
  cpf     text,
  email   text
);

create table if not exists public.stations (
  id         serial primary key,
  op         text not null references public.orgs(name),
  ch         text not null,
  cf         text not null default 'Média' check (cf in ('Média','Alta')),
  updated_at timestamptz not null default now(),
  nome       text,
  bairro     text,
  endereco   text,
  lat        double precision,
  lng        double precision,
  kw         numeric,
  preco      numeric,
  conectores jsonb not null default '[]'::jsonb,
  horario    text default '24 horas'
);

-- on delete cascade: sem isso, excluir um posto com avaliações/ocorrências falha.
create table if not exists public.reviews (
  id         bigserial primary key,
  station_id integer not null references public.stations(id) on delete cascade,
  user_id    uuid default auth.uid() references auth.users(id),
  star       integer not null check (star between 1 and 5),
  comment    text check (length(comment) <= 200),
  created_at timestamptz not null default now()
);

create table if not exists public.occurrences (
  id         bigserial primary key,
  station_id integer not null references public.stations(id) on delete cascade,
  user_id    uuid default auth.uid() references auth.users(id),
  tp         text not null check (tp in ('Status incorreto','Carregador indisponível','Informação de preço incorreta','Conector incompatível','Problema de funcionamento','Horário desatualizado')),
  d          text not null check (length(d) between 10 and 500),
  s          text not null default 'Aberta' check (s in ('Aberta','Em análise','Resolvida')),
  rs         text not null default '',
  created_at timestamptz not null default now()
);

create table if not exists public.notifications (
  id         bigserial primary key,
  t          text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.access_codes (
  role text primary key check (role in ('o','g')),
  code text not null
);

create table if not exists public.app_settings (
  key   text primary key,
  value text not null
);

create table if not exists public.charger_log (
  id         bigserial primary key,
  station_id integer not null references public.stations(id) on delete cascade,
  numero     integer not null,
  status     text not null check (status in ('d','o','m','f')),
  motivo     text,
  user_id    uuid default auth.uid(),
  created_at timestamptz not null default now()
);

create index if not exists reviews_station_idx     on public.reviews(station_id);
create index if not exists occurrences_station_idx on public.occurrences(station_id);
create index if not exists charger_log_station_idx on public.charger_log(station_id, id desc);

-- 2) FUNÇÕES AUXILIARES (security definer evita recursão nas políticas) --------
create or replace function public.my_role() returns text
language sql stable security definer set search_path = public as
$$ select role from public.profiles where id = auth.uid() $$;

create or replace function public.my_org() returns text
language sql stable security definer set search_path = public as
$$ select org from public.profiles where id = auth.uid() $$;

create or replace function public.org_blocked(o text) returns boolean
language sql stable security definer set search_path = public as
$$ select coalesce((select blocked from public.orgs where name = o), false) $$;

-- Administrador, ou operador da organização dona do posto (e não bloqueada).
create or replace function public.can_manage_station(op_name text) returns boolean
language sql stable security definer set search_path = public as
$$ select public.my_role() = 'a'
       or (public.my_role() = 'o' and public.my_org() = op_name and not public.org_blocked(op_name)) $$;

-- 3) CRIAÇÃO AUTOMÁTICA DO PERFIL NO CADASTRO ---------------------------------
-- O front manda tipo, org, código, conector, nome e cpf em raw_user_meta_data.
-- O código é conferido aqui de novo: ninguém vira operador/gestor só pelo metadata.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  m  jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  t  text  := coalesce(m->>'tipo', 'c');
  r  text  := 'c';
  o  text  := null;
  cn text  := m->>'conector';
begin
  if t in ('o','g') and exists (select 1 from public.access_codes where role = t and code = coalesce(m->>'codigo','')) then
    if t = 'g' then
      r := 'g';
    elsif exists (select 1 from public.orgs where name = m->>'org') then
      r := 'o';
      o := m->>'org';
    end if;
  end if;
  if cn is null or cn not in ('CCS2','Tipo 2','CHAdeMO','GBT') then
    cn := 'CCS2';
  end if;
  insert into public.profiles (id, nome, role, org, veiculo, cpf, email)
  values (
    new.id,
    coalesce(nullif(m->>'nome',''), 'Usuário'),
    r, o,
    jsonb_build_object('m','Meu veículo','conn',cn,'aut',220,'bat',60),
    nullif(m->>'cpf',''),
    new.email
  );
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Impede que o próprio usuário mude perfil/organização/e-mail pelo cliente.
-- Alterações pelo SQL Editor (auth.uid() nulo) e por admin_set_role são permitidas.
create or replace function public.profiles_protect() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or current_setting('app.bypass', true) = '1' then
    return new;
  end if;
  if new.id is distinct from old.id
     or new.role is distinct from old.role
     or new.org is distinct from old.org
     or new.email is distinct from old.email then
    raise exception 'Você não pode alterar perfil, organização ou e-mail.';
  end if;
  return new;
end $$;

drop trigger if exists profiles_protect on public.profiles;
create trigger profiles_protect
  before update on public.profiles
  for each row execute function public.profiles_protect();

-- 4) FUNÇÕES CHAMADAS PELO FRONT (sb.rpc) --------------------------------------
-- Antes do cadastro: confere o código de operador/gestor.
create or replace function public.check_access_code(r text, c text) returns boolean
language sql stable security definer set search_path = public as
$$ select exists (select 1 from public.access_codes where role = r and code = c) $$;

create or replace function public.admin_codes() returns setof public.access_codes
language plpgsql security definer set search_path = public as $$
begin
  if public.my_role() is distinct from 'a' then
    raise exception 'Apenas o administrador pode ver os códigos.';
  end if;
  return query select * from public.access_codes order by role;
end $$;

create or replace function public.admin_set_code(r text, c text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if public.my_role() is distinct from 'a' then
    raise exception 'Apenas o administrador pode definir códigos.';
  end if;
  if r not in ('o','g') then
    raise exception 'Perfil inválido.';
  end if;
  if length(trim(coalesce(c,''))) < 4 then
    raise exception 'O código precisa ter pelo menos 4 caracteres.';
  end if;
  insert into public.access_codes (role, code) values (r, trim(c))
  on conflict (role) do update set code = excluded.code;
end $$;

create or replace function public.admin_set_role(uid uuid, new_role text, new_org text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if public.my_role() is distinct from 'a' then
    raise exception 'Apenas o administrador pode alterar perfis.';
  end if;
  if new_role not in ('c','o','g','a') then
    raise exception 'Perfil inválido.';
  end if;
  if uid = auth.uid() and new_role <> 'a' then
    raise exception 'Você não pode remover o seu próprio acesso de administrador.';
  end if;
  if new_role = 'o' and not exists (select 1 from public.orgs where name = new_org) then
    raise exception 'Operadores precisam de uma organização válida.';
  end if;
  perform set_config('app.bypass', '1', true);
  update public.profiles
     set role = new_role,
         org  = case when new_role = 'o' then new_org else null end
   where id = uid;
end $$;

revoke all on function public.admin_codes()                       from public, anon;
revoke all on function public.admin_set_code(text, text)          from public, anon;
revoke all on function public.admin_set_role(uuid, text, text)    from public, anon;
grant execute on function public.admin_codes()                    to authenticated;
grant execute on function public.admin_set_code(text, text)       to authenticated;
grant execute on function public.admin_set_role(uuid, text, text) to authenticated;
grant execute on function public.check_access_code(text, text)    to anon, authenticated;

-- 5) NOTIFICAÇÃO AUTOMÁTICA QUANDO O STATUS DOS CARREGADORES MUDA -----------------
create or replace function public.notify_station_status() returns trigger
language plpgsql security definer set search_path = public as $$
declare livres int;
begin
  if new.ch is distinct from old.ch then
    livres := length(new.ch) - length(replace(new.ch, 'd', ''));
    insert into public.notifications (t)
    values ('Status atualizado em ' || coalesce(new.nome, 'eletroposto #' || new.id)
            || ': ' || livres || ' de ' || length(new.ch) || ' carregadores livres.');
  end if;
  return new;
end $$;

drop trigger if exists stations_notify on public.stations;
create trigger stations_notify
  after update of ch on public.stations
  for each row execute function public.notify_station_status();

-- 6) SEGURANÇA POR LINHA (RLS) ----------------------------------------------------
alter table public.orgs          enable row level security;
alter table public.profiles      enable row level security;
alter table public.stations      enable row level security;
alter table public.reviews       enable row level security;
alter table public.occurrences   enable row level security;
alter table public.notifications enable row level security;
alter table public.access_codes  enable row level security;
alter table public.app_settings  enable row level security;
alter table public.charger_log   enable row level security;

-- access_codes e app_settings: sem política = ninguém acessa direto (só pelas funções).
revoke all on public.access_codes from anon, authenticated;
revoke all on public.app_settings from anon, authenticated;

-- orgs: lista pública (tela de cadastro); só o administrador cria; gestor/administrador bloqueiam.
drop policy if exists orgs_select on public.orgs;
drop policy if exists orgs_insert on public.orgs;
drop policy if exists orgs_update on public.orgs;
create policy orgs_select on public.orgs for select to anon, authenticated using (true);
create policy orgs_insert on public.orgs for insert to authenticated with check (public.my_role() = 'a');
create policy orgs_update on public.orgs for update to authenticated
  using (public.my_role() in ('g','a')) with check (public.my_role() in ('g','a'));

-- profiles: cada um vê e edita o seu; o administrador vê todos.
drop policy if exists profiles_select on public.profiles;
drop policy if exists profiles_update on public.profiles;
create policy profiles_select on public.profiles for select to authenticated
  using (id = auth.uid() or public.my_role() = 'a');
create policy profiles_update on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

-- stations: leitura pública (visitante navega sem conta); escrita só do dono ou do administrador.
drop policy if exists stations_select on public.stations;
drop policy if exists stations_insert on public.stations;
drop policy if exists stations_update on public.stations;
drop policy if exists stations_delete on public.stations;
create policy stations_select on public.stations for select to anon, authenticated using (true);
create policy stations_insert on public.stations for insert to authenticated
  with check (public.can_manage_station(op));
create policy stations_update on public.stations for update to authenticated
  using (public.can_manage_station(op)) with check (public.can_manage_station(op));
create policy stations_delete on public.stations for delete to authenticated
  using (public.can_manage_station(op));

-- reviews: leitura pública; qualquer pessoa logada avalia em seu nome.
drop policy if exists reviews_select on public.reviews;
drop policy if exists reviews_insert on public.reviews;
create policy reviews_select on public.reviews for select to anon, authenticated using (true);
create policy reviews_insert on public.reviews for insert to authenticated
  with check (user_id = auth.uid());

-- occurrences: autor, operador dono do posto, gestor e administrador veem; só dono/admin respondem.
drop policy if exists occurrences_select on public.occurrences;
drop policy if exists occurrences_insert on public.occurrences;
drop policy if exists occurrences_update on public.occurrences;
create policy occurrences_select on public.occurrences for select to authenticated
  using (
    user_id = auth.uid()
    or public.my_role() in ('g','a')
    or (public.my_role() = 'o' and exists (
          select 1 from public.stations s where s.id = station_id and s.op = public.my_org()))
  );
create policy occurrences_insert on public.occurrences for insert to authenticated
  with check (user_id = auth.uid());
create policy occurrences_update on public.occurrences for update to authenticated
  using (exists (select 1 from public.stations s where s.id = station_id and public.can_manage_station(s.op)))
  with check (exists (select 1 from public.stations s where s.id = station_id and public.can_manage_station(s.op)));

-- notifications: leitura pública; só os triggers escrevem.
drop policy if exists notifications_select on public.notifications;
create policy notifications_select on public.notifications for select to anon, authenticated using (true);

-- charger_log: leitura pública (motivo da indisponibilidade); escrita do dono do posto/administrador.
drop policy if exists charger_log_select on public.charger_log;
drop policy if exists charger_log_insert on public.charger_log;
create policy charger_log_select on public.charger_log for select to anon, authenticated using (true);
create policy charger_log_insert on public.charger_log for insert to authenticated
  with check (exists (select 1 from public.stations s where s.id = station_id and public.can_manage_station(s.op)));

-- 7) TEMPO REAL (o front assina estas 5 tabelas) -----------------------------------
do $$
declare t text;
begin
  foreach t in array array['stations','reviews','occurrences','notifications','orgs'] loop
    begin
      execute format('alter publication supabase_realtime add table public.%I', t);
    exception when duplicate_object then null;
    end;
  end loop;
end $$;

-- 8) PRIMEIRO ADMINISTRADOR -----------------------------------------------------------
-- Crie sua conta pelo app e depois rode (trocando o e-mail). Pelo SQL Editor isto é permitido:
--   update public.profiles set role = 'a' where email = 'seu@email.com';
-- Depois, na aba "Usuários" do app, o administrador define os códigos de operador e gestor.
