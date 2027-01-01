#!/usr/bin/env python3
"""Download only pinned upstream files; no proprietary data or model weights committed."""
import concurrent.futures, gzip, hashlib, json, pathlib, shutil, sys, urllib.request
HERE = pathlib.Path(__file__).resolve().parent
UPSTREAM='caecfc07cc1ebc5cc13337642ae7641c56455a6d'
MODEL='e536ec4abc61625b162a37275b9bdb6b23c1cc5d'
PACKS={
    'en-ru-uk.tzf.gz': (33400935,'5215d4e6c90b9c119f1267862d83833ba5b6ea9c28c5df4ebefe4265e26f2f53','english.tzf'),
    'silero_vad.onnx.gz': (1936861,'4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13','silero_vad.onnx'),
}

def read_exact(url, size):
    with urllib.request.urlopen(url,timeout=90) as f:
        b=f.read(size+1)
    if len(b)!=size: raise ValueError(f'wrong length {url}: {len(b)} != {size}')
    return b

def main(out):
    out=pathlib.Path(out).resolve();out.mkdir(parents=True,exist_ok=True)
    src=out/'source';src.mkdir(exist_ok=True)
    rows=json.loads((HERE/'source-pins.json').read_text(encoding='utf-8-sig'))
    assert len(rows)==25 and len({r['path'] for r in rows})==25
    def file(r):
        rel=pathlib.PurePosixPath(r['path'])
        assert not rel.is_absolute() and '..' not in rel.parts
        data=read_exact(f'https://raw.githubusercontent.com/dkaraush/tinyasr/{UPSTREAM}/{rel}',r['size'])
        assert hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()==r['sha'],r['path']
        path=src.joinpath(*rel.parts);path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(data)
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as ex:list(ex.map(file,rows))
    result={'sourceCommit':UPSTREAM,'sourceFilesVerified':len(rows),'modelRevision':MODEL,'packs':{}}
    for gz,(size,digest,dst) in PACKS.items():
        data=read_exact(f'https://huggingface.co/TelegramMessenger/TinyASR/resolve/{MODEL}/models/{gz}',size)
        assert hashlib.sha256(data).hexdigest()==digest,gz
        z=out/gz;z.write_bytes(data); raw=out/dst
        with gzip.open(z,'rb') as inp,raw.open('wb') as f:
            n=0
            while chunk:=inp.read(1024*1024):
                n+=len(chunk)
                if n>128*1024*1024:raise ValueError('decoded pack over limit')
                f.write(chunk)
        # The EAS Xcode worker uses Python older than 3.11; use portable streaming SHA.
        raw_digest=hashlib.sha256()
        with raw.open('rb') as f:
            while chunk:=f.read(1024*1024): raw_digest.update(chunk)
        result['packs'][dst]={'compressedBytes':size,'compressedSHA256':digest,'rawBytes':raw.stat().st_size,'rawSHA256':raw_digest.hexdigest()}
    (out/'pins-verified.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
    print(json.dumps(result,indent=2))
if __name__=='__main__':main(sys.argv[1])
