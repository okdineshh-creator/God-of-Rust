"""Read-only check for the bundled cast and local release build configuration."""
import json
from pathlib import Path
from hashlib import sha256
import sys

base = Path(__file__).resolve().parents[1]
tree = json.loads((base / 'default.project.json').read_text())['tree']
assert tree['ServerStorage']['Cast']['$path'] == 'Cast.model.json'
assert 'Cast' not in tree['ReplicatedStorage']
assert tree['StarterGui']['$properties']['ScreenOrientation'] == 'LandscapeSensor'
for script in ('server/LocalSkin', 'server/Skins.server', 'client/Cast'):
    src = (base / ('src/' + script + '.luau')).read_text()
    assert 'IsStudio()' not in src and 'game.PlaceId' not in src
for script in ('server/Duel','client/init.client','client/Opening'):
    src = (base / ('src/' + script + '.luau')).read_text()
    assert 'IsStudio()' in src

cast = json.loads((base/'Cast.model.json').read_bytes())
required = {
    'crone3': {'C3_Shirt','C3_Trousers','C3_Head','C3_Sword','C3_ChestWrap','C3_TunicSkirt'},
    'vane2': {'V2_Gambeson','V2_Tabard','V2_Body','V2_LongToll','V2_Keys','V2_Iron1'},
}
assert {a['Name'] for a in cast['Children']} == set(required)
for bundle in cast['Children']:
    name = bundle['Name']
    contents = {}
    for folder in bundle['Children']:
        blocks = sorted(folder['Children'],key=lambda node:int(node['Name']))
        assert [int(b['Name']) for b in blocks] == list(range(1,len(blocks)+1))
        contents[folder['Name']] = ''.join(b['Properties']['Value'] for b in blocks)
    manifest = json.loads(contents['manifest'])
    parts = {p['n'] for p in manifest['parts']}
    assert required[name] <= parts <= contents.keys()
    bones = {bone['n'] for bone in manifest['bones']}
    assert {'head','pelvis','hand_l','hand_r','spine_03'} <= bones and len(bones)==58
    assert len(parts)+(name=='crone3')==19
    maps = {p['tex'] for p in manifest['parts'] if p.get('tex')}
    assert len(maps)==8 and maps <= manifest['textures'].keys()
    assert all(contents.get('tex_'+tex) for tex in maps)
    print(name, 'wardrobe, joints and map references verified')
if len(sys.argv)>1:
    data=Path(sys.argv[1]).read_bytes()
    assert data.startswith(b'<roblox!')
    print('Place SHA-256',sha256(data).hexdigest())
