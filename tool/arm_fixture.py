"""Ephemeral loopback test endpoints. No shell, no user data, no arbitrary egress."""
import asyncio,asyncssh,ipaddress
public={'one.one.one.one','1.1.1.1','1.0.0.1','2606:4700:4700::1111','2606:4700:4700::1001','8.8.8.8','8.8.4.4','dns.google','2001:4860:4860::8888','2001:4860:4860::8844'}
def v4(host):
    return {'2606:4700:4700::1111':'1.1.1.1','2606:4700:4700::1001':'1.0.0.1','2001:4860:4860::8888':'8.8.8.8','2001:4860:4860::8844':'8.8.4.4'}.get(host,host)
async def serve(reader,writer):
    writer.write(b'iranproxy-vpn-verified\n')
    await writer.drain()
    await asyncio.sleep(.2)
    writer.close()
class TestServer(asyncssh.SSHServer):
    def connection_made(self,conn):self.conn=conn
    def password_auth_supported(self): return True
    def validate_password(self,user,pwd): return user=='apptest' and pwd=='labpass'
    def connection_requested(self,host,port,*args):
        if host in ('192.0.2.1','iranproxy.test') and port==31486:
            print('QA TCP transfer',host,flush=True)
            return serve
        if host in public and port==443:
            print('QA SSH TLS',host,flush=True)
            return self.conn.forward_connection(v4(host),443)
        return False
class FirstHop(TestServer):
    def connection_requested(self,host,port,*args):
        return host=='127.0.0.1' and port==31485
async def pump(r,w):
    try:
        while chunk:=await r.read(65536):
            w.write(chunk)
            await w.drain()
    finally:w.close()
async def proxy(reader, writer):
    try:
        line=(await reader.readline()).split()
        if len(line)<2 or line[0]!=b'CONNECT':return
        host,port=line[1].decode().rsplit(':',1)
        host=host.strip('[]')
        while (await reader.readline()).strip():pass
        if port=='31486' and host in ('192.0.2.1','iranproxy.test'):
            print('QA TCP transfer',host,flush=True)
            writer.write(b'HTTP/1.1 200 OK\r\n\r\n')
            await writer.drain()
            await asyncio.sleep(.2)
            await serve(reader,writer)
        elif port=='443' and host in public:
            print('QA HTTP TLS',host,flush=True)
            r,w=await asyncio.open_connection(v4(host),443)
            writer.write(b'HTTP/1.1 200 OK\r\n\r\n')
            await writer.drain()
            await asyncio.gather(pump(r,writer),pump(reader,w))
    finally:writer.close()
async def main():
    hostkey=asyncssh.generate_private_key("ssh-ed25519")
    key=lambda:[hostkey]
    with open("pinned","wb") as file:file.write(hostkey.export_public_key())
    async with await asyncio.start_server(proxy,'127.0.0.1',31488), \
        asyncssh.listen('127.0.0.1',31485,server_factory=TestServer,server_host_keys=key()), \
        asyncssh.listen('127.0.0.1',31487,server_factory=FirstHop,server_host_keys=key()):
        print('Fixtures ready',flush=True)
        await asyncio.sleep(1200)
asyncio.run(main())
