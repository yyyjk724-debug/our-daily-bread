-- Create two confirmed password accounts in Authentication > Users first.
-- Then replace the UUID placeholders with their User UID values.
-- The nicknames here must match config.js. Never enter a password here or in config.js.
insert into public.pair_members (user_id,nickname) values
  ('00000000-0000-0000-0000-000000000001'::uuid,'라쿵'),
  ('00000000-0000-0000-0000-000000000002'::uuid,'독자 2')
on conflict(user_id) do update set nickname=excluded.nickname;
