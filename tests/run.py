import subprocess,json,os,time,shutil
from concurrent.futures import ThreadPoolExecutor
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); B=R+'/claude-ping'; T=os.environ.get('CLAUDE_PING_TEST_DIR') or __import__('tempfile').mkdtemp()
ON='echo "output volume:50, input volume:71, alert volume:100, output muted:false"'
FR='echo \'"CFBundleIdentifier"="%s"\''
Q='I have a question'; D='Done'; cases=[]
class C:
  def __init__(s,i):
    s.H=T+'/homes/%d'%i; os.makedirs(s.H); s.SP=s.H+'/spoken'; open(s.SP,'w').close()
    json.dump({'question_seconds':1,'done_seconds':3,'question_grace_seconds':0,'done_grace_seconds':0},open(s.H+'/config.json','w'))
    s.say=s.H+'/say.sh'; open(s.say,'w').write('#!/bin/sh\necho "$1" >> "%s"\n'%s.SP); os.chmod(s.say,0o755)
  def ev(s,e,sid='A',vol=ON,raw=None,**k):
    env=dict(os.environ,CLAUDE_PING_HOME=s.H,CLAUDE_PING_SAY_CMD=s.say,CLAUDE_PING_VOLUME_CMD=vol,CLAUDE_PING_OUTPUT=getattr(s,'out','speakers'),CLAUDE_PING_NOW=getattr(s,'now','12:00'),CLAUDE_PING_FRONT_CMD=getattr(s,'front',FR%'com.apple.Safari'),**({'CLAUDE_PING_SET_VOLUME_CMD':s.setcmd} if hasattr(s,'setcmd') else {}))
    r=subprocess.run([B,'hook'],input=raw or json.dumps(dict(session_id=sid,hook_event_name=e,**k)),text=True,capture_output=True,env=env)
    assert (r.returncode,r.stdout,r.stderr)==(0,'',''),r
  def P(s,sid='A',prompt='hi',wait=0): s.ev('UserPromptSubmit',sid,prompt=prompt); time.sleep(wait)
  def ask(s,**k): s.ev('PreToolUse',tool_name='AskUserQuestion',tool_input={},**k)
  def stop(s,m='All finished.',**k): s.ev('Stop',last_assistant_message=m,**k)
  def note(s,t='permission_prompt'): s.ev('Notification',notification_type=t)
  def perm(s,**k): s.ev('PermissionRequest',tool_name='Bash',**k)
  def box(s,**i): s.ev('PreToolUse',tool_name='mcp__ccd_turn__wrap_up',tool_input=i)
  def off(s): open(s.H+'/off','w').close()
def t(name,want,*steps): cases.append((name,want,steps))
L=lambda w:(lambda c:c.P(wait=w)); W=lambda w:(lambda c:time.sleep(w))
A=lambda c:c.ask(); N=lambda c:c.note(); X=lambda c:c.stop()
def S(m,**k): return lambda c:c.stop(m,**k)
t('question under limit',[],L(0),A)
t('question over limit',[Q],L(1.3),A)
t('done under limit',[],L(1.3),X)
t('done over limit',[D],L(3.3),X)
t('same stop twice',[D],L(3.3),X,X)
t('text question, no Done',[Q],L(1.3),S('Built it.\n\n**Shall I deploy?**'))
t('text question + options, past done limit',[Q],L(3.3),S('Which one?\n\n1. A\n2. B'))
t('two prompts, two questions',[Q,Q],L(1.3),A,L(1.3),A)
t('rhetorical question mid-text',[D],L(3.3),S('Why did it fail? The token expired. Fixed.'))
t('stop hook continuation',[D],L(3.3),S('ok'),S('ok again',stop_hook_active=True))
t('app question box',[Q],L(3.3),lambda c:c.box(ask='Which?'),X)
t('app box without question',[D],L(3.3),lambda c:c.box(recap='x'),X)
t('permission pending, notified twice',[Q],L(1.3),lambda c:c.perm(),W(5),N,N)
t('permission asked under limit, notified over',[],L(0),lambda c:c.perm(),W(5),N)
t('subagent permission',[],L(1.3),lambda c:c.perm(agent_id='x'),W(5),N)
t('ask tool + its notification',[Q],L(1.3),A,W(5.2),N)
t('permission notification without request',[Q],L(1.3),N)
t('MCP form',[Q],L(1.3),lambda c:c.note('elicitation_dialog'))
t('subagent ask/stop',[],L(3.3),lambda c:c.ask(agent_id='x'),lambda c:c.stop(agent_id='x'))
t('paused for subagent, then finished',[D],L(3.3),S('waiting',background_tasks=[{'type':'subagent','status':'running'}]),lambda c:c.P(prompt='<task-notification>x'),S('now finished'))
t('paused for subagent',[],L(3.3),S('waiting',background_tasks=[{'type':'subagent','status':'running'}]))
t('off',[],L(3.3),lambda c:c.off(),X,A)
for nm,v in [('muted',ON.replace('false','true')),('volume 0',ON.replace('volume:50','volume:0')),('unknown volume',ON.replace('volume:50','volume:missing value')),('osascript fails','exit 1')]:
  t(nm,[],L(3.3),S('x',vol=v))
t('two sessions: A over, B under',[D],lambda c:c.P('A',wait=2.3),lambda c:c.P('B',wait=1.2),S('a',sid='A'),S('b',sid='B'))
t('two sessions both over',[D,D],lambda c:c.P('A'),lambda c:c.P('B',wait=3.3),S('a',sid='A'),S('b',sid='B'))
t('session without timer',[],S('x',sid='never'))
t('bad input',[],lambda c:c.ev('',raw='not json'),lambda c:c.ev('',raw='{}'),S('x',sid='../../x'))
def fake(c,v,setter=True):
  vf=c.H+'/vol'; open(vf,'w').write(str(v)); c.vf=vf
  open(c.H+'/set.sh','w').write('#!/bin/sh\necho $1 > "%s"\n'%vf); os.chmod(c.H+'/set.sh',0o755)
  open(c.say,'w').write('#!/bin/sh\necho "$1@$(cat "%s")" >> "%s"\n'%(vf,c.SP))
  c.setcmd=c.H+'/set.sh'
  c.vol='echo "output volume:$(cat \'%s\'), output muted:false"'%vf
def VS(c): c.stop(vol=c.vol)
def after(c): time.sleep(1.5); open(c.SP,'a').write('after@'+open(c.vf).read().strip()+'\n')
t('volume raised to 100 then restored',['Done@56','after@30'],lambda c:fake(c,30),L(3.3),VS,after)
t('two at once, volume still restored',['Done@56','Done@56','after@30'],lambda c:fake(c,30),lambda c:c.P('A'),lambda c:c.P('B',wait=3.3),lambda c:c.stop(sid='A',vol=c.vol),lambda c:c.stop(sid='B',vol=c.vol),after)
t('volume 0 not raised',['after@0'],lambda c:fake(c,0),L(3.3),VS,after)
def F(v): return lambda c:setattr(c,'front',v)
CL=FR%'com.anthropic.claudefordesktop'
t('Claude in front: done silent',[],F(CL),L(3.3),X)
t('Claude in front: question silent',[],F(CL),L(1.3),A)
t('switched away before turn end',[D],F(CL),L(3.3),F(FR%'com.google.Chrome'),X)
t('front app unknown: speaks',[D],F('exit 1'),L(3.3),X)
# grace: front app is read from a file so it can change while the sound is waiting
def G(qg,dg):
  def f(c):
    json.dump({'question_seconds':1,'done_seconds':3,'question_grace_seconds':qg,'done_grace_seconds':dg},open(c.H+'/config.json','w'))
    c.front='cat "%s/front"'%c.H; look('com.apple.Safari')(c)
  return f
def look(a): return lambda c:open(c.H+'/front','w').write('"CFBundleIdentifier"="%s"'%a)
CB='com.anthropic.claudefordesktop'
def MARK(c): open(c.SP,'a').write('mark\n')
t('grace: question waits, then speaks',['mark',Q],G(4,8),L(1.3),A,W(2.5),MARK,W(2.5))
t('grace: done waits its own longer time',['mark',D],G(1,5),L(3.3),X,W(3.5),MARK,W(2.5))
t('grace: look then leave cancels question',[],G(5,9),L(1.3),A,W(1),look(CB),W(2),look('com.apple.Safari'),W(3))
t('grace: look cancels done',[],G(1,5),L(3.3),X,W(1),look(CB),W(2),look('com.apple.Safari'),W(3))
t('grace: answered elsewhere cancels',[],G(4,8),L(1.3),A,W(1),lambda c:c.ev('PostToolUse',tool_name='AskUserQuestion'),W(4))
t('grace: new prompt cancels done',[],G(1,4),L(3.3),X,W(1),L(4))
t('grace: Claude resumes, one Done',[D],G(1,4),L(3.3),X,W(1),lambda c:c.P(prompt='<task-notification>x'),W(1),S('really finished'),W(5))
t('grace: same-question notification does not cancel or repeat',[Q],G(8,9),L(1.3),A,W(6),N,W(3))
t('grace: other session does not cancel',[Q],G(3,9),L(1.3),A,W(1),lambda c:c.P('B',wait=3))
t('grace: approval counted from the request',['mark',Q],G(8,9),L(1.3),lambda c:c.perm(),W(6),N,W(.5),MARK,W(2))
t('grace: turned off while waiting',[],G(3,9),L(1.3),A,lambda c:c.off(),W(3))
def E(**k): return lambda c:c.__dict__.update(k)
def vol(name,v,out,want): t('volume '+name,['Done@%d'%want,'after@%d'%v],lambda c:fake(c,v),E(out=out),L(3.3),VS,after)
vol('speakers 5: floor 31',5,'speakers',31); vol('speakers 1: floor 30',1,'speakers',30); vol('speakers 90: capped',90,'speakers',100)
vol('headphones 50: one bar',50,'headphones',56); vol('headphones 5: no floor',5,'headphones',11); vol('headphones 98',98,'headphones',100)
for now,want in [('22:29',[D]),('22:30',[]),('23:59',[]),('00:00',[]),('05:59',[]),('06:00',[D])]:
  t('quiet hours '+now,want,E(now=now),L(3.3),X)
t('quiet hours question',[],E(now='03:00'),L(1.3),A)
t('quiet hours + headphones plays',[D],E(now='03:00',out='headphones'),L(3.3),X)
t('quiet hours + headphones + muted',[],E(now='03:00',out='headphones'),L(3.3),S('x',vol=ON.replace('false','true')))
t('quiet hours start during grace',[],G(1,3),E(now='22:30'),L(3.3),X)
def go(i):
  name,want,steps=cases[i]; c=C(i)
  try:
    for f in steps: f(c)
    end=time.time()+10
    while time.time()<end:
      time.sleep(.5)
      try: l=open(c.H+'/log').read()
      except OSError: break
      if l.count('sound in ')<=l.count('  speech  '): break
    else: raise Exception('sound never resolved')
    time.sleep(.3); got=open(c.SP).read().split('\n')[:-1]
  except Exception as e: got=repr(e)
  return ('PASS' if got==want else 'FAIL'),name,got
if os.path.isdir('homes'): shutil.rmtree('homes')
t0=time.time()
with ThreadPoolExecutor(9) as ex: R=list(ex.map(go,range(len(cases))))
for r in R: print(*r)
print(sum(r[0]=='PASS' for r in R),'/',len(R),'passed in %.0fs'%(time.time()-t0))
