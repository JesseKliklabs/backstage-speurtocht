-- Backstage speurtocht, 180 Days of CrossWise
-- Database-opzet voor Supabase.
-- Gebruik: Supabase, SQL Editor, New query, deze hele tekst plakken, Run.
-- Je kunt dit veilig nog een keer draaien: bestaande gegevens blijven staan.
--
-- De goede antwoorden staan hier bewust NIET in, want deze repository is openbaar.
-- Vul ze daarna in via Table Editor, tabel answer_key, kolom correct (0 = A, 1 = B, 2 = C).
-- Crewleden voeg je toe in de tabel crew (hun e-mailadres) en onder Authentication, Users.

create table if not exists public.teams (
  id          uuid primary key default gen_random_uuid(),
  code        text,
  name        text not null check (char_length(name) between 1 and 24),
  size        smallint not null check (size between 1 and 6),
  lang        text not null default 'nl' check (lang in ('nl', 'en')),
  started_at  timestamptz not null default now(),
  finished_at timestamptz
);

create table if not exists public.answer_key (
  location_id text primary key,
  correct     smallint check (correct between 0 and 2)
);

create table if not exists public.answers (
  team_id     uuid not null references public.teams (id) on delete cascade,
  location_id text not null references public.answer_key (location_id),
  choice      smallint check (choice between 0 and 2),
  timed_out   boolean not null default false,
  seconds     int not null default 0 check (seconds between 0 and 600),
  locked_at   timestamptz not null default now(),
  primary key (team_id, location_id)
);
alter table public.answers add column if not exists seconds int not null default 0 check (seconds between 0 and 600);

-- Moment waarop een groepje de QR-code bij een locatie scant. Hiermee meet de database zelf de tijd.
create table if not exists public.scans (
  team_id     uuid not null references public.teams (id) on delete cascade,
  location_id text not null references public.answer_key (location_id),
  opened_at   timestamptz not null default now(),
  primary key (team_id, location_id)
);

create table if not exists public.crew (
  email text primary key
);

-- De zes locaties, zonder antwoord. correct vul je zelf in.
insert into public.answer_key (location_id)
values ('keuken'), ('foyer'), ('tuinfoyer'), ('sensor'), ('kleedkamer'), ('gang')
on conflict do nothing;

-- Niemand mag de tabellen rechtstreeks lezen of wijzigen. Alles loopt via de functies hieronder.
alter table public.teams      enable row level security;
alter table public.answer_key enable row level security;
alter table public.answers    enable row level security;
alter table public.crew       enable row level security;
alter table public.scans      enable row level security;
revoke all on public.teams, public.answer_key, public.answers, public.crew, public.scans from anon, authenticated;

-- Een groepje meldt zich aan en krijgt een geheime id terug.
create or replace function public.start_team(p_code text, p_name text, p_size int, p_lang text)
returns uuid
language plpgsql security definer set search_path = public
as $$
declare v_id uuid;
begin
  insert into teams (code, name, size, lang)
  values (left(nullif(trim(p_code), ''), 40), left(trim(p_name), 24), p_size, coalesce(nullif(p_lang, ''), 'nl'))
  returning id into v_id;
  return v_id;
end $$;

-- Een groepje scant de QR-code bij een locatie: de tijd voor die vraag start.
create or replace function public.open_location(p_team uuid, p_location text)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not exists (select 1 from teams where id = p_team) then
    raise exception 'onbekend groepje';
  end if;
  insert into scans (team_id, location_id) values (p_team, p_location)
  on conflict (team_id, location_id) do nothing;
end $$;

-- Een groepje zet een antwoord vast. Een tweede keer voor dezelfde locatie telt niet.
-- De tijd voor de vraag loopt van het scannen tot het vastzetten. Lopen tussen locaties telt dus niet mee.
-- De database meet die tijd zelf (via open_location) en de telefoon meet hem ook. De hoogste telt:
-- zo wint niemand tijd door offline te zijn of de telefoon een lagere tijd te laten sturen.
drop function if exists public.submit_answer(uuid, text, int, boolean);
create or replace function public.submit_answer(p_team uuid, p_location text, p_choice int, p_timed_out boolean, p_seconds int)
returns int
language plpgsql security definer set search_path = public
as $$
declare v_done int; v_total int; v_opened timestamptz; v_sec int;
begin
  if not exists (select 1 from teams where id = p_team) then
    raise exception 'onbekend groepje';
  end if;
  select opened_at into v_opened from scans where team_id = p_team and location_id = p_location;
  v_sec := greatest(coalesce(extract(epoch from (now() - v_opened))::int, 0), coalesce(p_seconds, 0));
  v_sec := least(greatest(v_sec, 0), 600);
  insert into answers (team_id, location_id, choice, timed_out, seconds)
  values (p_team, p_location, p_choice, coalesce(p_timed_out, false), v_sec)
  on conflict (team_id, location_id) do nothing;
  select count(*) into v_done from answers where team_id = p_team;
  select count(*) into v_total from answer_key;
  if v_done >= v_total then
    update teams set finished_at = coalesce(finished_at, now()) where id = p_team;
  end if;
  return v_done;
end $$;

-- De uitslag: alleen score en tijd, pas als het groepje alle locaties heeft gedaan.
-- Welke antwoorden goed waren, geeft de app bewust niet terug. Zo kunnen groepjes die klaar zijn
-- de antwoorden niet doorgeven, en levert een nepgroepje geen antwoorden op.
drop function if exists public.get_result(uuid);
create or replace function public.get_score(p_team uuid)
returns table (score int, done int, total_seconds int)
language plpgsql security definer set search_path = public
as $$
#variable_conflict use_column
begin
  if not exists (select 1 from teams t where t.id = p_team and t.finished_at is not null) then
    raise exception 'nog niet klaar';
  end if;
  return query
    select (select count(*) from answers a join answer_key k
              on k.location_id = a.location_id and k.correct = a.choice
            where a.team_id = p_team)::int,
           (select count(*) from answers a where a.team_id = p_team)::int,
           (select coalesce(sum(a.seconds), 0) from answers a where a.team_id = p_team)::int;
end $$;

-- Overzicht voor het crewscherm. Alleen voor ingelogde crewleden uit de tabel crew.
create or replace function public.crew_overview()
returns table (team_id uuid, code text, name text, size smallint, lang text,
               started_at timestamptz, finished_at timestamptz, done int, score int, total_seconds int)
language plpgsql security definer set search_path = public
as $$
#variable_conflict use_column
begin
  if not exists (select 1 from crew c where lower(c.email) = lower(coalesce(auth.jwt() ->> 'email', ''))) then
    raise exception 'geen toegang';
  end if;
  return query
    select t.id, t.code, t.name, t.size, t.lang, t.started_at, t.finished_at,
           (select count(*) from answers a where a.team_id = t.id)::int,
           (select count(*) from answers a join answer_key k
              on k.location_id = a.location_id and k.correct = a.choice
            where a.team_id = t.id)::int,
           (select coalesce(sum(a.seconds), 0) from answers a where a.team_id = t.id)::int
    from teams t
    order by t.started_at desc;
end $$;

revoke execute on function public.start_team(text, text, int, text)        from public;
revoke execute on function public.open_location(uuid, text)               from public;
revoke execute on function public.submit_answer(uuid, text, int, boolean, int) from public;
revoke execute on function public.get_score(uuid)                          from public;
revoke execute on function public.crew_overview()                          from public, anon;
grant  execute on function public.start_team(text, text, int, text)        to anon, authenticated;
grant  execute on function public.open_location(uuid, text)               to anon, authenticated;
grant  execute on function public.submit_answer(uuid, text, int, boolean, int) to anon, authenticated;
grant  execute on function public.get_score(uuid)                          to anon, authenticated;
grant  execute on function public.crew_overview()                          to authenticated;
