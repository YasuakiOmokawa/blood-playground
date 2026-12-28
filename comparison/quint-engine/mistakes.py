import os
import re
import shutil
import subprocess
import sys
import tempfile

here = os.path.dirname(os.path.abspath(__file__))
quint = os.environ.get('QUINT', 'quint')
skill = os.environ.get('VERIFY_INVARIANTS')
if not skill:
    sys.exit('set VERIFY_INVARIANTS to plugins/verify-invariants/skills/verify-invariants of a clone of YasuakiOmokawa/skills')
check_model = os.path.join(skill, 'scripts', 'check-model.sh')
blood_model = os.path.join(skill, 'assets', 'model.blood')

cases = {
    '名前のタイプミス': {
        'blood': [('t.check("team.ts:26 an admin remains") { r => has_admin(r) }', 't.check("team.ts:26 an admin remains") { r => has_admn(r) }')],
        'quint': [('t2.check("team.ts:26 an admin remains", r => hasAdmin(r))', 't2.check("team.ts:26 an admin remains", r => hasAdmn(r))')],
    },
    'commit を書き忘れる': {
        'blood': [('            if !t.changed(.DropRecount) { t.check("team.ts:26 an admin remains") { r => has_admin(r) }? }\n            t.commit()?\n', '            if !t.changed(.DropRecount) { t.check("team.ts:26 an admin remains") { r => has_admin(r) }? }\n')],
        'quint': [('    | Leave(who) => t.inOrder6(', '    | Leave(who) => t.inOrder5('),
                  ('        t1 => t1.when(not(t1.changed(DropRecount)), t2 => t2.check("team.ts:26 an admin remains", r => hasAdmin(r))),\n        t1 => t1.commit()\n', '        t1 => t1.when(not(t1.changed(DropRecount)), t2 => t2.check("team.ts:26 an admin remains", r => hasAdmin(r)))\n')],
    },
    '型の違う値と比較する': {
        'blood': [('{ _, row => row == .Admin }?', '{ _, row => row == 1 }?')],
        'quint': [('(_, row) => row == Admin))', '(_, row) => row == 1))')],
    },
    '値のスペルミス': {
        'blood': [('{ _ => .Admin })?', '{ _ => .Admn })?')],
        'quint': [('_ => Admin),', '_ => Admn),')],
    },
    '追加した操作の処理を書き忘れる': {
        'blood': [('pub enum Op { Promote { target: User }, Leave { who: User } }', 'pub enum Op { Promote { target: User }, Leave { who: User }, Demote { target: User } }')],
        'quint': [('  type Op = Promote(User) | Leave(User)\n', '  type Op = Promote(User) | Leave(User) | Demote(User)\n')],
    },
    '追加したバリエーションを、検証の対象に入れ忘れる': {
        'blood': [('pub enum Change { DropTeamLock, DropRecount, LockAdminRows }', 'pub enum Change { DropTeamLock, DropRecount, LockAdminRows, DropMemberCheck }'),
                  ('t.check("team.ts:22 the user is in the team") { r => r.row(.Membership { user: who }) is .Some(_) }?', 'if !t.changed(.DropMemberCheck) { t.check("team.ts:22 the user is in the team") { r => r.row(.Membership { user: who }) is .Some(_) }? }')],
        'quint': [('  type Change = DropTeamLock | DropRecount | LockAdminRows\n', '  type Change = DropTeamLock | DropRecount | LockAdminRows | DropMemberCheck\n'),
                  ('        t1 => t1.check("team.ts:22 the user is in the team", r => r.get(Membership(who)) != None),', '        t1 => t1.when(not(t1.changed(DropMemberCheck)), t2 => t2.check("team.ts:22 the user is in the team", r => r.get(Membership(who)) != None)),')],
    },
    '追加した操作を、操作の一覧に入れ忘れる': {
        'blood': [('pub enum Op { Promote { target: User }, Leave { who: User } }', 'pub enum Op { Promote { target: User }, Leave { who: User }, Demote { target: User } }'),
                  ('        .Leave { who } => {', '        .Demote { target } => {\n            lock_team(mut t)?\n            t.update("team.ts:40 make the target a member", { key, _ => key == .Membership { user: target } }, { _ => .Member })?\n            t.commit()?\n        },\n        .Leave { who } => {')],
        'quint': [('  type Op = Promote(User) | Leave(User)\n', '  type Op = Promote(User) | Leave(User) | Demote(User)\n'),
                  ('    | Leave(who) => t.inOrder6(', '    | Demote(target) => t.inOrder4(\n        lockTeam,\n        lockAdminRows,\n        t1 => t1.update("team.ts:40 make the target a member", (key, _) => key == Membership(target), _ => Member),\n        t1 => t1.commit()\n      )\n    | Leave(who) => t.inOrder6(')],
    },
}
expected = ['v0h3=holds', 'v1h1=breaks:watchedRulesAreKept', 'v2h0=breaks:watchedRulesAreKept', 'v3h2=breaks:watchedRulesAreKept']


def run(command, cwd):
    finished = subprocess.run(command, cwd=cwd, capture_output=True, text=True, timeout=600)
    return finished.returncode, finished.stdout + finished.stderr


def first_line(text, patterns):
    for line in text.splitlines():
        if any(re.search(pattern, line) for pattern in patterns):
            return line.strip()[:210]
    return ''


def edited(source, edits, name):
    for old, new in edits:
        assert source.count(old) == 1, (name, old)
        source = source.replace(old, new)
    return source


def blood(name, edits, work):
    open(os.path.join(work, 'model.blood'), 'w').write(edited(open(blood_model).read(), edits, name))
    code, out = run(['bash', check_model, os.path.join(work, 'model.blood')], work)
    stage = {0: '検出されない', 1: '実行して検出', 2: 'コンパイルエラー'}.get(code, f'exit {code}')
    doubts = out.split('\nnot verified\n')[-1].strip().splitlines() if '\nnot verified\n' in out else []
    return stage, doubts[0].strip() if doubts else first_line(out, [r'rejected', r'error', r'stopped:'])


def quint_model(name, edits, work):
    for file in ('engine.qnt', 'interleave.qnt', 'runs.qnt'):
        shutil.copy(os.path.join(here, file), work)
    open(os.path.join(work, 'model.qnt'), 'w').write(edited(open(os.path.join(here, 'model.qnt')).read(), edits, name))
    code, out = run([quint, 'typecheck', 'runs.qnt'], work)
    if code != 0:
        return '型チェックでエラー', first_line(out, [r'Error \['])
    found = []
    for main in ('v0h3', 'v1h1', 'v2h0', 'v3h2'):
        code, out = run([quint, 'verify', 'runs.qnt', f'--main={main}', '--backend', 'veil'], work)
        if re.search(r'^\[violation\]', out, re.M):
            found.append(f'{main}=breaks:' + ','.join(re.findall(r'❌ (\w+)', out)))
        elif re.search(r'^\[ok\] No violation', out, re.M):
            found.append(f'{main}=holds')
        else:
            found.append(f'{main}=error')
    return ('検出されない' if found == expected else '実行して検出'), '; '.join(found)


for name, edits in cases.items():
    print(f'## {name}', flush=True)
    for label, check, key in (('Blood', blood, 'blood'), ('Quint', quint_model, 'quint')):
        with tempfile.TemporaryDirectory() as work:
            stage, detail = check(name, edits[key], work)
            print(f'  {label}: {stage} | {detail}', flush=True)
