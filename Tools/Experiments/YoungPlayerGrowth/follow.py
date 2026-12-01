"""File a scout's live estimates, then compare them with two seasons of development."""
import argparse
from contextlib import contextmanager
import json
from pathlib import Path
import shutil
import sys


def follow(executable, observer, output, seed, offer):
    sys.path.insert(0,str(observer))
    import record
    from filed_projections import measure
    from score_displayed_changes import score
    old_engine=record.engine
    folder=output/str(seed)
    @contextmanager
    def keep_draft_night(exe,saves):
        with old_engine(exe,saves) as send:
            def observe(command,**options):
                result=send(command,**options)
                if command=='draft' and not (folder/'predraft').exists():
                    assert result['phase']=='Draft'
                    (folder/'predraft').mkdir()
                    original,=saves.glob('*.career')
                    shutil.copyfile(original,folder/'predraft'/original.name)
                return result
            yield observe
    record.engine=keep_draft_night
    record.record(executable,output,seed,offer)
    measure(executable,folder,folder/'reports.json')
    observations=score(folder)
    (folder/'scored.json').write_text(json.dumps(observations,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
    print(seed,len(observations['measurements']),observations['unobserved'],flush=True)


if __name__=='__main__':
    cli=argparse.ArgumentParser(description=__doc__)
    for name in ('executable','observer','output'): cli.add_argument(name,type=Path)
    cli.add_argument('seed',type=int)
    cli.add_argument('offer',type=int)
    a=cli.parse_args()
    follow(a.executable.resolve(),a.observer.resolve(),a.output.resolve(),a.seed,a.offer)
