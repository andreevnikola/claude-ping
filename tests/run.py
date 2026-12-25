import subprocess,json,os,re,time,shutil
from concurrent.futures import ThreadPoolExecutor
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); B=R+'/claude-ping'; T=os.environ.get('CLAUDE_PING_TEST_DIR') or __import__('tempfile').mkdtemp()
ON='echo "output volume:50, input volume:71, alert volume:100, output muted:false"'
FR='echo \'"CFBundleIdentifier"="%s"\''
Q='I have a question'; D='Done'; cases=[]
class C:
  def __init__(s,i):
    s.H=T+'/homes/%d'%i; os.makedirs(s.H); s.SP=s.H+'/spoken'; open(s.SP,'w').close()
    json.dump({'question_seconds':1,'done_seconds':3,'mode':'sound','sound_question_after':0,'sound_done_after':0},open(s.H+'/config.json','w'))
    s.rec('local_A',100); s.host='local_A'
    s.say=s.H+'/say.sh'; open(s.say,'w').write('#!/bin/sh\necho "$1" >> "%s"\n'%s.SP); os.chmod(s.say,0o755)
  def rec(s,name,focused,**k):
    d=s.H+'/app/x/y'; os.makedirs(d,exist_ok=True); json.dump(dict(sessionId=name,lastFocusedAt=focused,**k),open(d+'/'+name+'.json','w'))
  def ev(s,e,sid='A',vol=ON,raw=None,**k):
    env=dict(os.environ,CLAUDE_PING_HOME=s.H,CLAUDE_CODE_HOST_SESSION_ID=k.pop('host',s.host),CLAUDE_PING_APP_SESSIONS=s.H+'/app',CLAUDE_PING_BUDDY=T+'/buddy.py',CLAUDE_PING_SAY_CMD=s.say,CLAUDE_PING_VOLUME_CMD=vol,CLAUDE_PING_OUTPUT=getattr(s,'out','speakers'),CLAUDE_PING_NOW=getattr(s,'now','12:00'),CLAUDE_PING_FRONT_CMD=getattr(s,'front',FR%'com.apple.Safari'),**({'CLAUDE_PING_SET_VOLUME_CMD':s.setcmd} if hasattr(s,'setcmd') else {}))
    r=subprocess.run([B,'hook'],input=raw or json.dumps(dict(session_id=sid,hook_event_name=e,**k)),text=True,capture_output=True,env=env)
    assert (r.returncode,r.stdout,r.stderr)==(0,'',''),r
  def P(s,sid='A',prompt='hi',wait=0,**k): s.ev('UserPromptSubmit',sid,prompt=prompt,**k); time.sleep(wait)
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
t('two prompts, two questions',[Q,Q],L(1.3),A,W(1.5),L(1.3),A)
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
def after(c):
  end=time.time()+10
  while time.time()<end and (lambda l:l.count('alert starts')>len(re.findall(r'  (?:sound|alert)  +-',l)))(open(c.H+'/log').read()): time.sleep(.2)
  open(c.SP,'a').write('after@'+open(c.vf).read().strip()+'\n')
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
    json.dump({'question_seconds':1,'done_seconds':3,'mode':'sound','sound_question_after':qg,'sound_done_after':dg},open(c.H+'/config.json','w'))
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
# --- the buddy, played by a stand-in that notes when it is shown and leaves on command
open(T+'/buddy.py','w').write("""#!/usr/bin/python3 -IS
import os,sys,time,select
H=os.environ['CLAUDE_PING_HOME']; a=sys.argv; k=a[a.index('--kind')+1]
w=lambda s:open(H+'/spoken','a').write(s+'\\n')
if os.path.exists(H+'/crash'): sys.exit(3)
if os.path.exists(H+'/busy'): print('busy'); sys.exit(0)
print('shown',flush=True)
w('buddy '+k+((' '+a[-1]) if os.path.exists(H+'/args') else ''))
while True:
  if select.select([sys.stdin],[],[],.05)[0] and not os.read(0,9): w('poof'); print('closed'); break
  if os.path.exists(H+'/react'): word=open(H+'/react').read(); os.unlink(H+'/react'); w(word); print(word); break
"""); os.chmod(T+'/buddy.py',0o755)
def BD(bq=1,bd=1,sq=4,sd=4,mode='both'):
  def f(c):
    json.dump({'question_seconds':1,'done_seconds':3,'mode':mode,'buddy_question_after':bq,'buddy_done_after':bd,'sound_question_after':sq,'sound_done_after':sd},open(c.H+'/config.json','w'))
    c.front='cat "%s/front"'%c.H; look('com.apple.Safari')(c); c.buddy=True
  return f
def do(w): return lambda c:(open(c.H+'/react.t','w').write(w),os.replace(c.H+'/react.t',c.H+'/react'))
def touch(n): return lambda c:open(c.H+'/'+n,'w').close()
def REC(n,f): return lambda c:c.rec(n,f)
OPEN=[look(CB)]
t('buddy: question, then sound, then stays',['buddy question','mark',Q,'mark'],BD(),L(1.3),A,W(2.5),MARK,W(6),MARK)
t('buddy: done after its delay',['mark','buddy done'],BD(bd=3,mode='buddy'),L(3.3),X,W(1.8),MARK,W(3))
t('buddy: click cancels the sound',['buddy question','clicked'],BD(),L(1.3),A,W(2.3),do('clicked'),W(4))
t('buddy: right-click cancels the sound',['buddy done','dismissed'],BD(),L(3.3),X,W(2.3),do('dismissed'),W(4))
t('buddy: opening the session closes it',['buddy question','poof'],BD(),L(1.3),A,W(2.3),*OPEN,W(4))
t('buddy: opened before it was due',[],BD(bq=3),L(1.3),A,W(1),*OPEN,W(1.5),look('com.apple.Safari'),W(4))
t('Claude in front, other session: alerts',['buddy question',Q],BD(),REC('local_B',200),look(CB),L(1.3),A,W(6))
t('Claude in front, this session: silent',[],BD(),REC('local_B',50),look(CB),L(1.3),A,W(6))
t('other session, then switch to this one',['buddy question','poof'],BD(),REC('local_B',200),look(CB),L(1.3),A,W(2.3),REC('local_A',300),W(4))
t('Claude in front, records unreadable: silent',[],BD(),lambda c:shutil.rmtree(c.H+'/app'),look(CB),L(1.3),A,W(6))
t('buddy: answering closes it',['buddy question','poof'],BD(),L(1.3),A,W(2.3),lambda c:c.ev('PostToolUse',tool_name='AskUserQuestion'),W(4))
t('buddy: new prompt closes it',['buddy done','poof'],BD(),L(3.3),X,W(2.3),L(4))
t('buddy: off closes it',['buddy question','poof'],BD(),L(1.3),A,W(2.3),lambda c:c.off(),W(4))
t('mode buddy: no sound',['buddy question'],BD(mode='buddy'),L(1.3),A,W(6))
t('mode sound: no buddy',[Q],BD(mode='sound'),L(1.3),A,W(6))
t('quiet hours: buddy only',['buddy question'],BD(),E(now='03:00'),L(1.3),A,W(6))
t('muted: buddy only',['buddy question'],BD(),L(1.3),lambda c:c.ask(vol=ON.replace('false','true')),W(6))
t('buddy crashes: sound still plays',[Q],BD(),touch('crash'),L(1.3),A,W(6))
t('task under the limit: nothing',[],BD(),L(.2),A,W(5))
t('one at a time, question before done',['buddy done','clicked','buddy question','clicked','buddy done','clicked'],BD(mode='buddy'),
  lambda c:[c.rec('local_'+x,1) for x in 'BC'],*[(lambda x:lambda c:c.P(x,host='local_'+x))(x) for x in 'ABC'],W(3.3),
  S('a',sid='A'),W(2.2),S('b',sid='B',host='local_B'),W(.5),S('c?',sid='C',host='local_C'),W(3),do('clicked'),W(2.5),do('clicked'),W(2.5),do('clicked'),W(1))
t('link opens this session',['buddy question claude://code/continue?session=local_A'],BD(mode='buddy'),touch('args'),L(1.3),A,W(3))
t('session id found without the variable',['buddy question claude://code/continue?session=local_Z'],BD(mode='buddy'),touch('args'),E(host=''),lambda c:c.rec('local_Z',1,cliSessionId='A'),L(1.3),A,W(3))
TM='com.apple.Terminal'
t('terminal session: click leads to the terminal',['buddy question '+TM],BD(mode='buddy'),touch('args'),E(host=''),look(TM),L(1.3),look(CB),A,W(3))
t('terminal session: looking at the terminal',[],BD(),E(host=''),look(TM),L(1.3),A,W(6))
def forget(c):
  p=c.H+'/sessions/A.json'; d=json.load(open(p)); d.pop('app',None); d.pop('terminal',None); json.dump(d,open(p,'w'))
t('prompt from an older version, looking at it: silent',[],BD(),look(CB),L(1.3),forget,A,W(6))
# --- plans, background work, several buddies
def plan(c):  # what a turn that works through a plan looks like from the outside
  for n in range(4):
    c.ev('PreToolUse',tool_name='mcp__ccd_turn__update_plan',tool_input={'advance':True})
    c.ev('PostToolUse',tool_name='Bash',tool_input={}); c.ev('TaskCompleted',task_id=str(n)); c.ev('SubagentStop',agent_id='x')
    c.ev('Stop',agent_id='x',last_assistant_message='step done'); time.sleep(.2)
SH=lambda *ids:[{'id':i,'type':'shell','status':'running'} for i in ids]
WAKE=lambda c:c.P(prompt='<task-notification>x')
t('plan steps: no done until the turn ends',['mark','buddy done'],BD(mode='buddy'),L(3.3),plan,W(3),MARK,X,W(2.5))
t('plan steps: nothing else is said',['buddy done','clicked'],BD(mode='buddy'),L(3.3),plan,X,W(2.3),do('clicked'),W(3))
t('background steps: done once, then when all is finished',['buddy done','clicked','mark','buddy done'],BD(mode='buddy'),L(3.3),S('started',background_tasks=SH('a','b')),W(2.3),do('clicked'),W(1.2),WAKE,S('a ok',background_tasks=SH('b')),W(2.5),MARK,WAKE,S('all ok'),W(2.5))
t('dev server from before does not count',['buddy done','clicked','buddy done'],BD(mode='buddy'),L(.1),S('up',background_tasks=SH('srv')),L(3.3),S('one',background_tasks=SH('srv')),W(2.3),do('clicked'),W(1.2),WAKE,S('two',background_tasks=SH('srv')),W(2.5))
t('preview on screen: waits, then shows',['mark','buddy question'],BD(mode='buddy'),touch('busy'),L(1.3),A,W(3),MARK,lambda c:os.unlink(c.H+'/busy'),W(2.5))
t('same session asks again: replaces the buddy',['buddy question','poof','buddy question'],BD(mode='buddy'),L(1.3),A,W(6),A,W(3))
t('sound waits for its time while the buddy is visible',['buddy question','mark',Q],BD(sq=6),L(1.3),A,W(5),MARK,W(3))
t('done: buddy visible, sound plays',['buddy done',D],BD(),L(3.3),X,W(6))
t('away before the sound: no sound',['buddy question','away'],BD(),L(1.3),A,W(2.3),do('away'),W(4))
def go(i):
  name,want,steps=cases[i]; c=C(i)
  try:
    for f in steps: f(c)
    if getattr(c,'buddy',0):
      late=time.time()+8
      while time.time()<late and len(open(c.SP).read().split('\n'))-1<len(want): time.sleep(.2)
      time.sleep(.7)
    end=time.time()+(0 if getattr(c,'buddy',0) else 10)
    while time.time()<end:
      time.sleep(.5)
      try: l=open(c.H+'/log').read()
      except OSError: break
      if l.count('alert starts')<=len(re.findall(r'  (?:sound|alert)  +-',l)): break
    else:
      if not getattr(c,'buddy',0): raise Exception('sound never resolved')
    time.sleep(.3); got=open(c.SP).read().split('\n')[:-1]; c.off()
  except Exception as e: got=repr(e)
  return ('PASS' if got==want else 'FAIL'),name,got
if os.path.isdir('homes'): shutil.rmtree('homes')
t0=time.time()
with ThreadPoolExecutor(12) as ex: R=list(ex.map(go,range(len(cases))))
for r in R: print(*r)
time.sleep(3); left=subprocess.run(['pgrep','-f',T+'/buddy.py'],capture_output=True,text=True).stdout.split(); print('leftover processes:',len(left))
print(sum(r[0]=='PASS' for r in R),'/',len(R),'passed in %.0fs'%(time.time()-t0))
