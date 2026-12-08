-- Pongkonsao: Daily Reset verification (READ ONLY)
-- Run in Supabase SQL Editor. This script does not modify data or schema.

-- 1) The configured daily playback/request window.
select enabled, start_time, stop_time, timezone, updated_at
from public.global_playback_settings
where id = true;

-- 2) The scheduled reset job must exist and be active.
select jobid, schedule, active, command
from cron.job
where command ilike '%cleanup_daily_music_room_if_due%'
order by jobid;

-- 3) Recent Cron executions should report succeeded.
select jobid, status, start_time, end_time, return_message
from cron.job_run_details
where jobid in (
  select jobid from cron.job
  where command ilike '%cleanup_daily_music_room_if_due%'
)
order by start_time desc
limit 10;

-- 4) Daily reset outcomes (one row per Bangkok date and room).
select reset_date, cleaned_at, deleted_sessions,
       deleted_waiting_requests, closed_playing_requests
from public.daily_music_cleanup_runs
order by cleaned_at desc
limit 10;

-- 5) Confirm the database function is present and inspect its definition.
select n.nspname as schema_name,
       p.proname as function_name,
       p.prosecdef as security_definer,
       pg_get_functiondef(p.oid) as definition
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname = 'cleanup_daily_music_room_if_due';

-- 6) Confirm session-owned data cascades while Room Collection is not session-owned.
select conrelid::regclass as child_table,
       conname as foreign_key,
       confrelid::regclass as parent_table,
       case confdeltype
         when 'c' then 'CASCADE'
         when 'n' then 'SET NULL'
         when 'a' then 'NO ACTION'
         when 'r' then 'RESTRICT'
         when 'd' then 'SET DEFAULT'
         else confdeltype::text
       end as on_delete
from pg_constraint
where contype = 'f'
  and connamespace = 'public'::regnamespace
  and (
    (conrelid = 'public.user_favorites'::regclass and confrelid = 'public.user_sessions'::regclass)
    or (conrelid = 'public.playlists'::regclass and confrelid = 'public.user_sessions'::regclass)
    or (conrelid = 'public.votes'::regclass and confrelid = 'public.user_sessions'::regclass)
    or (conrelid = 'public.play_history'::regclass and confrelid = 'public.songs'::regclass)
    or (conrelid = 'public.playlist_songs'::regclass and confrelid = 'public.playlists'::regclass)
  )
order by child_table::text, foreign_key;

-- 7) Song-submission time guard should be installed.
select trigger_name, event_object_table, action_timing,
       event_manipulation, action_statement
from information_schema.triggers
where trigger_schema = 'public'
  and trigger_name = 'trg_guard_music_request_submission_time';
