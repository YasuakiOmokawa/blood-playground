import os
import re
import shutil
import subprocess
import tempfile

here = os.path.dirname(os.path.abspath(__file__))
subject = os.path.join(here, '..', 'two-phase-commit')
jar = os.environ.get('TLA2TOOLS', os.path.join(here, '..', '..', 'tla', 'tla2tools.jar'))
quint = os.environ.get('QUINT', 'quint')
tsc = os.path.join(subject, 'ts', 'node_modules', '.bin', 'tsc')

TLA_TYPE_INVARIANT = '''TPTypeOK == /\\ rmState \\in [RM -> {"working", "prepared", "committed", "aborted"}]
            /\\ tmState \\in {"init", "committed", "aborted"}
            /\\ tmPrepared \\subseteq RM
            /\\ msgs \\subseteq Message

'''
QUINT_RESTART = '''  action rmRestart(rm: int): bool = all {
    rmState.get(rm) == Aborted,
    rmState' = rmState.set(rm, Working),
    tmState' = tmState,
    tmPrepared' = tmPrepared,
    msgs' = msgs,
  }

  action step = any {'''

cases = {
    '名前のタイプミス': {
        'blood': ('if s.tm is .Init && s.sent[r]', 'if s.tm is .Init && s.snt[r]'),
        'tla': ("tmPrepared' = tmPrepared \\cup {rm}", "tmPrepared' = tmPrepard \\cup {rm}"),
        'ts': ('Math.floor(s.sent / bit) % 2 === 1)', 'Math.floor(s.snt / bit) % 2 === 1)'),
        'quint': ("tmPrepared' = tmPrepared.union(Set(rm)),", "tmPrepared' = tmPrepard.union(Set(rm)),"),
    },
    '次の状態で、変数を 1 つ書き忘れる': {
        'blood': ('.TMCommit => .Some(State { tm: .Committed, commit: true, ..s })', '.TMCommit => .Some(State { tm: .Committed, commit: true, rm: s.rm, prepared: s.prepared, sent: s.sent })'),
        'tla': ('            /\\ UNCHANGED <<rmState, tmPrepared>>\n\nTMAbort', '            /\\ UNCHANGED <<rmState>>\n\nTMAbort'),
        'ts': ('next: { ...s, tm: 1, commit: true } }', 'next: { rm: s.rm, tm: 1, prepared: s.prepared, sent: s.sent, commit: true } }'),
        'quint': ("    msgs' = msgs.union(Set(CommitMsg)),\n    rmState' = rmState,\n    tmPrepared' = tmPrepared,\n", "    msgs' = msgs.union(Set(CommitMsg)),\n    rmState' = rmState,\n"),
    },
    '型の違う値と比較する': {
        'blood': ('if s.commit { out.push(Act.RMRcvCommit { r }) }', 'if s.commit == 1 { out.push(Act.RMRcvCommit { r }) }'),
        'tla': ('TMAbort == /\\ tmState = "init"', 'TMAbort == /\\ tmState = 0'),
        'ts': ('if (s.tm === 0) {', 'if (s.tm === "init") {'),
        'quint': ('  action tmAbort = all {\n    tmState == Init,', '  action tmAbort = all {\n    tmState == 0,'),
    },
    '状態の値のスペルミス': {
        'blood': ('rm: rm_becomes(s, r, .Prepared)', 'rm: rm_becomes(s, r, .Prepard)'),
        'tla': ("rmState' = [rmState EXCEPT ![rm] = \"prepared\"]", "rmState' = [rmState EXCEPT ![rm] = \"prepard\"]"),
        'ts': ('rm: withRm(s, r, 1), sent', 'rm: withRm(s, r, 11), sent'),
        'quint': ("rmState' = rmState.set(rm, Prepared),", "rmState' = rmState.set(rm, Prepard),"),
    },
    '追加した操作の登録漏れ': {
        'blood': ('    RMRcvAbort { r: u64 },\n}', '    RMRcvAbort { r: u64 },\n    RMRestart { r: u64 },\n}'),
        'tla': ('TPNext ==', 'RMRestart(rm) == /\\ rmState[rm] = "aborted"\n                 /\\ rmState\' = [rmState EXCEPT ![rm] = "working"]\n                 /\\ UNCHANGED <<tmState, tmPrepared, msgs>>\n\nTPNext =='),
        'ts': ('const broken =', 'const restart = (s: State, r: number): Step => ({ name: `RMRestart(${r})`, next: { ...s, rm: withRm(s, r, 0) } });\nconst broken ='),
        'quint': ('  action step = any {', QUINT_RESTART),
    },
    '不変条件の登録漏れ': {
        'blood': None,
        'tla': None,
        'ts': ('      if (broken(next)) {', '      if (false) {'),
        'quint': ('  invariant consistent = ', '  val consistent = '),
    },
}


def run(command, cwd):
    finished = subprocess.run(command, cwd=cwd, capture_output=True, text=True, timeout=300)
    return finished.returncode, finished.stdout + finished.stderr


def first_line(text, patterns):
    for line in text.splitlines():
        if any(re.search(pattern, line) for pattern in patterns):
            return line.strip()[:170]
    return ''


def edited(source, edit, name):
    old, new = edit
    assert source.count(old) == 1, (name, old)
    return source.replace(old, new)


def blood(name, edit, with_violation, work):
    shutil.copytree(os.path.join(subject, 'blood-typed'), work, ignore=shutil.ignore_patterns('twophase_typed', '.blood'))
    source = open(os.path.join(work, 'twophase.blood')).read()
    if edit is None:
        source = re.sub(r'    fn check\(.*?\n    }\n', '', source, flags=re.S)
    else:
        source = edited(source, edit, name)
    open(os.path.join(work, 'twophase.blood'), 'w').write(source)
    code, out = run(['blood', 'check'], work)
    if code != 0:
        return 'コンパイルエラー', first_line(out, [r'rejected', r'error'])
    run(['blood', 'build', '--release', '-o', 'twophase_typed'], work)
    code, out = run([os.path.join(work, 'twophase_typed'), '3'] + (['bug'] if with_violation else []), work)
    return ('検出されない' if code == 0 else '実行中にエラー'), out.strip()[:150]


def tla(name, edit, with_violation, work):
    os.makedirs(work)
    source = open(os.path.join(subject, 'tla', 'TwoPhase.tla')).read().replace('TPInit ==', TLA_TYPE_INVARIANT + 'TPInit ==', 1)
    invariants = 'INVARIANT TPTypeOK\n' if edit is None else 'INVARIANT TCConsistent\nINVARIANT TPTypeOK\n'
    if edit is not None:
        source = edited(source, edit, name)
    open(os.path.join(work, 'TwoPhase.tla'), 'w').write(source)
    open(os.path.join(work, 'TwoPhase.cfg'), 'w').write(
        f'INIT TPInit\nNEXT TPNext\n{invariants}CONSTANTS\n  RM = {{r1, r2, r3}}\n  CommitWithoutAllPrepared = {"TRUE" if with_violation else "FALSE"}\n')
    code, out = run(['java', '-XX:+UseParallelGC', '-cp', jar, 'tlc2.TLC', '-workers', '1', '-deadlock', '-metadir', os.path.join(work, 'states'), '-config', 'TwoPhase.cfg', 'TwoPhase'], work)
    line = first_line(out, [r'Unknown operator', r'Error:', r'Invariant .* is violated', r'not completely specified', r'Attempted', r'No error has been found', r'was not', r'undefined'])
    if 'No error has been found' in out:
        return '検出されない', line
    return ('実行中にエラー' if 'Computing initial states' in out else '起動時にエラー'), line


def ts(name, edit, with_violation, work):
    os.makedirs(work)
    source = open(os.path.join(subject, 'ts', 'twophase.ts')).read()
    source = source.replace('type State = { rm: number[];', 'type Rm = 0 | 1 | 2 | 3;\ntype State = { rm: Rm[];')
    source = source.replace('const withRm = (s: State, r: number, v: number) =>', 'const withRm = (s: State, r: number, v: Rm): Rm[] =>')
    open(os.path.join(work, 'twophase.ts'), 'w').write(edited(source, edit, name))
    types = os.path.join(subject, 'ts', 'node_modules', '@types')
    code, out = run([tsc, '--noEmit', '--strict', '--ignoreConfig', '--target', 'es2022', '--module', 'esnext', '--moduleResolution', 'bundler', '--types', 'bun', '--typeRoots', types, os.path.join(work, 'twophase.ts')], os.path.join(subject, 'ts'))
    if code != 0:
        return '型エラー', first_line(out, [r'error TS'])
    code, out = run(['bun', os.path.join(work, 'twophase.ts'), '3'] + (['bug'] if with_violation else []), work)
    return ('検出されない' if code == 0 else '実行中にエラー'), out.strip()[:150]


def quint_spec(name, edit, with_violation, work):
    os.makedirs(work)
    source = open(os.path.join(subject, 'quint', 'TwoPhase.qnt')).read()
    if with_violation:
        source = edited(source, ('pure val commitWithoutAllPrepared = false', 'pure val commitWithoutAllPrepared = true'), name)
    open(os.path.join(work, 'TwoPhase.qnt'), 'w').write(edited(source, edit, name))
    code, out = run([quint, 'typecheck', 'TwoPhase.qnt'], work)
    if code != 0:
        return '型チェックでエラー', first_line(out, [r'Error \['])
    code, out = run([quint, 'verify', 'TwoPhase.qnt', '--backend=tlc'], work)
    if re.search(r'^\[ok\] No violation', out, re.M):
        return '検出されない', first_line(out, [r'^\[ok\]'])
    return '実行中にエラー', first_line(out, [r'^\[violation\]', r'rror'])


for name, edits in cases.items():
    print(f'## {name}', flush=True)
    with_violation = name == '不変条件の登録漏れ'
    with tempfile.TemporaryDirectory() as root:
        for label, check in (('Blood', blood), ('TLA+', tla), ('TypeScript', ts), ('Quint', quint_spec)):
            key = {'Blood': 'blood', 'TLA+': 'tla', 'TypeScript': 'ts', 'Quint': 'quint'}[label]
            stage, detail = check(name, edits[key], with_violation, os.path.join(root, key))
            print(f'  {label}: {stage} | {detail}', flush=True)
