-- Made-up people and businesses. The block always ends in an error on purpose, so nothing it adds is kept.
do $t$
declare o uuid := gen_random_uuid(); a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); x uuid := gen_random_uuid();
  ba uuid := gen_random_uuid(); bb uuid := gen_random_uuid(); wa uuid := gen_random_uuid(); wb uuid := gen_random_uuid();
  t text; n int; ok int := 0; bad text := ''; q text; who text; uid uuid;
begin
  insert into auth.users (id, email) values (o,'owner@example.com'),(a,'ann@example.com'),(b,'bob@example.com'),(x,'nobody@example.com');
  insert into private.owners values (o);
  insert into public.businesses (id,name) values (ba,'Test A'),(bb,'Test B');
  insert into public.members (business_id,user_id) values (ba,a),(bb,b);
  insert into public.weeks (id,business_id,topic,starts_on) values (wa,ba,'Topic A','2027-01-04'),(wb,bb,'Topic B','2027-01-04');
  insert into public.posts (week_id,business_id,position,body) values (wa,ba,1,'Post A'),(wb,bb,1,'Post B');
  insert into public.requests (business_id,kind,details) values (ba,'topic','Request A'),(bb,'topic','Request B');
  insert into public.signatures (business_id,business_name,document,version,signed_text,sha256,signer_name,signer_email)
    values (ba,'Test A','agreement',1,'x',repeat('a',64),'Ann','ann@example.com'),(bb,'Test B','agreement',1,'x',repeat('b',64),'Bob','bob@example.com');

  -- How many rows each person sees in each table.
  foreach who in array array['owner:2','ann:1','bob:1','nobody:0'] loop
    uid := case split_part(who,':',1) when 'owner' then o when 'ann' then a when 'bob' then b else x end;
    perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated')::text, true);
    set local role authenticated;
    foreach t in array array['businesses','members','weeks','posts','requests','signatures'] loop
      execute format('select count(*) from public.%I',t) into n;
      if n = split_part(who,':',2)::int then ok := ok+1; else bad := bad||format(E'\n%s sees %s in %s',who,n,t); end if;
    end loop;
    reset role;
  end loop;
  -- Ann sees her own rows, not Bob's.
  perform set_config('request.jwt.claims', json_build_object('sub',a,'role','authenticated')::text, true);
  set local role authenticated;
  select count(*) into n from public.businesses where id = bb; if n=0 then ok:=ok+1; else bad:=bad||E'\nAnn sees Bob'; end if;
  -- Each of these must be refused, or change nothing.
  foreach q in array array[
    format('update public.businesses set name=''hacked'''),
    format('delete from public.businesses'),
    format('insert into public.businesses (name) values (''mine'')'),
    format('insert into public.members (business_id,user_id) values (%L,%L)',bb,a),
    format('update public.members set business_id=%L',bb),
    format('insert into public.weeks (business_id,topic,starts_on) values (%L,''Topic'',''2027-01-04'')',ba),
    format('update public.weeks set topic=''hacked'''),
    format('update public.posts set approved_at=now(), approved_by=''customer'''),
    format('delete from public.posts'),
    format('insert into public.requests (business_id,kind,details) values (%L,''topic'',''for Bob'')',bb),
    format('insert into public.requests (business_id,kind,details,status) values (%L,''topic'',''mine'',''done'')',ba),
    format('update public.requests set status=''done'''),
    format('insert into public.signatures (business_name,document,version,signed_text,sha256,signer_name,signer_email) values (''A'',''d'',1,''x'',%L,''a'',''a'')',repeat('a',64)),
    format('update public.signatures set signer_name=''hacked'''),
    format('delete from public.signatures'),
    format('insert into private.owners values (%L)',a),
    format('select 1 from private.owners')] loop
    begin execute q; get diagnostics n = row_count; if n=0 then ok:=ok+1; else bad:=bad||E'\nAnn could: '||q; end if;
    exception when insufficient_privilege then ok:=ok+1; end;
  end loop;
  begin execute format('insert into public.requests (business_id,kind,details) values (%L,''topic'',''my own'')',ba); ok:=ok+1; exception when others then bad:=bad||E'\nAnn cannot send her own request: '||sqlerrm; end;
  reset role;
  -- Signed out: nothing at all.
  perform set_config('request.jwt.claims','{"role":"anon"}',true); set local role anon;
  foreach t in array array['public.businesses','public.members','public.weeks','public.posts','public.requests','public.signatures','private.owners'] loop
    begin execute 'select 1 from '||t; bad:=bad||E'\nsigned out reads '||t; exception when insufficient_privilege then ok:=ok+1; end;
    begin execute 'delete from '||t; bad:=bad||E'\nsigned out deletes '||t; exception when insufficient_privilege then ok:=ok+1; end;
  end loop;
  reset role;
  -- The owner can work, but cannot change signatures or unlock Automatic. Bad values are refused.
  perform set_config('request.jwt.claims', json_build_object('sub',o,'role','authenticated')::text, true); set local role authenticated;
  update public.businesses set place='Tampa' where id=ba; get diagnostics n=row_count; if n=1 then ok:=ok+1; else bad:=bad||E'\nowner cannot edit'; end if;
  foreach q in array array[
    format('update public.businesses set posting_mode=''automatic'' where id=%L',ba),
    'insert into public.businesses (name) values (''   '')',
    format('update public.businesses set link=''javascript:alert(1)'' where id=%L',ba),
    format('update public.posts set body=repeat(''x'',301) where business_id=%L',ba),
    format('insert into public.posts (week_id,business_id,position,body) values (%L,%L,2,''mixed'')',wa,bb),
    'delete from public.signatures','update public.signatures set signer_name=''x'''] loop
    begin execute q; bad:=bad||E'\nowner could: '||q; exception when check_violation or foreign_key_violation or insufficient_privilege then ok:=ok+1; end;
  end loop;
  delete from public.businesses where id=bb;
  select count(*) into n from public.signatures; if n=2 then ok:=ok+1; else bad:=bad||E'\nsignature lost with the business'; end if;
  select count(*) into n from public.weeks; if n=1 then ok:=ok+1; else bad:=bad||E'\nweeks left behind'; end if;
  reset role;
  raise exception 'RESULT passed=% failed=%', ok, case when bad='' then 'none' else bad end;
end $t$;
