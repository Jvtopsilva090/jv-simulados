-- Private beta. Apply only to a dedicated Simulados Supabase project.
create schema if not exists jv_beta;
revoke all on schema jv_beta from public, anon, authenticated;
create table jv_beta.policy (
  singleton boolean primary key default true check (singleton),
  enabled boolean not null default false,
  daily_user_units integer not null default 20 check (daily_user_units > 0),
  daily_paid_units integer not null default 50 check (daily_paid_units > 0),
  daily_global_units integer not null default 100 check (daily_global_units > 0)
);
insert into jv_beta.policy(singleton) values (true);
create table jv_beta.members (
  user_id uuid primary key references auth.users(id) on delete cascade,
  enabled boolean not null default false,
  plan text not null default 'free_test' check (plan in ('free_test','paid_test')),
  expires_at timestamptz
);
create table jv_beta.sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  topic text not null,
  question_ids text[] not null,
  units integer not null check (units > 0),
  created_at timestamptz not null default now(),
  answers integer[],
  score integer,
  finished_at timestamptz
);
create index on jv_beta.sessions(user_id, created_at desc);
alter table jv_beta.policy enable row level security;
alter table jv_beta.members enable row level security;
alter table jv_beta.sessions enable row level security;
revoke all on all tables in schema jv_beta from public, anon, authenticated;

-- The Edge Function supplies the verified user id. Only service_role may call these RPCs.
create function public.jv_beta_start(p_user uuid, p_topic text, p_ids text[])
returns uuid language plpgsql security definer set search_path = '' as $$
declare pol jv_beta.policy%rowtype; used_user bigint; used_all bigint; sid uuid; n integer; member_plan text;
begin
  n := cardinality(p_ids);
  if n is null or n < 1 or n > 10 or p_topic is null or length(p_topic) > 80 then
    raise exception 'invalid_request';
  end if;
  select * into pol from jv_beta.policy where singleton for update;
  select plan into member_plan from jv_beta.members where user_id=p_user and enabled and (expires_at is null or expires_at > now());
  if not pol.enabled or member_plan is null then
    raise exception 'access_denied';
  end if;
  select coalesce(sum(units),0) into used_user from jv_beta.sessions where user_id=p_user and created_at >= date_trunc('day',now() at time zone 'UTC') at time zone 'UTC';
  select coalesce(sum(units),0) into used_all from jv_beta.sessions where created_at >= date_trunc('day',now() at time zone 'UTC') at time zone 'UTC';
  if used_user+n > (case when member_plan='paid_test' then pol.daily_paid_units else pol.daily_user_units end) or used_all+n > pol.daily_global_units then raise exception 'quota_exceeded'; end if;
  insert into jv_beta.sessions(user_id,topic,question_ids,units) values(p_user,p_topic,p_ids,n) returning id into sid;
  return sid;
end $$;
create function public.jv_beta_session(p_user uuid, p_id uuid)
returns jsonb language sql security definer set search_path = '' as $$
  select jsonb_build_object('id',id,'topic',topic,'question_ids',question_ids,'answers',answers,'score',score,'finished_at',finished_at)
  from jv_beta.sessions where id=p_id and user_id=p_user
    and exists(select 1 from jv_beta.policy where singleton and enabled)
    and exists(select 1 from jv_beta.members where user_id=p_user and enabled and (expires_at is null or expires_at>now()));
$$;
create function public.jv_beta_finish(p_user uuid, p_id uuid, p_answers integer[], p_score integer)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare s jv_beta.sessions%rowtype;
begin
  if not exists(select 1 from jv_beta.policy where singleton and enabled)
     or not exists(select 1 from jv_beta.members where user_id=p_user and enabled and (expires_at is null or expires_at>now())) then raise exception 'access_denied'; end if;
  select * into s from jv_beta.sessions where id=p_id and user_id=p_user for update;
  if not found then raise exception 'not_found'; end if;
  if s.finished_at is null then
    if p_answers is null or p_score is null or cardinality(p_answers) is distinct from cardinality(s.question_ids) or p_score < 0 or p_score > cardinality(s.question_ids) then raise exception 'invalid_request'; end if;
    update jv_beta.sessions set answers=p_answers,score=p_score,finished_at=now() where id=p_id;
  end if;
  return public.jv_beta_session(p_user,p_id);
end $$;
create function public.jv_beta_history(p_user uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if not exists(select 1 from jv_beta.policy where singleton and enabled)
     or not exists(select 1 from jv_beta.members where user_id=p_user and enabled and (expires_at is null or expires_at>now())) then raise exception 'access_denied'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb) from
    (select id,topic,score,units,created_at,finished_at from jv_beta.sessions where user_id=p_user order by created_at desc limit 50) x);
end $$;
revoke all on function public.jv_beta_start(uuid,text,text[]), public.jv_beta_session(uuid,uuid),
  public.jv_beta_finish(uuid,uuid,integer[],integer), public.jv_beta_history(uuid) from public, anon, authenticated;
grant execute on function public.jv_beta_start(uuid,text,text[]), public.jv_beta_session(uuid,uuid),
  public.jv_beta_finish(uuid,uuid,integer[],integer), public.jv_beta_history(uuid) to service_role;
