# fitness-app-backend

筋トレアプリのバックエンド（Go）。

API の仕様は [openapi.yml](openapi.yml) を正とし、そこから Go のコードを生成します。

## コード生成

`openapi.yml` を変更したら、次を実行して `internal/api/api.gen.go` を作り直します。

```txt
go generate ./...
```

`api.gen.go` は自動生成されるので、手で編集しません。

## ビルド確認

```txt
go build ./...
```

## ローカルの DB とマイグレーション

DB のテーブルは `db/migrations/` の SQL で管理します（golang-migrate を使用。インストールは不要）。

```txt
make db-up            # PostgreSQL を起動する
make migrate-up       # まだ流していないマイグレーションをすべて流す
make migrate-down     # 最後のマイグレーションを1つ戻す
make migrate-version  # どこまで流したかを表示する
make migrate-create name=create_users  # 新しいマイグレーションファイルを作る
```

`.env` の値は引用符で囲まずに書きます（`make` は引用符もそのまま値として読むため）。

## 本番の DB にマイグレーションを流す

RDS は外から直接つなげないので、NAT インスタンスを踏み台にして手元の 15432 番を RDS につなぎます。
事前に `session-manager-plugin`（`brew install --cask session-manager-plugin`）と `psql`（`brew install libpq`）を入れておきます。

```txt
export AWS_PROFILE=fitness
aws sso login

make db-tunnel             # ターミナル1：トンネルを開く（開いたままにする。Ctrl+C で閉じる）
make migrate-version-prod  # ターミナル2：どこまで流したかを見る
make migrate-up-prod       # ターミナル2：マイグレーションを流す
make psql-prod             # ターミナル2：中身を確かめる（\dt、SHOW max_connections;）
```

## 旧 TypeScript 版

Hono + Cloudflare Workers で書いていた版は、タグ `ts-final` に残っています。

## 環境変数

| 名前          | 必須 | デフォルト  | 説明                                                   |
| ------------- | ---- | ----------- | ------------------------------------------------------ |
| `PORT`        |      | `8080`      | HTTPサーバーのポート（Cloud Run では自動で設定される） |
| `DB_HOST`     |      | `localhost` | DBのホスト                                             |
| `DB_PORT`     |      | `5432`      | DBのポート                                             |
| `DB_USER`     | ✓    |             | DBのユーザー名                                         |
| `DB_PASSWORD` | ✓    |             | DBのパスワード                                         |
| `DB_NAME`     | ✓    |             | DB名                                                   |
| `DB_SSLMODE`  |      | `require`   | DBとの通信を暗号化するか。ローカルでは `disable`       |

ローカルでは `.env` に書きます。本番（Cloud Run）では Cloud Run の環境変数に設定し、
`DB_PASSWORD` は Secret Manager から渡します。
