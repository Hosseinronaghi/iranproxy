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
        if (host,port)==('192.0.2.1',31486):
            print('QA TCP transfer',flush=True)
            return ('127.0.0.1',31486)
        if (host,port)==('1.1.1.1',443):
            print('QA DoH request',flush=True)
            return True
        return False

class FirstHop(TestServer):
    def connection_requested(self,host,port,*args):
        return host=='127.0.0.1' and port==31485

async def main():
    key=lambda: [asyncssh.generate_private_key('ssh-ed25519')]
    async with await asyncio.start_server(serve,'127.0.0.1',31486), \
        asyncssh.listen('127.0.0.1',31485,server_factory=TestServer,server_host_keys=key()), \
        asyncssh.listen('127.0.0.1',31487,server_factory=FirstHop,server_host_keys=key()):
        await asyncio.sleep(400)
asyncio.run(main())
