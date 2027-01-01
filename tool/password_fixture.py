"""Loopback-only disposable fixture. No shell, OS users, or external network."""
import asyncio
import asyncssh
import pathlib

class TestServer(asyncssh.SSHServer):
    def password_auth_supported(self):
        return True
    def validate_password(self, username, password):
        return username == 'app-test' and password == 'fixture @ test'
    def connection_requested(self, dest_host, dest_port, orig_host, orig_port):
        return dest_host == '127.0.0.1' and dest_port == 31486

async def run():
    key = asyncssh.generate_private_key('ssh-ed25519')
    async with asyncssh.listen('127.0.0.1',31485,server_factory=TestServer,server_host_keys=[key]):
        pathlib.Path('build/test-public-key').write_bytes(key.export_public_key())
        await asyncio.sleep(200)
asyncio.run(run())
