"""Convert preview's pair-backup.json into append-only admin SQL (never uploads itself).
Usage: python migrate_local_backup.py pair-backup.json --member '라쿵=USER_UUID' --member '독자 2=USER_UUID' > import.sql
First restore legacy V6 JSON through preview CONNECT, then export a pair-backup.json.
Keep all backup and generated SQL files private.
"""
import argparse,json,uuid,sys
p=argparse.ArgumentParser();p.add_argument('backup');p.add_argument('--member',action='append',required=True);a=p.parse_args();mapping={k:str(uuid.UUID(v)) for k,v in (x.split('=',1) for x in a.member)}
d=json.load(open(a.backup,encoding='utf8'));assert d['format']=='pair-library-v1';events=d['events'];ns=uuid.UUID('159be214-8a7b-4c5f-a69e-4ce91461b7b2')
def make_id(x):
 try:return str(uuid.UUID(x))
 except ValueError:return str(uuid.uuid5(ns,str(x)))
ids={e['id']:make_id(e['id']) for e in events};rows=[];letters=[]
for e in events:
 payload=dict(e['payload']);author=e.get('localAuthor') or payload.get('author');actor=mapping.get(author)
 if not actor:raise SystemExit('작성자 매핑 누락: '+repr(author))
 for field in ('parent','target'):
  if payload.get(field) in ids:payload[field]=ids[payload[field]]
 if e['kind']=='letter':
  if not payload.get('body'):raise SystemExit('밀봉 편지 본문 누락: 관리자 백업으로 복원하세요.')
  letters.append(dict(id=ids[e['id']],actor=actor,title=payload['title'],body=payload['body'],mode=payload['mode'],not_before=payload.get('notBefore'),work=payload.get('work'),created_at=e['created_at']))
 else:
  rows.append(dict(id=ids[e['id']],kind=e['kind'],payload=payload,actor=actor,created_at=e['created_at']))
def sql_json(v):return "'"+json.dumps(v,ensure_ascii=False).replace("'","''")+"'::jsonb"
print('begin;\nset local standard_conforming_strings=on;')
for t,rs,fields in [('pair_events',rows,'id,kind,payload,actor,created_at'),('pair_letters',letters,'id,actor,title,body,mode,not_before,work,created_at')]:
 print(f'insert into public.{t} ({fields}) select {fields} from jsonb_populate_recordset(null::public.{t}, {sql_json(rs)}) on conflict(id) do nothing;')
print('commit;')
