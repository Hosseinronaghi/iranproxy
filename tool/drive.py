"""Instrument only a disposable GitHub Actions emulator with a synthetic account."""
import os,subprocess as sp,time,re,pathlib,xml.etree.ElementTree as ET
def adb(*args,check=True):
    return sp.run([os.environ['ANDROID_HOME']+'/platform-tools/adb','-s','emulator-5554',*args],capture_output=True,timeout=24,check=check).stdout
assert os.environ['RUNNER_ENVIRONMENT']=='github-hosted' and adb('shell','getprop','ro.kernel.qemu').strip()==b'1'
root=pathlib.Path('images')
root.mkdir(exist_ok=True)
edition=os.environ.get('EDITION','Lite')
def screen(k):
    (root/(edition+k+'.png')).write_bytes(adb('exec-out','screencap','-p'))
def tap(x,y):
    print('tap',x,y,flush=True)
    adb('shell','input','tap',str(x),str(y))
    time.sleep(1.7)
def inspect(k):
    screen(k)
    for i in range(2):
        adb('shell','uiautomator','dump','/sdcard/ip.xml',check=False)
        try:
            xml=ET.fromstring(adb('shell','cat','/sdcard/ip.xml',check=False))
        except Exception:continue
        row=[]
        for n in xml.iter('node'):
            text=(n.get('content-desc','') or n.get('text','')).strip()
            b=list(map(int,re.findall('[0-9]+',n.get('bounds',''))))
            if len(b)==4 and text:
                row.append((text[:60],(b[0]+b[2])//2,(b[1]+b[3])//2,n.get('clickable')))
        if len(row)>2:break
        time.sleep(1)
    print(k,row[:24],flush=True)
    return row
def click(k,names,fallback,nav=False):
    row=inspect(k)
    options=[r for r in row if any(t in r[0] for t in names)]
    if not nav:options=[r for r in options if r[2]<1950]
    options.sort(key=lambda r:(r[3]!='true',abs(r[2]-fallback[1])))
    tap(*(options[0][1:3] if options else fallback))
time.sleep(9)
if b"iranproxy" not in adb("shell","dumpsys","activity","top",check=False): raise ValueError("application not active")
click('a',['افزودن سرور','Add a server'],(540,583))
screen('b')
adb('shell','input','text','ssh://apptest:labpass@127.0.0.1:31485')
time.sleep(1)
click('c',['تأیید','OK'],(257,922))
time.sleep(3)
click('d',['اتصال','Connect'],(965,2115),True)
click('e',['اتصال','Connect'],(540,583))
time.sleep(3)
click('f',['ادامه','Continue'],(253,1370))
time.sleep(4)
inspect('g')
