#!/bin/zsh
# Run the app's SFTP integration suite against a disposable loopback server.
set -euo pipefail

project_dir="${0:A:h:h}"
fixture="$(mktemp -d /private/tmp/mimi-sftp-tests.XXXXXX)"
server_pid=""
cleanup() {
    if [[ -n "$server_pid" ]]; then
        kill "$server_pid" 2>/dev/null || true
        wait "$server_pid" 2>/dev/null || true
    fi
    if [[ -n "$fixture" && "$fixture" == /private/tmp/mimi-sftp-tests.* ]]; then
        rm -rf -- "$fixture"
    fi
}
trap cleanup EXIT
mkdir "$fixture/source" "$fixture/destination"
mkdir "$fixture/source/private" "$fixture/source/private/tmp"
ln -s private/tmp "$fixture/source/tmp"
touch "$fixture/source/private/tmp/marker"
ln -s private/tmp/marker "$fixture/source/file-link"
cat > "$fixture/server.py" <<'PY'
import asyncio
import pathlib
import sys

import asyncssh


class FixtureServer(asyncssh.SSHServer):
    def begin_auth(self, username):
        return True

    def password_auth_supported(self):
        return True

    def validate_password(self, username, password):
        return (username, password) == ("mimi-test", "fixture-only")


async def serve():
    fixture = pathlib.Path(sys.argv[1])
    servers = []
    for name in ("source", "destination"):
        root = str(fixture / name)
        server = await asyncssh.create_server(
            FixtureServer,
            "127.0.0.1",
            0,
            server_host_keys=[asyncssh.generate_private_key("ssh-ed25519")],
            sftp_factory=lambda channel, root=root: asyncssh.SFTPServer(channel, chroot=root),
        )
        servers.append(server)
        (fixture / (name + ".port")).write_text(str(server.get_port()))
    await asyncio.gather(*(server.wait_closed() for server in servers))


asyncio.run(serve())
PY
uv run --no-project --with 'asyncssh==2.24.2' python "$fixture/server.py" "$fixture" &
server_pid=$!
for attempt in {1..100}; do
    [[ -s "$fixture/destination.port" ]] && break
    kill -0 "$server_pid" 2>/dev/null || break
    sleep 0.1
done
if [[ ! -s "$fixture/source.port" ]]; then
    print -u2 "Loopback SFTP fixture failed to start."
    exit 1
fi

cd "$project_dir"
zsh Scripts/stamp_version.zsh
export TEST_RUNNER_MIMI_SFTP_TEST_PORT="$(cat "$fixture/source.port")"
export TEST_RUNNER_MIMI_SFTP_DESTINATION_TEST_PORT="$(cat "$fixture/destination.port")"
xcodebuild test -project MiMiNavigator.xcodeproj -scheme MiMiNavigator \
    -destination platform=macOS -parallel-testing-enabled NO \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 60 \
    -only-testing:MiMiNavigatorTests/SFTPFileOperationsIntegrationTests \
    CODE_SIGNING_ALLOWED=NO
