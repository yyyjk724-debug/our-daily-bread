"""Offline tool: create SQL from a private admin backup. Does not contact Supabase.
Usage: python restore_admin_backup.py backup.json > restore.sql
For migration to a NEW project: --map old_uuid=new_uuid (repeat for each member).
Run restore.sql as project admin, after registering target members. Existing IDs are preserved.
"""
import argparse,json,uuid
p=argparse.ArgumentParser();p.add_argument('backup');p.add_argument('--map',action='append',default=[]);a=p.parse_args()
d=json.load(open(a.backup,encoding='utf8')); assert d.get('format')=='pair-admin-v1','관리자 백업만 지원합니다.'
m={str(uuid.UUID(k)):str(uuid.UUID(v)) for k,v in (x.split('=',1) for x in a.map)}
for t in ['events','letters']:
 for r in d[t]:
  r['id']=str(uuid.UUID(r['id'])); actor=str(uuid.UUID(r['actor']));r['actor']=m.get(actor,actor)
def lit(v):return "'"+json.dumps(v,ensure_ascii=False,separators=(',',':')).replace("'","''")+"'::jsonb"
print('begin;\nset local standard_conforming_strings=on;')
for table,kind,fields in [('pair_events','events','id,kind,payload,actor,created_at'),('pair_letters','letters','id,actor,title,body,mode,not_before,work,created_at')]:
 print(f'insert into public.{table} ({fields}) select {fields} from jsonb_populate_recordset(null::public.{table}, {lit(d[kind])}) on conflict(id) do nothing;')
print('commit;')
