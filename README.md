# blood-playground

taimei-auth の「事業所の OWNER は必ず 1 人以上残る」「除名した事業所が現在の事業所に残らない」を、Blood の `verify` でモデル検査する。

```bash
export PATH="$HOME/.blood/bin:$PATH"
blood run --release          # 反例の手順を表示する
blood test --release         # 全部の検査
bash postgres/reproduce.sh   # 反例を本物の Postgres 16.8 (使い捨てコンテナ) で再現する
bash tla/check.sh            # 同じ OWNER のモデルを TLA+ (TLC 1.7.4) で検査する。Java が要る
```

| file | モデル |
|---|---|
| `owners.blood` | 離脱・譲渡・昇格・降格・OWNER としての参加と、OWNER 行のロック |
| `current_company.blood` | 除名と、現在の事業所の切り替え |
| `tla/Owners.tla` | `owners.blood` の反例の 4 つの操作を PlusCal で書いたもの |
| `comparison/` | Blood の `verify` を、TLA+、Quint、TypeScript の自作と比べた検証コード ([README](comparison/README.md)) |

## 分かったこと

- OWNER 行のロックでは、譲渡・昇格・2 人の離脱の 4 つが重なると OWNER が 0 人になる。ロックの対象が、待つ前に見えていた OWNER だけだから。3 つまでの全 77,140 通りでは起きない
- OWNER 行のロックでは、3 つの操作でデッドロックも起きる
- 事業所の行を 1 つロックすると、どちらも起きない (4 つの反例と、3 つまでの全通りで確認)
- 除名と切り替えは今の実装で守れている。user 行か membership 行のロックを外すと壊れる

## モデルに入れていないもの

- 事業所の削除、アカウントの削除、招待の期限、監査ログ、外部キーのロック
- ロックを待つ順番。どの待ち手が先に取ることもあるとして調べる
