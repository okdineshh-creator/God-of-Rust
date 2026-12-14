"""Build Studio-only cast data from already clothed local previews. No network."""
import base64, ctypes, json, pathlib, subprocess, sys
root = pathlib.Path(sys.argv[1])
subprocess.run([sys.executable, 'art/tools/upload_guard.py', 'art/characters'], cwd=root, check=True)
lib=ctypes.CDLL('/opt/homebrew/lib/libzstd.dylib')
def folder(name):
    return {'ClassName':'Folder','Name':name,'Children':[]}
out=folder('Cast'); out.pop('Name')
for actor in ['vane2','crone3']:
    path=root/'trailer/emesh'/actor
    group=folder(actor)
    out['Children'].append(group)
    meta=json.loads((path/'manifest.json').read_bytes())
    names=[part['n'] for part in meta['parts']]
    assert ('V2_Gambeson' in names and 'V2_Tabard' in names) or ('C3_Shirt' in names and 'C3_Trousers' in names)
    for name in ['manifest']+names+['tex_'+n for n in meta['textures']]:
        part=folder(name)
        group['Children'].append(part)
        if name=='manifest':
            data=json.dumps(meta)
        else:
            raw=base64.b64decode((path/(name+'.b64')).read_bytes())
            buf=ctypes.create_string_buffer(lib.ZSTD_compressBound(len(raw)))
            count=lib.ZSTD_compress(buf,len(buf),raw,len(raw),6)
            assert 0<count<=len(buf)
            data=base64.b64encode(buf.raw[:count]).decode()
        for i in range(0,len(data),96000):
            part['Children'].append(dict(Name=str(1+i//96000),ClassName='StringValue',Properties=dict(Value=data[i:i+96000])))
pathlib.Path('Cast.model.json').write_text(json.dumps(out))
