# comparison

Blood の `verify` を、TLA+ (TLC)、Quint、TypeScript で自作した探索と比べた検証コード。題材は Lamport の 2 相コミット (TwoPhase) と、verify-invariants のテンプレートのモデル。

計測は 2026-12-28、Apple M5 Pro (15 コア、48GB)。Blood 0.0.22、TLC 2026.12.27、Quint 0.35.1、bun 1.4.4、fast-check 5.0.1、Hypothesis 6.179.0。`measure.py` は macOS の `/usr/bin/time -l` と `ps` を使う。

## 準備

```bash
export PATH="$HOME/.blood/bin:$PATH"
npm i -g @informalsystems/quint          # または QUINT=<quint のパス>
bash ../tla/check.sh                     # tla/tla2tools.jar (TLC 1.7.4) を取得する。計測に使った版は TLA2TOOLS=<jar のパス> で指定する
(cd two-phase-commit/ts && bun install)
(cd shrinking/ts && bun install)
python3 -m venv .venv && .venv/bin/pip install hypothesis
```

## 実行

| 調べること | コマンド |
|---|---|
| 状態数、時間、メモリ | `bash two-phase-commit/bench.sh <tool> <参加者の数> [制限秒] [bug]` |
| 288 状態のモデル 1 回の時間 | `bash two-phase-commit/startup.sh` |
| ガードを外すと違反が出るか | `(cd guard-removal/blood && blood test --release)`、`bash guard-removal/tla/gate.sh`、`bash guard-removal/quint/gate.sh` |
| 記述ミス 6 種が検出されるタイミング | `python3 mistakes/two_phase_commit.py` |
| シュリンクの性能 | `PYTHON=.venv/bin/python bash shrinking/run.sh [seed の数]` |
| Quint のトレースを TypeScript で再生 | `bash trace-replay/run.sh` |
| エンジンを Quint で書いた時の判定 | `python3 quint-engine/verdicts.py` |
| Blood の反例を Quint 版で再生 | `quint test quint-engine/stories.qnt --main=<dropTeamLock1 / dropRecount0 / lockAdminRows2>` |
| エンジンのモデルに入れた記述ミス 7 種 | `VERIFY_INVARIANTS=<skills の clone>/plugins/verify-invariants/skills/verify-invariants python3 quint-engine/mistakes.py` |

`bench.sh` の tool は `blood` (ビットパック)、`typed` (enum 型)、`fold` (対称性)、`ts`、`tlc1`、`tlcauto`、`tlcsym`、`quint-typecheck`、`quint-sim`、`quint-tlc`、`quint-veil`、`quint-apalache`。4 つ目の引数に `bug` を渡すと、ガードを 1 つ外したモデルになる。

Quint の Veil バックエンドは、初回に Lean のツールチェーンを取得してビルドする (約 5 分、約 5GB)。置き場所は `QUINT_HOME` と `ELAN_HOME` で変えられる。

## 分かったこと

- 状態数、遷移の数、探索の深さは、どのツールでも一致した (参加者 3〜10 個、288〜61,515,776 状態)
- 175 万状態の探索は、Blood (enum 型) が 0.65 秒、TypeScript の自作が 1.7 秒、Quint (Veil) が 2.4 秒、TLC (15 worker) が 5.4 秒、Quint (TLC) が 8.3 秒
- 6,152 万状態では、Blood が 14.0GB、Quint (Veil) が 8.6GB、TLC が 5.7GB を使った。TypeScript の自作はメモリ不足で失敗した
- 記述ミス 6 種のうち実行前に検出したのは、Blood が 5、Quint と TypeScript の自作が 4、TLA+ が 1
- エンジンを Quint で書くと、テンプレートのモデルの判定は Blood と一致した。検証の時間は Blood が 1.7 秒、Quint が 108 秒。操作の一覧への入れ忘れは、Quint では検出されなかった

## 入れていないもの

- `quint-engine` は、エンジンのうちテンプレートのモデルに必要な部分だけ。値を返す文、INSERT と一意制約、外部キー、デッドロックの検出は無い
- 計測の出力 (`out/`) と、ビルドした実行ファイル
