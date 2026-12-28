"""Run doctor against disposable copies of real module declarations and metadata."""
import json
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
GX = ROOT.parent / 'bin/gx'


def verify_failure(project, expected):
    result = subprocess.run([GX, 'doctor', '--check'], cwd=project,
                            text=True, capture_output=True, timeout=60)
    if result.returncode == 0 or expected not in result.stderr:
        raise RuntimeError(f'Expected {expected!r}, got {result.stdout} {result.stderr}')
    if (project / 'packages/gx_contracts').exists():
        raise RuntimeError('doctor created a contracts package')
    print('Rejected:', expected)


def main():
    with tempfile.TemporaryDirectory(prefix='gx-doctor-') as tmp:
        project = Path(tmp)
        shutil.copyfile(ROOT / 'gx.yaml', project / 'gx.yaml')
        modules = project / 'packages/modules'
        shutil.copytree(ROOT / 'packages/modules', modules,
                        ignore=shutil.ignore_patterns('.dart_tool', 'build', '.idea'))
        guard = modules / 'catalog/lib/guards/refresh_allowed.dart'
        original = guard.read_text()
        guard.write_text("void registerGuard(r,s) => r.addGuard('wrong', allow);")
        verify_failure(project, 'Guard ID mismatch')
        guard.write_text("void registerGuard(r,s) => r.addGuard('refresh_allowed', allow, "
                         "dependsOn: ['refresh_allowed']);")
        verify_failure(project, 'cyclic guard dependencies')
        guard.write_text(original)
        metadata = modules / 'profile/lib/pages/profile_order.gx.json'
        rows = json.loads(metadata.read_text())
        rows[0]['path'] = '/orders/:id/:id'
        metadata.write_text(json.dumps(rows))
        verify_failure(project, 'duplicate path parameter')
        rows[0]['path'] = '/catalog/home'
        metadata.write_text(json.dumps(rows))
        verify_failure(project, 'Ambiguous route')


if __name__ == '__main__':
    main()
