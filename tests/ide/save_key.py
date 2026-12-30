r"""Ctrl+S saves the unit and its form together, whichever of the two is in front (it did nothing when only the one
behind was changed). The keys are posted to the IDE's window with the keyboard state of its thread: nothing is typed on
the user's screen. Run it on a desktop of its own; a project made in out\savekey.
  python -I save_key.py <bin folder>"""
import ctypes, json, os, shutil, subprocess, sys, time
from ctypes import wintypes as w
u=ctypes.WinDLL('user32'); k=ctypes.WinDLL('kernel32')
b=os.path.abspath(sys.argv[1]); root=os.path.dirname(b); out=root+r'\out\savekey'
failed=0
def check(name,ok,said=''):
    global failed
    failed+=not ok; print('ok  ' if ok else 'FAIL',name,said)
shutil.rmtree(out,ignore_errors=True); os.makedirs(out+r'\p'); os.makedirs(out+r'\appdata')
P=out+r'\p'
def put(n,t): open(P+'\\'+n,'w',encoding='utf-8',newline='\r\n').write(t)
put('Project1.lumiproj','{ "main": "Project1.fpr", "paths": ["."] }\n')
put('Project1.fpr','program Project1;\n\n{$APPTYPE GUI}\n\nuses\n  Vcl.Forms, Form1;\n\nbegin\n  Application.Initialize;\n  Application.CreateForm(TForm1, Form1Instance);\n  Application.Run;\nend.\n')
put('Form1.pas','unit Form1;\n\ninterface\n\nuses\n  Classes, Vcl.Forms, Vcl.Panel;\n\ntype\n  TForm1 = class(TForm)\n    Panel1: TPanel;\n  end;\n\nvar\n  Form1Instance: TForm1;\n\nimplementation\n\n{$R *.form}\n\nend.\n')
put('Form1.form','format 1\n\nform Form1: TForm1 {\n  Height = 480\n  Caption = "Form1"\n  Panel1: TPanel {\n    Bounds = (40, 60, 560, 316)\n    Caption = "Panel1"\n  }\n}\n')
env=dict(os.environ); env['PATH']=b+';'+env['PATH']; env['LOCALAPPDATA']=out+r'\appdata'
env['LUMI_INPUT_TRACE']=out+r'\input.log'
proc=subprocess.Popen([b+r'\lumiStudio.exe',P],cwd=root,env=env)
def call(*a):
    r=subprocess.run([b+r'\lumi.exe','ide','call',*a],env=env,capture_output=True,text=True,encoding='utf-8',timeout=40)
    try: v=json.loads(r.stdout)
    except ValueError: return (r.stdout+r.stderr)[:300]
    return v.get('result',v) if isinstance(v,dict) else v
def main():
    f=[]
    @ctypes.WINFUNCTYPE(w.BOOL,w.HWND,w.LPARAM)
    def cb(h,l):
        p=w.DWORD(); u.GetWindowThreadProcessId(h,ctypes.byref(p)); t=ctypes.create_unicode_buffer(128); u.GetWindowTextW(h,t,128)
        if p.value==proc.pid and u.IsWindowVisible(h) and 'lumiStudio' in t.value: f.append(h)
        return True
    u.EnumWindows(cb,0); return f[0] if f else None
def keyto(h,vk,ctrl=False,char=None):
    tid=u.GetWindowThreadProcessId(h,None); me=k.GetCurrentThreadId(); u.AttachThreadInput(me,tid,True)
    st=(ctypes.c_ubyte*256)(); 
    if ctrl: st[0x11]=0x80; st[0xA2]=0x80
    u.SetKeyboardState(st)
    if char: u.PostMessageW(h,0x102,ord(char),1)
    else: u.PostMessageW(h,0x100,vk,1); u.PostMessageW(h,0x101,vk,0xC0000001)
    time.sleep(.3); u.SetKeyboardState((ctypes.c_ubyte*256)()); u.AttachThreadInput(me,tid,False)
def disk(n): return open(P+'\\'+n,encoding='utf-8-sig').read()
try:
    h=None
    for _ in range(60):
        time.sleep(.5); h=main()
        if h and isinstance(call('editor.caret'),(dict,str)): break
    time.sleep(1.5)
    def focus(): 
        g=u.GetForegroundWindow(); u.SetForegroundWindow(h); u.SetFocus(h)
    U=P+r'\Form1.pas'
    call('ide.openFile',json.dumps({'path':U})); time.sleep(1); focus()
    st=lambda: call('editor.text',json.dumps({'path':U}))
    head=lambda: repr(disk('Form1.pas')[:14])
    call('view.toggleFormUnit'); time.sleep(.6); call('view.toggleFormUnit'); time.sleep(.6); focus()
    top=lambda: call('editor.setCaret',json.dumps({'path':U,'line':1,'column':1}))
    top()
    for c in '//a': keyto(h,0,char=c)
    keyto(h,0x53,True); check('typed code',disk('Form1.pas').startswith('//a'),head())
    for _ in range(4): keyto(h,0x5A,True)
    keyto(h,0x53,True); check('code undone after a save',disk('Form1.pas').startswith('unit'),head())
    # it brings the form to the front; the code again, and the key there
    call('form.setBounds',json.dumps({'path':P+r'\Form1.form','name':'Panel1','left':8,'top':8,'width':200,'height':100}))
    call('view.toggleFormUnit'); time.sleep(.8); focus()
    keyto(h,0x53,True); check('form changed, its code in front','560' not in disk('Form1.form'))
    top(); keyto(h,0,char='/'); keyto(h,0,char='/')
    call('view.toggleFormUnit'); time.sleep(.8); focus()
    keyto(h,0x53,True); check('code changed, its form in front',disk('Form1.pas').startswith('//'),head())
finally:
    proc.kill()
sys.exit(1 if failed else 0)
