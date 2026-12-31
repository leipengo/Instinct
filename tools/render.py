"""Shared local interface. Inline the exact assets with a digest-based CSP."""
from pathlib import Path
from hashlib import sha256
import base64,re,sys
root=Path(__file__).resolve().parents[1]
def encode(raw):
    return base64.b64encode(raw).decode('ascii')
def digest(text):
    return encode(sha256(text.encode('utf-8')).digest())
def html(mode):
    if mode not in ['mac','windows','lite']:raise ValueError('Unsupported mode')
    def read(name):return (root/'web'/name).read_text(encoding='utf-8')
    notice=(root/'LICENSE').read_text(encoding='utf-8').strip()
    if '--' in notice:raise ValueError('Invalid HTML comment in license')
    body=read('index.html').replace('__LICENSE__',notice)
    css=read('glass.css').rstrip()
    import json
    examples=json.dumps(json.loads(read('examples.json')),ensure_ascii=False,separators=(',',':')).replace('<','\\u003c')
    js="const examples="+examples+";\n"+read("card.js")+'\n'
    if mode=='lite':
        body=body[:body.index(' <section id="choose"')]+body[body.index(' <section id="offer"'):]
        body=body[:body.index(' <section id="working"')]+body[body.index(' <section id="ended"'):]
        js+=read('lite.js')
    else:
        body=body[:body.index('<div id="replayDock"')]+body[body.index('<script>__SCRIPT__'):]
        body=body[:body.index(' <section id="ended"')]+body[body.index(' <div role="alert"'):]
        body=re.sub(r'  <(?:button id="liteClient"|div id="(?:liteClients|noLaunch)").*?\n','',body)
        js+=read('core.js')+'\n'+read('app.js')
    icon=encode((root/'assets/mark.png').read_bytes())
    body=body.replace('__IMAGE__',icon).replace('__APP__',mode)
    return (body.replace('__STYLE_HASH__',digest(css)).replace('__SCRIPT_HASH__',digest(js))
            .replace('__STYLE__',css).replace('__SCRIPT__',js))
def build(mode,file):
    file=Path(file);file.parent.mkdir(parents=True,exist_ok=True)
    file.write_bytes(html(mode).encode('utf8'))
    print(file.name,file.stat().st_size)
if __name__=='__main__':
    build(*sys.argv[1:])
