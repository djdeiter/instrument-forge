#!/usr/bin/env python3
"""Run pure mapping tests and actual Engine code against deterministic audio stubs."""
import argparse
import pathlib
import shutil
import subprocess
import tempfile
parser = argparse.ArgumentParser()
parser.add_argument('--luau', default=shutil.which('luau'))
args = parser.parse_args()
if not args.luau:
    parser.error('Install the official Luau CLI or pass --luau /path/to/luau')
root = pathlib.Path(__file__).resolve().parents[1]
# Execute the actual embedded entry points outside their installed services.
# Any attempt to continue into runtime startup is a regression.
for name, service in [('Client.client.luau', 'Players'), ('Server.server.luau', 'ServerScriptService')]:
    source = (root/'src/Runtime'/name).read_text()
    suite = '''
local expected = %r
local service = {}
local checked = false
local script = {IsDescendantOf = function(_, ancestor)
    assert(ancestor == service)
    checked = true
    return false
end}
local game = {GetService = function(_, name)
    assert(name == expected, "Bundled runtime continued past its location guard")
    return service
end}
local function run()
%s
end
run()
assert(checked, "Location guard must execute before runtime startup")
print("PASS: bundled " .. expected .. " entry point stays inert")
''' % (service, source)
    with tempfile.TemporaryDirectory() as tmp:
        script = pathlib.Path(tmp)/'entrypoint.luau'
        script.write_text(suite)
        subprocess.run([args.luau, str(script)], check=True)
subprocess.run([args.luau, 'tests/core.luau'], cwd=root, check=True)
subprocess.run([args.luau, 'tests/network.luau'], cwd=root, check=True)
core = (root/'src/Shared/Core.luau').read_text()
engine = (root/'src/Runtime/Engine.luau').read_text().replace('local Core = require(script.Parent.Core)', '')
suite = (root/'tests/engine.luau').read_text().replace('-- ENGINE_INSERT', 'local Engine=(function()\n'+engine+'\nend)()')
with tempfile.TemporaryDirectory() as tmp:
    script = pathlib.Path(tmp)/'engine.luau'
    script.write_text('local Core=(function()\n'+core+'\nend)()\n'+suite)
    subprocess.run([args.luau, str(script)], check=True)

guard = (root/'src/Shared/NetworkGuard.luau').read_text()
server = (root/'src/Runtime/Server.server.luau').read_text()
server = server.replace('local Guard = require(root.NetworkGuard)', '').replace('local Core = require(root.Core)', '')
suite = (root/'tests/server.luau').read_text().replace('-- SERVER_INSERT', 'do\n'+server+'\nend')
with tempfile.TemporaryDirectory() as tmp:
    script = pathlib.Path(tmp)/'server.luau'
    script.write_text('local Core=(function()\n'+core+'\nend)()\nlocal Guard=(function()\n'+guard+'\nend)()\n'+suite)
    subprocess.run([args.luau, str(script)], check=True)

input_source = (root/'src/Runtime/InputController.luau').read_text()
suite = (root/'tests/input.luau').read_text().replace('-- INPUT_INSERT', 'local InputController=(function()\n'+input_source+'\nend)()')
with tempfile.TemporaryDirectory() as tmp:
    script = pathlib.Path(tmp)/'input.luau'
    script.write_text(suite)
    subprocess.run([args.luau, str(script)], check=True)

# Starter library validates against the actual Core implementation.
starter=(root/'src/Shared/StarterPresets.luau').read_text().replace('local Core = require(script.Parent.Core)','')
with tempfile.TemporaryDirectory() as tmp:
    path=pathlib.Path(tmp)/'starters.luau'
    path.write_text('local Core=(function()\n'+core+'\nend)()\nlocal Presets=(function()\n'+starter+'\nend)()\n'+(root/'tests/starters.luau').read_text())
    subprocess.run([args.luau,str(path)],check=True)
