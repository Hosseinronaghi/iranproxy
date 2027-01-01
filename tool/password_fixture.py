"""Loopback-only SSH accounts for the connection tests. No shell or OS users."""
import asyncio
import pathlib
import asyncssh


class Destination(asyncssh.SSHServer):
    ports = (31486,)

    def password_auth_supported(self):
        return True

    def validate_password(self, username, password):
        return username == 'app-test' and password == 'fixture @ test'

    def connection_requested(self, dest_host, dest_port, orig_host, orig_port):
        return dest_host == '127.0.0.1' and dest_port in self.ports


class FirstHop(Destination):
    ports = (31485, 31490, 31491, 31492)


async def run():
    target, hop = (asyncssh.generate_private_key('ssh-ed25519') for _ in range(2))
    async with asyncssh.listen('127.0.0.1', 31485, server_factory=Destination, server_host_keys=[target]), \
            asyncssh.listen('127.0.0.1', 31487, server_factory=FirstHop, server_host_keys=[hop]):
        pathlib.Path('build/test-hop-key').write_bytes(hop.export_public_key())
        pathlib.Path('build/test-public-key').write_bytes(target.export_public_key())
        await asyncio.sleep(600)


asyncio.run(run())
