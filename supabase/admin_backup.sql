-- ADMIN ONLY: run in SQL Editor. Export the single backup_json result into a private JSON file.
-- Includes sealed letters. Never share this backup with people who must not see the letters yet.
select jsonb_build_object(
  'format','pair-admin-v1',
  'members',coalesce((select jsonb_agg(to_jsonb(m)) from public.pair_members m),'[]'::jsonb),
  'events',coalesce((select jsonb_agg(to_jsonb(e) order by e.created_at,e.id) from public.pair_events e),'[]'::jsonb),
  'letters',coalesce((select jsonb_agg(to_jsonb(l) order by l.created_at,l.id) from public.pair_letters l),'[]'::jsonb)
) as backup_json;
-- Storage: separately download pair-private/source.json and any ost/ files.
