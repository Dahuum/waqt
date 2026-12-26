"""Explicitly authorized integration test. Never sends mail. Creates and removes two test users."""
import sys, uuid, secrets, requests
from dotenv import dotenv_values

if sys.argv[1:] != ['--approved-temporary-accounts'] or not __debug__:
    raise SystemExit('Requires approval for temporary accounts and enabled assertions')
root = 'https://mcgwisezjbrjlpealmxa.supabase.co'
public = 'sb_publishable_KQpYlMU2XmzPyHAXy_8mbw_BtfOJRKy'
admin = dotenv_values('.env', interpolate=False)['SUPABASE_SECRET_KEY']
def call(method, path, token=None, body=None, privileged=False, codes=(200,201,204)):
    headers = {'apikey':admin if privileged else public, 'Prefer':'return=representation'}
    if token: headers['Authorization']='Bearer '+token
    r=requests.request(method,root+path,json=body,headers=headers,timeout=20,allow_redirects=False)
    if r.status_code not in codes:
        raise RuntimeError((method,path.split('?')[0],r.status_code))
    return r.json() if r.content and r.status_code != 404 else None

users={}
profiles='/rest/v1/awdah_profiles'
backups='/rest/v1/awdah_review_backups'
auth='/auth/v1/admin/users'
try:
    for i in range(2):
        credentials={'email':f'awdah-{uuid.uuid4().hex}@example.com','password':secrets.token_urlsafe(36)}
        uid=call('POST',auth,body=dict(credentials,email_confirm=True),privileged=True)['id']
        users[uid]=None
        session=call('POST','/auth/v1/token?grant_type=password',body=credentials)
        users[uid]=token=session['access_token']
        assert session['user']['id']==uid
        call('POST',profiles,token,dict(display_name=f'Test {i}'))
        progress=dict(spots=list(range(i+1,481,8)),samples={},reviews={},heard={},bookmarks={})
        row=call('POST',backups,token,dict(progress=progress))[0]
        url=backups+'?revision=eq.'+row['revision']
        progress['readingPlace']=i+1
        updated=call('PATCH',url,token,dict(progress=progress))[0]
        assert updated['revision']!=row['revision']
        assert call('PATCH',url,token,dict(progress=progress))==[]
        refreshed=call('POST','/auth/v1/token?grant_type=refresh_token',body=dict(refresh_token=session['refresh_token']))
        users[uid]=refreshed['access_token']
        assert call('GET',backups,users[uid])[0]['progress']==progress
    for uid, token in users.items():
        other=next(u for u in users if u!=uid)
        for table in [profiles,backups]:
            assert [x['owner_id'] for x in call('GET',table,token)]==[uid]
            assert call('GET',table+'?owner_id=eq.'+other,token)==[]
        assert call('PATCH',profiles+'?owner_id=eq.'+other,token,dict(display_name='Blocked'))==[]
        assert call('DELETE',backups+'?owner_id=eq.'+other,token)==[]
    print('Login, refresh, readback, stale writes and two-owner isolation passed')
finally:
    failures=[]
    for uid,token in users.items():
        try:
            if token: call('POST','/functions/v1/delete-account',token,codes=(204,))
            else: failures.append('incomplete session')
        except Exception as e: failures.append(str(e))
        try:
            if call('GET',auth+'/'+uid,privileged=True,codes=(200,404)):
                call('DELETE',auth+'/'+uid,privileged=True)
                failures.append('needed admin cleanup')
            call('GET',auth+'/'+uid,privileged=True,codes=(404,))
            for table in [profiles,backups]:
                assert call('GET',table+'?owner_id=eq.'+uid,privileged=True)==[]
            print('Temporary user and associated rows confirmed absent')
        except Exception: failures.append('verify cleanup for '+uid)
    if failures: raise RuntimeError(failures)
