import asyncio,asyncssh

async def serve(reader,writer):
    writer.write(b'iranproxy-vpn-verified\n')
    await writer.drain()
    await asyncio.sleep(.2)
    writer.close()

class TestServer(asyncssh.SSHServer):
    def password_auth_supported(self): return True
    def validate_password(self,user,pwd): return user=='app-test' and pwd=='fixture @ test'
    def connection_requested(self,host,port,*args):
        if host in ('192.0.2.1','iranproxy.test') and port==31486:
            print('QA TCP transfer',host,flush=True)
            return serve
        return False

class FirstHop(TestServer):
    def connection_requested(self,host,port,*args):
        return host=='127.0.0.1' and port==31485

async def proxy(reader, writer):
    line = await reader.readline()
    print('QA HTTP request',line[:80],flush=True)
    if line.split()[:2] in ([b'CONNECT',b'iranproxy.test:31486'],[b'CONNECT',b'192.0.2.1:31486']):
        while (await reader.readline()).strip(): pass
        writer.write(b'HTTP/1.1 200 OK\r\n\r\n')
        await writer.drain()
        await asyncio.sleep(.2)
        await serve(reader,writer)
    else:
        writer.close()

async def main():
    http = await asyncio.start_server(proxy,'127.0.0.1',31488)
    key=lambda: [asyncssh.generate_private_key('ssh-ed25519')]
    async with asyncssh.listen('127.0.0.1',31485,server_factory=TestServer,server_host_keys=key()), \
        asyncssh.listen('127.0.0.1',31487,server_factory=FirstHop,server_host_keys=key()):
        await asyncio.sleep(400)
asyncio.run(main())
