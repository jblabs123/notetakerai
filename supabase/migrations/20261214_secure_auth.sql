-- NoteTaker.AI: secure login + lock down users/notes
--
-- Before: passwords were stored as plain text and the browser could read the
-- whole `users` table (passwords included) and every row of `notes`.
-- After:
--   * passwords are bcrypt-hashed; existing accounts keep their passwords
--   * the browser cannot read or write `users` / `notes` directly
--   * everything goes through the functions below, which check a session token
--   * the leaderboard only exposes username + score
--
-- Run once in the Supabase SQL editor. It runs as one transaction: if any
-- statement fails, nothing is changed.
-- NOTE: after this runs, older app versions that read `users` directly stop
-- working; deploy the matching app code at the same time.

begin;

create extension if not exists pgcrypto with schema extensions;

-- 1. Hash existing passwords, then drop the plain-text column ----------------
alter table public.users add column if not exists password_hash text;

update public.users
   set password_hash = extensions.crypt(password, extensions.gen_salt('bf'))
 where password is not null
   and password_hash is null;

alter table public.users drop column password;

alter table public.users alter column score set default 0;

-- 2. Sessions ----------------------------------------------------------------
create table if not exists public.user_sessions (
  token_hash text primary key,
  user_id    text not null,            -- users.id as text (works for uuid or int ids)
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '30 days'
);
create index if not exists user_sessions_user_id_idx on public.user_sessions (user_id);

-- 3. Lock the tables: no direct access from the browser ----------------------
alter table public.users         enable row level security;
alter table public.notes         enable row level security;
alter table public.user_sessions enable row level security;

revoke all on public.users, public.notes, public.user_sessions from anon, authenticated;

-- old "allow everything" policies; with the grants revoked they no longer apply,
-- dropping them keeps anyone from re-opening the tables by accident
drop policy if exists "Public Access Users"                 on public.users;
drop policy if exists "Allow individual updates"            on public.users;
drop policy if exists "Enable update for users based on id" on public.users;
drop policy if exists "Enable updates for everyone"         on public.users;
drop policy if exists "Public Access Notes"                 on public.notes;
drop policy if exists "Public Notes Access"                 on public.notes;

-- 4. Helper: token -> user row ----------------------------------------------
create or replace function public._session_user(p_token text)
returns public.users
language sql
stable
security definer
set search_path = public
as $$
  select u.*
    from public.user_sessions s
    join public.users u on u.id::text = s.user_id
   where s.token_hash = encode(sha256(convert_to(coalesce(p_token, ''), 'UTF8')), 'hex')
     and s.expires_at > now()
   limit 1;
$$;

-- 5. Log in (creates the account if the username is new) ---------------------
create or replace function public.auth_login(p_username text, p_password text)
returns json
language plpgsql
security definer
set search_path = public
as $$
declare
  v_name  text := trim(coalesce(p_username, ''));
  v_user  public.users;
  v_token text;
begin
  if length(v_name) < 2 or length(v_name) > 32 then
    raise exception 'Username must be 2 to 32 characters';
  end if;
  if coalesce(p_password, '') = '' then
    raise exception 'Enter a password';
  end if;

  select * into v_user from public.users where username = v_name limit 1;

  if found then
    if v_user.password_hash is null
       or v_user.password_hash <> extensions.crypt(p_password, v_user.password_hash) then
      raise exception 'Wrong username or password';
    end if;
    update public.users set last_active = now() where id = v_user.id returning * into v_user;
  else
    if length(p_password) < 6 then
      raise exception 'New passwords must be at least 6 characters';
    end if;
    insert into public.users (username, password_hash, score, last_active)
    values (v_name, extensions.crypt(p_password, extensions.gen_salt('bf')), 0, now())
    returning * into v_user;
  end if;

  v_token := encode(extensions.gen_random_bytes(32), 'hex');
  insert into public.user_sessions (token_hash, user_id)
  values (encode(sha256(convert_to(v_token, 'UTF8')), 'hex'), v_user.id::text);

  -- tidy up expired sessions
  delete from public.user_sessions where expires_at < now();

  return json_build_object(
    'token', v_token,
    'user', json_build_object('id', v_user.id, 'username', v_user.username, 'score', coalesce(v_user.score, 0))
  );
end;
$$;

-- 6. Current user from a token ------------------------------------------------
create or replace function public.auth_me(p_token text)
returns json
language sql
stable
security definer
set search_path = public
as $$
  select json_build_object('id', u.id, 'username', u.username, 'score', coalesce(u.score, 0))
    from public._session_user(p_token) u
   where u.id is not null;
$$;

-- 7. Log out ------------------------------------------------------------------
create or replace function public.auth_logout(p_token text)
returns void
language sql
security definer
set search_path = public
as $$
  delete from public.user_sessions
   where token_hash = encode(sha256(convert_to(coalesce(p_token, ''), 'UTF8')), 'hex');
$$;

-- 8. Save a generated result and add a point ----------------------------------
create or replace function public.add_note(p_token text, p_content text, p_result text, p_mode text)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user  public.users;
  v_score integer;
begin
  select * into v_user from public._session_user(p_token);
  if v_user.id is null then
    raise exception 'Session expired, please log in again';
  end if;

  insert into public.notes (user_id, content, result, mode)
  values (v_user.id, left(coalesce(p_content, ''), 100), p_result, p_mode);

  update public.users
     set score = coalesce(score, 0) + 1, last_active = now()
   where id = v_user.id
  returning score into v_score;

  return v_score;
end;
$$;

-- 9. The signed-in user's saved notes -----------------------------------------
create or replace function public.my_notes(p_token text)
returns json
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(json_agg(json_build_object(
           'id', n.id, 'content', n.content, 'result', n.result,
           'mode', n.mode, 'created_at', n.created_at)
         order by n.created_at desc), '[]'::json)
    from public.notes n
   where n.user_id = (select u.id from public._session_user(p_token) u);
$$;

-- 10. Public stats: leaderboard (username + score only) and member count -----
create or replace function public.leaderboard()
returns json
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(json_agg(t), '[]'::json)
    from (select id, username, coalesce(score, 0) as score
            from public.users
           order by score desc nulls last
           limit 5) t;
$$;

create or replace function public.member_count()
returns bigint
language sql
stable
security definer
set search_path = public
as $$
  select count(*) from public.users;
$$;

-- 11. Who may call what --------------------------------------------------------
revoke all on function public._session_user(text) from public, anon, authenticated;
revoke all on function public.auth_login(text, text), public.auth_me(text), public.auth_logout(text),
               public.add_note(text, text, text, text), public.my_notes(text),
               public.leaderboard(), public.member_count()
  from public;
grant execute on function public.auth_login(text, text), public.auth_me(text), public.auth_logout(text),
                public.add_note(text, text, text, text), public.my_notes(text),
                public.leaderboard(), public.member_count()
  to anon, authenticated;

commit;
