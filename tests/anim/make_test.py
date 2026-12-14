#!/usr/bin/env python3
"""Offline check of src/shared/AnimPlayer.luau against Blender's own numbers.

Blender (art/tools/anim_rig.py) writes, for a few frames of a clip, where every
bone should end up (tests/anim/expect_*.json). This script builds one Luau file
that plays the exported clip through the real AnimPlayer on a mock skeleton
whose bones have arbitrary local frames (as the Studio importer may choose),
then compares the result. No Roblox or Studio needed.

    python3 tests/anim/make_test.py            # writes tests/anim/_combined.luau
    luau tests/anim/_combined.luau             # AnimPlayer on one clip: prints PASS or FAIL
    luau tests/anim/_trailer.luau              # trailer/src/AnimV2.luau, both characters: PASS or FAIL
    luau tests/anim/_driver.luau               # src/shared/AnimDriver.luau and every exported clip: PASS or FAIL

`luau` is the standalone CLI from github.com/luau-lang/luau releases.
The mocks have to live in the same file: the CLI sandboxes each module's globals.
"""
import json, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
CLIP = sys.argv[1] if len(sys.argv) > 1 else 'Cine_Crone_C'
EXPECT = sys.argv[2] if len(sys.argv) > 2 else 'expect_crone_c.json'

def lua(v):
    if v is None: return 'nil'
    if isinstance(v, bool): return 'true' if v else 'false'
    if isinstance(v, (int, float)): return repr(v)
    if isinstance(v, str): return json.dumps(v)
    if isinstance(v, list): return '{' + ','.join(lua(x) for x in v) + '}'
    return '{' + ','.join('[%s]=%s' % (json.dumps(k), lua(x)) for k, x in v.items()) + '}'

def wrap(name, src):
    return 'local %s = (function()\n%s\nend)()\n' % (name, src.replace('export type', 'type'))

rd = lambda *p: open(os.path.join(*p)).read()
out = rd(HERE, 'mock.luau') + '\n'
out += wrap('AnimPlayer', rd(ROOT, 'src', 'shared', 'AnimPlayer.luau'))
out += wrap('clip', rd(ROOT, 'src', 'shared', 'AnimData', CLIP + '.luau'))
out += 'local E = ' + lua(json.loads(rd(HERE, EXPECT))) + '\n'
out += rd(HERE, 'body.luau')
dst = os.path.join(os.environ.get("GOR_TEST_OUT", HERE), '_combined.luau')
open(dst, 'w').write(out)
print('wrote', dst)

# second test: the trailer module (trailer/src/AnimV2.luau) with both characters and all five clips
if os.path.isfile(os.path.join(ROOT, 'trailer', 'src', 'AnimV2.luau')):
    CLIPS = ['Cine_Crone_A', 'Cine_Crone_B', 'Cine_Crone_C', 'Cine_Vane_A', 'Cine_Vane_B']
    out = rd(HERE, 'mock.luau') + '\n'
    out += wrap('AnimPlayerModule', rd(ROOT, 'src', 'shared', 'AnimPlayer.luau'))
    out += 'local DATA = {}\n'
    for c in CLIPS:
        out += 'DATA.%s = { module = (function()\n%s\nend)() }\n' % (c, rd(ROOT, 'src', 'shared', 'AnimData', c + '.luau'))
    out += 'local E = ' + lua(json.loads(rd(HERE, EXPECT))) + '\n'
    out += 'local X = ' + lua(json.loads(rd(HERE, 'expect_trailer.json'))) + '\n'
    out += """local dataFolder = { WaitForChild = function(_, n) return DATA[n] end }
    local siblings = { AnimPlayer = { module = AnimPlayerModule }, AnimData = dataFolder }
    local scriptMock = { Parent = { FindFirstChild = function(_, n) return siblings[n] end } }
    local gameMock = { GetService = function() return { FindFirstChild = function() return nil end } end }
    local function requireMock(inst) return inst.module end
    local Anim = (function(script, game, require)
    %s
    end)(scriptMock, gameMock, requireMock)
    """ % rd(ROOT, 'trailer', 'src', 'AnimV2.luau')
    out += rd(HERE, 'body_trailer.luau')
    dst = os.path.join(os.environ.get("GOR_TEST_OUT", HERE), '_trailer.luau')
    open(dst, 'w').write(out)
    print('wrote', dst)
    
# third test: the gameplay driver (src/shared/AnimDriver.luau) with every clip in src/shared/AnimData
import glob
names = sorted(os.path.splitext(os.path.basename(f))[0] for f in glob.glob(os.path.join(ROOT, 'src', 'shared', 'AnimData', '*.luau')))
out = rd(HERE, 'mock.luau') + '\n'
out += wrap('AnimPlayer', rd(ROOT, 'src', 'shared', 'AnimPlayer.luau'))
out += 'local DATA = {}\n'
for c in names:
    out += 'DATA.%s = { module = (function()\n%s\nend)() }\n' % (c, rd(ROOT, 'src', 'shared', 'AnimData', c + '.luau'))
out += 'local E = ' + lua(json.loads(rd(HERE, EXPECT))) + '\n'
out += """local dataFolder = { FindFirstChild = function(_, n) return DATA[n] end }
local parent = { AnimPlayer = { module = AnimPlayer }, WaitForChild = function(_, n) return dataFolder end, FindFirstChild = function() return nil end }
local scriptMock = { Parent = parent }
local gameMock = { GetService = function() return {} end }
local function requireMock(inst) return inst.module end
local AnimDriver = (function(script, game, require)
%s
end)(scriptMock, gameMock, requireMock)
""" % rd(ROOT, 'src', 'shared', 'AnimDriver.luau')
out += rd(HERE, 'body_driver.luau')
dst = os.path.join(os.environ.get("GOR_TEST_OUT", HERE), '_driver.luau')
open(dst, 'w').write(out)
print('wrote', dst)
