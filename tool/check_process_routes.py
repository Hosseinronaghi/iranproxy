"""Verify process-based selection on a native runner with loopback traffic only."""
import json
from pathlib import Path
import socket
import socketserver
import subprocess
import sys
import threading
import time

class Endpoint(socketserver.StreamRequestHandler):
    def handle(self):
        self.connection.settimeout(4)
        line = self.rfile.readline()
        if not line:
            return
        while self.rfile.readline().strip():
            pass
        if line.startswith(b'CONNECT '):
            self.wfile.write(b'HTTP/1.1 200 Connection established\r\n\r\n')
            if not self.rfile.readline().startswith(b'GET '):
                return
            while self.rfile.readline().strip():
                pass
        self.wfile.write(b'HTTP/1.1 200 OK\r\nConnection: close\r\nContent-Length: 1\r\n\r\n'+self.server.value)

def test(executable):
    local='127.0.0.1'
    curl='curl.exe' if sys.platform=='win32' else 'curl'
    with socketserver.ThreadingTCPServer((local,0),Endpoint) as dest, socketserver.ThreadingTCPServer((local,0),Endpoint) as hop:
        for host, value in [(dest,b'D'),(hop,b'P')]:
            host.value=value
            threading.Thread(target=host.serve_forever,daemon=True).start()
        for only, name, want in [(False,curl,b'D'), (False,'unrelated.invalid',b'P'), (True,curl,b'P'),(True,'unrelated.invalid',b'D')]:
            with socket.socket() as probe:
                probe.bind((local,0))
                port=probe.getsockname()[1]
            rules=[{'process_name':[name],'outbound':'proxy' if only else 'direct'}]
            if only:
                rules += [{'process_path_regex':['.+'],'outbound':'direct'},{'action':'reject'}]
            config={
                'log':{'level':'info'},
                'inbounds':[{'type':'mixed','listen':local,'listen_port':port}],
                'outbounds':[{'type':'http','server':local,'server_port':hop.server_address[1],'tag':'proxy'},{'type':'direct','tag':'direct'}],
                'route':{'final':'proxy','rules':rules}
            }
            with subprocess.Popen([str(executable),'run','-c','stdin'],stdin=subprocess.PIPE) as core:
                try:
                    core.stdin.write(json.dumps(config).encode())
                    core.stdin.close()
                    for _ in range(75):
                        if core.poll() is not None:
                            raise RuntimeError('Core stopped')
                        try:
                            with socket.create_connection((local,port),timeout=.25):
                                break
                        except OSError:
                            time.sleep(.1)
                    actual=subprocess.check_output([curl,'-q','-fsS','--noproxy','','--max-time','6',
                        '--proxy',f'socks5h://{local}:{port}',f'http://{local}:{dest.server_address[1]}/'])
                    if actual!=want:
                        raise ValueError(f'only={only} name={name} expected {want!r} got {actual!r}')
                    print(f'PASS per-app only={only} name={name} result={actual!r}',flush=True)
                finally:
                    if core.poll() is None:
                        core.terminate()
                    core.wait(timeout=8)
        hop.shutdown()
        dest.shutdown()

if __name__=='__main__':
    test(Path(sys.argv[1]).resolve())
